-- Headless integration tests: real packaged Memory.settle report -> causal feedback.
-- Run with: luau source/tests/causality_memory.luau
-- No game, no VISE, no native calls, no save.
local Memory=require("../release/Perpetuity/scripts/lib/inperpetuity_memory").memory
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

local function freeze(t)
    if type(t)=="table" then
        if table.isfrozen(t) then return t end
        for _,v in pairs(t) do freeze(v) end
        table.freeze(t)
    end
    return t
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
    assert(type(l)=="table" and lim,"line or channel missing")
    assert(type(l.id)=="string" and l.id~="","empty id")
    assert(type(l.kind)=="string" and l.kind~="","empty kind")
    assert(type(l.title)=="string" and l.title~="","empty title")
    assert(type(l.body)=="string" and l.body~="","empty body")
    assert(type(l.reason)=="string" and l.reason~="","empty reason")
    assert(#l.title<=lim.title,"title too long: "..#l.title.." > "..lim.title)
    assert(#l.body<=lim.body,"body too long: "..#l.body.." > "..lim.body)
    assert(#l.reason<=lim.reason,"reason too long: "..#l.reason.." > "..lim.reason)
    assert(C.tones[l.tone]==true,"invalid tone "..tostring(l.tone))
    assert(type(l.parents)=="table" and type(l.confirmed)=="boolean","parents/confirmed missing")
    assert(type(l.count)=="number" and l.count>=1,"count missing")
    assert(type(l.channel)=="string" and l.channel==(channel or l.channel),"channel mismatch")
    assert(type(l.key)=="string" and l.key~="","key missing")
    assert(type(l.dedup)=="string" and l.dedup==l.key,"dedup key missing")
    assert(validUtf8(l.title) and validUtf8(l.body) and validUtf8(l.reason),"invalid UTF-8")
end

local function checkAll(lines,channel)
    assert(type(lines)=="table" and #lines>=1,"expected at least one line")
    for _,l in ipairs(lines) do checkLine(l,channel) end
    return lines
end

local function names()
    return {p1="You",p42="Élodie",p43="François",p7="Marco",p8="Chloé",p44="Renée",p9="Zoë",
        fKolt="Kolt",fS4S="S4S",l12="Vespucci Arcade",["dVice City"]="Vice City",dDowntown="Downtown"}
end

local rawIds={"p1","p42","p43","p44","p7","p8","p9","fKolt","fS4S","l12","dVice City","dDowntown"}
local function assertNoRaw(line)
    local text=line.title.." | "..line.body.." | "..line.reason
    for _,id in ipairs(rawIds) do
        assert(not text:find(id,1,true),"raw entity id leaked: "..id.." in "..text)
    end
end

local function person(n) return assert(Memory.person(n)) end
local function family(id) return assert(Memory.family(id)) end
local function place(n) return assert(Memory.place(n)) end
local function district(id) return assert(Memory.district(id)) end

local function defendedSetup()
    local mem=assert(Memory.new({seed=7}))
    local id=assert(Memory.emit(mem,{type="defended",at=100,target=place(12),actor=person(1),
        district=district("Vice City"),note="Held the front",witnesses={
            {person=person(42),trait="Loyal",loyalty=3,family=family("Kolt"),district=district("Vice City"),kin={person(7)}},
            {person=person(43),trait="Hotheaded",loyalty=2,family=family("S4S"),district=district("Downtown"),kin={person(8)}},
        }}))
    local applied,report=assert(Memory.settle(mem,10))
    assert(applied==1 and #report==5,"defended with Loyal and Hotheaded witnesses delivers target + two family + two district")
    return mem,id,report
end

test("Real defended fact: direct confirmation, named reports and clear rumours",function()
    local mem,id,report=defendedSetup()
    local ctx={channel="chronicle",names=names()}
    local lines=checkAll(C.present(report,ctx),"chronicle")
    assert(#lines==5)
    local expected={
        {id="report:1:l12:target",title="Confirmed report",tone="info",confirmed=true,
            body="Confirmed at Vespucci Arcade: you defended Vespucci Arcade.",reason="Confirmed at Vespucci Arcade."},
        {id="report:1:fKolt:family",title="Rumor reaches Kolt",tone="rumour",confirmed=false,
            body="Rumor from Élodie reaches Kolt: you defended Vespucci Arcade.",reason="Unconfirmed; attributed to Élodie."},
        {id="report:1:dVice City:district",title="Rumor reaches Vice City",tone="rumour",confirmed=false,
            body="Rumor from Élodie reaches Vice City: you defended Vespucci Arcade.",reason="Unconfirmed; attributed to Élodie."},
        {id="report:1:fS4S:family",title="Rumor reaches S4S",tone="rumour",confirmed=false,
            body="Rumor from François reaches S4S: you defended Vespucci Arcade.",reason="Unconfirmed; attributed to François."},
        {id="report:1:dDowntown:district",title="Rumor reaches Downtown",tone="rumour",confirmed=false,
            body="Rumor from François reaches Downtown: you defended Vespucci Arcade.",reason="Unconfirmed; attributed to François."},
    }
    for i,exp in ipairs(expected) do
        local l=lines[i]
        assert(l.id==exp.id,"id "..l.id)
        assert(l.title==exp.title,"title "..l.title)
        assert(l.body==exp.body,"body "..l.body)
        assert(l.reason==exp.reason,"reason "..l.reason)
        assert(l.tone==exp.tone and l.confirmed==exp.confirmed,"tone/confirmed")
        assert(l.kind=="report" and l.count==1)
        assert(#l.parents==1 and l.parents[1]=="1","source fact parent")
        assertNoRaw(l)
    end
    -- Single-entry conveniences and both adapters accept real Memory entries.
    assert(same(C.report(report[1],ctx),lines[1]))
    assert(same(C.report(report[2],ctx),lines[2]))
    assert(same(C.report(report[2],ctx),C.present(report[2],ctx)[1]))
    local adapted=C.fromReport(report[2])
    assert(adapted.kind=="report" and adapted.fact.id==1 and adapted.fact.kind=="defended")
    assert(adapted.fact.actor=="p1" and adapted.fact.target=="l12" and adapted.fact.type==nil)
    assert(adapted.witness=="p42" and adapted.holder=="fKolt" and adapted.channel=="family")
    assert(adapted.confirmed==false and adapted.trait=="Loyal" and adapted.loyalty==3)
    local direct=C.fromReport(report[1])
    assert(direct.witness==nil and direct.holder=="l12" and direct.channel=="target" and direct.confirmed==true)
    assert(direct.fact.cause==nil and direct.cause==nil)
    assert(same(C.fromMemory(report[1]),direct))
    assert(same(C.fromMemory(report[2]),adapted))
    -- The real Memory fact itself, with witness tables, renders as a direct fact.
    local fact=Memory.get(mem,id)
    local directFact=checkAll({C.fact(C.fromMemory(fact),{channel="news",names=names()})},"news")[1]
    assert(directFact.kind=="defended" and directFact.tone=="positive" and directFact.confirmed==true)
    assert(directFact.title=="Front defended")
    assert(directFact.body=="You defended Vespucci Arcade. Élodie and François saw it.")
    assert(directFact.reason=="Vespucci Arcade held.")
    assert(#directFact.parents==0)
    -- Accents and proper names are intact; no raw entity id appears in player copy.
    local all=table.concat({directFact.body,lines[2].body,lines[4].body}," ")
    assert(all:find("Élodie",1,true) and all:find("François",1,true) and all:find("Vespucci Arcade",1,true))
    for _,l in ipairs(lines) do assertNoRaw(l) end
end)

test("Unresolved Memory entity ids fall back honestly, never as raw ids",function()
    local _,_,report=defendedSetup()
    local bare=checkAll(C.present(report,{channel="news"}),"news")
    assert(#bare==5)
    assert(bare[1].title=="Confirmed report" and bare[1].tone=="info" and bare[1].confirmed==true)
    assert(bare[1].body=="It is confirmed that someone defended a local front.")
    assert(bare[1].reason=="Confirmed, but no source was named.")
    for i=2,5 do
        assert(bare[i].title=="Unconfirmed rumor" and bare[i].tone=="rumour" and bare[i].confirmed==false)
        assert(bare[i].body=="An unconfirmed rumor says someone defended a local front.")
        assert(bare[i].reason=="Unconfirmed; no source was named.")
    end
    for _,l in ipairs(bare) do assertNoRaw(l) end
    -- Partial mapping: witness names resolve, recipient names do not.
    local partial=checkAll(C.present(report,{channel="news",names={p42="Élodie",p43="François"}}),"news")
    assert(partial[1].title=="Confirmed report")
    assert(partial[1].body=="It is confirmed that someone defended a local front.")
    assert(partial[1].reason=="Confirmed, but no source was named.")
    assert(partial[2].title=="Unconfirmed rumor")
    assert(partial[2].body=="A rumor attributed to Élodie says someone defended a local front.")
    assert(partial[2].reason=="Unconfirmed; attributed to Élodie.")
    for _,l in ipairs(partial) do assertNoRaw(l) end
    -- A resolved witness with an unresolved holder keeps the named source.
    local named=checkAll({C.report(report[2],{channel="news",names={p42="Élodie"}})},"news")[1]
    assert(named.body=="A rumor attributed to Élodie says someone defended a local front.")
    assert(named.reason=="Unconfirmed; attributed to Élodie.")
    assertNoRaw(named)
end)

test("Selection collapses deliveries into one confirmed line and one spreading line",function()
    local _,_,report=defendedSetup()
    local ctx={channel="toast",names=names()}
    local lines=checkAll(C.select(report,ctx,{max=2}),"toast")
    assert(#lines==2)
    local direct,spread=lines[1],lines[2]
    assert(direct.id=="report:1:l12:target" and direct.kind=="report" and direct.tone=="info" and direct.confirmed==true)
    assert(direct.title=="Confirmed report")
    assert(direct.body=="Confirmed at Vespucci Arcade: you defended Vespucci Arcade.")
    assert(direct.reason=="Confirmed at Vespucci Arcade.")
    assert(direct.count==1 and direct.dedup=="report|1|l12|true" and #direct.parents==1 and direct.parents[1]=="1")
    assert(spread.id=="spread:1" and spread.kind=="report" and spread.tone=="rumour" and spread.confirmed==false)
    assert(spread.title=="Word is spreading")
    assert(spread.body=="Élodie and François are spreading the word that you defended Vespucci Arcade.")
    assert(spread.reason=="Unconfirmed; reaching Kolt, Vice City, S4S and Downtown.")
    assert(spread.count==4 and spread.dedup=="spread|1" and #spread.parents==1 and spread.parents[1]=="1")
    assert(#spread.body<=88 and #spread.reason<=64,"spreading line fits the toast budget")
    -- A tighter budget keeps the immediate confirmed fact only.
    local one=checkAll(C.select(report,ctx,{max=1}),"toast")
    assert(#one==1 and one[1].dedup=="report|1|l12|true")
    -- Stable keys let the runtime suppress already shown lines across ticks.
    local seen={["report|1|l12|true"]=true}
    local after=checkAll(C.select(report,ctx,{max=2,seen=seen}),"toast")
    assert(#after==1 and after[1].dedup=="spread|1" and seen["spread|1"]==nil)
    local none=C.select(report,ctx,{max=2,seen={["report|1|l12|true"]=true,["spread|1"]=true}})
    assert(#none==0)
    assert(#C.select({},ctx)==0 and #C.select(nil,ctx)==0)
    -- A single rumour-only delivery still yields one bounded spreading line.
    local only=checkAll(C.select(report[2],ctx,{max=2}),"toast")
    assert(#only==1 and only[1].dedup=="spread|1" and only[1].count==1)
    assert(only[1].body=="Élodie is spreading the word that you defended Vespucci Arcade.")
    assert(only[1].reason=="Unconfirmed; reaching Kolt.")
    -- Normalized reports work with the same selector.
    local normalized=checkAll(C.select({C.fromReport(report[2])},ctx,{max=2}),"toast")
    assert(same(normalized,only))
    local factx={id="fx",kind="defended",actor="You",target="Kolt",place="the arcade"}
    local referenced=checkAll(C.select({{kind="report",fact="fx",witness="Élodie",holder="Kolt",confirmed=false}},
        {channel="toast",records={factx}},{max=1}),"toast")
    assert(#referenced==1 and referenced[1].title=="Word is spreading")
    assert(referenced[1].body=="Élodie is spreading the word that you defended the arcade against Kolt.")
    assert(referenced[1].reason=="Unconfirmed; reaching Kolt.")
    -- Pure on frozen inputs and deterministic.
    local frozenReport=freeze(report)
    local frozenCtx=freeze({channel="toast",names=names()})
    local frozenSeen=freeze({})
    local a=C.select(frozenReport,frozenCtx,freeze({max=2,seen=frozenSeen}))
    local b=C.select(frozenReport,frozenCtx,freeze({max=2,seen=frozenSeen}))
    assert(same(a,lines) and same(b,lines))
    assert(next(frozenSeen)==nil,"seen must not be mutated")
end)

test("Several facts in one tick: direct confirmations outrank spreading",function()
    local mem=assert(Memory.new({seed=9}))
    assert(Memory.emit(mem,{type="defended",at=10,target=place(12),actor=person(1),witnesses={
        {person=person(42),trait="Loyal",loyalty=3,family=family("Kolt")},
    }}))
    assert(Memory.emit(mem,{type="favor",at=10,target=person(42),actor=person(1),witnesses={
        {person=person(43),trait="Hotheaded",loyalty=2,family=family("S4S")},
    }}))
    local applied,report=assert(Memory.settle(mem,10))
    assert(applied==2 and #report==4)
    local ctx={channel="toast",names=names()}
    local top=checkAll(C.select(report,ctx,{max=2}),"toast")
    assert(#top==2)
    assert(top[1].dedup=="report|1|l12|true" and top[2].dedup=="report|2|p42|true")
    assert(top[1].title=="Confirmed report" and top[1].tone=="info")
    assert(top[2].title=="Favor done" and top[2].tone=="positive")
    assert(top[2].body=="You did Élodie a favor." and top[2].reason=="Élodie will remember the favor.")
    local all=checkAll(C.select(report,ctx,{max=4}),"toast")
    assert(#all==4)
    assert(all[1].dedup=="report|1|l12|true" and all[2].dedup=="report|2|p42|true")
    assert(all[3].dedup=="spread|1" and all[4].dedup=="spread|2")
    assert(all[3].body=="Élodie is spreading the word that you defended Vespucci Arcade.")
    assert(all[4].body=="François is spreading the word that you did Élodie a favor.")
    assert(all[4].reason=="Unconfirmed; reaching S4S.")
end)

test("A real causal parent is kept on facts and on every delivery",function()
    local mem=assert(Memory.new({seed=11}))
    local parent=assert(Memory.emit(mem,{type="defended",at=100,target=place(12),actor=person(1),witnesses={
        {person=person(42),trait="Loyal",loyalty=3,family=family("Kolt"),district=district("Vice City")},
    }}))
    local a1=assert(Memory.settle(mem,10))
    assert(a1==1)
    local child=assert(Memory.emit(mem,{type="betrayal",at=101,target=person(1),actor=person(42),cause=parent,
        note="Broke the promise",witnesses={
            {person=person(44),trait="Hotheaded",loyalty=5,family=family("Kolt"),district=district("Vice City"),kin={person(9)}},
        }}))
    local applied,report=assert(Memory.settle(mem,20))
    assert(applied==1 and #report==4)
    for _,entry in ipairs(report) do
        assert(entry.fact==child and entry.cause==parent,"Memory report keeps the causal parent")
    end
    local ctx={channel="chronicle",names=names()}
    local lines=checkAll(C.present(report,ctx),"chronicle")
    assert(#lines==4)
    for _,l in ipairs(lines) do
        assert(#l.parents==2 and l.parents[1]==tostring(child) and l.parents[2]==tostring(parent),"delivery parents")
        assertNoRaw(l)
    end
    assert(lines[1].title=="Betrayal recorded" and lines[1].tone=="negative" and lines[1].confirmed==true)
    assert(lines[1].body=="Élodie betrayed you.")
    assert(lines[1].reason=="You will remember the broken trust.")
    assert(lines[2].title=="Rumor reaches Kolt" and lines[2].tone=="rumour" and lines[2].confirmed==false)
    assert(lines[2].body=="Rumor from Renée reaches Kolt: Élodie betrayed you.")
    assert(lines[2].reason=="Unconfirmed; attributed to Renée.")
    assert(lines[3].title=="Rumor reaches Vice City" and lines[4].title=="Rumor reaches Zoë")
    local adapted=C.fromReport(report[1])
    assert(adapted.cause==parent and adapted.fact.cause==parent and adapted.fact.id==child)
    local fact=Memory.get(mem,child)
    assert(fact.cause==parent and fact.settled==20)
    local direct=checkAll({C.fact(C.fromMemory(fact),{channel="news",names=names()})},"news")[1]
    assert(direct.kind=="betrayal" and direct.tone=="negative" and direct.confirmed==true)
    assert(direct.title=="Betrayal recorded")
    assert(direct.body=="Élodie betrayed you. Renée saw it.")
    assert(direct.reason=="You will remember the broken trust.")
    assert(#direct.parents==1 and direct.parents[1]=="1")
    local top=checkAll(C.select(report,{channel="toast",names=names()},{max=2}),"toast")
    assert(#top==2)
    assert(top[1].dedup=="report|2|p1|true" and #top[1].parents==2 and top[1].parents[2]=="1")
    assert(top[2].dedup=="spread|2" and top[2].title=="Word is spreading" and top[2].tone=="rumour")
    assert(top[2].body=="Renée is spreading the word that Élodie betrayed you.")
    assert(top[2].reason=="Unconfirmed; reaching Kolt, Vice City and Zoë.")
    assert(top[2].count==3 and #top[2].parents==2 and top[2].parents[2]=="1")
end)

test("Every built-in Memory fact type renders through fromMemory",function()
    local cases={
        {event={type="favor",at=1,target=person(42),actor=person(1)},title="Favor done",body="You did Élodie a favor. No witnesses.",reason="Élodie will remember the favor.",tone="positive"},
        {event={type="grievance",at=2,target=person(42),actor=person(1)},title="Grievance recorded",body="Élodie took offense at you. No witnesses.",reason="Élodie will remember it.",tone="negative"},
        {event={type="defended",at=3,target=place(12),actor=person(1)},title="Front defended",body="You defended Vespucci Arcade. No witnesses.",reason="Vespucci Arcade held.",tone="positive"},
        {event={type="betrayal",at=4,target=person(42),actor=person(1)},title="Betrayal recorded",body="You betrayed Élodie. No witnesses.",reason="Élodie will remember the broken trust.",tone="negative"},
        {event={type="humiliation",at=5,target=person(42),actor=person(1)},title="Humiliation recorded",body="You humiliated Élodie. No witnesses.",reason="Élodie will remember the humiliation.",tone="negative"},
        {event={type="interrogation",at=6,target=person(42),actor=person(1)},title="Interrogation recorded",body="You questioned Élodie. No witnesses.",reason="Answers were demanded from Élodie.",tone="info"},
        {event={type="recruitment",at=7,target=person(42),actor=person(1)},title="Recruitment recorded",body="You recruited Élodie. No witnesses.",reason="Élodie will remember who made the offer.",tone="positive"},
        {event={type="loss",at=8,target=person(42),actor=person(1)},title="A loss to remember",body="Élodie lost someone close. No witnesses.",reason="Élodie blames you.",tone="negative"},
    }
    local reports={}
    for i,case in ipairs(cases) do
        -- One fresh memory per case: seven person facts on the same target would
        -- otherwise evict the oldest ring entry before it can be read back.
        local mem=assert(Memory.new({seed=3}))
        local id=assert(Memory.emit(mem,case.event))
        local applied,report=assert(Memory.settle(mem,1))
        assert(applied==1 and #report==1,"one confirmed target delivery per fact, no witnesses")
        reports[#reports+1]=report[1]
        local fact=Memory.get(mem,id)
        assert(fact~=nil)
        assert(fact.type==case.event.type and #fact.witnesses==0)
        local l=checkAll({C.fact(C.fromMemory(fact),{channel="news",names=names()})},"news")[1]
        assert(l.id==tostring(id) and l.kind==case.event.type)
        assert(l.title==case.title,"title "..l.title)
        assert(l.body==case.body,"body "..l.body)
        assert(l.reason==case.reason,"reason "..l.reason)
        assert(l.tone==case.tone and l.confirmed==true and l.count==1)
        assert(#l.parents==0)
        assertNoRaw(l)
    end
    -- And every real report entry of those facts presents without an index.
    local lines=checkAll(C.present(reports,{channel="chronicle",names=names()}),"chronicle")
    assert(#lines==#cases)
    for i,l in ipairs(lines) do
        local case=cases[i]
        assert(l.kind=="report" and l.confirmed==true and #l.parents==1)
        if case.event.type=="defended" then
            assert(l.title=="Confirmed report" and l.tone=="info")
        else
            assert(l.title==case.title and l.tone==case.tone and l.reason==case.reason,"direct report line for "..case.event.type)
            assert(l.body~="" and not l.body:find("No witnesses",1,true))
        end
        assertNoRaw(l)
    end
end)

print(string.format("All %d real Memory causal feedback tests passed",passed))
