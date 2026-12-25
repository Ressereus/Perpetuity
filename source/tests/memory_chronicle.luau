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
local C=require("../release/Perpetuity/scripts/lib/inperpetuity_causality")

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
    -- Only defended facts produce this News article.
    local other=assert(M.new({seed=8}))
    local otherId=assert(M.emit(other,{type="favor",at=1,target=M.person(42),actor=M.person(1)}))
    assert(M.settle(other,1))
    assert(C.newsArticle(M.get(other,otherId),nil,{names=names})==nil)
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

print(string.format("All %d memory chronicle tests passed",passed))
