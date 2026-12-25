-- Headless tests for the first memory-driven decision: daily gang attacker
-- weights in F.daily. Run with the Luau CLI:
--   luau source/tests/memory-decision.luau
-- No VISE, no game save, no native call and no RNG beyond the existing F.pick.
local F=require("../src/fronts")
local C=require("../src/catalog")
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
local shop=1
for id,p in ipairs(F.catalog) do if p[1]=="Nifty Threads Island Wear" then shop=id end end
local SHOP=F.catalog[shop][1]
-- With equal base weights (26 each), this seed makes the old weights pick M7
-- and the +2 S4S bonus pick S4S. The second seed does the same with two facts.
local FLIP_RNG,FLIP_RNG_TWO=8127,8817
local function world(memory,relations)
    local w={t=0,rng=1,relations=relations or {},memory=memory,feed={}}
    local f=F.ensure(w,C)
    f.owned[shop]=true
    for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
    f.stock[1]=1000
    f.cash=400
    return w,f
end
local function runDaily(memory,rng,relations)
    local w,f=world(memory,relations)
    f.rng=rng
    local events={}
    F.daily(w,C,f,43200,events)
    return w,f,events
end
local function attackEvent(events)
    for _,e in ipairs(events) do
        if e.signal=="War" and e.text:find("are attacking",1,true) then return e end
    end
    return nil
end
local function newMemory()
    return assert(M.new({seed=1}))
end
local function defended(mem,target,opts)
    opts=opts or {}
    local witnessFamily=if opts.family==false then nil else (opts.family or M.family("S4S"))
    local id=assert(M.emit(mem,{type="defended",at=opts.at or 100,target=M.place(target),actor=opts.actor or M.family(C.player),
        place=M.place(target),district=M.district("Vice City"),note=opts.note,witnesses={
            {person=M.person(opts.person or 42),trait=opts.trait or "Hotheaded",loyalty=opts.loyalty or 5,
                family=witnessFamily,district=opts.district or M.district("Vice City")},
        }}))
    return id
end
local function settle(mem,tick)
    local applied,report=assert(M.settle(mem,tick or 1))
    return applied,report
end
-- The pre-memory attacker formula, kept here as the reference for old runs.
local function legacyAttacker(rng,relations)
    local w,f=world(nil,relations)
    local r=rng
    local function pick(n) r=(r*48271)%2147483647 return (r%n)+1 end
    local roll=pick(100)
    if roll>20 then return nil,r end
    local total=0
    for id in pairs(f.owned) do if not f.attacks[id] then total+=F.catalog[id][7] end end
    local rp=pick(total)
    local target
    for id in pairs(f.owned) do
        if not f.attacks[id] then rp-=F.catalog[id][7] if rp<=0 then target=id break end end
    end
    local weights,sum={},0
    for _,family in ipairs(C.rivals) do
        local wgt=1+math.max(0,-F.relation(w,family,C.player))
        weights[family]=wgt
        sum+=wgt
    end
    local p=pick(sum)
    local attacker=C.rivals[1]
    for _,family in ipairs(C.rivals) do
        p-=weights[family]
        if p<=0 then attacker=family break end
    end
    return attacker,r,target
end
local function baseWeight(w,family)
    return 1+math.max(0,-F.relation(w,family,C.player))
end

test("Without memory the daily attacker sequence is the legacy one",function()
    local relations={}
    local function rel(a,b,v) relations[if a<b then a.."/"..b else b.."/"..a]=v end
    rel("S4S",C.player,-60)
    rel("M7",C.player,-10)
    rel("Kolt",C.player,-100)
    for _,rng in ipairs({1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,FLIP_RNG}) do
        for _,relationsCase in ipairs({{},relations}) do
            local expected,expectedRng,target=legacyAttacker(rng,relationsCase)
            local w,f=runDaily(nil,rng,relationsCase)
            local atk=f.attacks[shop]
            if expected then
                assert(atk and atk.gang==expected,"legacy attacker changed at rng "..rng)
                assert(target==shop and f.rng==expectedRng,"legacy rng or target changed at rng "..rng)
            else
                assert(atk==nil and f.rng==expectedRng,"legacy no-attack rng changed")
            end
            for _,family in ipairs(C.rivals) do
                assert(F.memoryBias(w,C,family)==0)
                assert(F.attackWeight(w,C,family)==baseWeight(w,family))
            end
        end
    end
end)

