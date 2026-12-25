-- Headless tests for the gang grievance fact and its memory-driven decision.
-- Run with the Luau CLI:
--   luau source/tests/memory-grievance.luau
-- No VISE, no game save, no native call and no extra RNG.
local campaign=require("../src/sim")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars,cfg.encounters,cfg.hunts=false,false,false
cfg.firstText,cfg.betweenJobs,cfg.firstWar,cfg.warGap,cfg.warAt,cfg.firstEvent=1e12,1e12,1e12,1e12,1e12,1e12
local S=campaign(C,cfg)
local F=require("../src/frontsui").fronts
local M=require("../src/memory").memory
local Mail=require("../src/mail")
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end
local function copy(v,seen)
    if type(v)~="table" then return v end
    seen=seen or {}
    if seen[v] then return seen[v] end
    local out={}
    seen[v]=out
    for k,val in pairs(v) do out[copy(k,seen)]=copy(val,seen) end
    return out
end
local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function contains(list,value)
    for _,v in ipairs(list) do if v==value then return true end end
    return false
end
local function idOf(name)
    for id,p in ipairs(F.catalog) do if p[1]==name then return id end end
    error("missing front "..name)
end
local function bank(amount)
    local wallet={balance=amount,spent=0}
    local function call(name,sig,bucket,delta)
        assert(name=="VISE::_ADD_CASH" and sig=="u32,i64->i64" and bucket==F.bankBucket)
        if delta==0 then return wallet.balance end
        if wallet.balance+delta<0 then return wallet.balance end
        wallet.balance+=delta
        if delta<0 then wallet.spent-=delta end
        return wallet.balance
    end
    return wallet,call
end
local function attackEvent(events)
    for _,e in ipairs(events) do
        if e.signal=="War" and e.text:find("are attacking",1,true) then return e end
    end
    return nil
end
local function pairKey(a,b)
    return if a<b then a.."/"..b else b.."/"..a
end
local function setRelation(w,family,value)
    w.relations[pairKey(family,C.player)]=value
end
local shop=idOf("Callus - Decor District")
local SHOP=F.catalog[shop][1]
local bankId=idOf("Gibson Brothers Bank")
local function attackOnce(seed)
    local w=S.new(seed or 810)
    local f=w.fronts
    local b,call=bank(500000)
    f.estate[shop]="M7"
    return w,f,b,call
