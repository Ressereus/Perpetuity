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
-- Same takeover shape as tests/crew.luau: a real S.change, then the new head.
local function take(w,i)
    local uid=w.bases[i].head.uid
    assert(S.change(w,i,C.player,uid,"Dispute"))
    local b=w.bases[i]
    b.owner,b.vacantUntil=C.player,nil
    b.head=S.newMember(w,C.player)
    b.paidAt,b.since=w.t,w.t
    S.city.track(w,i)
    return b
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
    -- Another person can still be hired: the travelling team takes no payroll
    -- place yet (the crew quota counts it from departure, see the tests below).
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

test("A travelling team holds its crew places so arrival never exceeds twelve",function()
    local w=world(2003)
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
    -- Payroll still charges nobody before arrival.
    local budget=M.budget(w)
    eq(budget.count,0,"en route not on payroll"); eq(budget.wages,0,"no wages before arrival")
    -- The three travellers already occupy three of the twelve crew places:
    -- only nine reserves can be hired while they travel.
    local accepted,firstRefusal=0,false
    for _=1,20 do
        local p=S.identity(w,"Civilian")
        local row=offerRow(p)
        local preview,why=M.offer(w,row)
        local ok,msg=M.hire(w,row)
        if ok then
            accepted+=1
            assert(preview,"accepted hire was previewed")
        else
            eq(preview,nil,"refused hire was not previewed")
            firstRefusal=true
            eq(why,msg,"offer and hire agree")
            eq(msg,"Your crew is full.","refusal message")
        end
        local b=M.budget(w)
        assert(b.count<=M.limit,"payroll never exceeds the limit")
        assert(#w.crew+#base.staff<=M.limit,"crew places never exceed the limit")
    end
    eq(accepted,9,"nine reserves fit beside the travelling team")
    assert(firstRefusal,"a tenth reserve was refused")
    eq(#w.crew,9,"nine reserves"); eq(#base.staff,3,"team intact")
    budget=M.budget(w)
    eq(budget.count,9,"payroll only charges the nine reserves"); eq(budget.wages,72,"nine wages before arrival")
    eq(budget.reserves,9,"nine idle")
    -- Arrival turns the travellers into one manager and two posted staff and
    -- adds no one beyond the twelve places already accounted for.
    advance(w,cfg.staffDelay)
    base=w.bases[i]
    assert(base.owner==crew and base.head.uid==p1.uid and #base.staff==2 and #w.crew==9)
    budget=M.budget(w)
    eq(budget.count,12,"manager + two posted + nine reserves"); eq(budget.wages,96,"twelve wages after arrival"); eq(budget.reserves,9,"nine idle after arrival")
    eq(#M.list(w)+#base.staff,12,"Roster count matches budget")
    local p=S.identity(w,"Civilian")
    local row=offerRow(p)
    local serial,rng=w.serial,w.rng
    local preview,why=M.offer(w,row)
    eq(preview,nil,"offer refused after arrival"); eq(why,"Your crew is full.","offer message")
    local ok,msg=M.hire(w,row)
    eq(ok,false,"hire refused after arrival"); eq(msg,"Your crew is full.","hire message")
    eq(#w.crew,9,"roster unchanged"); eq(w.serial,serial,"no new identity"); eq(w.rng,rng,"no RNG draw")
    eq(M.budget(w).count,12,"still twelve")
    assert(S.valid(w),"campaign still valid")
end)

test("Recall, loss and an old base without staff keep the twelve-place roster coherent",function()
    local w=world(2004)
    local i=3
    clear(w,i)
    local p1=recruit(w,"Nina Ellis")
    local p2=recruit(w,"Omar Reyes")
    local p3=recruit(w,"Pia Laurent")
    w.families[crew].funds=M.deployCost(w,i)
    assert(M.deploy(w,p1.uid,i))
    advance(w,cfg.staffDelay)
    local base=w.bases[i]
    assert(base.owner==crew and #base.staff==2 and #w.crew==0)
    for _=1,9 do assert(M.hire(w,offerRow(S.identity(w,"Civilian")))) end
    eq(M.budget(w).count,12,"full roster")
    -- Recalling the manager swaps a post for a reserve place: still twelve.
    assert(M.recall(w,i))
    eq(#w.crew,10,"manager back in reserve"); eq(M.budget(w).count,12,"recall keeps twelve")
    local preview,why=M.offer(w,offerRow(S.identity(w,"Civilian")))
    eq(preview,nil,"no thirteenth hire after recall"); eq(why,"Your crew is full.","recall refusal")
    -- Sending a reserve back to the post swaps the place again: still twelve.
    assert(M.assign(w,w.crew[#w.crew].uid,i))
    eq(M.budget(w).count,12,"assign keeps twelve"); eq(#w.crew,9,"nine reserves again")
    -- Losing the base returns its manager and posted staff to the reserve.
    local rival="M7"
    assert(C.groups[rival],"rival group exists")
    local manager=w.bases[i].head
    assert(S.change(w,i,rival,manager.uid,"Dispute"))
    assert(w.bases[i].owner==rival and not w.bases[i].staff)
    eq(#w.crew,12,"all twelve back in reserve"); eq(M.budget(w).count,12,"loss keeps twelve")
    local ok,msg=M.hire(w,offerRow(S.identity(w,"Civilian")))
    eq(ok,false,"no thirteenth hire after loss"); eq(msg,"Your crew is full.","loss refusal")
    eq(M.budget(w).reserves,12,"twelve idle"); eq(M.budget(w).wages,96,"twelve wages")
    assert(S.valid(w),"campaign still valid after loss")
    -- Legacy saves have no b.staff table at all: only the manager is counted.
    local legacy=world(2005)
    local l=1
    local lb=take(legacy,l)
    local lm=recruit(legacy,"Legacy Manager")
    assert(M.assign(legacy,lm.uid,l))
    lb.staff=nil
    local b=M.budget(legacy)
    eq(b.count,1,"legacy: manager only"); eq(b.wages,8,"legacy: one wage")
    for _=1,11 do assert(M.hire(legacy,offerRow(S.identity(legacy,"Civilian")))) end
    local lok,lmsg=M.hire(legacy,offerRow(S.identity(legacy,"Civilian")))
    eq(lok,false,"legacy: thirteenth refused"); eq(lmsg,"Your crew is full.","legacy refusal")
    eq(M.budget(legacy).count,12,"legacy: twelve")
    assert(S.valid(legacy),"legacy still valid")
end)

test("A fallen posted recruit stops costing a place and a wage",function()
    local w=world(2006)
    local i=3
    clear(w,i)
    local p1=recruit(w,"Nina Ellis")
    local p2=recruit(w,"Omar Reyes")
    local p3=recruit(w,"Pia Laurent")
    w.families[crew].funds=M.deployCost(w,i)
    assert(M.deploy(w,p1.uid,i))
    advance(w,cfg.staffDelay)
    local base=w.bases[i]
    assert(base.owner==crew and #base.staff==2)
    eq(M.budget(w).count,3,"manager + two posted")
    local victim=base.staff[1]
    local survivor=base.staff[2]
    M.dead(w,victim.uid)
    assert(victim.fallen,"victim marked fallen")
    eq(#base.staff,1,"dead recruit removed from posted staff"); eq(base.staff[1].uid,survivor.uid,"survivor still posted")
    local budget=M.budget(w)
    eq(budget.count,2,"manager + one posted"); eq(budget.wages,16,"two wages")
    -- The freed place can be hired again, up to the limit.
    local accepted=0
    for _=1,20 do
        if M.hire(w,offerRow(S.identity(w,"Civilian"))) then accepted+=1 end
    end
    eq(accepted,10,"ten places free again"); eq(M.budget(w).count,12,"full again")
    eq(#M.list(w)+#base.staff,12,"roster count matches budget")
    assert(S.valid(w),"campaign still valid")
end)

test("A travelling team wiped out releases the secured site and the crew places",function()
    local w=world(2007)
    local i=3
    clear(w,i)
    local team={recruit(w,"Nina Ellis"),recruit(w,"Omar Reyes"),(recruit(w,"Pia Laurent"))}
    w.families[crew].funds=M.deployCost(w,i)
    assert(M.deploy(w,team[1].uid,i))
    local base=w.bases[i]
    assert(base.owner=="Vacant" and base.staffDue and #base.staff==3)
    for _,p in ipairs(team) do M.dead(w,p.uid) end
    assert(base.owner=="Vacant" and base.vacantUntil,"site stays secured")
    assert(base.staff==nil and base.staffDue==nil,"travelling team cleared")
    eq(M.budget(w).count,0,"no wage for a wiped-out team")
    -- The site can be staffed again by a fresh team.
    for n=1,3 do recruit(w,"Fresh "..n) end
    w.families[crew].funds=M.deployCost(w,i)
    local first=M.reserves(w)[1]
    assert(M.deploy(w,first.uid,i))
    advance(w,cfg.staffDelay)
    base=w.bases[i]
    assert(base.owner==crew and #base.staff==2)
    eq(M.budget(w).count,3,"fresh team on payroll")
    assert(S.valid(w),"campaign still valid")
end)

print("PASS",passed,"crew quota tests: posted and travelling staff fill the roster, arrival never exceeds twelve")
