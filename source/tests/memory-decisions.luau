-- Headless tests for causal decisions stored in Memory. Run with the Luau CLI:
--   luau source/tests/memory-decisions.luau
-- No VISE, no game, no save, no native call and no RNG.
local M=require("../src/memory").memory
local Causality=require("../src/causality")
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
local function fresh()
    return assert(M.new({seed=5}))
end
local function addFact(mem)
    local id=assert(M.emit(mem,{type="defended",at=100,target=M.place(1),actor=M.family("Crew"),witnesses={
        {person=M.person(42),trait="Hotheaded",loyalty=5,family=M.family("S4S")},
    }}))
    local applied=assert(M.settle(mem,1))
    assert(applied==1)
    return id
end
local function baseDecision(overrides)
    local d={at=120,decider=M.family("S4S"),action="attacked your front Nifty Threads Island Wear",target=M.place(1),
        effect="Attacking Nifty Threads Island Wear.",causes={1},tone="negative"}
    for k,v in pairs(overrides or {}) do d[k]=v end
    return d
end
local function refused(mem,decision)
    local before=assert(M.pack(mem))
    local id,err=M.recordDecision(mem,decision)
    assert(id==nil and type(err)=="string","invalid decision must be refused with an error")
    assert(M.pack(mem)==before,"a refused decision must not change memory")
    return err
end

