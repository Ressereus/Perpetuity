-- Headless tests for the Memory bus. Run with the Luau CLI:
--   luau source/tests/memory.luau
-- No VISE, no game, no save, no native call, no wall clock and no RNG.
local M=require("../src/memory").memory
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
local function fresh(seed)
    local mem,err=M.new({seed=seed or 7})
    assert(mem,err)
    return mem
end
local function person(n) return assert(M.person(n)) end
local function family(id) return assert(M.family(id)) end
local function place(n) return assert(M.place(n)) end
local function district(id) return assert(M.district(id)) end
local function emit(mem,event)
    local id,err=M.emit(mem,event)
    assert(id,err)
    return id
end
local function settle(mem,tick)
    local applied,report=M.settle(mem,tick)
    assert(applied,report)
    assert(type(applied)=="number" and type(report)=="table")
    return applied,report
end
local function emitSettle(mem,tick,event)
    local id=emit(mem,event)
    local applied,report=settle(mem,tick)
    assert(applied>=1)
    return id,report
end
local function refused(fn,...)
    local ok,a,b=pcall(fn,...)
    assert(ok,"unexpected Luau error: "..tostring(a))
    assert(a==nil,"operation should have been refused, got "..tostring(a))
    assert(type(b)=="string" and #b>0,"refusal must include an error string")
    return b
end

test("Built-in catalogue exposes typed semantics and scopes",function()
    local names={"favor","grievance","defended","betrayal","humiliation","interrogation","recruitment","loss"}
    for _,name in ipairs(names) do
        local d=M.types[name]
        assert(type(d)=="table","missing type "..name)
        assert(d.name==name and type(d.code)=="string" and #d.code>=1 and #d.code<=3)
        assert(d.valence>=-2 and d.valence<=2 and d.gravity>=1 and d.gravity<=3)
        assert(type(d.channels)=="table" and type(d.targets)=="table" and #d.targets>=1)
        assert(M.type(name)==d and M.type(d.code)==d)
    end
    assert(M.types.favor.valence==2 and M.types.grievance.valence<0)
    assert(M.types.defended.place==true and M.types.defended.targets[1]=="place")
    for _,name in ipairs({"betrayal","loss"}) do assert(M.types[name].gravity==3) end
    assert(#M.types.favor.channels==2 and #M.types.loss.channels==3)
end)

test("Catalogue is extensible but refuses duplicates and malformed specs",function()
    local d,err=M.defineType({name="tipoff",code="T1",valence=1,gravity=2,channels={"kin","family"},targets={"person"}})
    assert(d,err)
    assert(M.type("tipoff")==d and M.type("T1")==d and d.place==false)
    assert(not M.defineType({name="tipoff",code="T2",valence=1,gravity=1,channels={}}))
    assert(not M.defineType({name="other",code="T1",valence=1,gravity=1,channels={}}))
    assert(not M.defineType({name="bad name",code="T3",valence=1,gravity=1,channels={}}))
    assert(not M.defineType({name="badcode",code="x",valence=1,gravity=1,channels={}}))
    assert(not M.defineType({name="badval",code="T4",valence=9,gravity=1,channels={}}))
    assert(not M.defineType({name="badgrav",code="T5",valence=1,gravity=0,channels={}}))
    assert(not M.defineType({name="badchan",code="T6",valence=1,gravity=1,channels={"radio"}}))
    assert(not M.defineType({name="badfield",code="T7",valence=1,gravity=1,channels={},bogus=true}))
    assert(not M.defineType({name="badtarget",code="T8",valence=1,gravity=1,channels={},targets={"ghost"}}))
    assert(not M.defineType("tipoff"))
end)

test("Entity keys are canonical and reject delimiters or invalid ids",function()
    assert(person(42)=="p42" and M.kindOf("p42")=="person")
    assert(family("Kolt")=="fKolt" and M.kindOf("fKolt")=="family")
    assert(place(12)=="l12" and M.kindOf("l12")=="place")
    assert(district("Decor District")=="dDecor District" and M.kindOf("dDecor District")=="district")
    for _,bad in ipairs({"p0","p01","p-1","p1.5","p","x42","l","f","d","p9999999999","p1|x","fA:B","dA;B","fA,B","fA+B","p1 "}) do
        assert(M.kindOf(bad)==nil,"accepted invalid entity key "..bad)
    end
    assert(not M.entity("ghost",1) and not M.entity("person",0) and not M.entity("place",1.5))
    assert(not M.entity("family","A|B") and not M.entity("district",""))
end)

test("Typed emission validates and assigns stable ids without applying",function()
    local mem=fresh(7)
    local event={type="grievance",at=100,target=person(5),actor=person(9),value=-2,note="Shoved at the door",witnesses={
        {person=person(7),trait="Hotheaded",loyalty=2,family=family("Kolt"),district=district("Vice City"),kin={person(8)}},
    }}
    local id=emit(mem,event)
    assert(id==1 and mem.serial==1 and #mem.queue==1)
    local fact=M.get(mem,id)
    assert(fact.id==1 and fact.type=="grievance" and fact.at==100 and fact.settled==0 and fact.cause==nil)
    assert(fact.value==-2 and fact.note=="Shoved at the door" and fact.actor==person(9) and fact.target==person(5))
    assert(#fact.witnesses==1 and fact.witnesses[1].trait=="Hotheaded" and fact.witnesses[1].loyalty==2)
    assert(#fact.witnesses[1].kin==1 and fact.witnesses[1].kin[1]==person(8))
    assert(#fact.deliveries==0 and #M.recent(mem,person(5))==0,"emit must not apply anything")
    assert(M.valid(mem))
    local bad={
        {type="unknown",at=1,target=person(1)},
        {type="grievance",at=-1,target=person(1)},
        {type="grievance",at=0/0,target=person(1)},
        {type="grievance",at=math.huge,target=person(1)},
        {type="grievance",at=1.5,target=person(1)},
        {type="grievance",at=1,target="nope"},
        {type="defended",at=1,target=person(1)},
        {type="grievance",at=1,target=place(1)},
        {type="grievance",at=1,target=person(1),actor=place(1)},
        {type="grievance",at=1,target=person(1),place=person(2)},
        {type="grievance",at=1,target=person(1),district=family("Kolt")},
        {type="grievance",at=1,target=person(1),value=9},
        {type="grievance",at=1,target=person(1),note="bad|note"},
        {type="grievance",at=1,target=person(1),note=string.rep("x",M.limits.note+1)},
        {type="grievance",at=1,target=person(1),unknown=true},
        {type="grievance",at=1,target=person(1),witnesses={{person=person(1),trait="Sleepy"}}},
        {type="grievance",at=1,target=person(1),witnesses={{person=person(1),loyalty=6}}},
        {type="grievance",at=1,target=person(1),witnesses={{person=person(1),family=person(2)}}},
        {type="grievance",at=1,target=person(1),witnesses={{person=person(1),extra=1}}},
        {type="grievance",at=1,target=person(1),witnesses={{person=person(1)},{person=person(1)}}},
        {type="grievance",at=1,target=person(1),witnesses={{person=person(1),kin={person(2),person(2),person(3),person(4),person(5)}}}},
    }
    local before=M.pack(mem)
    for _,case in ipairs(bad) do refused(M.emit,mem,case) end
    assert(M.pack(mem)==before,"rejected emissions must not change state or consume ids")
    local id2=emit(mem,{type="favor",at=101,target=person(5)})
    assert(id2==2 and M.get(mem,2).value==2,"default value comes from the type valence")
end)

test("Bounded queue refuses overflow and recovers after settle",function()
    local mem=fresh(11)
    local ids={}
    for i=1,M.limits.queue do
        ids[i]=emit(mem,{type="favor",at=i,target=person(1+i)})
    end
    assert(#mem.queue==M.limits.queue and mem.queue[1]==ids[1] and mem.queue[#mem.queue]==ids[#ids])
    refused(M.emit,mem,{type="favor",at=99,target=person(999)})
    assert(mem.serial==M.limits.queue,"overflow must not consume a serial")
    local applied,report=settle(mem,10)
    assert(applied==M.limits.queue and #mem.queue==0 and #report==M.limits.queue)
    local nextId=emit(mem,{type="favor",at=100,target=person(500)})
    assert(nextId==M.limits.queue+1 and M.valid(mem))
end)

test("Settle applies once per strictly newer tick and reports every delivery",function()
    local mem=fresh(3)
    local id=emit(mem,{type="grievance",at=55,target=person(1),note="Shoved",witnesses={
        {person=person(2),trait="Loyal",loyalty=1,family=family("Kolt"),district=district("Vice City"),kin={person(3)}},
    }})
    local applied,report=settle(mem,100)
    assert(applied==1 and #report==3,"grievance to Loyal witness reaches target, family and kin")
    assert(report[1].fact==id and report[1].to==person(1) and report[1].channel=="target")
    assert(report[1].confirmed==true and report[1].rumor==false and report[1].via=="")
    assert(report[1].cause==nil and report[1].at==55 and report[1].note=="Shoved")
    assert(report[2].fact==id and report[2].to==family("Kolt") and report[2].channel=="family")
    assert(report[2].confirmed==false and report[2].rumor==true and report[2].via==person(2))
    assert(report[2].trait=="Loyal" and report[2].loyalty==1)
    assert(report[3].to==person(3) and report[3].channel=="kin" and report[3].via==person(2))
    local again,empty=settle(mem,100)
    assert(again==0 and #empty==0 and #M.recent(mem,person(1))==1 and #M.recent(mem,family("Kolt"))==1)
    local older=settle(mem,99)
    assert(older==0)
    emit(mem,{type="favor",at=56,target=person(4)})
    local same=settle(mem,100)
    assert(same==0 and #mem.queue==1,"a new emission waits for a strictly newer tick")
    local later=settle(mem,101)
    assert(later==1 and #mem.queue==0 and #M.recent(mem,person(4))==1)
    assert(M.valid(mem))
end)

test("Rings keep only recent facts and evict the oldest entry",function()
    local mem=fresh(5)
    local target=person(77)
    local ids={}
    for i=1,M.limits.ring+5 do
        ids[i]=emitSettle(mem,i*10,{type="favor",at=i,target=target})
    end
    local recent=M.recent(mem,target)
    assert(#recent==M.limits.ring)
    for i=1,#recent do assert(recent[i].id==ids[#ids-i+1],"recent must be newest first") end
    assert(#M.recent(mem,target,2)==2 and M.recent(mem,target,2)[1].id==ids[#ids])
    assert(#M.recent(mem,target,999)==M.limits.ring)
    assert(#mem.rings[target]==M.limits.ring)
    assert(M.get(mem,ids[1])==nil,"facts that left every ring are dropped")
    assert(#M.recent(mem,person(78))==0)
    assert(M.valid(mem))
end)

test("Storage bounds hold under sustained emissions across many entities",function()
    local mem=fresh(9)
    for round=1,6 do
        for i=1,M.limits.queue do
            local n=(round-1)*M.limits.queue+i
            local target=if n%2==0 then person(n) else place(n)
            emit(mem,{type=if n%2==0 then "grievance" else "defended",at=n,target=target,
                actor=family("Kolt"),place=if n%2==1 then target else nil,district=district("Vice City"),
                note="Round "..round,witnesses={
                    {person=person(n),trait="Hotheaded",loyalty=2,family=family("Kolt"),district=district("Vice City"),kin={person(n+1),person(n+2)}},
                }})
        end
        local applied=settle(mem,round)
        assert(applied==M.limits.queue)
        local s=M.stats(mem)
        assert(s.facts<=M.limits.facts and s.pending==0)
        assert(s.entities<=M.limits.entities and s.entries<=M.limits.entities*M.limits.ring)
        assert(s.bytes<=M.limits.bytes)
        assert(M.valid(mem))
    end
    local ok,err=M.valid(mem)
    assert(ok,err)
end)

test("Pure propagation follows temperament, loyalty and gravity",function()
    local wLoyal={person=person(10),trait="Loyal",loyalty=1,family=family("Kolt"),district=district("Vice City"),kin={person(11)}}
    local wHot={person=person(20),trait="Hotheaded",loyalty=1,family=family("S4S"),district=district("Decor District"),kin={person(21)}}
    local wCautious={person=person(30),trait="Cautious",loyalty=2,family=family("M7"),district=district("Vice City"),kin={person(31)}}
    local wResourceful={person=person(40),trait="Resourceful",loyalty=1,family=family("Kingfishers"),district=district("Vice City"),kin={person(41)}}
    local wBold={person=person(50),trait="Bold",loyalty=1,family=family("FinalChapter"),district=district("Vice City"),kin={person(51)}}
    -- Gravity 1 grievance: personal channels only.
    local g=assert(M.propagate({type="grievance",target=person(1)},{
        wLoyal,wHot,wCautious,wResourceful,wBold,
    }))
    assert(#g==8,"target plus Loyal kin/family, Hot kin/family, Cautious kin, Bold kin/family")
    assert(g[1].to==person(1) and g[1].channel=="target")
    -- The target delivery has an empty via; inspect per-witness deliveries directly.
    local function byVia(list,via)
        local out={}
        for _,d in ipairs(list) do if d.via==via then out[#out+1]=d.channel..":"..d.to end end
        return out
    end
    local loyal=byVia(g,person(10))
    assert(#loyal==2 and loyal[1]=="family:fKolt" and loyal[2]=="kin:p11","Loyal loyalty 1 tells family then kin")
    local hot=byVia(g,person(20))
    assert(#hot==2 and hot[1]=="family:fS4S" and hot[2]=="kin:p21","Hotheaded cannot use district for a private grievance")
    local cautious=byVia(g,person(30))
    assert(#cautious==1 and cautious[1]=="kin:p31","Cautious loyalty 2 only tells kin")
    local resourceful=byVia(g,person(40))
    assert(#resourceful==0,"Resourceful loyalty 1 keeps a minor grievance quiet")
    local bold=byVia(g,person(50))
    assert(#bold==2 and bold[1]=="family:fFinalChapter" and bold[2]=="kin:p51")
    -- Humiliation is public and gravity 2: effective loyalty +1.
    local h=assert(M.propagate({type="humiliation",target=person(1)},{wLoyal,wHot,wCautious,wResourceful,wBold}))
    local hLoyal=byVia(h,person(10))
    assert(#hLoyal==1 and hLoyal[1]=="family:fKolt")
    local hHot=byVia(h,person(20))
    assert(#hHot==2 and hHot[1]=="family:fS4S" and hHot[2]=="district:dDecor District")
    local hCautious=byVia(h,person(30))
    assert(#hCautious==0,"Cautious loyalty 2 stays quiet about a public humiliation")
    local hResourceful=byVia(h,person(40))
    assert(#hResourceful==1 and hResourceful[1]=="family:fKingfishers","Resourceful loyalty 1 + gravity 2 reaches family only")
    local hBold=byVia(h,person(50))
    assert(#hBold==2 and hBold[1]=="family:fFinalChapter" and hBold[2]=="district:dVice City")
    -- Betrayal gravity 3: effective loyalty +2; Cautious loyalty 3 reaches 5 and tells everyone.
    local wCautiousHigh={person=person(32),trait="Cautious",loyalty=3,family=family("M7"),district=district("Vice City"),kin={person(33)}}
    local b=assert(M.propagate({type="betrayal",target=person(1)},{wCautiousHigh}))
    local bc=byVia(b,person(32))
    assert(#bc==3 and bc[1]=="family:fM7" and bc[2]=="district:dVice City" and bc[3]=="kin:p33")
    -- Cautious at maximum loyalty but gravity 1 only reaches kin (effective 5 actually reaches all).
    local wCautiousMax={person=person(34),trait="Cautious",loyalty=5,family=family("M7"),district=district("Vice City"),kin={person(35)}}
    local gMax=assert(M.propagate({type="grievance",target=person(1)},{wCautiousMax}))
    assert(#byVia(gMax,person(34))==2,"grievance channels still block district even at maximum loyalty")
    -- Neutral defaults and missing recipients.
    local neutral=assert(M.propagate({type="favor",target=person(1)},{{person=person(60)}}))
    assert(#neutral==1 and neutral[1].channel=="target","a witness without recipients adds nothing")
end)

test("Propagation is ordered, deduplicated and capped",function()
    local witnesses={}
    for i=1,M.limits.witnesses do
        witnesses[i]={person=person(100+i),trait="Hotheaded",loyalty=5,family=family("Kolt"),district=district("Vice City"),kin={person(200+i),person(300+i),person(400+i),person(500+i)}}
    end
    local fact={type="loss",target=person(1),place=place(2)}
    local snapshot=copy(fact)
    local wsSnapshot=copy(witnesses)
    local out=assert(M.propagate(fact,witnesses))
    assert(same(fact,snapshot) and same(witnesses,wsSnapshot),"propagate must not mutate inputs")
    assert(#out==M.limits.deliveries,"deliveries must be capped at "..M.limits.deliveries)
    assert(out[1].to==person(1) and out[1].channel=="target")
    local seen={}
    for _,d in ipairs(out) do
        assert(not seen[d.to],"duplicate recipient "..d.to)
        seen[d.to]=true
    end
    assert(out[2].to==family("Kolt") and out[2].channel=="family" and out[2].via==person(101))
    assert(out[3].to==district("Vice City") and out[3].channel=="district")
    assert(out[4].to==person(201) and out[4].channel=="kin")
    assert(out[5].to==person(301) and out[5].channel=="kin")
    -- A recipient already present (target also listed as kin/family) is never added twice.
    local dup=assert(M.propagate({type="favor",target=person(1)},{
        {person=person(2),trait="Loyal",loyalty=5,family=family("Kolt"),district=district("Vice City"),kin={person(1),person(3),person(3)}},
    }))
    local count=0
    for _,d in ipairs(dup) do if d.to==person(1) then count+=1 end end
    assert(count==1 and #dup==3,"target, family and unique kin only")
end)

test("Facts without witnesses stay with their direct target and place",function()
    local mem=fresh(2)
    local id=emitSettle(mem,10,{type="grievance",at=10,target=person(5),actor=person(9)})
    local fact=M.get(mem,id)
    assert(#fact.deliveries==1 and fact.deliveries[1].to==person(5) and fact.deliveries[1].channel=="target")
    assert(#M.recent(mem,person(5))==1 and #M.recent(mem,person(9))==0)
    local s=M.stats(mem)
    assert(s.entities==1 and s.entries==1)
    -- A place-bound type delivers to an explicit place as well as the target.
    local dId=emitSettle(mem,20,{type="defended",at=20,target=place(12),place=place(13),actor=family("Kolt")})
    local dfact=M.get(mem,dId)
    assert(#dfact.deliveries==2 and dfact.deliveries[1].channel=="target" and dfact.deliveries[2].channel=="place")
    assert(dfact.deliveries[2].to==place(13) and #M.recent(mem,place(12))==1 and #M.recent(mem,place(13))==1)
    assert(M.valid(mem))
end)

test("Settle feedback carries cause and confirmed/rumour flags",function()
    local mem=fresh(13)
    local parent=emitSettle(mem,10,{type="favor",at=10,target=person(1),actor=person(2),note="Paid the tab"})
    assert(M.get(mem,parent).cause==nil)
    local child=emit(mem,{type="betrayal",at=20,target=person(1),actor=person(2),cause=parent,note="Broke the promise",witnesses={
        {person=person(3),trait="Hotheaded",loyalty=1,family=family("Kolt"),district=district("Vice City"),kin={person(4)}},
    }})
    local applied,report=settle(mem,20)
    assert(applied==1)
    local confirmed,rumor=0,0
    for _,entry in ipairs(report) do
        assert(entry.fact==child and entry.cause==parent,"propagated facts keep their causal parent")
        assert(type(entry.confirmed)=="boolean" and entry.rumor==not entry.confirmed)
        if entry.confirmed then
            confirmed+=1
            assert(entry.channel=="target" or entry.channel=="place")
        else
            rumor+=1
            assert(entry.channel=="family" or entry.channel=="district" or entry.channel=="kin")
            assert(entry.via~="" and entry.trait~=nil and entry.loyalty~=nil)
        end
    end
    assert(confirmed==1 and rumor==3,"target confirmed; family, district and kin rumoured")
    assert(report[1].channel=="target" and report[1].to==person(1))
    assert(report[2].channel=="family" and report[2].to==family("Kolt"))
    assert(report[3].channel=="district" and report[3].to==district("Vice City"))
    assert(report[4].channel=="kin" and report[4].to==person(4))
    local fact=M.get(mem,child)
    assert(fact.cause==parent and fact.settled==20)
    local lines=M.explain(fact)
    assert(#lines==5 and lines[1]:find("caused by #"..parent,1,true),"explain must show the causal parent")
    assert(table.concat(lines,"\n"):find("Hotheaded",1,true),"explain must name the witness temperament")
    local again,empty=settle(mem,20)
    assert(again==0 and #empty==0,"a repeated settle never reports or applies the same facts twice")
end)

test("Causal parents are validated and causal cycles are refused",function()
    local mem=fresh(17)
    local p=emitSettle(mem,1,{type="favor",at=1,target=person(1)})
    refused(M.emit,mem,{type="grievance",at=2,target=person(1),cause=0})
    refused(M.emit,mem,{type="grievance",at=2,target=person(1),cause=p+1})
    refused(M.emit,mem,{type="grievance",at=2,target=person(1),cause=999})
    assert(mem.serial==1)
    local c=emit(mem,{type="grievance",at=2,target=person(1),cause=p})
    assert(c==2 and M.get(mem,c).cause==p)
    local bad=copy(mem)
    bad.facts[c].cause=c
    local ok,err=M.valid(bad)
    assert(not ok and type(err)=="string")
    bad=copy(mem)
    bad.facts[p].cause=c
    assert(not M.valid(bad),"a forward cause must be refused")
    bad=copy(mem)
    bad.facts[p].cause=0
    assert(not M.valid(bad))
    assert(M.valid(mem))
end)

test("Pack and unpack round-trip a rich state without loss",function()
    local mem=fresh(12345)
    local p1=emitSettle(mem,10,{type="defended",at=100,target=place(12),actor=family("Kolt"),district=district("Decor District"),note="Held the front",witnesses={
        {person=person(42),trait="Loyal",loyalty=3,family=family("Kolt"),district=district("Decor District"),kin={person(7),person(8)}},
        {person=person(43),trait="Hotheaded",loyalty=1,family=family("S4S"),district=district("Vice City"),kin={person(9)}},
    }})
    local p2=emit(mem,{type="favor",at=101,target=person(5),actor=person(42),cause=p1,note="Covered the shift",witnesses={
        {person=person(50),trait="Cautious",loyalty=2,kin={person(5)}},
    }})
    local p3=emit(mem,{type="interrogation",at=102,target=person(6),actor=family("S4S"),witnesses={
        {person=person(60),trait="Resourceful",loyalty=4,family=family("M7"),district=district("Vice City")},
    }})
    assert(#mem.queue==2,"two facts stay pending before the next settle")
    local packed=assert(M.pack(mem))
    assert(type(packed)=="string" and #packed<=M.limits.bytes and not packed:find("\n",1,true))
    local restored,err=M.unpack(packed)
    assert(restored,err)
    assert(M.valid(restored))
    assert(assert(M.pack(restored))==packed,"packing must be canonical and lossless")
    assert(same(M.stats(mem),M.stats(restored)))
    for _,entity in ipairs({place(12),family("Kolt"),family("S4S"),district("Decor District"),district("Vice City"),person(7),person(8),person(9),person(42),person(43),person(5),person(50),person(6)}) do
        assert(same(M.recent(mem,entity),M.recent(restored,entity)),"recent mismatch for "..entity)
    end
    for _,id in ipairs({p1,p2,p3}) do assert(same(M.get(mem,id),M.get(restored,id)),"fact mismatch for "..id) end
    -- Pending facts keep their witnesses and settle identically after a round-trip.
    local a1,r1=settle(mem,11)
    local a2,r2=settle(restored,11)
    assert(a1==2 and a2==2 and same(r1,r2) and same(M.stats(mem),M.stats(restored)))
    assert(assert(M.pack(mem))==assert(M.pack(restored)))
    -- Empty state also round-trips.
    local empty=fresh(0)
    local eText=assert(M.pack(empty))
    local eRestored=assert(M.unpack(eText))
    assert(M.pack(eRestored)==eText and M.valid(eRestored))
end)

test("Pack and unpack preserve custom fact types",function()
    local d=assert(M.defineType({name="tipped",code="TP",valence=1,gravity=2,channels={"family","district"},targets={"person"}}))
    local mem=fresh(21)
    local id=emitSettle(mem,5,{type="tipped",at=5,target=person(1),witnesses={
        {person=person(2),trait="Hotheaded",loyalty=1,family=family("Kolt"),district=district("Vice City")},
    }})
    local restored=assert(M.unpack(assert(M.pack(mem))))
    assert(M.get(restored,id).type=="tipped" and M.get(restored,id).type==d.name)
    assert(#M.get(restored,id).deliveries==3 and M.valid(restored))
end)

test("Unpack refuses corruption, handles and causal cycles",function()
    local mem=fresh(31)
    local id=emitSettle(mem,5,{type="defended",at=5,target=place(3),actor=family("Kolt"),district=district("Vice City"),note="Held",witnesses={
        {person=person(4),trait="Loyal",loyalty=3,family=family("Kolt"),district=district("Vice City"),kin={person(5)}},
    }})
    local packed=assert(M.pack(mem))
    local cases={
        "", "nope", "M2"..packed:sub(3), packed.."|extra", packed:sub(1,#packed-1), string.rep("x",M.limits.bytes+1),
        "M1|01|5|1|||", "M1|1|5|1||", "M1|1|-5|1|||", "M1|1|5|1|||bad", "M1|1|5|1|p1=1|1|",
    }
    for i,text in ipairs(cases) do
        local state,err=M.unpack(text)
        assert(state==nil and type(err)=="string","corrupt case "..i.." should be refused")
    end
    -- Corrupt a valid packed string in several structural places.
    local function corrupt(pattern,replacement)
        local text,count=packed:gsub(pattern,replacement)
        assert(count>0,"test pattern did not match: "..pattern)
        local state,err=M.unpack(text)
        assert(state==nil and type(err)=="string","corrupted packed text should be refused: "..pattern)
    end
    corrupt("^M1|31|5|1|","M1|31|5|1|x")
    corrupt("fKolt=1", "fKolt=2,1")
    corrupt("~Held~", "~Held~extra~")
    corrupt("~p4:L:3:fKolt:dVice City:p5~", "~p4:Z:3:fKolt:dVice City:p5~")
    corrupt("~p4:L:3:fKolt:dVice City:p5~", "~p4:L:9:fKolt:dVice City:p5~")
    corrupt("~p4:L:3:fKolt:dVice City:p5~", "~p4:L:3:fKolt:dVice City:p5+p5~")
    corrupt("l3::t", "l3::z")
    corrupt("fKolt:p4:f", "fM7:p4:f")
    -- State-level corruption: handles, cycles, non-finite numbers, extra fields.
    local function invalid(mutator)
        local state=copy(mem)
        mutator(state)
        local ok,err=M.valid(state)
        assert(not ok and type(err)=="string","state mutation should be refused")
        local text,perr=M.pack(state)
        assert(text==nil and type(perr)=="string","pack must refuse an invalid state")
    end
    invalid(function(s) s.extra=true end)
    invalid(function(s) s.handle=function() end end)
    invalid(function(s) s.thread=coroutine.create(function() end) end)
    invalid(function(s) s.facts[id].handle=function() end end)
    invalid(function(s) s.facts[id].at=0/0 end)
    invalid(function(s) s.facts[id].at=math.huge end)
    invalid(function(s) s.facts[id].note=string.rep("n",M.limits.note+1) end)
    invalid(function(s) s.facts[id].note="bad|note" end)
    invalid(function(s) s.rings[place(3)][1]=id+100 end)
    invalid(function(s) s.facts[id].deliveries[1].to=person(99) end)
    invalid(function(s) s.facts[id].deliveries[2].to=family("S4S") end)
    invalid(function(s) s.facts[id].cause=id end)
    invalid(function(s) s.facts[id].cause=id+1 end)
    invalid(function(s) s.facts[id].settled=99 end)
    invalid(function(s) s.queue[1]=id end)
    invalid(function(s) s.rings[place(3)][1]=0 end)
    invalid(function(s) s.rings[place(3)]={id,id} end)
    invalid(function(s) s.rings[place(3)][1]=nil end)
    invalid(function(s) s.facts[id].witnesses[1].extra=true end)
    invalid(function(s) s.facts[id].witnesses[1].kin={} end)
    invalid(function(s) s.facts[id].witnesses[1].kin={person(5),person(5)} end)
    invalid(function(s) s.facts[id].deliveries[1].confirmed=true end)
    invalid(function(s) s.rings.self=s.rings end)
    invalid(function(s) s.facts[id].witnesses[1].kin={s.facts[id].witnesses[1]} end)
    invalid(function(s) setmetatable(s,{}) end)
    assert(M.valid(mem))
end)

test("Emit and settle never mutate caller inputs or create foreign state",function()
    local mem=fresh(41)
    local other=fresh(41)
    local event={type="defended",at=7,target=place(1),actor=family("Kolt"),place=place(1),district=district("Vice City"),note="Held",witnesses={
        {person=person(2),trait="Loyal",loyalty=2,family=family("Kolt"),district=district("Vice City"),kin={person(3),person(4)}},
    }}
    local snapshot=copy(event)
    local id=emit(mem,event)
    assert(same(event,snapshot),"emit must not mutate the event or its nested witnesses")
    assert(M.get(mem,id)~=event and M.get(mem,id).witnesses~=event.witnesses)
    local applied=settle(mem,8)
    assert(applied==1 and same(event,snapshot),"settle must not mutate caller inputs")
    assert(M.stats(other).facts==0 and M.stats(other).entries==0,"another memory must stay untouched")
    assert(#other.queue==0 and other.serial==0)
    local packed=assert(M.pack(mem))
    assert(M.stats(other).bytes==0 or M.stats(other).facts==0)
    assert(#packed>0 and not packed:find("function",1,true) and not packed:find("userdata",1,true))
    local ok=assert(M.valid(mem))
    assert(ok)
    -- Rejected inputs leave no trace in the memory either.
    local before=assert(M.pack(mem))
    refused(M.emit,mem,{type="defended",at=7,target=place(1),witnesses={{person=person(2),trait="Loyal",loyalty=99}}})
    assert(M.pack(mem)==before)
end)

test("Idle settle ticks advance only the clock",function()
    local mem=fresh(13)
    for i=1,20 do
        emitSettle(mem,i,{type="defended",at=i,target=place(i%7+1),actor=family("Kolt"),place=place(i%7+1),district=district("Vice City"),note="Held "..i,witnesses={
            {person=person(i),trait="Hotheaded",loyalty=2,family=family("Kolt"),district=district("Vice City"),kin={person(i+1),person(i+2)}},
        }})
    end
    local before=M.stats(mem)
    local packed=assert(M.pack(mem))
    for tick=1000,1200 do
        local applied,report=settle(mem,tick)
        assert(applied==0 and #report==0 and mem.tick==tick)
    end
    local after=M.stats(mem)
    for _,key in ipairs({"facts","pending","entities","entries","decisions"}) do
        assert(before[key]==after[key],"idle ticks must not change "..key)
    end
    assert(after.bytes==#assert(M.pack(mem)),"stats bytes must match the packed size")
    assert(assert(M.pack(mem)):match("^M1|13|%d+|(.*)$")==packed:match("^M1|13|%d+|(.*)$"),"only the tick header may change")
    assert(M.valid(mem))
end)

test("Equal seeds and actions produce identical state and reports",function()
    local function typeNames()
        local names={}
        for name in pairs(M.types) do names[#names+1]=name end
        table.sort(names)
        return table.concat(names,",")
    end
    local catalogBefore=typeNames()
    local function run(seed)
        local mem=assert(M.new({seed=seed}))
        local reports={}
        local function emit(event) return assert(M.emit(mem,event)) end
        local function settle(tick)
            local applied,report=assert(M.settle(mem,tick))
            reports[#reports+1]=report
            return applied
        end
        local parent=emit({type="defended",at=100,target=place(12),actor=family("Kolt"),district=district("Decor District"),note="Held the front",witnesses={
            {person=person(42),trait="Loyal",loyalty=3,family=family("Kolt"),district=district("Decor District"),kin={person(7),person(8)}},
            {person=person(43),trait="Hotheaded",loyalty=1,family=family("S4S"),district=district("Vice City"),kin={person(9)}},
        }})
        emit({type="grievance",at=100,target=person(5),actor=person(43),witnesses={
            {person=person(44),trait="Cautious",loyalty=2,family=family("M7"),district=district("Vice City"),kin={person(6)}},
        }})
        assert(settle(10)==2)
        emit({type="favor",at=101,target=person(42),actor=person(5),cause=parent,note="Returned the favour"})
        assert(settle(11)==1)
        emit({type="betrayal",at=102,target=person(42),actor=person(5),cause=parent,witnesses={
            {person=person(45),trait="Bold",loyalty=2,family=family("S4S"),district=district("Vice City"),kin={person(42)}},
        }})
        return mem,reports
    end
    local a,ra=run(77)
    local b,rb=run(77)
    assert(assert(M.pack(a))==assert(M.pack(b)),"same seed and actions must pack identically")
    assert(same(ra,rb),"same seed and actions must report identically")
    assert(#a.queue==1 and #b.queue==1 and same(a.queue,b.queue))
    local packedA=assert(M.pack(a))
    local aa,ar=assert(M.settle(a,12))
    local ba,br=assert(M.settle(b,12))
    assert(aa==ba and same(ar,br) and assert(M.pack(a))==assert(M.pack(b)))
    -- The seed is provenance only: another seed follows the same rules.
    local c,rc=run(78)
    assert(same(ra,rc),"rules must not depend on the seed")
    assert(assert(M.pack(c)):gsub("^M1|78|","M1|77|")==packedA)
    -- Field insertion order in witness tables cannot change the decision.
    local w1={person=person(1),trait="Bold",loyalty=2,family=family("Kolt"),district=district("Vice City"),kin={person(2),person(3)}}
    local w2={kin={person(2),person(3)},district=district("Vice City"),family=family("Kolt"),loyalty=2,trait="Bold",person=person(1)}
    local p1=assert(M.propagate({type="humiliation",target=person(9)},{w1}))
    local p2=assert(M.propagate({type="humiliation",target=person(9)},{w2}))
    assert(same(p1,p2),"propagation must not depend on pairs order")
    -- Operations never extend or rewrite the module-level catalogue.
    assert(typeNames()==catalogBefore,"emit/settle must not create catalogue state")
end)

test("Malformed memory state is refused without raising or mutating",function()
    local cases={
        {name="empty",state={version=1}},
        {name="tick string",state={version=1,seed=1,tick="x",serial=0,queue={},rings={},facts={}}},
        {name="queue string",state={version=1,seed=1,tick=0,serial=0,queue="bad",rings={},facts={}}},
        {name="facts string",state={version=1,seed=1,tick=0,serial=0,queue={},rings={},facts="bad"}},
        {name="rings string",state={version=1,seed=1,tick=0,serial=0,queue={},rings="bad",facts={}}},
        {name="decisions string",state={version=1,seed=1,tick=0,serial=0,queue={},rings={},facts={},decisions="bad"}},
        {name="non-table queued fact",state={version=1,seed=1,tick=0,serial=1,queue={1},rings={},facts={1}}},
    }
    for _,case in ipairs(cases) do
        local function refused(label,fn)
            local state=copy(case.state)
            local ok,a,b=pcall(fn,state)
            assert(ok,label.." raised on "..case.name..": "..tostring(a))
            assert(a==nil and type(b)=="string",label.." must refuse "..case.name)
            assert(same(state,case.state),label.." must not mutate a refused state: "..case.name)
        end
        refused("settle",function(state) return M.settle(state,5) end)
        refused("emit",function(state) return M.emit(state,{type="defended",at=1,target=place(1)}) end)
        local state=copy(case.state)
        local ok,stats=pcall(M.stats,state)
        assert(ok and type(stats)=="table" and type(stats.facts)=="number" and type(stats.bytes)=="number",
            "stats must survive "..case.name..": "..tostring(stats))
        state=copy(case.state)
        local recentOk,recent=pcall(M.recent,state,family("Kolt"))
        assert(recentOk and type(recent)=="table" and #recent==0,"recent must survive "..case.name)
        state=copy(case.state)
        assert(not M.valid(state),"valid must refuse "..case.name)
    end
end)

print(string.format("All %d memory tests passed",passed))
