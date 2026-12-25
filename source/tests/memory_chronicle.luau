-- Persistent causal News/Chronicle traces for defended facts.
-- Headless: src sim/mail/memory + packaged Causality, no game or save.
local campaign=require("../src/sim")
local World=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars,cfg.encounters,cfg.hunts=false,false,false
cfg.firstText,cfg.betweenJobs,cfg.firstWar,cfg.warGap,cfg.warAt,cfg.firstEvent=1e12,1e12,1e12,1e12,1e12,1e12
local S=campaign(World,cfg)
local Mail=require("../src/mail")
local M=require("../src/memory").memory
local F=require("../src/fronts")
local C=require("../release/Perpetuity/scripts/lib/inperpetuity_causality")
local Notices=require("../src/notices")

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

local function dataOnly(value,seen,depth)
    local kind=type(value)
    if kind=="nil" or kind=="boolean" or kind=="string" then return true end
    if kind=="number" then return value==value and value~=math.huge and value~=-math.huge end
    if kind~="table" then return false,"non-data value: "..kind end
    if (depth or 0)>32 then return false,"state is too deep" end
    seen=seen or {}
    if seen[value] then return false,"cycle in state" end
    seen[value]=true
    for k,v in pairs(value) do
        local kt=type(k)
        if kt~="string" and kt~="number" then return false,"invalid key type "..kt end
        local ok,err=dataOnly(v,seen,(depth or 0)+1)
        if not ok then return false,err end
    end
    seen[value]=nil
    return true
end

local function countCausal(w)
    local n=0
    for _,e in ipairs(w.news or {}) do if type(e)=="table" and e.memoryTrace then n+=1 end end
    return n
end

local groups={Crew={label="Your crew"},Kolt={label="Kolt"},S4S={label="S4S"},M7={label="M7"}}
local catalog={{"Gibson Brothers Bank","Bank","Capri",-6928,271,15,1200000}}
local rows={{identity={uid=42,name="Élodie"}},{identity={uid=43,name="François"}}}
local names=C.memoryNames({player="Crew",groups=groups,catalog=catalog,rows=rows})

