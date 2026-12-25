-- Campaign integration tests for the Memory bus. Run with the Luau CLI:
--   luau source/tests/memory-campaign.luau
-- Headless only: no VISE, no game save, no native call and no RNG.
local campaign=require("../src/sim")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars,cfg.encounters,cfg.hunts=false,false,false
cfg.firstText,cfg.betweenJobs,cfg.firstWar,cfg.warGap,cfg.warAt,cfg.firstEvent=1e12,1e12,1e12,1e12,1e12,1e12
local S=campaign(C,cfg)
local Mail=require("../src/mail")
local M=require("../src/memory").memory
local pos=C.sites[1]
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
local function step(w,dt)
    local applied,report=S.update(w,dt or 60,pos.x,pos.y)
    assert(type(applied)=="number" and type(report)=="table")
    return applied,report
end

test("S.new owns a valid empty memory seeded from w.rng",function()
    local w=S.new(63993)
    assert(type(w.memory)=="table","S.new must create w.memory")
    local ok,err=M.valid(w.memory)
    assert(ok,err)
    assert(w.memory.seed==w.rng,"memory seed must be the bounded campaign rng")
    assert(w.memory.seed>=1 and w.memory.seed<=2147483646 and w.memory.seed%1==0)
    assert(w.memory.tick==0 and w.memory.serial==0 and #w.memory.queue==0)
    local stats=M.stats(w.memory)
    assert(stats.facts==0 and stats.pending==0 and stats.entities==0 and stats.entries==0)
    assert(S.valid(w))
    local other=S.new(1)
    assert(other.memory.seed==other.rng and other.memory.seed~=w.memory.seed)
    assert(M.valid(other.memory) and S.valid(other))
end)

test("S.update settles once per tick and returns applied, report",function()
    local w=S.new(100)
    for tick=1,5 do
        local applied,report=step(w,60)
        assert(applied==0,"empty campaign must apply no facts")
        assert(#report==0,"empty campaign must report nothing")
        assert(w.memory.tick==tick,"memory tick must advance by exactly one per update")
        local stats=M.stats(w.memory)
        assert(stats.facts==0 and stats.pending==0 and stats.entries==0,"memory must stay empty without emissions")
        assert(S.valid(w))
    end
    local applied,report=step(w,0)
    assert(applied==0 and #report==0 and w.memory.tick==6,"dt=0 still settles one tick")
end)

test("Older saves without memory stay valid and migrate on first tick",function()
    local w=S.new(7)
    local expectedSeed=w.rng
    w.memory=nil
    assert(S.valid(w),"S.valid must accept w.memory==nil")
    local stored=Mail.storage(w)
    assert(stored.memory==nil,"old save must not gain memory in storage")
    local restored=copy(stored)
    Mail.restore(restored)
    assert(restored.memory==nil and S.valid(restored))
    local applied,report=step(w,60)
    assert(applied==0 and #report==0)
    assert(type(w.memory)=="table" and M.valid(w.memory),"first tick must create the memory")
    assert(w.memory.seed==expectedSeed and w.memory.tick==1)
    assert(S.valid(w))
    local applied2,report2=step(w,60)
    assert(applied2==0 and #report2==0 and w.memory.tick==2)
    local applied3,report3=step(restored,60)
    assert(applied3==0 and #report3==0 and restored.memory.tick==1 and M.valid(restored.memory))
    assert(S.valid(restored))
end)

test("Emit, settle, save and restore preserve the exact memory",function()
    local w=S.new(4242)
    local target=M.place(1)
    local parent=assert(M.emit(w.memory,{type="defended",at=100,target=target,actor=M.family("Kolt"),place=target,
        district=M.district("Vice City"),note="Held the front",witnesses={
            {person=M.person(42),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Vice City"),kin={M.person(7)}},
            {person=M.person(43),trait="Hotheaded",loyalty=1,family=M.family("S4S"),district=M.district("Decor District"),kin={M.person(9)}},
        }}))
    local child=assert(M.emit(w.memory,{type="grievance",at=101,target=M.person(5),actor=M.person(43),cause=parent,
        note="Blamed for the raid"}))
    assert(#w.memory.queue==2 and w.memory.tick==0)
    local applied,report=step(w,60)
    assert(applied==2,"one S.update must settle the whole queue once")
    assert(#report==6,"defended report has target and four witness deliveries, grievance has its target")
    local confirmed,rumour,childCause=0,0,false
    for _,entry in ipairs(report) do
        if entry.confirmed then confirmed+=1 end
        if entry.rumor then rumour+=1 end
        if entry.fact==child and entry.cause==parent then childCause=true end
    end
    assert(confirmed==2 and rumour==4 and childCause,"report must keep confirmed/rumour flags and causal parents")
    assert(w.memory.tick==1 and #w.memory.queue==0)
    assert(#M.recent(w.memory,target)==1 and #M.recent(w.memory,M.person(5))==1)
    assert(S.valid(w))
    -- Leave one pending fact so the packed queue is exercised as well.
    local pending=assert(M.emit(w.memory,{type="favor",at=102,target=M.person(5),actor=M.person(42),cause=child,
        note="Covered the shift",witnesses={
            {person=M.person(44),trait="Cautious",loyalty=2,family=M.family("M7"),district=M.district("Vice City"),kin={M.person(6)}},
        }}))
    assert(#w.memory.queue==1 and w.memory.queue[1]==pending)
    local canonical=assert(M.pack(w.memory))
    local before=copy(w)
    local stored=Mail.storage(w)
    assert(same(w,before),"Mail.storage must be a pure projection and leave w untouched")
    assert(type(stored.memory)=="string" and stored.memory==canonical,"stored memory must be canonical packed text")
    assert(S.valid(stored),"S.valid must accept the storage projection with packed memory")
    assert(type(w.memory)=="table" and same(w.memory,before.memory),"live w.memory stays a table")
    local okData,dataErr=dataOnly(w)
    assert(okData,dataErr)
    local okStored,storedErr=dataOnly(stored)
    assert(okStored,storedErr)
    local restored=copy(stored)
    Mail.restore(restored)
    assert(type(restored.memory)=="table" and M.valid(restored.memory),"Mail.restore must rebuild a valid memory table")
    assert(assert(M.pack(restored.memory))==canonical,"restored memory must pack to the same canonical string")
    assert(same(M.stats(restored.memory),M.stats(w.memory)))
    assert(same(M.recent(restored.memory,target),M.recent(w.memory,target)))
    assert(same(M.get(restored.memory,parent),M.get(w.memory,parent)))
    assert(same(M.get(restored.memory,pending),M.get(w.memory,pending)))
    assert(S.valid(restored))
    -- Both campaigns resume the pending fact on the next tick identically.
    local a1,r1=step(w,60)
    local a2,r2=step(restored,60)
    assert(a1==1 and a2==1 and same(r1,r2),"restored memory must settle the pending fact identically")
    assert(M.pack(w.memory)==M.pack(restored.memory))
    assert(w.memory.tick==2 and restored.memory.tick==2)
    assert(Mail.storage(restored).memory==Mail.storage(w).memory)
    local a3,r3=step(w,60)
    assert(a3==0 and #r3==0,"the following tick has nothing left to apply")
end)

test("Corrupt memory is refused cleanly and older saves stay readable",function()
    local w=S.new(11)
    step(w,60)
    local good=assert(M.pack(w.memory))
    local stored=Mail.storage(w)
    assert(type(stored.memory)=="string" and stored.memory==good)
    local corrupt=copy(stored)
    corrupt.memory=good.."|extra"
    assert(not S.valid(corrupt),"S.valid must reject a corrupt packed memory")
    local ok=pcall(Mail.restore,corrupt)
    assert(ok and corrupt.memory==nil,"a corrupt packed memory must be refused without raising")
    assert(S.valid(corrupt),"the rest of the save must remain valid after refusal")
    local applied,report=step(corrupt,60)
    assert(applied==0 and #report==0 and type(corrupt.memory)=="table" and M.valid(corrupt.memory))
    assert(corrupt.memory.tick==1,"a refused memory is recreated empty on the next tick")
    for _,bad in ipairs({"garbage","M1|1|2|3|||bad",123,{version=1}}) do
        local c=copy(stored)
        c.memory=bad
        local ok2=pcall(Mail.restore,c)
        assert(ok2 and c.memory==nil and S.valid(c),"bad memory must be dropped cleanly")
    end
    -- Corrupt live memory is rejected by S.valid and omitted by storage without a crash.
    local live=S.new(12)
    live.memory={version=1,seed=1,tick=0,serial=0,queue={},rings={},facts={},handle=function() end}
    assert(not S.valid(live),"S.valid must reject a corrupt memory table")
    local okSave,out=pcall(Mail.storage,live)
    assert(okSave and type(out)=="table" and out.memory==nil,"Mail.storage must omit an unpackable memory")
    assert(type(live.memory)=="table" and type(live.memory.handle)=="function","Mail.storage must not repair or mutate live memory")
    local okData,dataErr=dataOnly(out)
    assert(okData,dataErr)
    live.memory=nil
    assert(S.valid(live),"a save without memory stays readable")
end)

print(string.format("All %d memory campaign integration tests passed",passed))
