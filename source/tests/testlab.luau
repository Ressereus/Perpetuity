-- Headless tests for the Tests tab helpers and real Memory acceptance.
-- Packaged Memory + Causality; no game, no VISE, no native call, no save.
local M=require("../release/Perpetuity/scripts/lib/inperpetuity_memory").memory
local C=require("../release/Perpetuity/scripts/lib/inperpetuity_causality")

local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end

local groups={Crew={label="Your crew"},Kolt={label="Kolt & Associates"},S4S={label="San4San"},M7={label="M7"}}
local catalog={{"Vespucci Arcade","Club","Vice City",100,200,10,1000},{"Other Front","Bank","Capri",1,2,3,100}}
local names=C.memoryNames({player="Crew",groups=groups,catalog=catalog,rows={{identity={uid=7,name="Marco"}}}})
local rawIds={"p7","p990001","p990002","p990003","fCrew","fKolt","fS4S","l1","dVice City"}
local function noRaw(text)
    for _,raw in ipairs(rawIds) do
        assert(not text:find(raw,1,true),"raw id leaked: "..raw.." in "..text)
    end
end
local function opts(extra)
    local o={M=M,now=123.9,player="Crew",rivals={"Kolt","S4S","M7"},catalog=catalog,frontId=1,
        realPeople={{uid=7,name="Marco"}}}
    if extra then for k,v in pairs(extra) do o[k]=v end end
    return o
end

