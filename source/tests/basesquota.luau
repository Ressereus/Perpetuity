-- Standalone Luau CLI. Crew quota with posted staff; never touches a game save.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.fronts=false
cfg.wars=false
cfg.encounters=false
cfg.firstText=1e9
local S=require("../src/sim")(C,cfg)
local M=assert(S.crew)
local crew=C.player
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end
local function eq(actual,expected,what)
    assert(actual==expected,(what or "value")..": expected "..tostring(expected)..", got "..tostring(actual))
end
local function world(seed)
    local w=S.new(seed)
    w.news={}
    w.options={alerts=false}
    w.offerAt=1e9
    return w
end
local function advance(w,dt) S.update(w,dt,0,0) end
local function clear(w,i)
    assert(S.takedown(w,i,w.bases[i].head.uid))
    assert(S.secure(w,i,0,cfg.exitRange))
    local b=w.bases[i]
    assert(not w.claim and b.owner=="Vacant" and b.vacantUntil==w.world)
    return b
end
local function recruit(w,name)
    local p=S.identity(w,"Civilian")
    if name then p.name=name end
    assert(M.hire(w,{uid=p.uid,name=p.name,owner="Civilian",role="Local",status="Met"}))
    return assert(M.find(w,p.uid))
end
-- The same local row a recruit screen passes to M.offer/M.hire.
local function offerRow(p)
    return {uid=p.uid,name=p.name,owner="Civilian",role="Local",status="Met",site=0,t=0}
end

test("A team en route is not paid or counted before arrival but cannot be hired again",function()
    local w=world(2001)
    local i=3
    clear(w,i)
    local p1=recruit(w,"Nina Ellis")
    local p2=recruit(w,"Omar Reyes")
    local p3=recruit(w,"Pia Laurent")
    local cost=M.deployCost(w,i)
    w.families[crew].funds=cost
    assert(M.deploy(w,p1.uid,i))
    local base=w.bases[i]
    assert(base.owner=="Vacant" and base.staffDue and #base.staff==3 and #w.crew==0)
    local budget=M.budget(w)
    eq(budget.count,0,"en route not counted"); eq(budget.wages,0,"no wages before arrival"); eq(budget.gross,0,"no gross")
    eq(#M.list(w),0,"not on M.list either")
    for _,p in ipairs({p1,p2,p3}) do
        local row=offerRow(p)
        local preview,why=M.offer(w,row)
        eq(preview,nil,"en route offer refused"); eq(why,"Already in your crew.","en route offer message")
        local hired,msg=M.hire(w,row)
        eq(hired,false,"en route hire refused"); eq(msg,"Already in your crew.","en route hire message")
    end
    eq(#w.crew,0,"no duplicate hire"); eq(#w.bases[i].staff,3,"team intact")
    -- Another person can still be hired: the travelling team takes no place yet.
    local d=recruit(w,"Dana Fox")
    budget=M.budget(w)
    eq(budget.count,1,"only the new reserve counts"); eq(budget.wages,8,"one wage"); eq(budget.reserves,1,"one idle")
    eq(#M.list(w),1,"one roster entry")
    advance(w,cfg.staffDelay)
    base=w.bases[i]
    assert(base.owner==crew and base.head.uid==p1.uid and base.staffDue==nil and #base.staff==2 and #w.crew==1)
    eq(base.staff[1].uid,p2.uid,"first posted recruit"); eq(base.staff[2].uid,p3.uid,"second posted recruit")
    budget=M.budget(w)
    eq(budget.count,4,"arrived: manager + 2 posted + 1 reserve"); eq(budget.wages,32,"four wages after arrival"); eq(budget.reserves,1,"one idle after arrival")
    eq(#M.list(w),2,"manager and reserve on M.list")
    -- Posted recruits are real roster members now: still not hireable again.
    for _,p in ipairs({p2,p3}) do
        local row=offerRow(p)
        local preview,why=M.offer(w,row)
        eq(preview,nil,"posted offer refused"); eq(why,"Already in your crew.","posted offer message")
        local hired,msg=M.hire(w,row)
        eq(hired,false,"posted hire refused"); eq(msg,"Already in your crew.","posted hire message")
    end
    local _,why=M.offer(w,offerRow(p1))
    eq(why,"Already holds a senior post.","manager already posted")
    budget=M.budget(w)
    eq(budget.count,4,"refused hires changed nothing"); eq(#w.crew,1,"reserve unchanged")
    eq(M.find(w,d.uid),d,"reserve still found")
    assert(S.valid(w),"campaign still valid")
end)

test("Posted staff occupy the twelve places so a thirteenth hire is refused",function()
    local w=world(2002)
    local i=3
    clear(w,i)
    local p1=recruit(w,"Nina Ellis")
    local p2=recruit(w,"Omar Reyes")
    local p3=recruit(w,"Pia Laurent")
    w.families[crew].funds=M.deployCost(w,i)
    assert(M.deploy(w,p1.uid,i))
    advance(w,cfg.staffDelay)
    local base=w.bases[i]
    assert(base.owner==crew and base.head.uid==p1.uid and #base.staff==2 and #w.crew==0)
    local budget=M.budget(w)
    eq(budget.count,3,"manager + 2 posted before reserves"); eq(budget.wages,24,"three wages before reserves")
    local accepted=0
    local firstRefusal
    for _=1,20 do
        local p=S.identity(w,"Civilian")
        local row=offerRow(p)
        local ok,msg=M.hire(w,row)
        if ok then
            accepted+=1
        else
            firstRefusal=firstRefusal or msg
            eq(msg,"Your crew is full.","refusal message")
        end
        local b=M.budget(w)
        assert(b.count<=M.limit,"payroll never exceeds the limit")
    end
    eq(accepted,9,"exactly nine more hires fit"); eq(firstRefusal,"Your crew is full.","first refusal")
    eq(#w.crew,9,"nine reserves"); eq(#base.staff,2,"posted staff untouched")
    budget=M.budget(w)
    eq(budget.count,12,"payroll at the limit"); eq(budget.wages,96,"twelve wages"); eq(budget.reserves,9,"nine idle")
    eq(#M.list(w),10,"M.list counts manager + nine reserves"); eq(#M.list(w)+#base.staff,12,"Roster count matches budget")
    -- Candidate/offer refuse the thirteenth before any mutation.
    local p=S.identity(w,"Civilian")
    local row=offerRow(p)
    local serial,rng=w.serial,w.rng
    local preview,why=M.offer(w,row)
    eq(preview,nil,"offer refused at limit"); eq(why,"Your crew is full.","offer message")
    local ok,msg=M.hire(w,row)
    eq(ok,false,"hire refused at limit"); eq(msg,"Your crew is full.","hire message")
    eq(#w.crew,9,"roster unchanged"); eq(w.serial,serial,"no new identity"); eq(w.rng,rng,"no RNG draw")
    eq(M.budget(w).count,12,"still twelve")
    assert(S.valid(w),"campaign still valid")
end)

print("PASS",passed,"crew quota tests: posted staff fill the roster, en route teams stay unhireable until arrival")