test("Recording a decision assigns stable ids and validates its fields",function()
    local mem=fresh()
    assert(mem.decisions==nil,"a new memory keeps the legacy state shape")
    local fact=addFact(mem)
    assert(not assert(M.pack(mem)):find("|D",1,true))
    local id=assert(M.recordDecision(mem,baseDecision({causes={fact}})))
    assert(id=="d1")
    local d=M.getDecision(mem,"d1")
    assert(d.kind=="decision" and d.id=="d1" and d.at==120)
    assert(d.decider==M.family("S4S") and d.target==M.place(1))
    assert(d.action=="attacked your front Nifty Threads Island Wear")
    assert(d.effect=="Attacking Nifty Threads Island Wear.")
    assert(d.tone=="negative" and #d.causes==1 and d.causes[1]==fact)
    assert(M.recentDecisions(mem)[1]==d and #M.recentDecisions(mem)==1)
    assert(M.recentDecisions(mem,M.family("S4S"))[1]==d)
    assert(M.recentDecisions(mem,M.place(1))[1]==d)
    assert(#M.recentDecisions(mem,M.family("M7"))==0)
    assert(#M.recentDecisions(mem,M.person(42))==0)
    assert(M.recentDecisions(mem,1)[1]==d,"numeric second argument is a limit")
    assert(M.getDecision(mem,"d2")==nil and M.getDecision(mem,"x")==nil and M.getDecision(mem,1)==nil)
    assert(M.stats(mem).decisions==1)
    assert(M.valid(mem))
    local view=Causality.fromMemory(d)
    assert(view.kind=="decision" and view.id=="d1" and view.decider==M.family("S4S"))
    assert(view.action==d.action and view.effect==d.effect and view.tone=="negative")
    -- A later decision may cite both a fact and an earlier decision.
    local id2=assert(M.recordDecision(mem,{at=121,decider=M.person(42),action="kept the grudge",causes={fact,"d1"}}))
    assert(id2=="d2")
    local d2=M.getDecision(mem,"d2")
    assert(d2.decider==M.person(42) and d2.target==nil and d2.effect==nil and d2.tone==nil)
    assert(#d2.causes==2 and d2.causes[1]==fact and d2.causes[2]=="d1")
    -- Every tone is accepted; omitted optional fields are fine.
    for i,tone in ipairs({"info","positive","negative","rumour"}) do
        local idn=assert(M.recordDecision(mem,{at=130+i,decider=M.family("M7"),action="tone "..tone,causes={"d2"},tone=tone}))
        assert(M.getDecision(mem,idn).tone==tone)
    end
    assert(M.recentDecisions(mem,2)[1].id=="d6" and #M.recentDecisions(mem,2)==2)
    assert(M.valid(mem))
end)

test("Invalid decisions are refused without consuming ids or mutating memory",function()
    local mem=fresh()
    local fact=addFact(mem)
    local base=baseDecision({causes={fact}})
    local function bad(mutator)
        local d=copy(base)
        mutator(d)
        refused(mem,d)
    end
    bad(function(d) d.extra=true end)
    bad(function(d) d.id="d1" end)
    bad(function(d) d.kind="choice" end)
    bad(function(d) d.at=-1 end)
    bad(function(d) d.at=0/0 end)
    bad(function(d) d.at=math.huge end)
    bad(function(d) d.at=1.5 end)
    bad(function(d) d.decider=M.place(1) end)
    bad(function(d) d.decider=M.district("Vice City") end)
    bad(function(d) d.decider="nope" end)
    bad(function(d) d.action="" end)
    bad(function(d) d.action="bad\nline" end)
    bad(function(d) d.action=string.rep("x",M.limits.decisionText+1) end)
    bad(function(d) d.target="nope" end)
    bad(function(d) d.target="p0" end)
    bad(function(d) d.effect="" end)
    bad(function(d) d.effect=string.rep("y",M.limits.decisionText+1) end)
    bad(function(d) d.causes={} end)
    bad(function(d) d.causes={fact,fact} end)
    bad(function(d) d.causes={fact,fact+1,fact+2,fact+3,fact+4} end)
    bad(function(d) d.causes={999} end)
    bad(function(d) d.causes={"d1"} end)
    bad(function(d) d.causes={0} end)
    bad(function(d) d.causes={"d0"} end)
    bad(function(d) d.causes={{id="d1"}} end)
    bad(function(d) d.causes=fact end)
    bad(function(d) d.causes={[2]=fact} end)
    bad(function(d) d.tone="angry" end)
    refused(mem,"not a table")
    assert(mem.decisions==nil)
    local id=assert(M.recordDecision(mem,base))
    assert(id=="d1")
    local function bad2(mutator)
        local d=copy(base)
        mutator(d)
        refused(mem,d)
    end
    bad2(function(d) d.causes={"d2"} end)
    bad2(function(d) d.causes={"d1","d1"} end)
    bad2(function(d) d.causes={fact,"d2"} end)
    local id2=assert(M.recordDecision(mem,{at=122,decider=M.family("S4S"),action="used the earlier decision",causes={"d1"}}))
    assert(id2=="d2")
    assert(M.valid(mem))
end)

test("The decision ring is bounded and older causal ids stay readable",function()
    local mem=fresh()
    local fact=addFact(mem)
    local ids={}
    for i=1,M.limits.decisions do
        ids[i]=assert(M.recordDecision(mem,{at=i,decider=M.family("S4S"),action="decision "..i,causes={fact}}))
    end
    assert(ids[1]=="d1" and ids[#ids]=="d16" and #mem.decisions==M.limits.decisions)
    assert(M.stats(mem).decisions==16 and M.valid(mem))
    local recent=M.recentDecisions(mem)
    assert(#recent==16 and recent[1].id=="d16" and recent[16].id=="d1")
    assert(#M.recentDecisions(mem,16)==16 and M.recentDecisions(mem,16)[1].id=="d16")
    local d17=assert(M.recordDecision(mem,{at=17,decider=M.family("S4S"),action="decision 17",causes={"d16"}}))
    assert(d17=="d17" and #mem.decisions==16 and M.getDecision(mem,"d1")==nil)
    assert(M.getDecision(mem,"d17").causes[1]=="d16")
    assert(M.valid(mem))
    -- Evict d16 while d17 is still retained: d17 keeps its earlier causal id.
    for i=18,32 do
        assert(M.recordDecision(mem,{at=i,decider=M.family("S4S"),action="decision "..i,causes={"d17"}}))
    end
    assert(M.getDecision(mem,"d16")==nil and M.getDecision(mem,"d17")~=nil)
    assert(M.getDecision(mem,"d17").causes[1]=="d16")
    assert(M.valid(mem),"an evicted earlier decision cause must stay valid")
    local packed=assert(M.pack(mem))
    local restored=assert(M.unpack(packed))
    assert(M.valid(restored) and assert(M.pack(restored))==packed)
    assert(same(M.recentDecisions(restored),M.recentDecisions(mem)))
    -- The same holds when the evicted cause is a fact.
    local facts=fresh()
    local f1=assert(M.emit(facts,{type="defended",at=100,target=M.place(1)}))
    assert(M.settle(facts,1)==1)
    assert(M.recordDecision(facts,{at=50,decider=M.family("S4S"),action="remembered the front",causes={f1}})=="d1")
    for i=1,12 do
        local fid=assert(M.emit(facts,{type="defended",at=200+i,target=M.place(1)}))
        assert(M.settle(facts,10+i)==1)
    end
    assert(M.get(facts,f1)==nil,"the old fact has left every ring")
    assert(M.getDecision(facts,"d1").causes[1]==f1)
    assert(M.valid(facts))
    assert(assert(M.pack(assert(M.unpack(assert(M.pack(facts)))))==assert(M.pack(facts))))
end)

test("Pack and unpack preserve decisions and old strings stay byte-identical",function()
    local mem=fresh()
    local fact=addFact(mem)
    local oldPacked=assert(M.pack(mem))
    local function fieldCount(text)
        local n=1
        for _ in text:gmatch("|") do n+=1 end
        return n
    end
    assert(fieldCount(oldPacked)==7 and not oldPacked:find("|D",1,true))
    local oldRestored=assert(M.unpack(oldPacked))
    assert(oldRestored.decisions==nil and M.pack(oldRestored)==oldPacked and M.valid(oldRestored))
    local emptyOld="M1|5|0|0|||"
    local emptyRestored=assert(M.unpack(emptyOld))
    assert(emptyRestored.decisions==nil and M.pack(emptyRestored)==emptyOld and M.valid(emptyRestored))
    local id1=assert(M.recordDecision(mem,{at=120,decider=M.family("S4S"),action="attacked Café, table | 2 & 100%",target=M.place(1),effect="Attacking Nifty's front.",causes={fact},tone="negative"}))
    local id2=assert(M.recordDecision(mem,{at=121,decider=M.person(42),action="remembered the favour",causes={fact,id1},tone="positive"}))
    local packed=assert(M.pack(mem))
    assert(fieldCount(packed)==8,"decisions add exactly one optional field")
    assert(packed:sub(1,#oldPacked)==oldPacked,"the legacy prefix must not change")
    assert(packed:sub(#oldPacked+1,#oldPacked+2)=="|D")
    assert(#packed<=M.limits.bytes)
    local restored=assert(M.unpack(packed))
    assert(M.valid(restored) and assert(M.pack(restored))==packed)
    assert(same(M.recentDecisions(mem),M.recentDecisions(restored)))
    assert(same(M.getDecision(restored,id1),M.getDecision(mem,id1)))
    assert(same(M.getDecision(restored,id2),M.getDecision(mem,id2)))
    assert(M.getDecision(restored,id1).action=="attacked Café, table | 2 & 100%")
    assert(M.getDecision(restored,id1).effect=="Attacking Nifty's front.")
    assert(M.getDecision(restored,id2).causes[1]==fact and M.getDecision(restored,id2).causes[2]==id1)
    assert(same(M.stats(mem),M.stats(restored)) and M.stats(restored).decisions==2)
    -- Old strings are still accepted and repack to the exact same bytes.
    local oldAgain=assert(M.unpack(oldPacked))
    assert(oldAgain.decisions==nil and assert(M.pack(oldAgain))==oldPacked)
end)

test("Corrupt packed decisions and invalid decision state are refused",function()
    local mem=fresh()
    local fact=addFact(mem)
    assert(M.recordDecision(mem,{at=120,decider=M.family("S4S"),action="attacked Café, table",target=M.place(1),effect="Attacking.",causes={fact},tone="negative"})=="d1")
    assert(M.recordDecision(mem,{at=121,decider=M.person(42),action="remembered the favour",causes={fact,"d1"},tone="positive"})=="d2")
    local packed=assert(M.pack(mem))
    local function corrupt(pattern,replacement)
        local text,count=packed:gsub(pattern,replacement)
        assert(count>0,"corruption pattern did not match: "..pattern)
        local state,err=M.unpack(text)
        assert(state==nil and type(err)=="string","corrupt decision text must be refused: "..pattern)
    end
    corrupt("|D","|X")
    corrupt("|D","|")
    corrupt("d1~120","d1~bad")
    corrupt("attacked","attacked%%ZZ")
    corrupt("attacked","%%61ttacked")
    corrupt("~negative","~angry")
    corrupt(";d2~",";d1~")
    corrupt(",d1~positive",",d9~positive")
    corrupt("~1~negative","~999~negative")
    corrupt("~negative","~negative~extra")
    local function invalid(mutator)
        local state=copy(mem)
        mutator(state)
        local ok,err=M.valid(state)
        assert(not ok and type(err)=="string","invalid decision state must be refused")
        local text,perr=M.pack(state)
        assert(text==nil and type(perr)=="string","pack must refuse an invalid decision state")
    end
    invalid(function(s) s.decisions[1].extra=true end)
    invalid(function(s) s.decisions[1].id="d2" end)
    invalid(function(s) s.decisions[2].id="d1" end)
    invalid(function(s) s.decisions[1].at=-1 end)
    invalid(function(s) s.decisions[1].decider=M.place(1) end)
    invalid(function(s) s.decisions[1].action="" end)
    invalid(function(s) s.decisions[1].action="bad\nline" end)
    invalid(function(s) s.decisions[1].action=string.rep("x",M.limits.decisionText+1) end)
    invalid(function(s) s.decisions[1].causes={} end)
    invalid(function(s) s.decisions[1].causes={fact,fact} end)
    invalid(function(s) s.decisions[1].causes={999} end)
    invalid(function(s) s.decisions[1].causes={"d9"} end)
    invalid(function(s) s.decisions[1].causes={"d1"} end)
    invalid(function(s) s.decisions[2].causes={fact,"d2"} end)
    invalid(function(s) s.decisions[2].causes={"d3"} end)
    invalid(function(s) s.decisions[1].tone="angry" end)
    invalid(function(s) s.decisions[1].handle=function() end end)
    invalid(function(s) s.decisions[1].causes={s.decisions[1]} end)
    invalid(function(s) s.decisions={s.decisions[1],s.decisions[1]} end)
    invalid(function(s) s.decisions="bad" end)
    invalid(function(s) s.decisions[1]=nil end)
    assert(M.valid(mem))
end)

test("Decisions respect the byte budget and refused records change nothing",function()
    local function bigEvent(i,withPlace)
        local fam="Fam"..string.rep("x",20)
        local dist="Dist"..string.rep("y",20)
        local witnesses={}
        for wi=1,6 do
            witnesses[wi]={person=M.person(900000000+i*10+wi),trait="Hotheaded",loyalty=5,family=M.family(fam),district=M.district(dist),
                kin={M.person(800000001+wi),M.person(800000011+wi),M.person(800000021+wi),M.person(800000031+wi)}}
        end
        return {type="betrayal",at=100000000+i,target=M.person(700000000+i),actor=M.family("Crew"..string.rep("z",19)),
            place=if withPlace then M.place(999999999) else nil,district=M.district(dist),note=string.rep("n",24),witnesses=witnesses}
    end
    local function fill(withPlace,minBytes)
        local mem=fresh()
        for round=1,14 do
            for i=1,M.limits.queue do assert(M.emit(mem,bigEvent((round-1)*M.limits.queue+i,withPlace))) end
            assert(M.settle(mem,round))
            if #assert(M.pack(mem))>=minBytes then break end
        end
        local cause
        for fid in pairs(mem.facts) do if cause==nil or fid<cause then cause=fid end end
        return mem,cause
    end
    local action=string.rep("é,;|~%",7)
    -- Near the byte ceiling a new decision still fits by evicting the oldest one.
    local mem,cause=fill(false,M.limits.bytes-642)
    assert(#assert(M.pack(mem))>M.limits.bytes-642)
    for i=1,4 do
        local id=assert(M.recordDecision(mem,{at=i,decider=M.family("S4S"),action=action..i,effect=action,causes={cause},tone="negative"}))
        assert(id=="d"..i and M.stats(mem).decisions==1,"the oldest decision must fade to fit the budget")
        local packed=assert(M.pack(mem))
        assert(#packed<=M.limits.bytes and M.valid(mem))
        assert(M.pack(assert(M.unpack(packed)))==packed)
    end
    -- A single decision that no longer fits is refused without changing memory.
    local full,causeFull=fill(true,M.limits.bytes-330)
    assert(#assert(M.pack(full))>M.limits.bytes-330)
    local before=assert(M.pack(full))
    local id,err=M.recordDecision(full,{at=1,decider=M.family("S4S"),action=action.."1",effect=action,causes={causeFull},tone="negative"})
    assert(id==nil and type(err)=="string" and full.decisions==nil)
    assert(M.pack(full)==before and M.valid(full))
end)

print(string.format("All %d memory decision storage tests passed",passed))