test("testActions lists the eight facts, decision, price mode and reset",function()
    local ids={}
    for _,a in ipairs(C.testActions) do
        assert(type(a.id)=="string" and type(a.label)=="string" and type(a.desc)=="string")
        assert(a.id~="" and a.label~="" and a.desc~="")
        ids[#ids+1]=a.id
    end
    assert(#C.testActions==11)
    local expected={"favor","grievance","defended","betrayal","humiliation","interrogation","recruitment","loss","decision","pricemode","reset"}
    for i,id in ipairs(expected) do assert(ids[i]==id) end
end)

test("testNames resolve reserved ids; real names keep priority",function()
    assert(C.testNames.p990001=="Élodie (test)" and C.testNames.p990002=="François (test)" and C.testNames.p990003=="Sam (test)")
    local default=C.memoryNames({player="Crew",groups=groups,catalog=catalog})
    assert(default.p990001=="Élodie (test)" and default.p990002=="François (test)" and default.p990003=="Sam (test)")
    local real=C.memoryNames({player="Crew",groups=groups,catalog=catalog,
        rows={{identity={uid=990001,name="Real Person"}},{identity={uid=7,name="Marco"}}}})
    assert(real.p990001=="Real Person" and real.p990002=="François (test)" and real.p7=="Marco")
end)

test("every test event is accepted by real Memory and renders readable feedback",function()
    local expected={
        favor={actor="fCrew",target="p7",place="l1",district="dVice City",note="Spared your life",value=2,who="Favor",
            title="Favor done",tone="positive",toastBody="You did Marco a favor at Vespucci Arcade.",reason="Marco will remember the favor.",
            headline="Favor done at Vespucci Arcade",text="You did Marco a favor at Vespucci Arcade. No witnesses."},
        grievance={actor="fCrew",target="fKolt",place="l1",district="dVice City",note="Lost the front",value=-1,who="Grievance",
            title="Grievance recorded",tone="negative",toastBody="Kolt & Associates took offense at you over what happened at Vespucci Arcade.",reason="Kolt & Associates will remember it.",
            headline="Grievance at Vespucci Arcade",text="Kolt & Associates took offense at you over what happened at Vespucci Arcade. No witnesses."},
        betrayal={actor="p990002",target="p7",place="l1",note="Broke the truce",value=-2,who="Betrayal",
            title="Betrayal recorded",tone="negative",toastBody="François (test) betrayed Marco at Vespucci Arcade.",reason="Marco will remember the broken trust.",
            headline="Betrayal recorded at Vespucci Arcade",text="François (test) betrayed Marco at Vespucci Arcade. No witnesses."},
        humiliation={actor="fCrew",target="p7",place="l1",note="Public humiliation",value=-1,who="Humiliation",
            title="Humiliation recorded",tone="negative",toastBody="You humiliated Marco at Vespucci Arcade.",reason="Marco will remember the humiliation.",
            headline="Humiliation recorded at Vespucci Arcade",text="You humiliated Marco at Vespucci Arcade. No witnesses."},
        interrogation={actor="fCrew",target="p7",place="l1",note="Gave up a lead",value=-1,who="Interrogation",
            title="Interrogation recorded",tone="info",toastBody="You questioned Marco at Vespucci Arcade.",reason="Answers were demanded from Marco.",
            headline="Interrogation recorded at Vespucci Arcade",text="You questioned Marco at Vespucci Arcade. No witnesses."},
        recruitment={actor="fCrew",target="p7",note="Joined your crew",value=1,who="Recruitment",
            title="Recruitment recorded",tone="positive",toastBody="You recruited Marco.",reason="Marco will remember who made the offer.",
            headline="Recruitment recorded",text="You recruited Marco. No witnesses."},
        loss={target="p7",note="Lost someone close",value=-2,who="Loss",
            title="A loss to remember",tone="negative",toastBody="Marco lost someone close.",reason="Marco will not forget.",
            headline="A loss to remember",text="Marco lost someone close. No witnesses."},
    }
    for kind,exp in pairs(expected) do
        local event=assert(C.testEvent(kind,opts()),kind.." must produce an event")
        assert(event.type==kind and event.at==123)
        assert(event.actor==exp.actor and event.target==exp.target)
        assert(event.place==exp.place and event.district==exp.district)
        assert(event.note==exp.note and event.value==exp.value)
        assert(event.witnesses==nil)
        local mem=assert(M.new({seed=10}))
        local id=assert(M.emit(mem,event))
        local applied,report=assert(M.settle(mem,10))
        assert(applied==1 and #report==1 and report[1].confirmed==true)
        local fact=assert(M.get(mem,id))
        -- Immediate toast line: fact-specific, not a generic wire confirmation.
        local lines=C.select(report,{channel="toast",names=names},{max=2})
        assert(#lines==1)
        local l=lines[1]
        assert(l.title==exp.title and l.tone==exp.tone and l.confirmed==true,"toast for "..kind)
        assert(l.body==exp.toastBody,"toast body for "..kind..": "..l.body)
        assert(l.reason==exp.reason,"toast reason for "..kind..": "..l.reason)
        assert(#l.title<=32 and #l.body<=88 and #l.reason<=64)
        noRaw(l.title.." "..l.body.." "..l.reason)
        -- Persistent article with Why and readable body.
        local article=assert(C.newsArticle(fact,report,{names=names},{time=20,world=30}))
        assert(article.who==exp.who and article.headline==exp.headline,"headline for "..kind..": "..article.headline)
        assert(article.text==exp.text,"article text for "..kind..": "..article.text)
        assert(article.context=="Why: "..exp.reason,"context for "..kind..": "..article.context)
        assert(article.tone==exp.tone and article.count==1 and article.eventId==id)
        assert(article.dedup=="news|"..kind.."|"..id and article.memoryTrace==true)
        assert(#article.parents==1 and article.parents[1]==tostring(id))
        assert(#article.headline<=64 and #article.text<=300 and #article.context<=175)
        noRaw(article.headline.." "..article.text.." "..article.context)
    end
end)

test("Front defended test event carries two reserved witnesses and spreads",function()
    local event=assert(C.testEvent("defended",opts()))
    assert(event.type=="defended" and event.actor=="fCrew" and event.target=="l1" and event.place=="l1")
    assert(event.district=="dVice City" and event.note=="Held the front" and event.value==1)
    assert(#event.witnesses==2)
    assert(event.witnesses[1].person=="p990001" and event.witnesses[1].trait=="Loyal" and event.witnesses[1].loyalty==3)
    assert(event.witnesses[1].family=="fKolt" and event.witnesses[1].district=="dVice City")
    assert(event.witnesses[2].person=="p990002" and event.witnesses[2].trait=="Hotheaded" and event.witnesses[2].loyalty==2)
    assert(event.witnesses[2].family=="fS4S" and event.witnesses[2].district=="dVice City")
    local mem=assert(M.new({seed=11}))
    local id=assert(M.emit(mem,event))
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==4,"confirmed target plus family/district rumours, duplicate district skipped")
    local chronicle=C.select(report,{channel="chronicle",names=names},{max=2})
    assert(#chronicle==2 and chronicle[1].title=="Confirmed report" and chronicle[2].title=="Word is spreading")
    assert(chronicle[2].tone=="rumour" and chronicle[2].confirmed==false and chronicle[2].count==3)
    assert(chronicle[2].body=="Élodie (test) and François (test) are spreading the word that you defended Vespucci Arcade.")
    assert(chronicle[2].reason=="Unconfirmed; reaching Kolt & Associates, Vice City and San4San.")
    noRaw(chronicle[2].title.." "..chronicle[2].body.." "..chronicle[2].reason)
    local article=assert(C.newsArticle(assert(M.get(mem,id)),report,{names=names},{time=20,world=30}))
    assert(article.who=="Front defended" and article.headline=="Front defended at Vespucci Arcade")
    assert(article.text=="You defended Vespucci Arcade. Élodie (test) and François (test) saw it. Élodie (test) and François (test) are spreading the word that you defended Vespucci Arcade.")
    assert(article.context=="Why: Vespucci Arcade held. Unconfirmed; reaching Kolt & Associates, Vice City and San4San.")
    assert(article.count==4 and article.tone=="positive")
    noRaw(article.headline.." "..article.text.." "..article.context)
    -- Missing names still use honest fallbacks, never reserved ids.
    local bare=C.select(report,{channel="toast",names={}},{max=2})
    for _,l in ipairs(bare) do
        assert(not l.title:find("p990",1,true) and not l.body:find("p990",1,true) and not l.reason:find("p990",1,true))
        assert(not l.body:find("fKolt",1,true) and not l.body:find("l1",1,true))
    end
end)

test("Real people are preferred when available, reserved test people otherwise",function()
    local favorReal=assert(C.testEvent("favor",opts()))
    assert(favorReal.target=="p7")
    local favorTest=assert(C.testEvent("favor",opts({realPeople={}})))
    assert(favorTest.target=="p990003")
    local favorBad=assert(C.testEvent("favor",opts({realPeople={{uid=0,name="Nobody"},{uid=7,name="Marco"}}})))
    assert(favorBad.target=="p7")
    local grievance=assert(C.testEvent("grievance",opts({realPeople={}})))
    assert(grievance.target=="fKolt")
    local betrayal=assert(C.testEvent("betrayal",opts({realPeople={}})))
    assert(betrayal.actor=="p990002" and betrayal.target=="p990001")
    local loss=assert(C.testEvent("loss",opts({realPeople={}})))
    assert(loss.target=="p990001" and loss.actor==nil)
    local mem=assert(M.new({seed=12}))
    local id=assert(M.emit(mem,favorTest))
    local _,report=assert(M.settle(mem,10))
    local l=C.select(report,{channel="toast",names=names},{max=1})[1]
    assert(l.body=="You did Sam (test) a favor at Vespucci Arcade." and l.reason=="Sam (test) will remember the favor.")
    noRaw(l.title.." "..l.body.." "..l.reason)
    -- Bad/missing options fail cleanly.
    assert(C.testEvent("favor",nil)==nil and C.testEvent("unknown",opts())==nil and C.testEvent("favor",{M=nil})==nil)
end)

test("Test decision is accepted by Memory and cites the defended fact",function()
    local o=opts()
    local mem=assert(M.new({seed=13}))
    local factId=assert(M.emit(mem,assert(C.testEvent("defended",o))))
    local decision=assert(C.testDecision(o,factId))
    assert(decision.at==123 and decision.decider=="fKolt" and decision.target=="l1")
    assert(decision.action=="attacked your front Vespucci Arcade")
    assert(decision.effect=="Attacking Vespucci Arcade.")
    assert(decision.causes[1]==factId and decision.tone=="negative")
    local did=assert(M.recordDecision(mem,decision))
    assert(did=="d1" and M.valid(mem))
    local stored=assert(M.getDecision(mem,did))
    assert(stored.causes[1]==factId)
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==4)
    local fact=assert(M.get(mem,factId))
    local ctx={channel="news",names=names,records={fact}}
    local line=C.decision(C.fromMemory(stored),ctx)
    assert(line.title=="Kolt & Associates attacked your front Vespucci Arcade")
    assert(line.body=="Kolt & Associates attacked your front Vespucci Arcade. Attacking Vespucci Arcade.")
    assert(line.reason=="Because you defended Vespucci Arcade.")
    assert(line.tone=="negative" and line.confirmed==true and line.parents[1]==tostring(factId))
    local article=assert(C.newsArticle(stored,nil,ctx,{time=20,world=30}))
    assert(article.who=="Decision" and article.headline==line.title and article.text==line.body)
    assert(article.context=="Why: you defended Vespucci Arcade.")
    assert(article.place=="Vespucci Arcade" and article.tone=="negative" and article.count==1)
    assert(article.eventId=="d1" and article.dedup=="news|decision|d1")
    assert(#article.parents==1 and article.parents[1]==tostring(factId) and article.causes[1]==factId)
    assert(article.memoryTrace==true)
    noRaw(article.headline.." "..article.text.." "..article.context)
    assert(C.testDecision(o,0)==nil and C.testDecision(nil,1)==nil)
end)

test("testReset returns a valid empty memory without touching the old one",function()
    local old=assert(M.new({seed=14}))
    assert(M.emit(old,assert(C.testEvent("defended",opts()))))
    assert(M.settle(old,10))
    assert(M.recordDecision(old,assert(C.testDecision(opts(),1))))
    local before=M.pack(old)
    local fresh,err=C.testReset(M,{seed=old.seed,tick=old.tick})
    assert(fresh and not err)
    assert(M.valid(fresh))
    assert(fresh.seed==old.seed and fresh.tick==old.tick)
    local stats=M.stats(fresh)
    assert(stats.facts==0 and stats.pending==0 and stats.entries==0 and stats.decisions==0)
    assert(M.pack(old)==before,"reset must not mutate the old memory")
    local nilMem,why=C.testReset(nil,{})
    assert(nilMem==nil and type(why)=="string")
end)

print(string.format("All %d test lab tests passed",passed))