local function defendedEvent(extra)
    local event={type="defended",at=100,target=M.place(1),actor=M.family("Crew"),place=M.place(1),
        district=M.district("Capri"),note="Held the front",witnesses={
            {person=M.person(42),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Capri")},
            {person=M.person(43),trait="Hotheaded",loyalty=2,family=M.family("S4S"),district=M.district("Capri")},
        }}
    if extra then for k,v in pairs(extra) do event[k]=v end end
    return event
end

test("newsArticle builds one readable article from a real settled defended fact",function()
    local mem=assert(M.new({seed=7}))
    local id=assert(M.emit(mem,defendedEvent()))
    local pendingFact=assert(M.get(mem,id))
    local pending=C.newsArticle(pendingFact,nil,{names=names},{time=42,world=1234})
    assert(type(pending)=="table")
    assert(pending.count==0 and pending.tone=="positive")
    assert(pending.headline=="Front defended at Gibson Brothers Bank")
    assert(pending.text=="You defended Gibson Brothers Bank. Élodie and François saw it.")
    assert(pending.context=="Why: Gibson Brothers Bank held.")
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==4)
    local fact=assert(M.get(mem,id))
    local article=C.newsArticle(fact,report,{names=names},{time=42,world=1234})
    assert(article.who=="Front defended")
    assert(article.headline=="Front defended at Gibson Brothers Bank")
    assert(article.place=="Gibson Brothers Bank")
    assert(article.text=="You defended Gibson Brothers Bank. Élodie and François saw it. Élodie and François are spreading the word that you defended Gibson Brothers Bank.")
    assert(article.context=="Why: Gibson Brothers Bank held. Unconfirmed; reaching Kolt, Capri and S4S.")
    assert(article.tone=="positive" and article.count==4)
    assert(article.eventId==id and article.cause==nil)
    assert(article.dedup=="news|defended|"..id and #article.parents==1 and article.parents[1]==tostring(id))
    assert(article.memoryTrace==true)
    assert(article.time==42 and article.world==1234)
    assert(#article.headline<=C.limits.news.title and #article.text<=C.limits.news.body and #article.context<=C.limits.news.reason+5)
    for _,text in ipairs({article.headline,article.text,article.context}) do
        for _,raw in ipairs({"p42","p43","fCrew","fKolt","fS4S","l1","dCapri"}) do
            assert(not text:find(raw,1,true),"raw id leaked: "..raw.." in "..text)
        end
    end
    -- The same article is rebuilt from fact.deliveries without a report argument.
    local fromDeliveries=C.newsArticle(fact,nil,{names=names},{time=42,world=1234})
    assert(same(article,fromDeliveries))
    -- Other built-in facts also produce a readable article now.
    local other=assert(M.new({seed=8}))
    local otherId=assert(M.emit(other,{type="favor",at=1,target=M.person(42),actor=M.person(1)}))
    assert(M.settle(other,1))
    local favorArticle=C.newsArticle(M.get(other,otherId),nil,{names=names})
    assert(type(favorArticle)=="table" and favorArticle.who=="Favor" and favorArticle.memoryTrace==true)
    assert(favorArticle.headline=="Favor done" and favorArticle.dedup=="news|favor|"..otherId)
end)

test("newsArticle handles no witnesses and keeps the causal parent",function()
    local lone=assert(M.new({seed=9}))
    local id=assert(M.emit(lone,{type="defended",at=10,target=M.place(1),actor=M.family("Crew"),note="Held the front"}))
    local applied,report=assert(M.settle(lone,10))
    assert(applied==1 and #report==1)
    local fact=assert(M.get(lone,id))
    local article=C.newsArticle(fact,report,{names=names},{time=10,world=50})
    assert(article.headline=="Front defended at Gibson Brothers Bank")
    assert(article.text=="You defended Gibson Brothers Bank. No witnesses.")
    assert(article.context=="Why: Gibson Brothers Bank held.")
    assert(article.count==1 and not article.text:find("spreading",1,true))
    -- A defended fact can carry a causal parent.
    local mem=assert(M.new({seed=11}))
    local parent=assert(M.emit(mem,{type="defended",at=20,target=M.place(1),actor=M.family("Crew"),note="Held the front"}))
    assert(M.settle(mem,20))
    local child=assert(M.emit(mem,{type="defended",at=30,target=M.place(1),actor=M.family("Crew"),cause=parent,
        note="Held it again",witnesses={{person=M.person(42),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Capri")}}}))
    local applied2,report2=assert(M.settle(mem,30))
    assert(applied2==1 and #report2==3)
    local childFact=assert(M.get(mem,child))
    local childArticle=C.newsArticle(childFact,report2,{names=names},{time=30,world=70})
    assert(#childArticle.parents==2 and childArticle.parents[1]==tostring(child) and childArticle.parents[2]==tostring(parent))
    assert(childArticle.cause==parent)
    assert(childArticle.text=="You defended Gibson Brothers Bank. Élodie saw it. Élodie is spreading the word that you defended Gibson Brothers Bank.")
    assert(childArticle.context=="Why: Gibson Brothers Bank held. Unconfirmed; reaching Kolt and Capri.")
end)

test("One article per fact in w.news, updated at settle, exposed by the edition",function()
    local w=S.new(4242)
    local pos=World.sites[1]
    local namesLocal=C.memoryNames({player=World.player,groups=World.groups,catalog=S.fronts.catalog,
        rows={{identity={uid=42,name="Élodie"}},{identity={uid=43,name="François"}}}})
    local id=assert(M.emit(w.memory,{type="defended",at=math.floor(w.t),target=M.place(1),actor=M.family(World.player),
        place=M.place(1),district=M.district("Capri"),note="Held the front",witnesses={
            {person=M.person(42),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Capri")},
            {person=M.person(43),trait="Hotheaded",loyalty=2,family=M.family("S4S"),district=M.district("Capri")},
        }}))
    local pendingFact=assert(M.get(w.memory,id))
    local pending=C.newsArticle(pendingFact,nil,{names=namesLocal},{time=w.t,world=w.world})
    local feedBefore,seqBefore=#w.feed,w.seq
    local entry,isNew=S.recordCausalArticle(w,pending)
    assert(isNew==true and w.news[1]==entry and countCausal(w)==1)
    assert(w.causalNews==nil)
    assert(#w.feed==feedBefore and w.seq==seqBefore,"recording must not touch the toast feed")
    local applied,report=S.update(w,60,pos.x,pos.y)
    assert(applied==1 and #report==4)
    local fact=assert(M.get(w.memory,id))
    local settled=C.newsArticle(fact,report,{names=namesLocal},{time=w.t,world=w.world})
    local updated,isNew2=S.recordCausalArticle(w,settled)
    assert(isNew2==false and updated==entry and countCausal(w)==1)
    assert(updated.count==4)
    assert(updated.context=="Why: Gibson Brothers Bank held. Unconfirmed; reaching Kolt & Associates, Capri and San4San.")
    assert(updated.text=="You defended Gibson Brothers Bank. Élodie and François saw it. Élodie and François are spreading the word that you defended Gibson Brothers Bank.")
    assert(updated.tone=="positive")
    -- Re-recording the same article does not add a duplicate.
    local again,isNew3=S.recordCausalArticle(w,settled)
    assert(isNew3==false and again==entry and countCausal(w)==1)
    -- The newspaper edition exposes the article and its causal reason; a duplicate
    -- copy in the archive is still printed once.
    assert(S.public(entry)==true and S.topic(entry)=="Front defense")
    local function causalInEdition()
        local n,found=0,nil
        for _,e in ipairs(S.stories(w)) do
            if e.memoryTrace and e.dedup==entry.dedup then n+=1 found=e end
        end
        return n,found
    end
    local n,found=causalInEdition()
    assert(n==1 and found==entry and found.context:sub(1,5)=="Why: " and found.text==entry.text)
    table.insert(w.news,1,copy(entry))
    local n2=causalInEdition()
    assert(n2==1,"edition must print one article per source fact")
    -- A normal article in the same archive still renders through the same edition.
    local normal={who="Raid",text="Raiders left the front.",time=w.t,world=w.world,headline="Raiders leave",copy="Raiders left the front.",context="The defense held.",place="Elsewhere"}
    table.insert(w.news,1,normal)
    local normalSeen=false
    for _,e in ipairs(S.stories(w)) do if e==normal then normalSeen=true end end
    assert(normalSeen,"existing news must remain in the edition")
    -- Mail.storage keeps a bounded backup; Mail.restore + rehydrate rebuilds News.
    local stored=Mail.storage(w)
    assert(stored.news==nil and type(stored.causalNews)=="table" and #stored.causalNews>=1)
    assert(stored.causalNews[1].dedup==entry.dedup and stored.causalNews[1].context==entry.context)
    local okData,dataErr=dataOnly(stored)
    assert(okData,dataErr)
    local restored=copy(stored)
    Mail.restore(restored)
    assert(restored.news==nil and type(restored.causalNews)=="table")
    local added=S.rehydrateCausalNews(restored)
    assert(added==1 and restored.causalNews==nil and type(restored.news)=="table")
    assert(countCausal(restored)==1 and restored.news[1].dedup==entry.dedup)
    assert(restored.news[1].context==entry.context and restored.news[1].text==entry.text and restored.news[1].place==entry.place)
    -- A second restore from the same backup, or a load where worldNews already
    -- has the article, never duplicates it.
    restored.causalNews=copy(stored.causalNews)
    assert(S.rehydrateCausalNews(restored)==0 and countCausal(restored)==1)
    local withNews=copy(stored)
    withNews.news={copy(entry)}
    Mail.restore(withNews)
    assert(S.rehydrateCausalNews(withNews)==0 and countCausal(withNews)==1)
    -- Campaigns without causal traces have an unchanged snapshot shape.
    local plain=S.new(1)
    local plainStored=Mail.storage(plain)
    assert(plainStored.causalNews==nil)
end)

test("Mail.storage bounds the causal backup to the twelve newest traces",function()
    local w=S.new(9)
    w.news={}
    for i=1,20 do
        local article={who="Front defended",topic="Front defense",headline="Front defended at Front "..i,
            text="Body "..i,copy="Body "..i,context="Why: Reason "..i,time=i,world=i,tone="positive",
            count=1,parents={tostring(i)},eventId=i,dedup="news|defended|"..i,
            memoryTrace=true,causal=true}
        local entry,isNew=S.recordCausalArticle(w,article)
        assert(isNew==true and entry==w.news[1])
    end
    assert(#w.news==20 and w.causalNews==nil)
    local stored=Mail.storage(w)
    assert(type(stored.causalNews)=="table" and #stored.causalNews==12)
    assert(stored.causalNews[1].eventId==20 and stored.causalNews[12].eventId==9)
    local okData,dataErr=dataOnly(stored)
    assert(okData,dataErr)
    assert(#w.news==20 and w.causalNews==nil,"Mail.storage must be a pure projection")
    local restored=copy(stored)
    restored.news={}
    Mail.restore(restored)
    assert(S.rehydrateCausalNews(restored)==12 and #restored.news==12)
    assert(restored.news[1].eventId==20 and restored.news[12].eventId==9)
end)

test("Simulated runtime Defend: direct trace, settle update, toast dedup and reload",function()
    local w=S.new(77)
    local pos=World.sites[1]
    local front=S.fronts.catalog[1]
    local actorRows={
        {h="H42",owner="Kolt",role="guard",identity={uid=42,name="Élodie",trait="Loyal"},x=front[4],y=front[5],z=front[6]},
        {h="H43",owner="S4S",role="guard",identity={uid=43,name="François",trait="Hotheaded"},x=front[4]+2,y=front[5],z=front[6]},
    }
    local event=C.defendFact({action="Defend",id=1,ok=true},actorRows,{M=M,player=World.player,now=w.t,me="H49",
        catalog=S.fronts.catalog,groups=World.groups,
        exists=function() return true end,dead=function() return false end,
        pos=function(h) local r=if h=="H42" then actorRows[1] else actorRows[2] return r.x,r.y,r.z end,
        attitude=function(person) if person.uid==42 then return 0,12 end return 0,0 end})
    assert(event and #event.witnesses==2)
    local id=assert(M.emit(w.memory,event))
    local namesLocal=C.memoryNames({player=World.player,groups=World.groups,catalog=S.fronts.catalog,rows=actorRows})
    local ctx={channel="toast",names=namesLocal}
    local factPending=assert(M.get(w.memory,id))
    local direct=C.fact(C.fromMemory(factPending),ctx)
    assert(direct.title=="Front defended" and direct.tone=="positive")
    assert(direct.body=="You defended Gibson Brothers Bank. Élodie and François saw it.")
    local seen={["report|"..id.."|"..event.target.."|true"]=true}
    local pending=C.newsArticle(factPending,nil,{names=namesLocal},{time=w.t,world=w.world})
    local entry,isNew=S.recordCausalArticle(w,pending)
    assert(isNew and entry.count==0 and w.news[1]==entry)
    local applied,report=S.update(w,60,pos.x,pos.y)
    assert(applied==1 and #report==4)
    local fact=assert(M.get(w.memory,id))
    local settled=C.newsArticle(fact,report,{names=namesLocal},{time=w.t,world=w.world})
    local updated,isNew2=S.recordCausalArticle(w,settled)
    assert(isNew2==false and updated==entry and countCausal(w)==1)
    assert(updated.count==4 and updated.context:sub(1,5)=="Why: ")
    assert(updated.text:find("Élodie and François are spreading the word",1,true))
    -- Existing toast path: confirmed delivery already shown directly, only the
    -- spreading line is new; reprocessing the same report shows nothing.
    local lines=C.select(report,ctx,{max=2,seen=seen})
    assert(#lines==1 and lines[1].title=="Word is spreading" and lines[1].tone=="rumour")
    seen[lines[1].dedup]=true
    assert(#C.select(report,ctx,{max=2,seen=seen})==0)
    -- Reload: the snapshot backup restores the same readable trace.
    local stored=Mail.storage(w)
    local restored=copy(stored)
    Mail.restore(restored)
    assert(S.rehydrateCausalNews(restored)==1)
    assert(restored.news[1].dedup==entry.dedup and restored.news[1].context==entry.context)
    assert(restored.news[1].text==entry.text and restored.news[1].headline==entry.headline)
    local okData,dataErr=dataOnly(restored.news[1])
    assert(okData,dataErr)
end)

local function shopId()
    local id=1
    for i,p in ipairs(F.catalog) do if p[1]=="Nifty Threads Island Wear" then id=i end end
    return id
end

test("Grievance fact: clear toast line, spreading line and persistent Why article",function()
    local shop=shopId()
    local namesG=C.memoryNames({player="Crew",groups=World.groups,catalog=F.catalog,
        rows={{identity={uid=42,name="Élodie"}},{identity={uid=43,name="François"}}}})
    local mem=assert(M.new({seed=21}))
    local gid=assert(M.emit(mem,{type="grievance",at=10,target=M.person(42),actor=M.family("Crew"),
        place=M.place(shop),district=M.district("Key Lento"),witnesses={
            {person=M.person(43),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Key Lento")},
        }}))
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and #report==2,"grievance target plus family rumour")
    -- Immediate toast path: the confirmed delivery is the fact itself, not a
    -- generic "Confirmed report"; the spreading line is clearly a rumour.
    local toast=C.select(report,{channel="toast",names=namesG},{max=1})
    assert(#toast==1)
    local l=toast[1]
    assert(l.title=="Grievance recorded" and l.tone=="negative" and l.confirmed==true)
    assert(l.body=="Élodie took offense at you over what happened at Nifty Threads Island Wear.")
    assert(l.reason=="Élodie will remember it.")
    assert(l.dedup=="report|"..gid.."|p42|true")
    assert(#l.title<=32 and #l.body<=88 and #l.reason<=64)
    local both=C.select(report,{channel="chronicle",names=namesG},{max=2})
    assert(#both==2 and both[2].title=="Word is spreading" and both[2].tone=="rumour" and both[2].confirmed==false)
    assert(both[2].body=="François is spreading the word that Élodie took offense at you over what happened at Nifty Threads Island Wear.")
    assert(both[2].reason=="Unconfirmed; reaching Kolt & Associates.")
    -- Persistent article: direct fact + spreading, Why line with the reason.
    local fact=assert(M.get(mem,gid))
    local article=C.newsArticle(fact,report,{names=namesG},{time=12,world=34})
    assert(article.who=="Grievance" and article.headline=="Grievance at Nifty Threads Island Wear")
    assert(article.text=="Élodie took offense at you over what happened at Nifty Threads Island Wear. François saw it. François is spreading the word that Élodie took offense at you over what happened at Nifty Threads Island Wear.")
    assert(article.context=="Why: Élodie will remember it. Unconfirmed; reaching Kolt & Associates.")
    assert(article.place=="Nifty Threads Island Wear" and article.tone=="negative" and article.count==2)
    assert(article.eventId==gid and article.dedup=="news|grievance|"..gid and #article.parents==1 and article.parents[1]==tostring(gid))
    assert(article.memoryTrace==true and article.time==12 and article.world==34)
    for _,text in ipairs({article.headline,article.text,article.context}) do
        for _,raw in ipairs({"p42","p43","fCrew","fKolt","fS4S","l"..shop,"dKey Lento"}) do
            assert(not text:find(raw,1,true),"raw id leaked: "..raw.." in "..text)
        end
    end
    -- Persist in w.news, edition, backup and restore.
    local wG=S.new(31)
    wG.news={}
    local entry,isNew=S.recordCausalArticle(wG,article)
    assert(isNew==true and entry==wG.news[1] and countCausal(wG)==1)
    local again,isNew2=S.recordCausalArticle(wG,article)
    assert(isNew2==false and again==entry and countCausal(wG)==1)
    assert(S.public(entry)==true and S.topic(entry)=="Grievances")
    local inEdition=false
    for _,e in ipairs(S.stories(wG)) do if e==entry then inEdition=true end end
    assert(inEdition)
    local stored=Mail.storage(wG)
    assert(type(stored.causalNews)=="table" and #stored.causalNews==1 and stored.causalNews[1].dedup==article.dedup)
    local restored=copy(stored)
    Mail.restore(restored)
    assert(S.rehydrateCausalNews(restored)==1 and countCausal(restored)==1)
    assert(restored.news[1].context==article.context and restored.news[1].text==article.text)
    -- Without witnesses there is no spreading line; the direct trace remains.
    local lone=assert(M.new({seed=22}))
    local lid=assert(M.emit(lone,{type="grievance",at=11,target=M.person(42),actor=M.family("Crew"),place=M.place(shop)}))
    local appliedLone,reportLone=assert(M.settle(lone,11))
    assert(appliedLone==1 and #reportLone==1)
    local loneLine=C.select(reportLone,{channel="toast",names=namesG},{max=2})
    assert(#loneLine==1 and loneLine[1].title=="Grievance recorded" and loneLine[1].tone=="negative")
    local loneArticle=C.newsArticle(assert(M.get(lone,lid)),reportLone,{names=namesG},{time=11,world=35})
    assert(loneArticle.text=="Élodie took offense at you over what happened at Nifty Threads Island Wear. No witnesses.")
    assert(loneArticle.context=="Why: Élodie will remember it." and loneArticle.count==1)
    -- A family-targeted grievance (the rival-front reprisal shape) reads the same.
    local familyGrievance=C.newsArticle({id="g9",kind="grievance",actor="fCrew",target="fKolt",place="l"..shop},
        nil,{names=namesG},{time=1,world=1})
    assert(familyGrievance.headline=="Grievance at Nifty Threads Island Wear")
    assert(familyGrievance.text=="Kolt & Associates took offense at you over what happened at Nifty Threads Island Wear. No witnesses.")
    assert(familyGrievance.context=="Why: Kolt & Associates will remember it.")
end)

test("Real F.daily decision becomes a readable News trace and survives restore",function()
    local shop=shopId()
    local w=S.new(4242)
    local factId=assert(M.emit(w.memory,{type="defended",at=100,target=M.place(shop),actor=M.family(World.player),
        place=M.place(shop),district=M.district("Key Lento"),note="Held the front",witnesses={
            {person=M.person(42),trait="Hotheaded",loyalty=5,family=M.family("S4S"),district=M.district("Key Lento")},
        }}))
    local applied=assert(M.settle(w.memory,1))
    assert(applied==1)
    local f=F.ensure(w,World)
    f.owned[shop]=true
    for _,family in ipairs(World.rivals) do f.gangFunds[family]=0 end
    f.stock[1]=1000
    f.cash=400
    f.rng=8127
    local events={}
    F.daily(w,World,f,43200,events)
    local attack
    for _,e in ipairs(events) do
        if e.signal=="War" and e.text:find("are attacking",1,true) then attack=e break end
    end
    assert(attack and attack.decision=="d1" and attack.cause=="memory" and attack.fact==factId)
    local decision=assert(M.getDecision(w.memory,"d1"))
    assert(decision.decider=="fS4S" and decision.action=="attacked your front Nifty Threads Island Wear")
    assert(decision.target=="l"..shop and decision.effect=="Attacking Nifty Threads Island Wear.")
    assert(#decision.causes==1 and decision.causes[1]==factId and decision.tone=="negative")
    local namesD=C.memoryNames({player=World.player,groups=World.groups,catalog=F.catalog,
        rows={{identity={uid=42,name="Élodie"}}}})
    local ctx={channel="news",names=namesD,records={assert(M.get(w.memory,factId))}}
    local line=C.decision(C.fromMemory(decision),ctx)
    assert(line.title=="San4San attacked your front Nifty Threads Island Wear")
    assert(line.body=="San4San attacked your front Nifty Threads Island Wear. Attacking Nifty Threads Island Wear.")
    assert(line.reason=="Because you defended Nifty Threads Island Wear.")
    assert(line.tone=="negative" and line.confirmed==true and #line.parents==1 and line.parents[1]==tostring(factId))
    local article=C.newsArticle(decision,nil,ctx,{time=w.t,world=w.world})
    assert(article.who=="Decision" and article.headline==line.title and article.text==line.body)
    assert(article.context=="Why: you defended Nifty Threads Island Wear.")
    assert(article.place=="Nifty Threads Island Wear" and article.tone=="negative" and article.count==1)
    assert(article.eventId=="d1" and article.dedup=="news|decision|d1")
    assert(#article.parents==1 and article.parents[1]==tostring(factId) and #article.causes==1 and article.causes[1]==factId)
    assert(article.memoryTrace==true)
    assert(#article.headline<=64 and #article.text<=300 and #article.context<=175)
    for _,text in ipairs({article.headline,article.text,article.context}) do
        for _,raw in ipairs({"fS4S","l"..shop,"d1","p42"}) do
            assert(not text:find(raw,1,true),"raw id leaked: "..raw.." in "..text)
        end
    end
    -- Record once, update/dedup in place, expose in edition.
    w.news={}
    local entry,isNew=S.recordCausalArticle(w,article)
    assert(isNew==true and entry==w.news[1] and countCausal(w)==1)
    local again,isNew2=S.recordCausalArticle(w,article)
    assert(isNew2==false and again==entry and countCausal(w)==1)
    assert(S.public(entry)==true and S.topic(entry)=="Decisions")
    local inEdition=false
    for _,e in ipairs(S.stories(w)) do if e==entry then inEdition=true end end
    assert(inEdition)
    local stored=Mail.storage(w)
    assert(type(stored.causalNews)=="table" and #stored.causalNews==1 and stored.causalNews[1].dedup=="news|decision|d1")
    local okData,dataErr=dataOnly(stored)
    assert(okData,dataErr)
    local restored=copy(stored)
    Mail.restore(restored)
    assert(S.rehydrateCausalNews(restored)==1 and countCausal(restored)==1)
    assert(restored.news[1].context==article.context and restored.news[1].text==article.text)
    -- decisionSeen semantics: old ids are primed; a new d2 is traced once.
    local seen={}
    for _,d in ipairs(w.memory.decisions) do seen[d.id]=true end
    assert(seen.d1==true)
    local d2=assert(M.recordDecision(w.memory,{at=30,decider=M.family("M7"),action="pulled its offer",
        target=M.place(shop),causes={factId},tone="negative"}))
    local newCount=0
    for _,d in ipairs(w.memory.decisions) do
        if not seen[d.id] then
            local a2=C.newsArticle(d,nil,ctx,{time=w.t,world=w.world})
            local e2,new2=S.recordCausalArticle(w,a2)
            assert(new2 and e2.dedup=="news|decision|d2")
            seen[d.id]=true
            newCount+=1
        end
    end
    assert(newCount==1 and countCausal(w)==2)
    local replayed=0
    for _,d in ipairs(w.memory.decisions) do if not seen[d.id] then replayed+=1 end end
    assert(replayed==0)
    local stored2=Mail.storage(w)
    assert(#stored2.causalNews==2)
    local restored2=copy(stored2)
    Mail.restore(restored2)
    assert(S.rehydrateCausalNews(restored2)==2 and countCausal(restored2)==2)
end)

test("Decision citing a grievance fact cites it in Why; decision causes stay readable",function()
    local shop=shopId()
    local namesD=C.memoryNames({player="Crew",groups=World.groups,catalog=F.catalog,
        rows={{identity={uid=42,name="Kolt"}},{identity={uid=43,name="François"}}}})
    local mem=assert(M.new({seed=23}))
    local gid=assert(M.emit(mem,{type="grievance",at=10,target=M.person(42),actor=M.family("Crew"),
        place=M.place(shop),district=M.district("Key Lento"),witnesses={
            {person=M.person(43),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Key Lento")},
        }}))
    assert(M.settle(mem,10))
    local fact=assert(M.get(mem,gid))
    local did=assert(M.recordDecision(mem,{at=20,decider=M.family("S4S"),action="pulled its offer",
        target=M.place(shop),effect="The offer is gone.",causes={gid},tone="negative"}))
    local decision=assert(M.getDecision(mem,did))
    local article=C.newsArticle(decision,nil,{names=namesD,records={fact}},{time=20,world=70})
    assert(article.headline=="San4San pulled its offer")
    assert(article.text=="San4San pulled its offer. The offer is gone.")
    assert(article.context=="Why: Kolt took offense at you over what happened at Nifty Threads Island Wear.")
    assert(article.place=="Nifty Threads Island Wear" and article.tone=="negative")
    assert(#article.parents==1 and article.parents[1]==tostring(gid) and #article.causes==1 and article.causes[1]==gid)
    -- A decision cause is not printed as a raw d-id.
    local d2=assert(M.recordDecision(mem,{at=30,decider=M.family("M7"),action="followed suit",
        causes={did},tone="info"}))
    local a2=C.newsArticle(assert(M.getDecision(mem,d2)),nil,{names=namesD,records={decision}},{time=30,world=71})
    assert(a2.context=="Why: an earlier decision.")
    assert(a2.parents[1]==did and not a2.context:find("d1",1,true) and not a2.text:find("d1",1,true))
end)

test("Causal News articles are not re-announced as feed alerts",function()
    -- Runtime tick contract: the feed alert collector runs first, then causal
    -- traces are recorded in w.news and the bulletin head moves past them.
    -- Notices.collect treats a new Betrayal story as a feed alert, so a memory
    -- article recorded before it would toast the same fact a second time.
    local w=S.new(4242)
    w.news={}
    w.options={alerts=true,sounds=false}
    local rt={notices={}}
    Notices.reset(w,rt)
    local function notify(title,body,seconds)
        table.insert(rt.notices,{title=title,body=body,remaining=(seconds or 6)+3})
    end
    local shop=shopId()
    local memId=assert(M.emit(w.memory,{type="betrayal",at=100,actor=M.person(990002),target=M.person(42),
        place=M.place(shop),note="Broke the truce",value=-2}))
    local applied,report=assert(M.settle(w.memory,1))
    assert(applied==1 and #report==1)
    local namesB=C.memoryNames({player=World.player,groups=World.groups,catalog=F.catalog,
        rows={{identity={uid=42,name="Maximiliano Richardson"}}}})
    local lines=C.select(report,{channel="toast",names=namesB},{max=2})
    assert(#lines==1)
    local card=C.toast(lines[1])
    assert(card.title=="Betrayal recorded")
    assert(card.body=="François (test) betrayed Maximiliano Richardson at Nifty Threads Island Wear.",card.body)
    notify(card.title,card.body,6)
    -- A regular Betrayal story from the simulation is still a feed alert.
    S.say(w,"Betrayal","A regular feed story arrived.")
    Notices.tick({},w,rt,{},notify)
    assert(#rt.notices==2 and rt.notices[2].title=="Betrayal" and rt.notices[2].body=="A regular feed story arrived.")
    -- The causal article for the memory fact lands in w.news after collection.
    local fact=assert(M.get(w.memory,memId))
    local article=assert(C.newsArticle(fact,report,{names=namesB},{time=w.t,world=w.world}))
    assert(article.who=="Betrayal" and article.memoryTrace==true)
    assert(article.text=="François (test) betrayed Maximiliano Richardson at Nifty Threads Island Wear. No witnesses.")
    local entry,isNew=S.recordCausalArticle(w,article)
    assert(isNew==true and w.news[1]==entry)
    rt.bulletins.head=w.news[1]
    Notices.tick({},w,rt,{},notify)
    assert(#rt.notices==2,"the memory article must not be announced as a feed alert")
    assert(rt.notices[1].title=="Betrayal recorded" and rt.notices[2].title=="Betrayal" and rt.notices[2].motif=="betrayal")
    assert(rt.notices[1].motif==nil,"the memory card keeps its own copy and is not aggregated as a feed alert")
    -- A later real feed story is still announced after a causal trace.
    S.say(w,"Death","Marco died.")
    Notices.tick({},w,rt,{},notify)
    local found=false
    for _,n in ipairs(rt.notices) do if n.body=="Marco died." then found=true end end
    assert(found,"regular feed alerts must keep working after a causal trace")
    assert(#rt.notices==3)
end)

print(string.format("All %d memory chronicle tests passed",passed))
