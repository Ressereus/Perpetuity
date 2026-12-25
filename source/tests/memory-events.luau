-- Headless tests for the recruitment, interrogation and favor facts emitted by
-- campaign actions. Run with the Luau CLI:
--   luau source/tests/memory-events.luau
-- No VISE, no game save, no native call and no extra RNG.
local campaign=require("../src/sim")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars=true
cfg.encounters=false
cfg.hunts=false
cfg.firstText=0
cfg.betweenJobs=1e12
local S=campaign(C,cfg)
local M=require("../src/memory").memory
local Mail=require("../src/mail")
local Connections=require("../src/connections")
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
local function settle(w,tick)
    local applied,report=assert(M.settle(w.memory,tick or 1))
    return applied,report
end
local function readable(fact)
    local line=Causality.fact(Causality.fromMemory(fact),{channel="news"})
    assert(type(line)=="table" and type(line.title)=="string" and #line.title>0,"missing title for "..tostring(fact.type))
    assert(type(line.body)=="string" and #line.body>0,"missing body for "..tostring(fact.type))
    assert(line.kind==fact.type and tostring(line.id)==tostring(fact.id))
    return line
end
local function recruitWorld(seed)
    local w=S.new(seed)
    w.offerAt=1e9
    Connections(C,S,w,{})
    local p=S.identity(w,"Civilian")
    local row={uid=p.uid,name=p.name,owner="Civilian",role="Local",status="Met",site=0,t=0}
    return w,p,row
end
local function spareWorld(seed)
    local w=S.new(seed)
    w.offerAt=1e9
    w.t=50
    local site
    for i,b in ipairs(w.bases) do
        if b.owner~="Crew" and not b.vacantUntil and not b.head.due and not b.head.fallen then site=i break end
    end
    assert(site,"no rival base for spare setup")
    local b=w.bases[site]
    w.job={site=site,uid=b.head.uid,name=b.head.name,owner=b.owner,active=true,hunt=nil,
        fee=1000,bonuses={},flags={},reward=0,aside=""}
    return w,site,b
end

test("A successful hire emits recruitment for the person, not previews or release",function()
    local w,p,row=recruitWorld(900)
    local preview=assert(S.crew.offer(w,row))
    assert(preview.uid==p.uid and #w.memory.queue==0 and w.memory.serial==0,"a preview must not emit")
    local ok,msg=S.crew.hire(w,row)
    assert(ok,msg)
    assert(#w.memory.queue==1 and w.memory.serial==1)
    local id=w.memory.queue[1]
    local fact=M.get(w.memory,id)
    assert(fact.type=="recruitment" and fact.actor==M.family(C.player) and fact.target==M.person(p.uid))
    assert(fact.value==1 and fact.note=="Joined your crew" and fact.at==math.floor(w.t))
    assert(fact.place==nil and #fact.witnesses==0 and #fact.deliveries==0)
    assert(M.valid(w.memory))
    local applied,report=settle(w,1)
    assert(applied==1 and #report==1)
    assert(report[1].to==M.person(p.uid) and report[1].channel=="target" and report[1].confirmed==true and report[1].rumor==false)
    assert(#M.recent(w.memory,M.person(p.uid))==1)
    for _,family in ipairs(C.rivals) do assert(#M.recent(w.memory,M.family(family))==0) end
    readable(fact)
    -- A refused duplicate hire while still in the crew does not emit either.
    local dup=S.crew.hire(w,row)
    assert(not dup and #w.memory.queue==0 and w.memory.serial==1)
    -- Releasing the recruit does not emit anything.
    local before=assert(M.pack(w.memory))
    local released,why=S.crew.release(w,p.uid)
    assert(released,why)
    assert(#w.memory.queue==0 and w.memory.serial==1 and assert(M.pack(w.memory))==before)
    -- The fact survives pack/unpack and the save projection.
    local packed=assert(M.pack(w.memory))
    local restored=assert(M.unpack(packed))
    assert(M.valid(restored) and assert(M.pack(restored))==packed)
    assert(M.get(restored,id).type=="recruitment" and M.get(restored,id).target==M.person(p.uid))
    local stored=Mail.storage(w)
    assert(type(stored.memory)=="string" and stored.memory==packed)
    local restoredSave=copy(stored)
    Mail.restore(restoredSave)
    assert(type(restoredSave.memory)=="table" and M.valid(restoredSave.memory))
    assert(assert(M.pack(restoredSave.memory))==packed and M.get(restoredSave.memory,id).type=="recruitment")
end)

test("Question successes emit one interrogation; refusals emit nothing",function()
    -- Tip branch: a real raid plan for the asked family.
    local w=S.new(645)
    w.offerAt=10000
    w.rng=100
    local person=S.identity(w,"S4S")
    local note={}
    local site,tip,key=S.question(w,person,"S4S","Member","orders",100,note)
    assert(site and key=="tip" and w.plan and site==w.plan.site)
    assert(#w.memory.queue==1 and w.memory.serial==1)
    local tipFact=M.get(w.memory,1)
    assert(tipFact.type=="interrogation" and tipFact.actor==M.family(C.player) and tipFact.target==M.person(person.uid))
    assert(tipFact.place==M.place(site) and tipFact.value==-1 and tipFact.note=="Gave up a lead" and tipFact.at==math.floor(w.t))
    assert(#tipFact.witnesses==0)
    assert(M.valid(w.memory))
    local applied,report=settle(w,1)
    assert(applied==1 and #report==1 and report[1].to==M.person(person.uid) and report[1].channel=="target" and report[1].confirmed)
    assert(#M.recent(w.memory,M.person(person.uid))==1)
    readable(tipFact)
    -- Repeating the question is a refusal and emits nothing new.
    local serial=w.memory.serial
    local s2,t2,k2=S.question(w,person,"S4S","Member","orders",100,note)
    assert(s2==nil and k2=="told" and w.memory.serial==serial and #w.memory.queue==0)
    -- Name branch.
    local wn=S.new(646)
    wn.offerAt=10000
    wn.rng=100
    local pn=S.identity(wn,"S4S")
    local bossSite=S.command(wn,"S4S")[1]
    local ns,nt,nk=S.question(wn,pn,"S4S","Officer","boss",100,{})
    assert(ns==bossSite and nk=="name" and #wn.memory.queue==1 and wn.memory.serial==1)
    local nameFact=M.get(wn.memory,1)
    assert(nameFact.type=="interrogation" and nameFact.target==M.person(pn.uid) and nameFact.place==M.place(bossSite))
    assert(nameFact.note=="Gave up a lead" and nameFact.value==-1)
    assert(settle(wn,1)==1 and #M.recent(wn.memory,M.person(pn.uid))==1)
    readable(nameFact)
    -- Memorial branch: a funeral tip is a success with no base/front place.
    local wm=S.new(648)
    wm.offerAt=10000
    wm.rng=100
    local owner="S4S"
    local former=S.identity(wm,owner)
    S.loss(wm,former,owner,1)
    wm.t+=100
    wm.world+=3800
    local loss,spot=S.memorial(wm,owner)
    assert(loss and spot)
    local hostSite
    for i,b in ipairs(wm.bases) do
        if b.owner==owner and b.head.uid~=former.uid then hostSite=i break end
    end
    assert(hostSite)
    local host=wm.bases[hostSite].head
    local ms,mt,mk=S.question(wm,host,owner,"Officer","orders",100,{})
    assert(ms==nil and mk=="memorial" and loss.revealed==true)
    assert(#wm.memory.queue==1 and wm.memory.serial==1)
    local memFact=M.get(wm.memory,1)
    assert(memFact.type=="interrogation" and memFact.target==M.person(host.uid) and memFact.place==nil)
    assert(memFact.note=="Gave up a lead" and memFact.value==-1)
    assert(settle(wm,1)==1 and #M.recent(wm.memory,M.person(host.uid))==1)
    readable(memFact)
    -- Refusals: a failed roll and a wait leave the memory untouched.
    local wr=S.new(647)
    wr.offerAt=10000
    wr.rng=100
    local pr=S.identity(wr,"S4S")
    local before=assert(M.pack(wr.memory))
    local rs,rt,rk=S.question(wr,pr,"S4S","Officer","boss",0,{})
    assert(rs==nil and rk=="boss" and #wr.memory.queue==0 and wr.memory.serial==0 and assert(M.pack(wr.memory))==before)
    local ws,wt,wk=S.question(wr,pr,"S4S","Officer","boss",100,{intel="0,0,999,0"})
    assert(ws==nil and wk=="wait" and #wr.memory.queue==0 and assert(M.pack(wr.memory))==before)
    readable(nameFact)
    -- The three interrogation facts survive a canonical round-trip.
    for _,world in ipairs({w,wn,wm}) do
        local packed=assert(M.pack(world.memory))
        local restored=assert(M.unpack(packed))
        assert(M.valid(restored) and assert(M.pack(restored))==packed)
        local target=M.get(world.memory,1).target
        assert(same(M.recent(restored,target),M.recent(world.memory,target)))
    end
    local stored=Mail.storage(wm)
    local restoredSave=copy(stored)
    Mail.restore(restoredSave)
    assert(type(restoredSave.memory)=="table" and M.valid(restoredSave.memory))
    assert(M.get(restoredSave.memory,1).type=="interrogation" and M.get(restoredSave.memory,1).place==nil)
end)

test("A successful spare emits favor; a failed spare emits nothing",function()
    local calls={}
    S.contractChoice=function(p,i,choice) calls[#calls+1]={p.uid,i,choice} end
    local w,site,b=spareWorld(910)
    local uid=b.head.uid
    assert(S.canSpare(w,uid))
    local ok=S.spare(w,uid)
    assert(ok==true and #calls==1 and calls[1][1]==uid and calls[1][2]==site and calls[1][3]=="mercy")
    assert(w.job==nil)
    assert(#w.memory.queue==1 and w.memory.serial==1)
    local fact=M.get(w.memory,1)
    assert(fact.type=="favor" and fact.actor==M.family(C.player) and fact.target==M.person(uid))
    assert(fact.place==M.place(site) and fact.value==2 and fact.note=="Spared your life" and fact.at==math.floor(w.t))
    assert(#fact.witnesses==0)
    assert(M.valid(w.memory))
    local applied,report=settle(w,1)
    assert(applied==1 and #report==1 and report[1].to==M.person(uid) and report[1].channel=="target" and report[1].confirmed==true and report[1].rumor==false)
    assert(#M.recent(w.memory,M.person(uid))==1)
    readable(fact)
    -- A second spare has no live contract and emits nothing.
    local ok2=S.spare(w,uid)
    assert(not ok2 and #w.memory.queue==0 and w.memory.serial==1)
    -- No job, or a mismatched uid, fails before emitting.
    local w2=S.new(911)
    w2.t=50
    local before=assert(M.pack(w2.memory))
    assert(not S.spare(w2,123) and #w2.memory.queue==0 and assert(M.pack(w2.memory))==before)
    local w3,_,b3=spareWorld(912)
    local before3=assert(M.pack(w3.memory))
    assert(not S.spare(w3,b3.head.uid+999) and #w3.memory.queue==0 and assert(M.pack(w3.memory))==before3)
    -- Canonical round-trip and save projection keep the favor.
    local packed=assert(M.pack(w.memory))
    local restored=assert(M.unpack(packed))
    assert(M.valid(restored) and assert(M.pack(restored))==packed and M.get(restored,1).type=="favor")
    local stored=Mail.storage(w)
    local restoredSave=copy(stored)
    Mail.restore(restoredSave)
    assert(type(restoredSave.memory)=="table" and M.valid(restoredSave.memory))
    assert(M.get(restoredSave.memory,1).type=="favor" and M.get(restoredSave.memory,1).target==M.person(uid))
end)

test("Missing, corrupt, full or out-of-range memory never blocks the action",function()
    -- Recruitment with missing memory.
    local wa,pa,rowa=recruitWorld(920)
    wa.memory=nil
    local oka=S.crew.hire(wa,rowa)
    assert(oka and wa.memory==nil)
    -- Recruitment with corrupt memory.
    local wb,pb,rowb=recruitWorld(921)
    wb.memory={version=1,queue="bad",rings={},facts={}}
    local okb=S.crew.hire(wb,rowb)
    assert(okb and wb.memory.queue=="bad")
    -- Recruitment with a full queue: hire succeeds and the queue is unchanged.
    local wc,pc,rowc=recruitWorld(922)
    for i=1,M.limits.queue do assert(M.emit(wc.memory,{type="favor",at=i,target=M.person(1000+i)})) end
    local serialC=wc.memory.serial
    local okc=S.crew.hire(wc,rowc)
    assert(okc and #wc.memory.queue==M.limits.queue and wc.memory.serial==serialC)
    -- Question with missing memory.
    local wd=S.new(923)
    wd.offerAt=10000
    wd.rng=100
    local pd=S.identity(wd,"S4S")
    wd.memory=nil
    local sd,td,kd=S.question(wd,pd,"S4S","Officer","boss",100,{})
    assert(sd and kd=="name" and wd.memory==nil)
    -- Question with corrupt memory.
    local we=S.new(924)
    we.offerAt=10000
    we.rng=100
    local pe=S.identity(we,"S4S")
    we.memory={version=1,queue="bad",rings={},facts={}}
    local se,te,ke=S.question(we,pe,"S4S","Officer","boss",100,{})
    assert(se and ke=="name" and we.memory.queue=="bad")
    -- Spare with missing memory.
    S.contractChoice=function() end
    local wf,_,bf=spareWorld(925)
    wf.memory=nil
    local okf=S.spare(wf,bf.head.uid)
    assert(okf==true and wf.job==nil and wf.memory==nil)
    -- Spare with corrupt memory.
    local wg,_,bg=spareWorld(926)
    wg.memory={version=1,queue="bad",rings={},facts={}}
    local okg=S.spare(wg,bg.head.uid)
    assert(okg==true and wg.job==nil and wg.memory.queue=="bad")
    -- Spare with an out-of-range game date: the action succeeds, the emit is refused.
    local wh,_,bh=spareWorld(927)
    wh.t=2000000000
    local okh=S.spare(wh,bh.head.uid)
    assert(okh==true and wh.job==nil and #wh.memory.queue==0 and wh.memory.serial==0 and M.valid(wh.memory))
end)

print(string.format("All %d memory event tests passed",passed))
