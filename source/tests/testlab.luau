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

local function newEnv(extra)
    local env={}
    env.w={t=100,rng=77,memory=assert(M.new({seed=21,tick=5})),options={testMode=true,sounds=true},
        crew={{uid=7,name="Marco"}},bases={{head={uid=8,name="Nina"}}},fronts={owned={[1]=true}},cash=1234,money=9876}
    env.Fronts={testMode=true,testScale=1000}
    function env.Fronts.setTestMode(on) env.Fronts.testMode=on==true return env.Fronts.testMode end
    env.M=M
    env.cfg={testMode=true}
    env.rt={memorySeen={old=true},decisionSeen={d9=true}}
    env.lab={choice=1}
    env.player="Crew"
    env.rivals={"Kolt","S4S","M7"}
    env.catalog=catalog
    env.rows={{identity={uid=9,name="Élodie"}}}
    env.saved=0
    env.logs={}
    env.notices={}
    env.save=function() env.saved+=1 return true end
    env.log=function(text) env.logs[#env.logs+1]=text end
    env.notify=function(title,body,seconds) env.notices[#env.notices+1]={title=title,body=body,seconds=seconds} end
    env.context=function(channel)
        return {channel=channel,names=C.memoryNames({player="Crew",groups=groups,catalog=env.catalog,
            rows=env.rows,crew=env.w.crew,bases=env.w.bases})}
    end
    if extra then for k,v in pairs(extra) do env[k]=v end end
    return env
end

local factOrder={"favor","grievance","defended","betrayal","humiliation","interrogation","recruitment","loss"}
local factTitles={favor="Favor done",grievance="Grievance recorded",defended="Front defended",betrayal="Betrayal recorded",
    humiliation="Humiliation recorded",interrogation="Interrogation recorded",recruitment="Recruitment recorded",loss="A loss to remember"}

test("testLabAction emits every fact through real Memory with readable toast and article",function()
    for _,kind in ipairs(factOrder) do
        local env=newEnv()
        local ok=C.testLabAction(kind,env)
        assert(ok==true,kind.." failed: "..tostring(env.lab.msg))
        assert(env.lab.good==true and env.saved==1,"saved/good for "..kind)
        assert(env.lab.msg=="Emitted: "..kind.." (fact #1).",env.lab.msg)
        local stats=M.stats(env.w.memory)
        assert(stats.facts==1 and stats.pending==1,"one pending fact for "..kind)
        if kind=="defended" then
            assert(#env.notices==1 and env.notices[1].title=="Front defended","direct defended toast")
            assert(env.notices[1].body=="You defended Vespucci Arcade. Élodie (test) and François (test) saw it.",env.notices[1].body)
            assert(env.notices[1].seconds==8 and env.rt.memorySeen["report|1|l1|true"]==true,"direct toast marks confirmed key")
        else
            assert(#env.notices==0,"fact actions leave the settle toast to the tick")
        end
        local applied,report=assert(M.settle(env.w.memory,10))
        assert(applied==1 and #report>=1,"settle "..kind)
        local lines=C.select(report,{channel="toast",names=names},{max=2,seen=env.rt.memorySeen})
        assert(#lines>=1,"toast after settle for "..kind)
        if kind=="defended" then
            assert(#lines==1 and lines[1].title=="Word is spreading" and lines[1].tone=="rumour","settle only adds the rumour after direct toast")
            assert(C.toast(lines[1]).title=="Unconfirmed rumor","rumour card must say unconfirmed")
            assert(C.toast(lines[1]).body==lines[1].body)
            assert(env.rt.memorySeen[lines[1].dedup]==nil,"action does not mark the spread key before the tick")
        else
            assert(lines[1].title==factTitles[kind] and lines[1].confirmed==true and lines[1].tone~="rumour","confirmed fact toast for "..kind..": "..tostring(lines[1].title))
            assert(C.toast(lines[1]).title==lines[1].title)
        end
        for _,line in ipairs(lines) do
            assert(#line.title<=32 and #line.body<=88 and #line.reason<=64)
            noRaw(line.title.." "..line.body.." "..line.reason)
        end
        local fact=assert(M.get(env.w.memory,1))
        local article=assert(C.newsArticle(fact,report,{channel="news",names=names},{time=20,world=30}))
        assert(article.memoryTrace==true and article.eventId==1 and article.dedup=="news|"..kind.."|1")
        assert(article.who~="Memory" and #article.headline<=64 and #article.text<=300 and #article.context<=175)
        noRaw(article.headline.." "..article.text.." "..article.context)
    end
end)

test("testLabAction decision records d1 citing the defended fact and settles once",function()
    local env=newEnv()
    assert(C.testLabAction("decision",env)==true,env.lab.msg)
    assert(env.lab.good==true and env.saved==1)
    assert(env.lab.msg=="Emitted: front defended (fact #1) and decision d1.",env.lab.msg)
    assert(#env.notices==1 and env.notices[1].title=="Front defended")
    assert(env.rt.memorySeen["report|1|l1|true"]==true)
    local stats=M.stats(env.w.memory)
    assert(stats.facts==1 and stats.pending==1 and stats.decisions==1)
    local decision=assert(M.getDecision(env.w.memory,"d1"))
    assert(decision.causes[1]==1 and decision.decider=="fKolt" and decision.target=="l1")
    assert(env.rt.decisionSeen.d1==nil,"the action leaves detection to the next tick")
    local applied,report=assert(M.settle(env.w.memory,10))
    assert(applied==1 and #report==4)
    local lines=C.select(report,{channel="toast",names=names},{max=2,seen=env.rt.memorySeen})
    assert(#lines==1 and lines[1].title=="Word is spreading" and C.toast(lines[1]).title=="Unconfirmed rumor")
    local fact=assert(M.get(env.w.memory,1))
    local article=assert(C.newsArticle(decision,nil,{channel="news",names=names,records={fact}},{time=20,world=30}))
    assert(article.headline=="Kolt & Associates attacked your front Vespucci Arcade")
    assert(article.context=="Why: you defended Vespucci Arcade.")
    assert(article.eventId=="d1" and article.dedup=="news|decision|d1" and article.memoryTrace==true)
    assert(#article.parents==1 and article.parents[1]=="1" and article.causes[1]==1)
    noRaw(article.headline.." "..article.text.." "..article.context)
end)

test("testLabAction price mode works without memory and OFF is a success",function()
    local env=newEnv()
    env.M=nil
    env.w.memory=nil
    assert(C.testLabAction("pricemode",env)==true,env.lab.msg)
    assert(env.Fronts.testMode==false and env.cfg.testMode==false and env.w.options.testMode==false)
    assert(env.saved==1 and env.lab.good==true and env.lab.msg=="Price test mode OFF - normal prices.")
    assert(C.testLabAction("pricemode",env)==true,env.lab.msg)
    assert(env.Fronts.testMode==true and env.cfg.testMode==true and env.w.options.testMode==true)
    assert(env.saved==2 and env.lab.good==true and env.lab.msg=="Price test mode ON - prices divided by 1000.")
    -- Missing options table is created; the choice still reaches cfg and Fronts.
    local noOptions=newEnv()
    noOptions.M=nil
    noOptions.w.memory=nil
    noOptions.w.options=nil
    assert(C.testLabAction("pricemode",noOptions)==true)
    assert(type(noOptions.w.options)=="table" and noOptions.w.options.testMode==false and noOptions.cfg.testMode==false)
    -- Missing or throwing price API is reported, never fatal.
    local noApi=newEnv()
    noApi.Fronts={testMode=false,testScale=1000}
    assert(C.testLabAction("pricemode",noApi)==false)
    assert(noApi.lab.good==false and noApi.lab.msg=="Price test mode is unavailable in this build." and noApi.saved==0)
    local throws=newEnv()
    throws.Fronts.setTestMode=function() error("boom") end
    assert(C.testLabAction("pricemode",throws)==false)
    assert(throws.lab.good==false and throws.lab.msg:find("Could not toggle price test mode: ",1,true)
        and throws.lab.msg:find("boom",1,true) and throws.saved==0)
end)

test("testLabAction reset needs two presses, preserves fronts/money and clears caches",function()
    local env=newEnv()
    local old=env.w.memory
    assert(M.emit(old,assert(C.testEvent("defended",opts()))))
    assert(M.settle(old,10))
    assert(M.recordDecision(old,assert(C.testDecision(opts(),1))))
    local before=M.pack(old)
    env.rt.memorySeen={["report|1|l1|true"]=true}
    env.rt.decisionSeen={d1=true}
    assert(C.testLabAction("reset",env)==true)
    assert(env.lab.confirmReset==105 and env.lab.good==false and env.lab.msg:find("Press again",1,true))
    assert(env.w.memory==old and M.pack(old)==before and env.saved==0,"first press must not erase or save")
    assert(env.rt.memorySeen["report|1|l1|true"]==true and env.rt.decisionSeen.d1==true)
    assert(C.testLabAction("reset",env)==true,env.lab.msg)
    assert(env.lab.confirmReset==nil and env.lab.good==true and env.lab.msg=="Campaign memory reset. Fronts and money were kept.")
    assert(env.saved==1 and env.w.memory~=old and M.valid(env.w.memory))
    local stats=M.stats(env.w.memory)
    assert(stats.facts==0 and stats.pending==0 and stats.entries==0 and stats.decisions==0)
    assert(env.w.memory.seed==old.seed and env.w.memory.tick==old.tick)
    assert(env.w.fronts.owned[1]==true and env.w.cash==1234 and env.w.money==9876,"fronts and money survive reset")
    assert(next(env.rt.memorySeen)==nil and next(env.rt.decisionSeen)==nil,"ephemeral seen caches are cleared")
    assert(M.pack(old)==before,"old memory stays untouched")
    -- A late second press asks again instead of erasing.
    local late=newEnv()
    assert(C.testLabAction("reset",late)==true and late.lab.confirmReset==105)
    late.w.t=106
    assert(C.testLabAction("reset",late)==true)
    assert(late.lab.confirmReset==111 and late.lab.good==false and late.saved==0)
    local oddLab=newEnv()
    oddLab.lab.confirmReset="bad"
    assert(C.testLabAction("reset",oddLab)==true and oddLab.lab.confirmReset==105 and oddLab.lab.good==false)
    -- Changing action cancels the pending confirmation.
    local moved=newEnv()
    assert(C.testLabAction("reset",moved)==true and moved.lab.confirmReset==105)
    assert(C.testLabAction("pricemode",moved)==true and moved.lab.confirmReset==nil)
    -- Missing or corrupt memory can be recovered by reset.
    for _,bad in ipairs({42,true,"packed","bad table",{version=99,seed="x",tick="y"}}) do
        local recover=newEnv()
        recover.w.memory=bad
        recover.w.rng=777
        assert(C.testLabAction("reset",recover)==true,"first press with "..tostring(bad))
        assert(C.testLabAction("reset",recover)==true,recover.lab.msg)
        assert(recover.lab.good==true and type(recover.w.memory)=="table" and M.valid(recover.w.memory))
        assert(recover.w.memory.seed==777 and recover.w.memory.tick==0 and recover.saved==1)
        assert(next(recover.rt.memorySeen)==nil and next(recover.rt.decisionSeen)==nil)
    end
    local absent=newEnv()
    absent.w.memory=nil
    assert(C.testLabAction("reset",absent)==true and C.testLabAction("reset",absent)==true)
    assert(absent.lab.good==true and type(absent.w.memory)=="table" and M.valid(absent.w.memory))
    assert(absent.w.memory.seed==77 and absent.w.memory.tick==0)
    -- Missing Memory or a throwing constructor fails cleanly.
    local noMemory=newEnv()
    noMemory.M=nil
    assert(C.testLabAction("reset",noMemory)==false)
    assert(noMemory.lab.good==false and noMemory.lab.msg=="Campaign memory is unavailable." and noMemory.saved==0)
    local broken=newEnv()
    local brokenM=table.clone(M)
    brokenM.new=function() return nil,"boom" end
    broken.M=brokenM
    assert(C.testLabAction("reset",broken)==true)
    assert(C.testLabAction("reset",broken)==false)
    assert(broken.lab.good==false and broken.lab.msg=="Memory reset failed: boom" and broken.saved==0)
    local throwing=newEnv()
    local throwingM=table.clone(M)
    throwingM.new=function() error("boom") end
    throwing.M=throwingM
    assert(C.testLabAction("reset",throwing)==true)
    assert(C.testLabAction("reset",throwing)==false)
    assert(throwing.lab.good==false and throwing.lab.msg:find("Memory reset failed: ",1,true)
        and throwing.lab.msg:find("boom",1,true) and throwing.saved==0)
end)

test("testLabAction refuses missing, corrupt or full memory without crashing",function()
    local noBook=newEnv()
    noBook.M=nil
    for _,env in ipairs({noBook,newEnv()}) do
        if env.M~=nil then env.w.memory=nil end
        assert(C.testLabAction("favor",env)==false)
        assert(env.lab.good==false and env.lab.msg=="Campaign memory is unavailable." and env.saved==0)
        assert(C.testLabAction("decision",env)==false and env.saved==0)
    end
    local number=newEnv()
    number.w.memory=42
    assert(C.testLabAction("favor",number)==false)
    assert(number.lab.good==false and number.lab.msg=="Campaign memory is unavailable." and number.saved==0)
    local invalid=newEnv()
    invalid.w.memory={version=99}
    assert(C.testLabAction("favor",invalid)==false)
    assert(invalid.lab.good==false and invalid.lab.msg=="Could not emit favor: invalid memory" and invalid.saved==0)
    -- Full queue: the next emit is refused with Memory's reason.
    local full=newEnv()
    for i=1,M.limits.queue do assert(M.emit(full.w.memory,assert(C.testEvent("favor",opts())))) end
    assert(#full.w.memory.queue==M.limits.queue)
    assert(C.testLabAction("favor",full)==false)
    assert(full.lab.good==false and full.lab.msg=="Could not emit favor: queue is full" and full.saved==0)
    assert(#full.w.memory.queue==M.limits.queue and M.stats(full.w.memory).facts==M.limits.queue)
    -- A throwing Memory call is caught and reported.
    local throws=newEnv()
    local throwing=table.clone(M)
    throwing.emit=function() error("boom") end
    throws.M=throwing
    assert(C.testLabAction("favor",throws)==false)
    assert(throws.lab.good==false and throws.lab.msg:find("Could not emit favor: ",1,true)
        and throws.lab.msg:find("boom",1,true) and throws.saved==0)
    -- Without a front catalogue, front-dependent tests refuse but place-less facts work.
    local bare=newEnv({catalog={}})
    assert(C.testLabAction("grievance",bare)==false and bare.lab.msg=="Could not emit grievance: unavailable")
    assert(C.testLabAction("defended",bare)==false and bare.lab.msg=="Could not emit defended: unavailable")
    assert(C.testLabAction("decision",bare)==false and bare.lab.msg=="Could not emit the test fact: unavailable")
    assert(bare.saved==0 and #bare.notices==0)
    local favorBare=newEnv({catalog={}})
    assert(C.testLabAction("favor",favorBare)==true,favorBare.lab.msg)
    local applied,report=assert(M.settle(favorBare.w.memory,10))
    assert(applied==1)
    local line=C.select(report,{channel="toast",names=names},{max=2})[1]
    assert(line.title=="Favor done" and line.body=="You did Marco a favor.")
end)

test("testLabAction resolves real people, owned fronts and reserved fallbacks without raw ids",function()
    local env=newEnv()
    env.w.fronts.owned={[2]=true}
    env.w.crew={false}
    env.rows={{identity={uid=7,name="Marco"}},{identity={uid=0,name="Nobody"}},false,"junk"}
    env.w.bases={{head=false}}
    assert(C.testLabAction("favor",env)==true,env.lab.msg)
    local _,report=assert(M.settle(env.w.memory,10))
    local line=C.select(report,{channel="toast",names=names},{max=2})[1]
    assert(line.body=="You did Marco a favor at Other Front.",line.body)
    assert(line.reason=="Marco will remember the favor.")
    -- No real people: reserved test names are used and rendered, never raw ids.
    local reserved=newEnv()
    reserved.w.crew={}
    reserved.rows={}
    reserved.w.bases={}
    assert(C.testLabAction("favor",reserved)==true)
    assert(M.get(reserved.w.memory,1).target=="p990003")
    local _,r1=assert(M.settle(reserved.w.memory,10))
    local l1=C.select(r1,{channel="toast",names=names},{max=2})[1]
    assert(l1.body=="You did Sam (test) a favor at Vespucci Arcade." and l1.reason=="Sam (test) will remember the favor.")
    noRaw(l1.title.." "..l1.body.." "..l1.reason)
    local loss=newEnv()
    loss.w.crew={}
    loss.rows={}
    loss.w.bases={}
    assert(C.testLabAction("loss",loss)==true)
    assert(M.get(loss.w.memory,1).target=="p990001")
    local _,r2=assert(M.settle(loss.w.memory,10))
    local l2=C.select(r2,{channel="toast",names=names},{max=2})[1]
    assert(l2.title=="A loss to remember" and l2.body=="Élodie (test) lost someone close." and l2.reason=="Élodie (test) will not forget.")
    noRaw(l2.title.." "..l2.body.." "..l2.reason)
    -- A failing notice callback never blocks the action or marks the confirmed key.
    local mute=newEnv()
    mute.notify=function() error("no notices") end
    assert(C.testLabAction("defended",mute)==true and mute.saved==1 and mute.lab.good==true)
    assert(mute.rt.memorySeen["report|1|l1|true"]==nil)
    local _,r3=assert(M.settle(mute.w.memory,10))
    local lines=C.select(r3,{channel="toast",names=names},{max=2,seen=mute.rt.memorySeen})
    assert(#lines==2 and lines[1].title=="Confirmed report" and lines[2].title=="Word is spreading")
    -- testDecision refuses a fractional fact id.
    assert(C.testDecision(opts(),1.5)==nil and C.testDecision(opts(),1)~=nil)
end)

test("Article helpers handle normalized records without id and because aliases",function()
    local article=assert(C.newsArticle({kind="favor",actor="fCrew",target="p7",place="l1"},nil,{names=names},{time=1}))
    assert(article.parents[1]~="nil" and article.dedup~="news|favor|nil","missing id must not become the string nil")
    assert(type(article.parents[1])=="string" and article.parents[1]:find("favor",1,true))
    local decision=C.decisionArticle({kind="decision",id="d1",decider="fKolt",action="raised prices",
        because={kind="favor",id="f1",actor="fCrew",target="p7"}},{names=names},{time=1})
    assert(decision and decision.context=="Why: you did Marco a favor.")
    assert(#decision.causes==1 and decision.causes[1].id=="f1" and decision.parents[1]=="f1")
    -- Normalized defended records carry the attacker in target and the front in
    -- place; the article headline and place must name the defended front.
    local normalized=C.newsArticle({id="f9",kind="defended",actor="fCrew",target="fKolt",place="l1",
        witnesses={{person="p7",trait="Loyal",loyalty=3}}},nil,{names=names},{time=1})
    assert(normalized.headline=="Front defended at Vespucci Arcade",normalized.headline)
    assert(normalized.place=="Vespucci Arcade" and normalized.who=="Front defended")
    assert(normalized.text=="You defended Vespucci Arcade against Kolt & Associates. Marco saw it.",normalized.text)
    assert(normalized.context=="Why: Kolt & Associates failed to take Vespucci Arcade.",normalized.context)
    local noPlace=C.newsArticle({id="f10",kind="defended",actor="fCrew",target="fKolt"},nil,{names=names},{time=1})
    assert(noPlace.headline=="Front defended" and noPlace.place==nil and noPlace.context=="Why: Kolt & Associates failed to take the front.")
    -- A real Memory defended fact still takes the front from its place target,
    -- even when the optional place field is absent.
    local real=C.newsArticle({id=9,type="defended",at=1,actor="fCrew",target="l1",settled=1,witnesses={},deliveries={}},nil,{names=names},{time=1})
    assert(real.headline=="Front defended at Vespucci Arcade",real.headline)
    assert(real.place=="Vespucci Arcade" and real.text=="You defended Vespucci Arcade. No witnesses.")
end)

print(string.format("All %d test lab tests passed",passed))