test("A witnessed defended fact raises the weight and flips a chosen attacker",function()
    local mem=newMemory()
    local fact=defended(mem,shop)
    local applied,report=settle(mem,1)
    assert(applied==1 and #report==3,"target plus family and district rumour")
    assert(#M.recent(mem,M.family("S4S"))==1 and #M.recent(mem,M.family("M7"))==0)
    local wNo=world(nil)
    local wMem=world(mem)
    assert(F.memoryBias(wNo,C,"S4S")==0 and F.memoryBias(wMem,C,"S4S")==2)
    assert(F.attackWeight(wMem,C,"S4S")==baseWeight(wNo,"S4S")+2)
    assert(F.attackWeight(wMem,C,"S4S")==28 and F.attackWeight(wMem,C,"M7")==26)
    assert(F.memoryBias(wMem,C,"M7")==0 and F.attackWeight(wMem,C,"M7")==baseWeight(wNo,"M7"))
    local before=assert(M.pack(mem))
    local w0,f0,e0=runDaily(nil,FLIP_RNG)
    local w1,f1,e1=runDaily(mem,FLIP_RNG)
    assert(f0.attacks[shop] and f0.attacks[shop].gang=="M7","the old weights must pick M7")
    assert(f1.attacks[shop] and f1.attacks[shop].gang=="S4S","the memory bonus must flip the pick to S4S")
    assert(f0.rng==f1.rng,"memory must not add an RNG draw")
    local after=assert(M.pack(mem))
    assert(after~=before and after:sub(1,#before)==before,"F.daily appends a decision without rewriting facts")
    assert(#mem.decisions==1 and M.valid(mem))
    local decision=assert(M.getDecision(mem,"d1"))
    assert(decision.kind=="decision" and decision.id=="d1" and decision.at==math.floor(w1.t))
    assert(decision.decider==M.family("S4S") and decision.target==M.place(shop))
    assert(decision.action=="attacked your front "..SHOP)
    assert(decision.effect=="Attacking "..SHOP..".")
    assert(decision.tone=="negative" and #decision.causes==1 and decision.causes[1]==fact)
    assert(M.recentDecisions(mem)[1]==decision and M.recentDecisions(mem,M.family("S4S"))[1]==decision)
    assert(M.stats(mem).decisions==1)
    local event=assert(attackEvent(e1))
    assert(event.signal=="War" and event.who=="Fronts")
    assert(event.cause=="memory" and event.fact==fact)
    assert(event.decision=="d1")
    local sentence="They remember you defending "..SHOP.."."
    assert(event.reason==sentence and event.text:find(sentence,1,true))
    assert(event.text:find("San4San are attacking "..SHOP.."!",1,true))
    assert(event.text:find("$350",1,true),"existing stolen-cash text must remain")
    for _,raw in ipairs({M.place(shop),M.family("S4S"),M.family(C.player),M.person(42)}) do
        assert(not event.text:find(raw,1,true),"raw entity key leaked into text: "..raw)
    end
    assert(not event.text:find("l"..shop.." ",1,true))
    local oldEvent=assert(attackEvent(e0))
    assert(oldEvent.signal=="War" and oldEvent.cause==nil and oldEvent.reason==nil and oldEvent.fact==nil and oldEvent.decision==nil)
    assert(not oldEvent.text:find("remember",1,true))
    -- The decision survives the save projection, restore and a direct Memory unpack.
    local stored=Mail.storage(w1)
    assert(type(stored.memory)=="string" and stored.memory==after)
    assert(type(w1.memory)=="table" and assert(M.pack(w1.memory))==after)
    local restored=copy(stored)
    Mail.restore(restored)
    assert(type(restored.memory)=="table" and M.valid(restored.memory))
    assert(assert(M.pack(restored.memory))==after)
    assert(same(M.recentDecisions(restored.memory),M.recentDecisions(mem)))
    assert(same(M.getDecision(restored.memory,"d1"),decision))
    local direct=assert(M.unpack(stored.memory))
    assert(same(M.getDecision(direct,"d1"),decision) and assert(M.pack(direct))==after)
end)

test("A fact not received by a family does not bias that family",function()
    -- The witness belongs to M7, so only M7 (and not S4S) hears the rumour.
    local mem=newMemory()
    local fact=defended(mem,shop,{family=M.family("M7"),person=50})
    settle(mem,1)
    assert(#M.recent(mem,M.family("M7"))==1 and #M.recent(mem,M.family("S4S"))==0)
    local w=world(mem)
    assert(F.memoryBias(w,C,"S4S")==0 and F.attackWeight(w,C,"S4S")==26)
    assert(F.memoryBias(w,C,"M7")==2 and F.attackWeight(w,C,"M7")==28)
    -- A witness with no family membership spreads to no family ring.
    local lone=newMemory()
    defended(lone,shop,{family=false})
    settle(lone,1)
    local wLone=world(lone)
    for _,family in ipairs(C.rivals) do
        assert(F.memoryBias(wLone,C,family)==0,"unaffiliated witness biased "..family)
    end
    -- A defended fact by another actor is not the player's defence.
    local other=newMemory()
    defended(other,shop,{actor=M.family("Kolt")})
    settle(other,1)
    assert(#M.recent(other,M.family("S4S"))==1,"the fact is in the S4S ring but by another actor")
    local wOther=world(other)
    assert(F.memoryBias(wOther,C,"S4S")==0 and F.attackWeight(wOther,C,"S4S")==26)
    -- An unknown front id in a valid defended fact cannot bias or leak an id.
    local unknown=newMemory()
    defended(unknown,#F.catalog+500)
    settle(unknown,1)
    assert(F.memoryBias(world(unknown),C,"S4S")==0)
end)

test("Several defended facts cap the bonus and the newest one explains",function()
    local mem=newMemory()
    for i=1,5 do defended(mem,shop,{person=40+i,at=100+i}) end
    settle(mem,1)
    assert(#M.recent(mem,M.family("S4S"))==5)
    local w=world(mem)
    assert(F.memoryBias(w,C,"S4S")==F.memoryBiasCap and F.memoryBiasCap==6)
    assert(F.attackWeight(w,C,"S4S")==26+6)
    -- The ring keeps only recent facts; two different fronts, newest wins the explanation.
    local two=newMemory()
    local first=defended(two,shop,{at=100})
    local newest=defended(two,1,{at=101})
    settle(two,1)
    local wTwo=world(two)
    assert(F.memoryBias(wTwo,C,"S4S")==4 and F.attackWeight(wTwo,C,"S4S")==30)
    local w0,f0,e0=runDaily(nil,FLIP_RNG_TWO)
    local w1,f1,e1=runDaily(two,FLIP_RNG_TWO)
    assert(f0.attacks[shop].gang=="M7" and f1.attacks[shop].gang=="S4S")
    assert(f0.rng==f1.rng)
    local event=assert(attackEvent(e1))
    assert(event.cause=="memory" and event.fact==newest)
    assert(event.decision=="d1")
    local newestName=F.catalog[1][1]
    assert(event.reason=="They remember you defending "..newestName..".")
    assert(event.text:find("They remember you defending "..newestName..".",1,true))
    assert(not event.text:find("They remember you defending "..SHOP..".",1,true))
    assert(first~=newest)
    local decision=assert(M.getDecision(two,"d1"))
    assert(decision.causes[1]==newest and decision.target==M.place(shop))
    assert(decision.action=="attacked your front "..SHOP and decision.effect=="Attacking "..SHOP..".")
end)

test("Missing, packed or corrupt memory leaves the attacker unchanged",function()
    local baselineW,baselineF,baselineEvents=runDaily(nil,FLIP_RNG)
    local baselineEvent=assert(attackEvent(baselineEvents))
    local cyclic={version=1,seed=1,tick=0,serial=0,queue={},facts={}}
    cyclic.rings=cyclic
    local variants={
        {name="nil",memory=nil},
        {name="empty",memory=newMemory()},
        {name="packed",memory="M1|1|1|0|||"},
        {name="empty-table",memory={}},
        {name="missing-rings",memory={version=1,seed=1,tick=0,serial=0,queue={},facts={}}},
        {name="handle",memory={version=1,seed=1,tick=0,serial=0,queue={},rings={},facts={},handle=function() end}},
        {name="cyclic",memory=cyclic},
        {name="bad-ring",memory={version=1,seed=1,tick=0,serial=0,queue={},rings={fS4S={"x"}},facts={}}},
        {name="dangling-ring",memory={version=1,seed=1,tick=0,serial=1,queue={},rings={fS4S={1}},facts={}}},
    }
    for _,case in ipairs(variants) do
        local w,f,events=runDaily(case.memory,FLIP_RNG)
        for _,family in ipairs(C.rivals) do
            assert(F.memoryBias(w,C,family)==0,case.name.." must not bias "..family)
            assert(F.attackWeight(w,C,family)==baseWeight(w,family))
        end
        assert(f.attacks[shop] and f.attacks[shop].gang=="M7",case.name.." changed the attacker")
        assert(f.rng==baselineF.rng,case.name.." changed the RNG")
        local event=assert(attackEvent(events))
        assert(same(event,baselineEvent),case.name.." changed the event")
        assert(event.decision==nil)
        if type(case.memory)=="table" and type(case.memory.decisions)=="table" then
            assert(#case.memory.decisions==0,case.name.." must not record a decision")
        end
    end
end)

test("Equal rng and facts produce identical attackers and events",function()
    local function scripted(memory)
        return runDaily(memory,FLIP_RNG)
    end
    local memA=newMemory()
    local idA=defended(memA,shop,{at=100})
    settle(memA,1)
    local memB=assert(M.unpack(assert(M.pack(memA))))
    local wA,fA,eA=scripted(memA)
    local wB,fB,eB=scripted(memB)
    assert(fA.attacks[shop].gang==fB.attacks[shop].gang and fA.rng==fB.rng)
    assert(same(eA,eB),"same memory and rng must produce identical events")
    assert(same(M.recentDecisions(memA),M.recentDecisions(memB)) and #M.recentDecisions(memA)==1)
    assert(assert(M.pack(memA))==assert(M.pack(memB)))
    local memC=newMemory()
    local idC=defended(memC,shop,{at=100})
    settle(memC,1)
    local wC,fC,eC=scripted(memC)
    assert(fC.attacks[shop].gang==fA.attacks[shop].gang and fC.rng==fA.rng)
    assert(same(eC,eA) and idA==idC)
    assert(assert(M.pack(memA))==assert(M.pack(memC)))
end)

test("A refused decision record never blocks the attack",function()
    local mem=newMemory()
    local fact=defended(mem,shop,{at=100})
    settle(mem,1)
    local w,f=world(mem)
    w.t=2000000000 -- beyond the bounded decision date, so recordDecision refuses it
    f.rng=FLIP_RNG
    local events={}
    F.daily(w,C,f,43200,events)
    assert(f.attacks[shop] and f.attacks[shop].gang=="S4S","the attack must still happen")
    assert(f.rng==413655633,"the RNG sequence must not change")
    assert(mem.decisions==nil and M.valid(mem),"a refused record must leave memory without decisions")
    local event=assert(attackEvent(events))
    assert(event.signal=="War" and event.cause=="memory" and event.reason and event.fact==fact)
    assert(event.decision==nil,"no decision id when the record was refused")
    assert(event.text:find("They remember you defending "..SHOP..".",1,true))
end)

test("The daily pass validates the live memory once for every rival",function()
    local mem=newMemory()
    local fact=defended(mem,shop,{at=100})
    settle(mem,1)
    local w,f=world(mem)
    f.rng=FLIP_RNG
    local events={}
    local original=M.valid
    local calls=0
    M.valid=function(...) calls+=1 return original(...) end
    local ok,err=pcall(F.daily,w,C,f,43200,events)
    M.valid=original
    assert(ok,err)
    assert(calls==1,"F.daily validated the memory "..calls.." times for "..#C.rivals.." rivals")
    local event=assert(attackEvent(events))
    assert(event.cause=="memory" and event.fact==fact and event.decision=="d1")
    assert(#M.recentDecisions(mem)==1 and M.valid(mem))
    -- An invalid memory is checked once too and still contributes nothing.
    local bad={version=1,seed=1,tick=0,serial=0,queue={},facts={}}
    bad.rings=bad
    local w2,f2=world(bad)
    f2.rng=FLIP_RNG
    calls=0
    M.valid=function(...) calls+=1 return original(...) end
    local ok2,err2=pcall(F.daily,w2,C,f2,43200,{})
    M.valid=original
    assert(ok2,err2)
    assert(calls==1,"a corrupt memory must be rejected once per daily pass, got "..calls)
    assert(f2.attacks[shop] and f2.attacks[shop].gang=="M7")
end)

print(string.format("All %d memory decision tests passed",passed))
