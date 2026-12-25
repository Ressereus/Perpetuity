-- Headless causal feedback tests. No game, no VISE, no native calls.
-- Run with: luau source/tests/causality.luau
local C=require("../src/causality")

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
    assert(type(l)=="table","line must be a table")
    assert(lim,"unknown channel "..tostring(channel or l.channel))
    assert(type(l.id)=="string" and l.id~="","empty id: "..tostring(l.id).." kind="..tostring(l.kind).." title="..tostring(l.title))
    assert(type(l.kind)=="string" and l.kind~="","empty kind")
    assert(type(l.title)=="string" and l.title~="","empty title")
    assert(type(l.body)=="string" and l.body~="","empty body")
    assert(type(l.reason)=="string" and l.reason~="","empty reason")
    assert(#l.title<=lim.title,"title too long: "..#l.title.." > "..lim.title)
    assert(#l.body<=lim.body,"body too long: "..#l.body.." > "..lim.body)
    assert(#l.reason<=lim.reason,"reason too long: "..#l.reason.." > "..lim.reason)
    assert(C.tones[l.tone]==true,"invalid tone "..tostring(l.tone))
    assert(type(l.parents)=="table","parents must be a table")
    assert(type(l.confirmed)=="boolean","confirmed must be boolean")
    assert(type(l.count)=="number" and l.count>=1,"count must be positive")
    assert(type(l.channel)=="string" and l.channel~="","channel missing")
    assert(type(l.key)=="string","key missing")
    assert(type(l.dedup)=="string" and l.dedup==l.key,"dedup key missing")
    assert(validUtf8(l.title) and validUtf8(l.body) and validUtf8(l.reason),"invalid UTF-8")
    if l.date~=nil then assert(type(l.date)=="string" and l.date~="") end
end

local function checkAll(lines,channel)
    assert(type(lines)=="table" and #lines>=1,"expected at least one line")
    for _,l in ipairs(lines) do checkLine(l,channel) end
    return lines
end

local function names()
    return {p1="You",p2="Élodie",p3="François",p4="Chloé",f1="Kolt",f2="M7",l1="Vespucci Arcade",l2="the docks"}
end

local function ctx(channel,extra)
    local c={channel=channel or "news",names=names()}
    if extra then for k,v in pairs(extra) do c[k]=v end end
    return c
end

local f1={id="f1",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}}
local r1={id="r1",kind="report",fact="f1",witness="p2",holder="f1",confirmed=true}
local r2={id="r2",kind="report",fact="f1",witness="p2",holder="f1",confirmed=false}
local f2={id="f2",kind="grievance",actor="p1",target="f1",place="l1"}
local d1={id="d1",kind="decision",decider="f1",action="raised its prices on you",effect="Its prices at the arcade are up 20%.",causes={"f2","r1"},tone="negative"}
local d2={id="d2",kind="decision",decider="f1",action="pulled its offer",causes={"r2"},tone="negative"}

test("Module surface, limits and tones",function()
    assert(C.version==1)
    for _,name in ipairs({"present","line","fact","report","decision","chain","aggregate","fromMemory","fromReport","select"}) do
        assert(type(C[name])=="function","missing "..name)
    end
    assert(C.defaultChannel=="news")
    assert(#C.factKinds==8)
    for _,name in ipairs(C.factKinds) do assert(type(name)=="string") end
    for _,ch in ipairs({"toast","menu","feed","news","chronicle"}) do
        local b=C.limits[ch]
        assert(type(b)=="table" and b.title>0 and b.body>0 and b.reason>0)
    end
    assert(C.tones.info and C.tones.positive and C.tones.negative and C.tones.rumour)
end)

test("Direct facts for every canonical kind",function()
    local cases={
        {kind="favor",title="Favor done",tone="positive",body="You did Élodie a favor at the docks. No witnesses.",reason="Élodie will remember the favor.",fact={id="c1",kind="favor",actor="p1",target="p2",place="l2"}},
        {kind="grievance",title="Grievance recorded",tone="negative",body="Kolt took offense at you over what happened at Vespucci Arcade. No witnesses.",reason="Kolt will remember it.",fact={id="c2",kind="grievance",actor="p1",target="f1",place="l1"}},
        {kind="defended",title="Front defended",tone="positive",body="You defended Vespucci Arcade against Kolt. No witnesses.",reason="Kolt failed to take Vespucci Arcade.",fact={id="c3",kind="defended",actor="p1",target="f1",place="l1"}},
        {kind="betrayal",title="Betrayal recorded",tone="negative",body="You betrayed Élodie at the docks. No witnesses.",reason="Élodie will remember the broken trust.",fact={id="c4",kind="betrayal",actor="p1",target="p2",place="l2"}},
        {kind="humiliation",title="Humiliation recorded",tone="negative",body="You humiliated Kolt at Vespucci Arcade. No witnesses.",reason="Kolt will remember the humiliation.",fact={id="c5",kind="humiliation",actor="p1",target="f1",place="l1"}},
        {kind="interrogation",title="Interrogation recorded",tone="info",body="You questioned M7 at the docks. No witnesses.",reason="Answers were demanded from M7.",fact={id="c6",kind="interrogation",actor="p1",target="f2",place="l2"}},
        {kind="recruitment",title="Recruitment recorded",tone="positive",body="You recruited Élodie at the docks. No witnesses.",reason="Élodie will remember who made the offer.",fact={id="c7",kind="recruitment",actor="p1",target="p2",place="l2"}},
        {kind="loss",title="A loss to remember",tone="negative",body="Élodie lost François. No witnesses.",reason="Élodie blames you.",fact={id="c8",kind="loss",actor="p1",target="p2",victim="p3"}},
    }
    for _,case in ipairs(cases) do
        local l=checkAll({C.fact(case.fact,ctx("news"))},"news")[1]
        assert(l.id==case.fact.id and l.kind==case.kind)
        assert(l.title==case.title,"title: "..l.title)
        assert(l.body==case.body,"body: "..l.body)
        assert(l.reason==case.reason,"reason: "..l.reason)
        assert(l.tone==case.tone,"tone: "..l.tone)
        assert(l.confirmed==true and l.count==1 and #l.parents==0)
    end
    -- Memory-core type spelling and presenter aliases reach the same templates.
    local a=C.fact({id="a1",type="defended",actor="p1",target="f1",place="l1"},ctx("news"))
    local b=C.fact({id="a1",kind="front_defended",actor="p1",target="f1",place="l1"},ctx("news"))
    assert(a.title=="Front defended" and a.title==b.title and a.body==b.body and a.tone==b.tone)
    local q=C.fact({id="a2",kind="questioning",actor="p1",target="f2"},ctx("news"))
    assert(q.kind=="interrogation" and q.title=="Interrogation recorded")
end)

test("Witnesses are named, counted or explicitly absent",function()
    local one=C.fact({id="w1",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}},ctx("news"))
    assert(one.body=="You defended Vespucci Arcade against Kolt. Élodie saw it.")
    local two=C.fact({id="w2",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2","p3"}},ctx("news"))
    assert(two.body=="You defended Vespucci Arcade against Kolt. Élodie and François saw it.")
    local three=C.fact({id="w3",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2","p3","p4"}},ctx("news"))
    assert(three.body=="You defended Vespucci Arcade against Kolt. Élodie, François and 1 other saw it.")
    local unnamed=C.fact({id="w4",kind="defended",actor="p1",target="f1",place="l1",witnesses={1,2}},ctx("news"))
    assert(unnamed.body=="You defended Vespucci Arcade against Kolt. 2 witnesses.")
    local mixed=C.fact({id="w5",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2",99}},ctx("news"))
    assert(mixed.body=="You defended Vespucci Arcade against Kolt. Élodie and 1 other saw it.")
    local none=C.fact({id="w6",kind="defended",actor="p1",target="f1",place="l1"},ctx("news"))
    assert(none.body=="You defended Vespucci Arcade against Kolt. No witnesses.")
    local count=C.fact({id="w7",kind="defended",actor="p1",target="f1",place="l1",witnesses=3},ctx("news"))
    assert(count.body=="You defended Vespucci Arcade against Kolt. 3 witnesses.")
end)

test("Confirmed witness accounts and unconfirmed rumours",function()
    local c=ctx("news",{records={f1}})
    local cases={
        {report={id="r1",kind="report",fact="f1",witness="p2",holder="f1",confirmed=true},title="Witness account",tone="info",confirmed=true,body="Kolt heard from Élodie that you defended Vespucci Arcade against Kolt.",reason="Named source: Élodie."},
        {report={id="r1b",kind="report",fact="f1",witness="p2",confirmed=true},title="Witness account",tone="info",confirmed=true,body="According to Élodie, you defended Vespucci Arcade against Kolt.",reason="Named source: Élodie."},
        {report={id="r1c",kind="report",fact="f1",holder="f1",confirmed=true},title="Confirmed report",tone="info",confirmed=true,body="Kolt received confirmation that you defended Vespucci Arcade against Kolt.",reason="Confirmed, but no source was named."},
        {report={id="r1d",kind="report",fact="f1",confirmed=true},title="Confirmed report",tone="info",confirmed=true,body="It is confirmed that you defended Vespucci Arcade against Kolt.",reason="Confirmed, but no source was named."},
        {report={id="r2",kind="report",fact="f1",witness="p2",holder="f1",confirmed=false},title="Rumor reaches Kolt",tone="rumour",confirmed=false,body="Rumor from Élodie reaches Kolt: you defended Vespucci Arcade against Kolt.",reason="Unconfirmed; attributed to Élodie."},
        {report={id="r2b",kind="report",fact="f1",witness="p2",confirmed=false},title="Unconfirmed rumor",tone="rumour",confirmed=false,body="A rumor attributed to Élodie says you defended Vespucci Arcade against Kolt.",reason="Unconfirmed; attributed to Élodie."},
        {report={id="r2c",kind="report",fact="f1",holder="f1",confirmed=false},title="Rumor reaches Kolt",tone="rumour",confirmed=false,body="An unconfirmed rumor reached Kolt: you defended Vespucci Arcade against Kolt.",reason="Unconfirmed; no source was named."},
        {report={id="r2d",kind="report",fact="f1",confirmed=false},title="Unconfirmed rumor",tone="rumour",confirmed=false,body="An unconfirmed rumor says you defended Vespucci Arcade against Kolt.",reason="Unconfirmed; no source was named."},
        -- Missing confirmed defaults to unconfirmed: never overclaim.
        {report={id="r2e",kind="report",fact="f1",witness="p2",holder="f1"},title="Rumor reaches Kolt",tone="rumour",confirmed=false,body="Rumor from Élodie reaches Kolt: you defended Vespucci Arcade against Kolt.",reason="Unconfirmed; attributed to Élodie."},
    }
    for _,case in ipairs(cases) do
        local l=checkAll({C.report(case.report,c)},"news")[1]
        assert(l.id==case.report.id and l.kind=="report")
        assert(l.title==case.title,"title: "..l.title)
        assert(l.body==case.body,"body: "..l.body)
        assert(l.reason==case.reason,"reason: "..l.reason)
        assert(l.tone==case.tone and l.confirmed==case.confirmed,"tone/confirmed")
        assert(#l.parents==1 and l.parents[1]=="f1","parent fact id missing")
        assert(l.count==1)
    end
    -- Propagation aliases and inline facts, with or without an id.
    local inline={id="r3",kind="propagation",fact={id="f9",kind="favor",actor="p1",target="p2",place="l2"},witness="p3",confirmed=true}
    local li=C.report(inline,c)
    assert(li.body=="According to François, you did Élodie a favor at the docks." and li.parents[1]=="f9")
    local noid={id="r4",kind="rumour",fact={kind="favor",actor="p1",target="p2",place="l2"},witness="p3",confirmed=false}
    local ln=C.report(noid,c)
    assert(ln.title=="Unconfirmed rumor" and ln.tone=="rumour" and ln.parents[1]=="r4:fact")
    -- An unknown fact reference falls back to the claim, never to a raw id.
    local claim={id="r5",kind="report",fact="missing",claim="you took the money",confirmed=false}
    local lc=C.report(claim,c)
    assert(lc.body=="An unconfirmed rumor says you took the money." and lc.parents[1]=="missing")
    local vague=C.report({id="r6",kind="report",fact="missing",confirmed=false},c)
    assert(vague.body=="An unconfirmed rumor says something happened, but the details are unclear.")
    assert(vague.reason=="Unconfirmed; no source was named.")
end)

test("Decision with a single cause explains the motive",function()
    local c=ctx("news",{records={f1}})
    local d={id="d1",kind="decision",decider="f1",action="raised its prices on you",effect="Its prices at the arcade are up 20%.",causes={"f1"},tone="negative"}
    local l=checkAll({C.decision(d,c)},"news")[1]
    assert(l.id=="d1" and l.kind=="decision")
    assert(l.title=="Kolt raised its prices on you")
    assert(l.body=="Kolt raised its prices on you. Its prices at the arcade are up 20%.")
    assert(l.reason=="Because you defended Vespucci Arcade against Kolt.")
    assert(l.tone=="negative" and l.confirmed==true and l.count==1)
    assert(#l.parents==1 and l.parents[1]=="f1")
    assert(l.basedOnRumour==nil)
    -- Same resolution through ctx.causes, an inline fact and default tone.
    local byMap=C.decision({id="d1",kind="decision",decider="f1",action="closed its doors",causes={"f1"}},ctx("news",{causes={f1=f1}}))
    assert(byMap.title=="Kolt closed its doors" and byMap.body=="Kolt closed its doors." and byMap.tone=="info")
    assert(byMap.reason=="Because you defended Vespucci Arcade against Kolt.")
    local inline=C.decision({id="d2",kind="decision",decider="Kolt",action="walked away",causes={{id="fx",kind="favor",actor="You",target="Élodie"}}},ctx("news"))
    assert(inline.reason=="Because you did Élodie a favor." and inline.parents[1]=="fx")
    -- Missing or unknown motives are admitted, not invented.
    local none=C.decision({id="d3",kind="decision",decider="Kolt",action="stayed quiet"},ctx("news"))
    assert(none.title=="Kolt stayed quiet" and none.reason=="Because the reason was not recorded." and #none.parents==0)
    local ghost=C.decision({id="d4",kind="decision",decider="Kolt",action="stayed quiet",causes={"ghost"}},ctx("news"))
    assert(ghost.reason=="Because of an earlier event." and ghost.parents[1]=="ghost")
    local fallback=C.decision({id="d5",kind="decision",decider="Kolt",causes={}},ctx("news"))
    assert(fallback.title=="Kolt made a different call" and fallback.body=="Kolt made a different call.")
end)

test("Decision with several causes links every parent",function()
    local fa={id="fa",kind="defended",actor="You",target="Kolt",place="the docks"}
    local fb={id="fb",kind="favor",actor="You",target="Élodie"}
    local fc={id="fc",kind="grievance",actor="You",target="Kolt"}
    local c=ctx("news",{records={fa,fb,fc}})
    local two=C.decision({id="d2",kind="decision",decider="Kolt",action="pulled its offer",causes={"fa","fb"}},c)
    assert(two.reason=="Because you defended the docks against Kolt and you did Élodie a favor.")
    assert(#two.parents==2 and two.parents[1]=="fa" and two.parents[2]=="fb")
    assert(two.title=="Kolt pulled its offer" and two.body=="Kolt pulled its offer." and two.tone=="info")
    local three=C.decision({id="d3",kind="decision",decider="Kolt",action="pulled its offer",causes={"fa","fb","fc"}},c)
    assert(three.reason=="Because you defended the docks against Kolt, you did Élodie a favor and Kolt took offense at you.")
    assert(#three.parents==3 and three.parents[3]=="fc")
    -- Inline causes without ids get deterministic synthetic parents.
    local inline=C.decision({id="d4",kind="decision",decider="Kolt",action="pulled its offer",causes={{kind="favor",actor="You",target="Élodie"}}},ctx("news"))
    assert(inline.reason=="Because you did Élodie a favor." and inline.parents[1]=="d4:cause:1")
    -- Mixed known and unknown causes remain honest.
    local mixed=C.decision({id="d5",kind="decision",decider="Kolt",action="pulled its offer",causes={"ghost","fb"}},c)
    assert(mixed.reason=="Because of an earlier event and you did Élodie a favor.")
    assert(#mixed.parents==2 and mixed.parents[1]=="ghost" and mixed.parents[2]=="fb")
end)

test("A decision motivated by a rumour says so",function()
    local c=ctx("news",{records={f1,r1,r2}})
    local rumoured=C.decision(d2,c)
    assert(rumoured.title=="Kolt pulled its offer" and rumoured.body=="Kolt pulled its offer.")
    assert(rumoured.reason=="Because a rumor attributed to Élodie says you defended Vespucci Arcade against Kolt.")
    assert(rumoured.tone=="negative" and rumoured.confirmed==true and rumoured.basedOnRumour==true)
    assert(#rumoured.parents==1 and rumoured.parents[1]=="r2")
    local witnessed=C.decision({id="d3",kind="decision",decider="Kolt",action="pulled its offer",causes={"r1"}},c)
    assert(witnessed.reason=="Because a witness account from Élodie says you defended Vespucci Arcade against Kolt.")
    assert(witnessed.basedOnRumour==nil)
    local confirmedNoWitness=C.decision({id="d4",kind="decision",decider="Kolt",action="pulled its offer",causes={{kind="report",fact="f1",confirmed=true}}},c)
    assert(confirmedNoWitness.reason=="Because a confirmed report says you defended Vespucci Arcade against Kolt.")
    assert(confirmedNoWitness.basedOnRumour==nil)
    local bareRumour=C.decision({id="d5",kind="decision",decider="Kolt",action="pulled its offer",causes={{kind="report",fact="f1",confirmed=false}}},c)
    assert(bareRumour.reason=="Because an unconfirmed rumor says you defended Vespucci Arcade against Kolt.")
    assert(bareRumour.basedOnRumour==true)
    -- A decision is an occurrence; an invalid rumour tone is not accepted for it.
    local badTone=C.decision({id="d6",kind="decision",decider="Kolt",action="pulled its offer",causes={"r2"},tone="rumour"},c)
    assert(badTone.tone=="info" and badTone.basedOnRumour==true and badTone.confirmed==true)
end)

test("Repeated facts aggregate into one bounded line",function()
    local fa={id="fa",kind="favor",actor="You",target="Élodie",place="the docks"}
    local fb={id="fb",kind="favor",actor="You",target="Élodie",place="the docks"}
    local fc={id="fc",kind="favor",actor="You",target="Élodie",place="the docks"}
    local lines=checkAll(C.present({fa,fb,fc},ctx("news")),"news")
    assert(#lines==1,"three favours must collapse to one line")
    local l=lines[1]
    assert(l.id=="summary:fa" and l.kind=="favor" and l.count==3)
    assert(l.title=="3 favors remembered")
    assert(l.body=="You did Élodie 3 favors at the docks.")
    assert(l.reason=="Élodie will remember each one.")
    assert(l.tone=="positive" and l.confirmed==true)
    assert(#l.parents==3 and l.parents[1]=="fa" and l.parents[2]=="fb" and l.parents[3]=="fc")
    local fronts={}
    for i=1,3 do fronts[i]={id="df"..i,kind="defended",actor="You",target="Kolt",place="the arcade"} end
    local dl=C.aggregate(fronts,ctx("news"))
    assert(#dl==1 and dl[1].count==3 and dl[1].title=="3 fronts defended")
    assert(dl[1].body=="You defended the arcade 3 times against Kolt.")
    assert(dl[1].reason=="Kolt failed 3 times to take it.")
    local gs={{id="g1",kind="grievance",actor="You",target="Kolt",place="the arcade"},{id="g2",kind="grievance",actor="You",target="Kolt",place="the arcade"}}
    local gl=C.aggregate(gs,ctx("news"))
    assert(#gl==1 and gl[1].title=="2 grievances recorded")
    assert(gl[1].body=="Kolt logged 2 grievances against you over what happened at the arcade.")
    assert(gl[1].reason=="None of them has been settled.")
    -- A single fact keeps its individual title; different keys never merge.
    local single=C.fact(fa,ctx("news"))
    assert(single.title=="Favor done" and single.count==1 and #single.parents==0)
    local fk={id="fk",kind="favor",actor="You",target="Kolt",place="the docks"}
    local mixed=C.present({fa,fk},ctx("news"))
    assert(#mixed==2 and mixed[1].count==1 and mixed[2].count==1)
    -- Only a consecutive burst collapses; a report in between keeps order.
    local burst=C.present({f1,r1,{id="f1b",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}}},ctx("news"))
    assert(#burst==3 and burst[1].count==1 and burst[2].kind=="report" and burst[3].count==1)
    -- A full chain keeps one summary plus the report and the decision.
    local chainLines=C.present({f1,{id="f1b",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}},r1,d2},ctx("news",{records={f1,f2,r2}}))
    assert(#chainLines==3 and chainLines[1].count==2 and chainLines[2].kind=="report" and chainLines[3].kind=="decision")
    assert(#chainLines[1].parents==2 and chainLines[1].parents[2]=="f1b")
    assert(chainLines[3].reason=="Because a rumor attributed to Élodie says you defended Vespucci Arcade against Kolt.")
end)

test("Every channel bounds every template, even with hostile names",function()
    local longNames={p1="You",p2="François-Éloïse de la Très Longue Famille",p3="Chloé-Àmélie Renée-Joséphine",f1="Les Kingfishers de Port Gellhorn",l1="La Grande Arcade du Vieux Port de Vice City"}
    local records={}
    for i,kind in ipairs(C.factKinds) do
        records[#records+1]={id="long_"..kind,kind=kind,actor="p1",target=(if kind=="defended" or kind=="grievance" then "f1" else "p2"),victim=(if kind=="loss" then "p3" else nil),place="l1",witnesses={"p2","p3"}}
    end
    local reports={
        {id="lr_true",kind="report",fact="long_favor",witness="p2",holder="f1",confirmed=true},
        {id="lr_false",kind="report",fact="long_favor",witness="p2",holder="f1",confirmed=false},
        {id="lr_bare",kind="report",fact="long_favor",confirmed=false},
    }
    local decision={id="ld",kind="decision",decider="f1",action="raised every price at the front by twenty percent before noon",effect="Its prices at the old port are now higher than anywhere else in the city.",causes={"long_defended","lr_false"},tone="negative"}
    for _,ch in ipairs({"toast","menu","feed","news","chronicle"}) do
        local c={channel=ch,names=longNames,date="Day 12, 14:30",place="l1",records={records[1],records[2],reports[2]}}
        local lim=C.limits[ch]
        for _,rec in ipairs(records) do
            local l=checkAll(C.present(rec,c),ch)[1]
            assert(l.date=="Day 12, 14:30")
            if #l.body>lim.body then error("unbounded body") end
        end
        for _,rec in ipairs(reports) do checkAll(C.present(rec,c),ch) end
        local dl=checkAll(C.present(decision,c),ch)[1]
        assert(dl.kind=="decision" and dl.basedOnRumour==true and #dl.parents==2)
        -- Aggregates use the same budgets.
        local burst={records[1],records[1],records[1]}
        for i=2,3 do burst[i]={id="long_favor"..i,kind="favor",actor="p1",target="p2",place="l1"} end
        local al=checkAll(C.present(burst,c),ch)[1]
        assert(al.count==3)
        -- Worst case: no names at all, so fallbacks must still be readable and bounded.
        local bare=checkAll(C.present({kind="defended",witnesses={"p2"}},{channel=ch}),ch)[1]
        assert(bare.body=="Someone defended a local front. 1 witness." and bare.reason=="The front held.")
        local longLine=checkAll(C.present({id="x",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2","p3"}},c),ch)[1]
        if ch=="toast" then assert(#longLine.body==lim.body and longLine.body:sub(-3)=="...") end
    end
end)

test("Malformed or empty inputs still return honest non-empty lines",function()
    local c=ctx("news")
    for _,input in ipairs({nil,{}, {kind="chain"}, {kind="chain",facts={},reports={},decisions={}}}) do
        local lines=checkAll(C.present(input,c),"news")
        assert(#lines==1 and lines[1].title=="Nothing to report" and lines[1].kind=="empty")
        assert(lines[1].body=="No event was recorded." and lines[1].reason=="No cause was given.")
    end
    local unknown=checkAll({C.fact({id="u1",kind="mystery",actor="p1",place="l1"},c)},"news")[1]
    assert(unknown.title=="Incident recorded" and unknown.tone=="info")
    assert(unknown.body~="" and unknown.reason~="")
    local nonTable=C.present({1,2},c)
    assert(#nonTable==2 and nonTable[1].body~="" and nonTable[2].title=="Incident recorded")
    -- Unknown channel falls back to news; absent context works.
    local fallback=checkAll({C.fact(f1,{channel="nowhere",names=names()})},"news")[1]
    assert(fallback.channel=="news" and fallback.body=="You defended Vespucci Arcade against Kolt. Élodie saw it.")
    local noCtx=checkAll({C.fact({id="nc",kind="favor",actor="You",target="Élodie"})},"news")[1]
    assert(noCtx.channel=="news" and noCtx.body=="You did Élodie a favor. No witnesses.")
    assert(C.line(nil,nil).title=="Nothing to report")
end)

test("Accents and proper names are preserved without case damage",function()
    local l=C.fact({id="a1",kind="favor",actor="Élodie",target="François",place="Chloé's café"},ctx("news"))
    assert(l.body=="Élodie did François a favor at Chloé's café. No witnesses.")
    assert(l.reason=="François will remember the favor.")
    assert(l.body:find("Élodie",1,true) and l.body:find("François",1,true) and l.body:find("Chloé",1,true))
    assert(not l.body:find("élodie",1,true) and not l.body:find("FRANÇOIS",1,true))
    local named=C.fact({id="a2",kind="defended",actor="Renée",target="José",place="Zoë's club",witnesses={"Amélie"}},ctx("news"))
    assert(named.body=="Renée defended Zoë's club against José. Amélie saw it.")
    assert(named.reason=="José failed to take Zoë's club.")
    local asked=C.fact({id="a5",kind="interrogation",actor="Élodie",target="You"},ctx("news"))
    assert(asked.body=="Élodie questioned you. No witnesses." and asked.reason=="Answers were demanded from you.")
    -- The player label is the only thing lower-cased mid-sentence.
    local r=C.report(r1,ctx("news",{records={f1}}))
    assert(r.body=="Kolt heard from Élodie that you defended Vespucci Arcade against Kolt.")
    local self=C.fact({id="a3",kind="betrayal",actor="You",target="Élodie"},ctx("news"))
    assert(self.body=="You betrayed Élodie. No witnesses.")
    -- Long accented names are clipped on a UTF-8 boundary and keep the ellipsis.
    local long="Élodie-Àmélie-Françoise-Renée-Joséphine-Chloé-Zoë-Éléonore"
    local clipped=C.fact({id="a4",kind="favor",actor=long,target=long,place=long},ctx("toast"))
    assert(clipped.body:sub(-3)=="..." and #clipped.body<=C.limits.toast.body)
    assert(validUtf8(clipped.title) and validUtf8(clipped.body) and validUtf8(clipped.reason))
    assert(not clipped.body:find("\195\191",1,true),"replacement bytes in clipped body")
end)

test("The Memory adapter maps real memory-core fields",function()
    local mFact={id="m1",type="favor",at=123,actor="p1",target="p2",place="l2",district="d1",value=25,note="a lift home",witnesses={"p3"}}
    local mapped=C.fromMemory(mFact)
    local l=C.fact(mapped,ctx("news"))
    assert(l.id=="m1" and l.kind=="favor" and l.title=="Favor done")
    assert(l.body=="You did Élodie a favor at the docks. François saw it.")
    assert(l.reason=="Élodie will remember the favor.")
    -- Built-in memory-core types stay unchanged.
    local defended=C.fromMemory({id="m2",type="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}})
    assert(C.fact(defended,ctx("news")).title=="Front defended")
    local interrogation=C.fromMemory({id="m3",type="interrogation",actor="p1",target="f2"})
    assert(C.fact(interrogation,ctx("news")).title=="Interrogation recorded")
    -- Propagation and decision records reuse the same adapter.
    local report=C.fromMemory({id="mr",type="propagation",fact="m1",via="p3",knownBy="f1",confirmed=false})
    local rl=C.report(report,ctx("news",{records={mapped}}))
    assert(rl.title=="Rumor reaches Kolt" and rl.tone=="rumour" and rl.confirmed==false)
    assert(rl.body=="Rumor from François reaches Kolt: you did Élodie a favor at the docks.")
    local decision=C.fromMemory({id="md",type="decision",by="f1",change="closed its doors",because={"m1"},tone="negative"})
    local dl=C.decision(decision,ctx("news",{records={mapped}}))
    assert(dl.title=="Kolt closed its doors" and dl.reason=="Because you did Élodie a favor at the docks.")
    assert(dl.tone=="negative" and dl.parents[1]=="m1")
    -- Memory entity ids never leak when the caller did not resolve them.
    local raw={id="m4",type="defended",actor="p1",target="f2",place="l7",witnesses={"p9"}}
    local bare=C.fact(C.fromMemory(raw),{channel="news"})
    assert(bare.body=="Someone defended a local front. 1 witness." and bare.reason=="The front held.")
    for _,leak in ipairs({"p1","f2","l7","p9"}) do
        assert(not bare.body:find(leak,1,true) and not bare.reason:find(leak,1,true),"raw entity id leaked")
    end
end)

test("The full defended-front chain is readable at every channel",function()
    local c=ctx("chronicle",{records={f1,f2,r1}})
    local lines=checkAll(C.present({kind="chain",facts={f1,f2},reports={r1},decisions={d1}},c),"chronicle")
    assert(#lines==4)
    assert(lines[1].id=="f1" and lines[1].kind=="defended" and lines[1].tone=="positive")
    assert(lines[1].body=="You defended Vespucci Arcade against Kolt. Élodie saw it.")
    assert(lines[2].id=="f2" and lines[2].kind=="grievance" and lines[2].tone=="negative")
    assert(lines[3].id=="r1" and lines[3].kind=="report" and lines[3].tone=="info" and lines[3].confirmed==true)
    assert(lines[3].parents[1]=="f1" and lines[3].body=="Kolt heard from Élodie that you defended Vespucci Arcade against Kolt.")
    assert(lines[4].id=="d1" and lines[4].kind=="decision" and lines[4].tone=="negative")
    assert(lines[4].body=="Kolt raised its prices on you. Its prices at the arcade are up 20%.")
    assert(lines[4].reason=="Because Kolt took offense at you over what happened at Vespucci Arcade and a witness account from Élodie says you defended Vespucci Arcade against Kolt.")
    assert(#lines[4].parents==2 and lines[4].parents[1]=="f2" and lines[4].parents[2]=="r1")
    -- The same events fit the four-line toast budget with the cause in the body.
    local toast=checkAll(C.present({f1,r1,f2,d1},ctx("toast",{records={f1,f2,r1}})),"toast")
    assert(#toast==4)
    assert(toast[1].title=="Front defended" and toast[1].body=="You defended Vespucci Arcade against Kolt. Élodie saw it.")
    assert(toast[2].title=="Witness account" and toast[2].body=="Kolt heard from Élodie that you defended Vespucci Arcade against Kolt.")
    assert(toast[4].title=="Kolt raised its prices on you")
    assert(toast[4].body=="Kolt raised its prices on you. Its prices at the arcade are up 20%.")
    -- The rumour variant stays unconfirmed and the decision reveals its source.
    local rumour=checkAll(C.present({f1,r2,d2},ctx("chronicle",{records={f1,r2}})),"chronicle")
    assert(rumour[2].tone=="rumour" and rumour[2].confirmed==false)
    assert(rumour[2].body=="Rumor from Élodie reaches Kolt: you defended Vespucci Arcade against Kolt.")
    assert(rumour[2].reason=="Unconfirmed; attributed to Élodie.")
    assert(rumour[3].confirmed==true and rumour[3].basedOnRumour==true and rumour[3].tone=="negative")
    assert(rumour[3].reason=="Because a rumor attributed to Élodie says you defended Vespucci Arcade against Kolt.")
end)

test("Pure, deterministic and safe on frozen inputs",function()
    local c=freeze({channel="chronicle",names=names(),records={f1,f2,r1,r2},date="Day 12, 14:30"})
    local chain=freeze({kind="chain",facts={f1,f2},reports={r1,r2},decisions={d1,d2}})
    local a=C.present(chain,c)
    local b=C.present(chain,c)
    assert(same(a,b),"two identical calls must return identical lines")
    checkAll(a,"chronicle")
    assert(a[1].date=="Day 12, 14:30")
    assert(a[5].id=="d1" and a[5].reason=="Because Kolt took offense at you over what happened at Vespucci Arcade and a witness account from Élodie says you defended Vespucci Arcade against Kolt.")
    -- Returned tables are fresh: changing one call must not alter another.
    a[1].title="changed"
    a[1].parents[1]="changed"
    assert(b[1].title=="Front defended" and #b[1].parents==0)
    -- The adapter also never mutates its input.
    local entry=freeze({id="m1",type="favor",actor="p1",target="p2",witnesses={"p3"}})
    local mapped=C.fromMemory(entry)
    assert(mapped.id=="m1" and mapped.actor=="p1" and mapped.witnesses[1]=="p3")
    local l1=C.present(C.fromMemory(entry),c)[1]
    local l2=C.present(C.fromMemory(entry),c)[1]
    assert(same(l1,l2))
    -- No line is empty across all channels and tones.
    for _,ch in ipairs({"toast","menu","feed","news","chronicle"}) do
        for _,line in ipairs(C.present(chain,{channel=ch,names=names()})) do
            checkLine(line,ch)
            assert(#line.title>0 and #line.body>0 and #line.reason>0)
        end
    end
end)

print(string.format("All %d causal feedback tests passed",passed))
