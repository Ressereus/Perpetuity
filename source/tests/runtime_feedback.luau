-- Headless tests for the runtime feedback helpers extracted into Causality.
-- Real packaged Memory + Causality; no game, no VISE, no save, no native call.
local M=require("../release/Perpetuity/scripts/lib/inperpetuity_memory").memory
local C=require("../release/Perpetuity/scripts/lib/inperpetuity_causality")

local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end

local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

local function validUtf8(s)
    local i,n=1,#s
    while i<=n do
        local b=string.byte(s,i)
        local len
        if b<0x80 then len=1
        elseif b>=0xC2 and b<=0xDF then len=2
        elseif b>=0xE0 and b<=0xEF then len=3
        elseif b>=0xF0 and b<=0xF4 then len=4
        else return false end
        for k=1,len-1 do
            local c=string.byte(s,i+k)
            if not c or c<0x80 or c>0xBF then return false end
        end
        i+=len
    end
    return true
end

local function checkLine(l,channel)
    local lim=C.limits[channel or l.channel]
    assert(type(l)=="table" and lim)
    assert(type(l.title)=="string" and l.title~="")
    assert(type(l.body)=="string" and l.body~="")
    assert(type(l.reason)=="string" and l.reason~="")
    assert(#l.title<=lim.title and #l.body<=lim.body and #l.reason<=lim.reason,"budget exceeded")
    assert(C.tones[l.tone]==true)
    assert(type(l.confirmed)=="boolean" and type(l.parents)=="table")
    assert(type(l.dedup)=="string" and l.dedup==l.key)
    assert(validUtf8(l.title) and validUtf8(l.body) and validUtf8(l.reason))
end

local rawIds={"p42","p43","p44","p41","p52","p48","p53","fKolt","fS4S","fM7","fCrew","l1","dOcean Beach","dOcean Beach"}
local function noRaw(text)
    for _,id in ipairs(rawIds) do
        assert(not text:find(id,1,true),"raw entity id leaked: "..id.." in "..text)
    end
end

local groups={Crew={label="Your crew"},Kolt={label="Kolt"},M7={label="M7"},S4S={label="S4S"},Vacant={label="Vacant"}}
local catalog={
    {"Vespucci Arcade","Club","Ocean Beach",100,200,10,1000},
    {"Gibson Brothers Bank","Bank","Capri",-6928,271,15,1200000},
}

test("memoryNames resolves player, gangs, places, districts and people",function()
    local names=C.memoryNames({player="Crew",groups=groups,catalog=catalog,
        rows={{identity={uid=42,name="Élodie"}},{identity={uid=43,name="François"}}},
        crew={{uid=1,name="You"}},links={{uid=42,name="Élodie"}},
        bases={{head={uid=50,name="Marco"},vets={{uid=51,name="Chloé"}}}},
        displaced={{uid=52,name="Renée"}},people={p7="Zoë"}})
    assert(names.fCrew=="You" and names.fKolt=="Kolt" and names.fM7=="M7" and names.fS4S=="S4S")
    assert(names.fVacant==nil and names.fCivilian==nil and names.fAnimal==nil)
    assert(names.l1=="Vespucci Arcade" and names.l2=="Gibson Brothers Bank")
    assert(names["dOcean Beach"]=="Ocean Beach" and names.dCapri=="Capri")
    assert(names.p42=="Élodie" and names.p43=="François" and names.p1=="You")
    assert(names.p50=="Marco" and names.p51=="Chloé" and names.p52=="Renée" and names.p7=="Zoë")
    -- Missing / malformed data never throws and never invents a name.
    local empty=C.memoryNames(nil)
    assert(next(empty)==nil)
    local emptyTable=C.memoryNames({})
    assert(emptyTable.p42==nil and emptyTable.l1==nil and emptyTable.p990002=="François (test)")
    local bad=C.memoryNames({player="Crew",groups="no",catalog={{}},rows={{identity={uid=-1,name="Ghost"}}},people={{uid=0,name="Zero"}}})
    assert(bad.fCrew=="You" and bad.p0==nil)
end)

local function defendedRows()
    return {
        {h="H44",owner="Crew",role="guard",identity={uid=44,name="Chloé",trait="Bold"},x=101,y=200,z=10},
        {h="H42",owner="Kolt",role="guard",identity={uid=42,name="Élodie",trait="Loyal"},x=102,y=200,z=10},
        {h="H41",owner="M7",role="guard",identity={uid=41,name="Amélie",trait="Cautious"},x=103,y=200,z=10},
        {h="H52",owner="M7",role="guard",identity={uid=52,name="Renée",trait="Cautious"},x=103,y=200,z=10},
        {h="H43",owner="S4S",role="guard",identity={uid=43,name="François",trait="Hotheaded"},x=104,y=200,z=10},
        {h="H48",owner="Civilian",role="guard",identity={uid=48,name="José",trait="Unknown"},x=105,y=200,z=10},
        {h="H53",owner="Kolt",role="guard",identity={uid=53,name="Zoë",trait="Loyal"},x=106,y=200,z=10},
        {h="H45",owner="Kolt",role="guard",identity={uid=45,name="Dead",trait="Loyal"},x=100,y=200,z=10},
        {h="H46",owner="Kolt",role="guard",identity={uid=46,name="Gone",trait="Loyal"},x=100,y=200,z=10},
        {h="H47",owner="Kolt",role="guard",identity={uid=47,name="Far",trait="Loyal"},x=500,y=200,z=10},
        {h="H49",owner="Crew",role="guard",identity={uid=49,name="Player",trait="Loyal"},x=100,y=200,z=10},
        {h="H50",owner="Kolt",role="guard",x=100,y=200,z=10},
        {h="H51",owner="Animal",role="guard",identity={uid=51,name="Dog",trait="Loyal"},x=100,y=200,z=10},
    }
end

local function defendedOpts(extra)
    local positions={}
    for _,row in ipairs(defendedRows()) do positions[row.h]=row end
    local attitudeCalls={}
    local opts={
        M=M,player="Crew",now=123.9,me="H49",catalog=catalog,groups=groups,
        exists=function(h) return h~="H46" end,
        dead=function(h) return h=="H45" end,
        pos=function(h) local row=positions[h] return row and row.x,row and row.y,row and row.z end,
        attitude=function(person,role)
            attitudeCalls[person.uid]={role=role}
            if person.uid==42 then return 0,12 end
            if person.uid==43 then return 0,0 end
            if person.uid==44 then return 0,33 end
            if person.uid==41 then return 0,-7 end
            if person.uid==52 then return 0,6 end
            if person.uid==48 then return 0,nil end
            return 0,0
        end,
    }
    if extra then for k,v in pairs(extra) do opts[k]=v end end
    return opts,attitudeCalls
end

test("defendFact builds a real Memory event from simulated actor rows",function()
    local opts,calls=defendedOpts()
    local outcome={action="Defend",id=1,ok=true,detail={gang="Kolt",defense=5,strength=4,recovered=50}}
    local event=C.defendFact(outcome,defendedRows(),opts)
    assert(type(event)=="table")
    assert(event.type=="defended" and event.at==123 and event.target=="l1" and event.place=="l1")
    assert(event.actor=="fCrew" and event.district=="dOcean Beach" and event.note=="Held the front")
    assert(#event.witnesses==6,"capped at M.limits.witnesses")
    local expected={
        {person="p44",trait="Bold",loyalty=5,district="dOcean Beach"},
        {person="p42",trait="Loyal",loyalty=3,family="fKolt",district="dOcean Beach"},
        {person="p41",trait="Cautious",loyalty=0,family="fM7",district="dOcean Beach"},
        {person="p52",trait="Cautious",loyalty=2,family="fM7",district="dOcean Beach"},
        {person="p43",trait="Hotheaded",loyalty=1,family="fS4S",district="dOcean Beach"},
        {person="p48",trait="Neutral",loyalty=1,district="dOcean Beach"},
    }
    for i,exp in ipairs(expected) do
        assert(same(event.witnesses[i],exp),"witness "..i.." mismatch: "..tostring(event.witnesses[i].person))
    end
    -- Distance, then uid tie-break; dead, missing, far, player, identity-less and animal rows excluded.
    assert(event.witnesses[3].person=="p41" and event.witnesses[4].person=="p52")
    for _,w in ipairs(event.witnesses) do
        assert(w.person~="p53" and w.person~="p45" and w.person~="p46" and w.person~="p47" and w.person~="p49" and w.person~="p51")
    end
    assert(calls[42].role=="Officer" or calls[42].role=="Member")
    -- The event contains pure data only: no native handle from the rows.
    local seen={}
    local function scan(v)
        if type(v)=="table" then
            for k,val in pairs(v) do assert(type(k)~="userdata" and type(k)~="function") scan(k) scan(val) end
        elseif type(v)=="string" then
            assert(not v:match("^H%d+$"),"handle leaked: "..v)
            seen[v]=true
        else
            assert(type(v)=="number" or type(v)=="boolean" or type(v)=="nil")
        end
    end
    scan(event)
    -- Real Memory accepts and settles it; witness tables round-trip.
    local mem=assert(M.new({seed=7}))
    local id=assert(M.emit(mem,event))
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report>=2)
    local fact=assert(M.get(mem,id))
    assert(fact.type=="defended" and fact.actor=="fCrew" and fact.target=="l1" and fact.district=="dOcean Beach")
    assert(#fact.witnesses==6 and fact.witnesses[1].person=="p44" and fact.witnesses[1].loyalty==5)
    assert(fact.witnesses[2].family=="fKolt" and fact.witnesses[2].loyalty==3)
end)

test("defendFact omits invalid districts and survives missing callbacks or no witnesses",function()
    local badCatalog={{"Bad|Area Front","Club","Bad|Area",100,200,10,1000}}
    local opts=defendedOpts({catalog=badCatalog})
    local event=C.defendFact({action="Defend",id=1,ok=true},defendedRows(),opts)
    assert(event and event.district==nil)
    for _,w in ipairs(event.witnesses) do assert(w.district==nil) end
    local mem=assert(M.new({seed=8}))
    local id=assert(M.emit(mem,event))
    local applied=assert(M.settle(mem,10))
    assert(applied==1 and M.get(mem,id).district==nil)
    -- No callbacks: rows still need their own coordinates; no valid witness emits the direct fact alone.
    local lone={action="Defend",id=1,ok=true}
    local noWitness=C.defendFact(lone,{}, {M=M,player="Crew",now=0,catalog=catalog,groups=groups})
    assert(noWitness and noWitness.witnesses==nil and noWitness.actor=="fCrew")
    assert(noWitness.at==0 and noWitness.district=="dOcean Beach")
    local mem2=assert(M.new({seed=9}))
    local id2=assert(M.emit(mem2,noWitness))
    local applied2,report2=assert(M.settle(mem2,10))
    assert(applied2==1 and #report2==1 and report2[1].confirmed==true)
    assert(#M.get(mem2,id2).witnesses==0)
    -- Refused / malformed outcomes return nil and never throw.
    assert(C.defendFact({action="Defend",id=1,ok=false},defendedRows(),defendedOpts())==nil)
    assert(C.defendFact({action="Sell",id=1,ok=true},defendedRows(),defendedOpts())==nil)
    assert(C.defendFact({action="Defend",id=0,ok=true},defendedRows(),defendedOpts())==nil)
    assert(C.defendFact(nil,defendedRows(),defendedOpts())==nil)
    assert(C.defendFact(lone,defendedRows(),nil)==nil)
end)

test("Defended before two witnesses: direct toast then one spreading line, no retry duplicate",function()
    local rows={
        {h="H42",owner="Kolt",role="guard",identity={uid=42,name="Élodie",trait="Loyal"},x=102,y=200,z=10},
        {h="H43",owner="S4S",role="guard",identity={uid=43,name="François",trait="Hotheaded"},x=104,y=200,z=10},
    }
    local positions={H42=rows[1],H43=rows[2]}
    local opts={M=M,player="Crew",now=50,me="H49",catalog=catalog,groups=groups,
        exists=function() return true end,dead=function() return false end,
        pos=function(h) local r=positions[h] return r.x,r.y,r.z end,
        attitude=function(person) if person.uid==42 then return 0,12 end return 0,0 end}
    local event=C.defendFact({action="Defend",id=1,ok=true},rows,opts)
    assert(event and #event.witnesses==2)
    local mem=assert(M.new({seed=7}))
    local id=assert(M.emit(mem,event))
    local fact=assert(M.get(mem,id))
    local names=C.memoryNames({player="Crew",groups=groups,catalog=catalog,rows=rows})
    local ctx={channel="toast",names=names}
    -- Direct feedback, shown immediately by the runtime after Memory.emit.
    local direct=C.fact(C.fromMemory(fact),ctx)
    checkLine(direct,"toast")
    assert(direct.title=="Front defended" and direct.tone=="positive" and direct.confirmed==true)
    assert(direct.body=="You defended Vespucci Arcade. Élodie and François saw it.")
    assert(direct.reason=="Vespucci Arcade held.")
    assert(#direct.body<=88 and #direct.title<=32)
    noRaw(direct.title.." "..direct.body.." "..direct.reason)
    -- Runtime marks the confirmed delivery key seen after showing the direct toast.
    local seen={["report|"..id.."|"..event.target.."|true"]=true}
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==4)
    local lines=C.select(report,ctx,{max=2,seen=seen})
    assert(#lines==1,"only the spreading summary remains after the direct toast")
    local spread=lines[1]
    checkLine(spread,"toast")
    assert(spread.id=="spread:"..id and spread.title=="Word is spreading")
    assert(spread.tone=="rumour" and spread.confirmed==false)
    assert(spread.body=="Élodie and François are spreading the word that you defended Vespucci Arcade.")
    assert(spread.reason=="Unconfirmed; reaching Kolt, Ocean Beach and S4S.")
    assert(spread.count==3 and spread.dedup=="spread|"..id and #spread.parents==1 and spread.parents[1]==tostring(id))
    assert(#spread.body<=88 and #spread.reason<=64)
    noRaw(spread.title.." "..spread.body.." "..spread.reason)
    -- Runtime marks shown keys after notify; reprocessing the same report shows nothing.
    seen[spread.dedup]=true
    assert(#C.select(report,ctx,{max=2,seen=seen})==0)
    assert(#C.select(report,ctx,{max=2,seen=seen})==0,"same report must not toast twice")
    -- Without the direct-toast suppression, the selector still gives confirmed then spreading.
    local fresh=C.select(report,ctx,{max=2})
    assert(#fresh==2 and fresh[1].title=="Confirmed report" and fresh[1].dedup=="report|"..id.."|l1|true")
    assert(fresh[2].title=="Word is spreading" and fresh[2].dedup=="spread|"..id)
    -- Per-delivery news/chronicle lines resolve every name.
    local detail=C.present(report,{channel="chronicle",names=names})
    assert(#detail==4)
    for _,line in ipairs(detail) do
        checkLine(line,"chronicle")
        noRaw(line.title.." "..line.body.." "..line.reason)
    end
    assert(detail[1].title=="Confirmed report" and detail[1].body=="Confirmed at Vespucci Arcade: you defended Vespucci Arcade.")
    assert(detail[2].title=="Rumor reaches Kolt" and detail[2].body=="Rumor from Élodie reaches Kolt: you defended Vespucci Arcade.")
    assert(detail[3].title=="Rumor reaches Ocean Beach" and detail[3].body=="Rumor from Élodie reaches Ocean Beach: you defended Vespucci Arcade.")
    assert(detail[4].title=="Rumor reaches S4S" and detail[4].body=="Rumor from François reaches S4S: you defended Vespucci Arcade.")
end)

test("No witnesses: direct fact still renders and settle produces no spreading line",function()
    local event=C.defendFact({action="Defend",id=1,ok=true},{},{M=M,player="Crew",now=10,catalog=catalog,groups=groups})
    local mem=assert(M.new({seed=4}))
    local id=assert(M.emit(mem,event))
    local fact=assert(M.get(mem,id))
    local names=C.memoryNames({player="Crew",groups=groups,catalog=catalog})
    local ctx={channel="toast",names=names}
    local direct=C.fact(C.fromMemory(fact),ctx)
    checkLine(direct,"toast")
    assert(direct.title=="Front defended" and direct.body=="You defended Vespucci Arcade. No witnesses.")
    local seen={["report|"..id.."|"..event.target.."|true"]=true}
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==1)
    assert(#C.select(report,ctx,{max=2,seen=seen})==0)
end)

test("Notice copy marks a spreading rumour as unconfirmed and keeps confirmed titles",function()
    local mem=assert(M.new({seed=5}))
    local event=C.testEvent("defended",{M=M,player="Crew",now=10,catalog=catalog,frontId=1,
        rivals={"Kolt","S4S"},realPeople={}})
    local id=assert(M.emit(mem,event))
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==4)
    local names=C.memoryNames({player="Crew",groups=groups,catalog=catalog})
    local lines=C.select(report,{channel="toast",names=names},{max=2})
    assert(#lines==2)
    local confirmed,spread=lines[1],lines[2]
    assert(confirmed.tone=="info" and C.toast(confirmed).title==confirmed.title)
    assert(spread.title=="Word is spreading" and spread.tone=="rumour" and spread.confirmed==false)
    assert(not spread.title:find("Unconfirmed",1,true) and not spread.body:find("Unconfirmed",1,true),
        "the presenter line carries the unconfirmed wording only in its reason")
    local card=C.toast(spread)
    assert(card.title=="Unconfirmed rumor" and card.body==spread.body)
    assert(#card.title<=C.limits.toast.title and #card.body<=C.limits.toast.body)
    assert(card.body:find("spreading the word",1,true))
    noRaw(card.title.." "..card.body)
    -- Direct fact lines keep their specific title.
    local fact=assert(M.get(mem,id))
    local direct=C.fact(C.fromMemory(fact),{channel="toast",names=names})
    assert(C.toast(direct).title=="Front defended" and C.toast(direct).body==direct.body)
    assert(C.toast(nil).title=="" and C.toast({}).body=="")
end)

print(string.format("All %d runtime feedback helper tests passed",passed))
