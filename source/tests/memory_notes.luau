-- Menu memory notes and new-fact feedback through the packaged libraries.
-- Headless: no game, no VISE, no native call, no save.
local M=require("../release/Perpetuity/scripts/lib/inperpetuity_memory").memory
local C=require("../release/Perpetuity/scripts/lib/inperpetuity_causality")

local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end

local function names()
    return {p1="You",p42="Élodie",p43="François",fCrew="You",fKolt="Kolt & Associates",
        fS4S="San4San",l12="Vespucci Arcade",["dVice City"]="Vice City"}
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

local function noRaw(text)
    for _,raw in ipairs({"p1","p42","p43","fCrew","fKolt","fS4S","l12","dVice City"}) do
        assert(not text:find(raw,1,true),"raw id leaked: "..raw.." in "..text)
    end
end

local function person(n) return assert(M.person(n)) end
local function family(id) return assert(M.family(id)) end
local function place(n) return assert(M.place(n)) end
local function district(id) return assert(M.district(id)) end

test("memoryNotes formats newest-first bounded reasons for a person with mixed facts",function()
    local mem=assert(M.new({seed=31}))
    local favor=assert(M.emit(mem,{type="favor",at=1,target=person(42),actor=person(1)}))
    local recruit=assert(M.emit(mem,{type="recruitment",at=2,target=person(42),actor=person(1)}))
    local question=assert(M.emit(mem,{type="interrogation",at=3,target=person(42),actor=person(1),place=place(12)}))
    local grievance=assert(M.emit(mem,{type="grievance",at=4,target=person(42),actor=person(1)}))
    local applied=assert(M.settle(mem,1))
    assert(applied==4)
    local recent=M.recent(mem,person(42),6)
    assert(#recent==4 and recent[1].id==grievance and recent[4].id==favor)
    local ctx={names=names()}
    local notes=C.memoryNotes(recent,ctx,{limit=3})
    assert(#notes==3)
    assert(notes[1]=="Élodie will remember it.")
    assert(notes[2]=="Answers were demanded from Élodie.")
    assert(notes[3]=="Élodie will remember who made the offer.")
    for _,text in ipairs(notes) do
        assert(type(text)=="string" and text~="" and #text<=C.limits.menu.reason)
        assert(validUtf8(text))
        noRaw(text)
    end
    -- Limit is clamped to 1..3; default is 3; duplicates are removed.
    local one=C.memoryNotes(recent,ctx,{limit=1})
    assert(#one==1 and one[1]==notes[1])
    local two=C.memoryNotes(recent,ctx,{limit=2})
    assert(#two==2 and two[2]==notes[2])
    local all=C.memoryNotes(recent,ctx)
    assert(#all==3 and all[3]==notes[3])
    local capped=C.memoryNotes(recent,ctx,{limit=10})
    assert(#capped==3)
    local zero=C.memoryNotes(recent,ctx,{limit=0})
    assert(#zero==1)
    local dup=C.memoryNotes({recent[1],recent[1],recent[2]},ctx,{limit=3})
    assert(#dup==2 and dup[1]==notes[1] and dup[2]==notes[2])
    -- Missing names fall back honestly, never raw entity ids.
    local bare=C.memoryNotes(recent,{names={}},{limit=3})
    assert(#bare==3)
    for _,text in ipairs(bare) do noRaw(text) end
    assert(bare[1]=="Someone will remember it.")
    assert(bare[2]=="Answers were demanded from someone.")
    assert(bare[3]=="Someone will remember who made the offer.")
    -- No memory or malformed records produce no notes (nothing to draw).
    assert(#C.memoryNotes({},ctx)==0)
    assert(#C.memoryNotes(nil,ctx)==0)
    assert(#C.memoryNotes(M.recent(mem,person(99),3),ctx)==0)
    assert(#C.memoryNotes({nil,{id=99,kind="mystery"}},ctx)==0)
end)

test("memoryNotes covers family memories and defended facts",function()
    local mem=assert(M.new({seed=32}))
    local id=assert(M.emit(mem,{type="defended",at=10,target=place(12),actor=family("Crew"),place=place(12),
        district=district("Vice City"),witnesses={
            {person=person(42),trait="Loyal",loyalty=3,family=family("Kolt"),district=district("Vice City")},
        }}))
    local applied=assert(M.settle(mem,10))
    assert(applied==1 and id==1)
    local ctx={names=names()}
    local kolt=M.recent(mem,family("Kolt"),3)
    assert(#kolt==1 and kolt[1].type=="defended")
    local familyNotes=C.memoryNotes(kolt,ctx,{limit=2})
    assert(#familyNotes==1 and familyNotes[1]=="Vespucci Arcade held.")
    noRaw(familyNotes[1])
    -- The witness's person ring has no fact unless delivered; the crew family
    -- ring stays empty here, so no note is invented.
    assert(#C.memoryNotes(M.recent(mem,person(42),3),ctx)==0)
    assert(#C.memoryNotes(M.recent(mem,family("Crew"),3),ctx)==0)
end)

local function emitCase(kind,withWitness)
    local mem=assert(M.new({seed=40}))
    local event={type=kind,at=10,target=person(42),actor=person(1)}
    if kind=="interrogation" then event.place=place(12) end
    if withWitness then
        event.witnesses={{person=person(43),trait="Hotheaded",loyalty=2,family=family("S4S"),district=district("Vice City")}}
    end
    local id=assert(M.emit(mem,event))
    local applied,report=assert(M.settle(mem,10))
    assert(applied==1 and type(report)=="table")
    return mem,id,report
end

test("Recruitment, interrogation and favor: clear toast lines without witnesses",function()
    local ctx={channel="toast",names=names()}
    local cases={
        {kind="recruitment",title="Recruitment recorded",tone="positive",body="You recruited Élodie.",
            reason="Élodie will remember who made the offer.",headline="Recruitment recorded",
            article="You recruited Élodie. No witnesses.",who="Recruitment",count=1},
        {kind="interrogation",title="Interrogation recorded",tone="info",body="You questioned Élodie at Vespucci Arcade.",
            reason="Answers were demanded from Élodie.",headline="Interrogation recorded at Vespucci Arcade",
            article="You questioned Élodie at Vespucci Arcade. No witnesses.",who="Interrogation",count=1},
        {kind="favor",title="Favor done",tone="positive",body="You did Élodie a favor.",
            reason="Élodie will remember the favor.",headline="Favor done",
            article="You did Élodie a favor. No witnesses.",who="Favor",count=1},
    }
    for _,case in ipairs(cases) do
        local mem,id,report=emitCase(case.kind,false)
        assert(#report==1 and report[1].confirmed==true)
        local lines=C.select(report,ctx,{max=2})
        assert(#lines==1,"only the direct line without witnesses")
        local l=lines[1]
        assert(l.title==case.title,"title "..l.title)
        assert(l.tone==case.tone and l.confirmed==true)
        assert(l.body==case.body,"body "..l.body)
        assert(l.reason==case.reason,"reason "..l.reason)
        assert(l.dedup=="report|"..id.."|p42|true")
        assert(#l.title<=32 and #l.body<=88 and #l.reason<=64)
        noRaw(l.title.." "..l.body.." "..l.reason)
        -- Direct fact line carries the explicit no-witness sentence.
        local fact=assert(M.get(mem,id))
        local direct=C.fact(C.fromMemory(fact),{channel="news",names=names()})
        assert(direct.title==case.title and direct.body==case.article and direct.reason==case.reason)
        -- Persistent article: readable headline/body/Why, bounded, no raw ids.
        local article=C.newsArticle(fact,report,{names=names()},{time=20,world=30})
        assert(article.who==case.who and article.headline==case.headline,"headline "..article.headline)
        assert(article.text==case.article,"article "..article.text)
        assert(article.context=="Why: "..case.reason)
        assert(article.place=="Vespucci Arcade" or (case.kind~="interrogation" and article.place==nil))
        assert(article.tone==case.tone and article.count==case.count)
        assert(article.eventId==id and article.dedup=="news|"..case.kind.."|"..id)
        assert(#article.parents==1 and article.parents[1]==tostring(id) and article.memoryTrace==true)
        assert(#article.headline<=C.limits.news.title and #article.text<=C.limits.news.body and #article.context<=C.limits.news.reason+5)
        noRaw(article.headline.." "..article.text.." "..article.context)
        assert(validUtf8(article.text) and article.text:find("Élodie",1,true))
    end
end)

test("Recruitment, interrogation and favor with a witness distinguish rumour",function()
    local ctx={channel="chronicle",names=names()}
    local cases={
        {kind="recruitment",who="Recruitment",headline="Recruitment recorded",
            direct="You recruited Élodie. François saw it.",
            spread="François is spreading the word that you recruited Élodie.",
            reason="Élodie will remember who made the offer.",unconfirmed="Unconfirmed; reaching San4San and Vice City.",count=3},
        {kind="interrogation",who="Interrogation",headline="Interrogation recorded at Vespucci Arcade",
            direct="You questioned Élodie at Vespucci Arcade. François saw it.",
            spread="François is spreading the word that you questioned Élodie at Vespucci Arcade.",
            reason="Answers were demanded from Élodie.",unconfirmed="Unconfirmed; reaching San4San.",count=2},
        {kind="favor",who="Favor",headline="Favor done",
            direct="You did Élodie a favor. François saw it.",
            spread="François is spreading the word that you did Élodie a favor.",
            reason="Élodie will remember the favor.",unconfirmed="Unconfirmed; reaching San4San.",count=2},
    }
    for _,case in ipairs(cases) do
        local mem,id,report=emitCase(case.kind,true)
        local lines=C.select(report,ctx,{max=2})
        assert(#lines==2,"direct confirmed plus one spreading line")
        assert(lines[1].tone~="rumour" and lines[1].confirmed==true and lines[2].tone=="rumour" and lines[2].confirmed==false)
        assert(lines[2].title=="Word is spreading" and lines[2].body==case.spread)
        assert(lines[2].reason==case.unconfirmed)
        assert(lines[2].count==case.count-1)
        local article=C.newsArticle(assert(M.get(mem,id)),report,{names=names()},{time=20,world=30})
        assert(article.who==case.who and article.headline==case.headline)
        assert(article.text==case.direct.." "..case.spread)
        assert(article.context=="Why: "..case.reason.." "..case.unconfirmed)
        assert(article.count==case.count)
        assert(#article.text<=C.limits.news.body and #article.context<=C.limits.news.reason+5)
        noRaw(article.headline.." "..article.text.." "..article.context)
    end
end)

print(string.format("All %d memory notes tests passed",passed))