end
local function settledAttack(seed)
    local w,f,b,call=attackOnce(seed or 820)
    local ok,msg,factId=F.attackGang(w,C,shop,call)
    assert(ok and type(factId)=="number",msg)
    local applied,report=assert(M.settle(w.memory,1))
    assert(applied==1 and #report==1 and report[1].to==M.family("M7") and report[1].channel=="target")
    return w,f,factId
end
local function forceM7(w)
    for _,family in ipairs(C.rivals) do setRelation(w,family,if family=="M7" then -100 else 0) end
end

test("Memory grievance accepts a person or family target with the same G code",function()
    local mem=assert(M.new({seed=1}))
    assert(M.types.grievance.code=="G" and M.types.grievance.valence==-1 and M.types.grievance.gravity==1)
    assert(contains(M.types.grievance.targets,"person") and contains(M.types.grievance.targets,"family"))
    assert(not contains(M.types.betrayal.targets,"family") and not contains(M.types.loss.targets,"family"))
    local id=assert(M.emit(mem,{type="grievance",at=100,actor=M.family(C.player),target=M.family("Kolt"),
        place=M.place(shop),note="Lost the front",value=-1}))
    local applied,report=assert(M.settle(mem,1))
    assert(applied==1 and #report==1)
    local fact=M.get(mem,id)
    assert(fact.type=="grievance" and fact.actor==M.family(C.player) and fact.target==M.family("Kolt"))
    assert(fact.place==M.place(shop) and fact.value==-1 and fact.note=="Lost the front")
    assert(#fact.witnesses==0 and #fact.deliveries==1)
    assert(fact.deliveries[1].to==M.family("Kolt") and fact.deliveries[1].channel=="target" and fact.deliveries[1].via=="")
    assert(#M.recent(mem,M.family("Kolt"))==1 and #M.recent(mem,M.family("S4S"))==0)
    local packed=assert(M.pack(mem))
    assert(packed:find("~G~",1,true),"grievance keeps its G pack code")
    local restored=assert(M.unpack(packed))
    assert(M.valid(restored) and assert(M.pack(restored))==packed)
    local rf=M.get(restored,id)
    assert(rf.type=="grievance" and rf.target==M.family("Kolt") and rf.place==M.place(shop))
    -- Person targets and the other fact types keep their existing scope.
    assert(M.emit(mem,{type="grievance",at=101,actor=M.person(1),target=M.person(2)}))
    assert(not M.emit(mem,{type="grievance",at=102,target=M.place(1)}))
    assert(not M.emit(mem,{type="betrayal",at=103,target=M.family("Kolt")}))
    assert(not M.emit(mem,{type="loss",at=104,target=M.family("Kolt")}))
    assert(M.valid(mem))
end)

test("A successful attackGang emits one grievance for the robbed family",function()
    local w,f,b,call=attackOnce(810)
    local before=assert(M.pack(w.memory))
    local ok,msg,factId=F.attackGang(w,C,shop,call)
    assert(ok and type(factId)=="number" and factId==1,msg)
    assert(f.estate[shop]==nil and f.owned[shop]==true and b.balance==489000)
    assert(#w.memory.queue==1 and w.memory.serial==1)
    local fact=M.get(w.memory,factId)
    assert(fact.type=="grievance" and fact.actor==M.family(C.player) and fact.target==M.family("M7"))
    assert(fact.place==M.place(shop) and fact.at==math.floor(w.t) and fact.note=="Lost the front" and fact.value==-1)
    assert(fact.settled==0 and #fact.witnesses==0 and #fact.deliveries==0)
    assert(M.valid(w.memory))
    local pendingPack=assert(M.pack(w.memory))
    assert(pendingPack:find("~G~",1,true) and not before:find("~G~",1,true),"the pending grievance is packed as type G")
    local applied,report=assert(M.settle(w.memory,1))
    assert(applied==1 and #report==1 and report[1].fact==factId)
    assert(report[1].to==M.family("M7") and report[1].channel=="target" and report[1].confirmed==true and report[1].rumor==false)
    assert(assert(M.settle(w.memory,1))==0)
    assert(M.get(w.memory,factId).settled==1 and #M.recent(w.memory,M.family("M7"))==1)
    assert(#M.recent(w.memory,M.family("S4S"))==0)
    local packed=assert(M.pack(w.memory))
    local restored=assert(M.unpack(packed))
    assert(M.valid(restored) and assert(M.pack(restored))==packed)
    assert(M.get(restored,factId).target==M.family("M7") and M.get(restored,factId).place==M.place(shop))
end)

test("F.input returns an Attack outcome carrying the emitted grievance id",function()
    local w=S.new(817)
    local f=w.fronts
    local b,call=bank(500000)
    f.estate[shop]="M7"
    local filters=F.defaultHomeFilters()
    local rows=F.rows(w,C,2,filters)
    local at=assert(table.find(rows,shop))
    local ui={tab=1,fronts={mode=2,at=at,confirm=shop,filters=filters}}
    local outcome=F.input(ui,w,S,C,{},0,0,true,nil,call)
    assert(type(outcome)=="table" and outcome.action=="Attack" and outcome.id==shop and outcome.ok==true)
    assert(type(outcome.fact)=="number" and outcome.fact==w.memory.serial and #w.memory.queue==1)
    assert(f.owned[shop]==true and f.estate[shop]==nil)
    assert(M.get(w.memory,outcome.fact).type=="grievance" and M.get(w.memory,outcome.fact).target==M.family("M7"))
end)

test("Failed attacks emit nothing and a bad memory never blocks an attack",function()
    -- Insufficient funds: the debit fails before any state change or fact.
    local w,f,b,call=attackOnce(811)
    local broke=bank(0)
    local serial=w.memory.serial
    local ok,msg,factId=F.attackGang(w,C,shop,broke.call)
    assert(not ok and factId==nil and #w.memory.queue==0 and w.memory.serial==serial and f.estate[shop]=="M7")
    -- Not a rival front.
    local w2=S.new(812)
    local b2,call2=bank(500000)
    local ok2,msg2,id2=F.attackGang(w2,C,shop,call2)
    assert(not ok2 and id2==nil and #w2.memory.queue==0 and b2.balance==500000)
    -- Force too low: the private bank cannot be taken at the start.
    local w3,f3,b3,call3=attackOnce(813)
    f3.estate[bankId]="Guardia"
    local ok3,msg3,id3=F.attackGang(w3,C,bankId,call3)
    assert(not ok3 and id3==nil and #w3.memory.queue==0 and f3.estate[bankId]=="Guardia" and b3.balance==500000)
    -- Missing memory.
    local wa=S.new(814)
    local ba,calla=bank(500000)
    wa.memory=nil
    wa.fronts.estate[shop]="M7"
    local oka,msga,ida=F.attackGang(wa,C,shop,calla)
    assert(oka and ida==nil and wa.fronts.owned[shop] and wa.fronts.estate[shop]==nil,msga)
    -- Corrupt memory that the emitter refuses safely.
    local wb=S.new(815)
    local bb,callb=bank(500000)
    wb.memory={version=1,queue="bad",rings={},facts={}}
    wb.fronts.estate[shop]="M7"
    local okb,msgb,idb=F.attackGang(wb,C,shop,callb)
    assert(okb and idb==nil and wb.fronts.owned[shop] and wb.fronts.estate[shop]==nil,msgb)
    assert(type(wb.memory)=="table" and wb.memory.queue=="bad")
    -- Full queue: the emit is refused, the attack still succeeds.
    local wc=S.new(816)
    local bc,callc=bank(500000)
    wc.fronts.estate[shop]="M7"
    for i=1,M.limits.queue do
        assert(M.emit(wc.memory,{type="favor",at=i,target=M.person(1000+i)}))
    end
    local serialC=wc.memory.serial
    local okc,msgc,idc=F.attackGang(wc,C,shop,callc)
    assert(okc and idc==nil and wc.fronts.owned[shop] and wc.fronts.estate[shop]==nil,msgc)
    assert(#wc.memory.queue==M.limits.queue and wc.memory.serial==serialC and M.valid(wc.memory))
end)

test("A direct grievance biases the robbed family, not another one, and caps at six",function()
    local w,f,fact=settledAttack(820)
    w.relations={}
    assert(F.memoryBias(w,C,"M7")==2)
    assert(F.attackWeight(w,C,"M7")==1+math.max(0,-F.relation(w,"M7",C.player))+2)
    assert(F.memoryBias(w,C,"S4S")==0 and F.attackWeight(w,C,"S4S")==26)
    assert(F.memoryBias(w,C,"Kolt")==0)
    -- A grievance against another family biases only that family.
    local other=S.new(821)
    assert(M.emit(other.memory,{type="grievance",at=10,actor=M.family(C.player),target=M.family("Kolt"),place=M.place(shop)}))
    assert(M.settle(other.memory,1)==1)
    assert(F.memoryBias(other,C,"Kolt")==2 and F.memoryBias(other,C,"M7")==0 and F.memoryBias(other,C,"S4S")==0)
    -- Four direct grievances cap the bonus at 6.
    local capped=S.new(822)
    for i=1,4 do
        assert(M.emit(capped.memory,{type="grievance",at=10+i,actor=M.family(C.player),target=M.family("M7"),place=M.place(shop)}))
    end
    assert(M.settle(capped.memory,1)==4)
    assert(#M.recent(capped.memory,M.family("M7"))==4)
    assert(F.memoryBias(capped,C,"M7")==F.memoryBiasCap and F.memoryBiasCap==6)
    assert(F.attackWeight(capped,C,"M7")==26+6)
    -- A defended rumour and a grievance mix, still capped at 6.
    local mixed=S.new(823)
    assert(M.emit(mixed.memory,{type="defended",at=10,target=M.place(shop),actor=M.family(C.player),witnesses={
        {person=M.person(42),trait="Hotheaded",loyalty=5,family=M.family("M7")},
    }}))
    for i=1,2 do
        assert(M.emit(mixed.memory,{type="grievance",at=11+i,actor=M.family(C.player),target=M.family("M7"),place=M.place(shop)}))
    end
    assert(M.settle(mixed.memory,1)==3)
    assert(F.memoryBias(mixed,C,"M7")==6)
end)

test("The daily pick flips to the grieving gang and records a causal decision",function()
    local w,f,fact=settledAttack(830)
    w.relations={}
    w.t=500
    for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
    f.stock[1]=1000 f.cash=400 f.rng=1731
    local events={}
    F.daily(w,C,f,43200,events)
    assert(f.attacks[shop] and f.attacks[shop].gang=="M7","the grievance must flip S4S to M7 at this draw")
    local w0=S.new(831)
    local f0=w0.fronts
    w0.memory=nil w0.relations={}
    f0.owned[shop]=true
    for _,family in ipairs(C.rivals) do f0.gangFunds[family]=0 end
    f0.stock[1]=1000 f0.cash=400 f0.rng=1731
    local events0={}
    F.daily(w0,C,f0,43200,events0)
    assert(f0.attacks[shop] and f0.attacks[shop].gang=="S4S","the old weights must pick S4S")
    assert(f.rng==f0.rng,"the grievance must not add an RNG draw")
    local event=assert(attackEvent(events))
    assert(event.who=="Fronts" and event.signal=="War")
    assert(event.cause=="memory" and event.fact==fact and event.decision=="d1")
    local reason="They remember you taking "..SHOP.."."
    assert(event.reason==reason and event.text:find(reason,1,true))
    assert(event.text:find("are attacking "..SHOP.."!",1,true))
    for _,raw in ipairs({M.place(shop),M.family("M7"),M.family(C.player),M.person(42)}) do
        assert(not event.text:find(raw,1,true),"raw entity key leaked into text: "..raw)
    end
    local decision=assert(M.getDecision(w.memory,"d1"))
    assert(decision.kind=="decision" and decision.id=="d1" and decision.at==500)
    assert(decision.decider==M.family("M7") and decision.target==M.place(shop))
    assert(decision.action=="attacked your front "..SHOP)
    assert(decision.effect=="Attacking "..SHOP..".")
    assert(decision.tone=="negative" and #decision.causes==1 and decision.causes[1]==fact)
    assert(#M.recentDecisions(w.memory)==1 and M.recentDecisions(w.memory,M.family("M7"))[1]==decision)
    assert(M.valid(w.memory))
    local baselineEvent=assert(attackEvent(events0))
    assert(baselineEvent.cause==nil and baselineEvent.reason==nil and baselineEvent.fact==nil and baselineEvent.decision==nil)
    -- Save/restore and direct unpack keep the grievance and the decision.
    local stored=Mail.storage(w)
    assert(type(stored.memory)=="string")
    local restored=copy(stored)
    Mail.restore(restored)
    assert(type(restored.memory)=="table" and M.valid(restored.memory))
    assert(assert(M.pack(restored.memory))==stored.memory)
    assert(same(M.getDecision(restored.memory,"d1"),decision))
    assert(same(M.get(restored.memory,fact),M.get(w.memory,fact)))
    local direct=assert(M.unpack(stored.memory))
    assert(same(M.getDecision(direct,"d1"),decision) and M.get(direct,fact).type=="grievance")
    assert(assert(M.pack(direct))==stored.memory)
end)

test("With mixed facts the newest one is cited deterministically",function()
    local function runWith(order)
        local w=S.new(840)
        local f=w.fronts
        local ids={}
        if order=="grievance-last" then
            ids.defended=assert(M.emit(w.memory,{type="defended",at=100,target=M.place(shop),actor=M.family(C.player),witnesses={
                {person=M.person(42),trait="Hotheaded",loyalty=5,family=M.family("M7")},
            }}))
            ids.grievance=assert(M.emit(w.memory,{type="grievance",at=101,actor=M.family(C.player),target=M.family("M7"),place=M.place(shop)}))
        else
            ids.grievance=assert(M.emit(w.memory,{type="grievance",at=100,actor=M.family(C.player),target=M.family("M7"),place=M.place(shop)}))
            ids.defended=assert(M.emit(w.memory,{type="defended",at=101,target=M.place(shop),actor=M.family(C.player),witnesses={
                {person=M.person(42),trait="Hotheaded",loyalty=5,family=M.family("M7")},
            }}))
        end
        assert(M.settle(w.memory,1)==2)
        assert(F.memoryBias(w,C,"M7")==4)
        forceM7(w)
        w.t=700
        f.owned[shop]=true
        for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
        f.stock[1]=1000 f.cash=400 f.rng=8127
        local events={}
        F.daily(w,C,f,43200,events)
        assert(f.attacks[shop] and f.attacks[shop].gang=="M7")
        return w,ids,assert(attackEvent(events))
    end
    local w1,ids1,e1=runWith("grievance-last")
    assert(e1.fact==ids1.grievance and e1.reason=="They remember you taking "..SHOP..".")
    assert(M.getDecision(w1.memory,"d1").causes[1]==ids1.grievance)
    local w2,ids2,e2=runWith("defended-last")
    assert(e2.fact==ids2.defended and e2.reason=="They remember you defending "..SHOP..".")
    assert(M.getDecision(w2.memory,"d1").causes[1]==ids2.defended)
end)

print(string.format("All %d memory grievance tests passed",passed))
