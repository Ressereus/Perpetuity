-- Standalone Luau CLI. Pure Bases view model checks; never touches a game save.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.fronts=false
cfg.wars=false
cfg.encounters=false
cfg.firstText=1e9
local S=require("../src/sim")(C,cfg)
local M=assert(S.crew)
local Fronts=require("../src/fronts")
local B=require("../src/basesview")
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
local function actionsOf(row)
    local out={}
    for _,a in ipairs(row.actions) do table.insert(out,a.id..":"..a.label) end
    return table.concat(out,",")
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
    -- M.hire stores its own person record; return the live roster entry.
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
-- Canonical deep snapshot used to prove that projecting never writes to w.
local function snapshot(value,seen)
    local kind=type(value)
    if kind~="table" then
        if kind=="string" then return "s:"..string.format("%q",value) end
        return kind..":"..tostring(value)
    end
    seen=seen or {}
    if seen[value] then return "<cycle>" end
    seen[value]=true
    local keys={}
    for k in pairs(value) do table.insert(keys,k) end
    table.sort(keys,function(a,b)
        local ta,tb=type(a),type(b)
        if ta~=tb then return ta<tb end
        return a<b
    end)
    local parts={"{"}
    for _,k in ipairs(keys) do
        table.insert(parts,tostring(k).."="..snapshot(value[k],seen)..";")
    end
    table.insert(parts,"}")
    seen[value]=nil
    return table.concat(parts)
end
local function ids(rows)
    local out={}
    for _,r in ipairs(rows) do table.insert(out,r.id) end
    return out
end

test("Statuses follow the exact precedence, labels, tones and priorities",function()
    local w=world(1001)
    local i=1
    local b=take(w,i)
    local function check(site,key,label,priority,tone)
        local st=assert(B.status(w,S,C,site),"missing status for "..site)
        eq(st.key,key,"key"); eq(st.label,label,"label"); eq(st.priority,priority,"priority"); eq(st.tone,tone,"tone")
    end
    check(i,"operating","Operating",8,"mint")
    assert(M.home(w,i))
    check(i,"home","Home",7,"mint")
    w.plan={site=i}
    check(i,"raid_due","Raid due",2,"red")
    w.war={site=i}
    check(i,"under_raid","Under raid",1,"red")
    w.war=nil
    check(i,"raid_due","Raid due",2,"red")
    w.plan=nil
    check(i,"home","Home",7,"mint")
    w.claim={site=i,uid=b.head.uid}
    check(i,"claim_pending","Claim pending",3,"lilac")
    w.claim.tasks="1/3"
    check(i,"objectives","Objectives",3,"gold")
    w.claim=nil
    check(i,"home","Home",7,"mint")
    b.head.due=w.world+100
    check(i,"vacant","Vacant",6,"gold")
    b.head.due=nil
    check(i,"home","Home",7,"mint")

    -- Secured site waiting for staff, then the same site with a team en route.
    local j=2
    local bj=clear(w,j)
    check(j,"staff_needed","Staff needed",4,"gold")
    w.plan={site=j}
    check(j,"raid_due","Raid due",2,"red")
    w.war={site=j}
    check(j,"under_raid","Under raid",1,"red")
    w.war=nil
    check(j,"raid_due","Raid due",2,"red")
    w.plan=nil
    check(j,"staff_needed","Staff needed",4,"gold")
    bj.staffDue=w.world+3600
    bj.staff={}
    check(j,"staff_en_route","Staff en route",5,"blue")
    w.claim={site=j,uid=bj.head.uid}
    check(j,"claim_pending","Claim pending",3,"lilac")
    w.claim.tasks="0/2"
    check(j,"objectives","Objectives",3,"gold")
    w.claim=nil
    check(j,"staff_en_route","Staff en route",5,"blue")
    bj.staffDue=nil
    bj.staff=nil
    check(j,"staff_needed","Staff needed",4,"gold")

    -- Objectives come from b.tasks too, even without w.claim.
    local k=3
    w.bases[k].tasks="1/3"
    check(k,"objectives","Objectives",3,"gold")
    w.bases[k].tasks=nil
    -- Fallback for an existing non-owned site outside the project scope.
    check(k,"operating","Operating",8,"mint")
    eq(B.status(w,S,C,999),nil,"invalid site status")
    eq(B.base(w,S,C,Fronts,999),nil,"invalid site row")
    -- Callers get a fresh status table, not the shared catalogue.
    local st=assert(B.status(w,S,C,i))
    st.key,st.label,st.priority,st.tone="mutated","Mutated",99,"black"
    check(i,"home","Home",7,"mint")
end)

test("An owned Home with a Manager exposes Trust, bonus, defense and protection",function()
    local w=world(1002)
    local i=3
    local site=C.sites[i]
    local b=take(w,i)
    w.fronts.stock[i]=4321
    local p=recruit(w,"Nina Ellis")
    p.trait="Resourceful"
    assert(M.assign(w,p.uid,i))
    assert(b.head==p and p.originCrew)
    p.trust,p.trustProgress,p.wins,p.hurtAt=3,1,1,nil
    assert(M.home(w,i))
    local outlook={Resourceful="Favors income"}
    local row=assert(B.base(w,S,C,Fronts,i,{outlook=outlook,distance=function(k) return "D"..k end}))
    eq(row.id,i,"id"); eq(row.name,site.label,"name"); eq(row.storefront,site.storefront,"storefront"); eq(row.distance,"D"..i,"distance")
    eq(row.status,"Home","status"); eq(row.statusKey,"home","statusKey"); eq(row.priority,7,"priority"); eq(row.tone,"mint","tone")
    assert(row.owned and row.home and row.protected and not row.secured and not row.enRoute)
    local role,money,points=M.role(p)
    eq(role,"Resourceful","role"); eq(money,17,"money"); eq(points,2,"points")
    eq(row.baseRate,site.rate,"baseRate"); eq(row.rate,site.rate+17,"rate"); eq(row.rate,M.rate(w,i),"rate vs M.rate"); eq(row.incomeBonus,17,"incomeBonus")
    eq(M.defense(w,i),6,"M.defense role+protected"); eq(M.personal(w,p,true),1,"personal"); eq(row.defense,7,"row.defense")
    eq(row.stock,4321,"stock"); eq(row.stockCap,Fronts.baseCap(site),"stockCap")
    local m=row.manager
    eq(m.role,"Manager","manager.role"); eq(m.name,p.name,"manager.name"); eq(m.trait,"Resourceful","manager.trait"); eq(m.outlook,"Favors income","manager.outlook")
    eq(m.trust,3,"trust"); eq(m.trustMax,5,"trustMax"); eq(m.trustProgress,1,"trustProgress"); eq(m.trustNext,2,"trustNext home")
    eq(m.wage,M.budget(w).wage,"manager.wage"); eq(m.wage,8,"wage value"); eq(m.income,17,"manager.income"); eq(m.defense,7,"manager.defense")
    eq(#row.posted,0,"posted empty"); eq(#row.enRouteStaff,0,"enRouteStaff empty"); eq(row.etaSeconds,nil,"etaSeconds"); eq(row.etaMinutes,nil,"etaMinutes"); eq(row.vacancy,nil,"vacancy")
    eq(row.homeBlock,M.homeBlock(w,i),"homeBlock"); eq(row.homeBlock,"Already home.","homeBlock home")
    eq(row.homeWait,M.homeWait(w),"homeWait"); eq(row.homeWait,"24h 00m","homeWait value")
    eq(actionsOf(row),"gps:GPS site,history:Site history,manage:Assign Crew","actions home")

    -- Same Manager away from Home: one-cycle Trust growth and no protected bonus.
    local j=1
    take(w,j)
    local q=recruit(w,"Cautious Manager")
    q.trait="Cautious"
    assert(M.assign(w,q.uid,j))
    q.trust,q.trustProgress,q.wins,q.hurtAt=2,0,0,nil
    local r=assert(B.base(w,S,C,Fronts,j,{outlook=outlook}))
    assert(r.owned and not r.home and not r.protected and r.manager.role=="Manager")
    eq(r.manager.trust,2,"away trust"); eq(r.manager.trustProgress,0,"away progress"); eq(r.manager.trustNext,4,"away trustNext")
    eq(r.manager.outlook,nil,"unknown trait outlook")
    eq(r.incomeBonus,11,"Cautious bonus"); eq(r.defense,5,"Cautious defense no protection"); eq(r.manager.defense,5,"manager defense"); eq(r.manager.income,11,"manager income")
    -- The Home handoff wait blocks moving Home for another day.
    eq(r.homeBlock,M.homeBlock(w,j),"homeBlock while waiting"); eq(r.homeBlock,"Home can move in 24h 00m.","homeBlock wait text")
    eq(r.homeWait,"24h 00m","away homeWait")
    eq(actionsOf(r),"gps:GPS site,history:Site history,manage:Assign Crew","actions while Home waits")
    -- Once the wait is over the same owned site offers Move Home here.
    w.world=w.homeMoveAt
    local ready=assert(B.base(w,S,C,Fronts,j,{outlook=outlook}))
    eq(ready.homeWait,nil,"homeWait after handoff"); eq(ready.homeBlock,nil,"homeBlock after handoff")
    eq(actionsOf(ready),"gps:GPS site,history:Site history,manage:Assign Crew,home:Move Home here","actions Move Home here")
    eq(ready.manager.trustNext,4,"away trustNext still per cycle")
end)

test("A local Foreman costs no wage or quota, brings no income bonus and adds only personal defense",function()
    local w=world(1003)
    local i=2
    local site=C.sites[i]
    local b=take(w,i)
    local head=b.head
    assert(head and not head.originCrew and not head.due and not head.fallen)
    head.trait="Loyal"; head.wins=2; head.hurtAt=nil; head.trust=nil; head.trustProgress=nil
    local row=assert(B.base(w,S,C,Fronts,i,{outlook={Loyal="Strengthens defenses"}}))
    eq(row.statusKey,"operating","statusKey"); eq(row.status,"Operating","status"); eq(row.priority,8,"priority"); eq(row.tone,"mint","tone")
    assert(row.owned and not row.home and not row.protected and not row.secured and not row.enRoute)
    local m=row.manager
    eq(m.role,"Foreman","role"); eq(m.name,head.name,"name"); eq(m.trait,"Loyal","trait"); eq(m.outlook,"Strengthens defenses","outlook")
    eq(m.trust,nil,"trust"); eq(m.trustProgress,nil,"trustProgress"); eq(m.trustNext,nil,"trustNext"); eq(m.trustMax,5,"trustMax")
    eq(m.wage,0,"wage"); eq(m.income,0,"income"); eq(m.defense,row.defense,"defense")
    eq(row.baseRate,site.rate,"baseRate"); eq(row.rate,site.rate,"rate"); eq(row.rate,M.rate(w,i),"rate M"); eq(row.incomeBonus,0,"bonus")
    eq(M.defense(w,i),0,"M.defense no role"); eq(M.personal(w,head,true),6,"personal Loyal defending"); eq(row.defense,6,"row defense")
    eq(row.stock,0,"stock default"); eq(row.stockCap,Fronts.baseCap(site),"stockCap")
    local budget=M.budget(w)
    eq(budget.count,0,"foreman off payroll"); eq(budget.wages,0,"no wage"); eq(#M.list(w),0,"off M.list")
    eq(#row.posted,0,"posted"); eq(#row.enRouteStaff,0,"enRouteStaff"); eq(row.vacancy,nil,"vacancy")
    eq(row.homeBlock,nil,"homeBlock"); eq(row.homeWait,nil,"homeWait")
    eq(actionsOf(row),"gps:GPS site,history:Site history,manage:Assign Crew,home:Set as Home","actions")
    -- A due head on an owned site is a vacant post, not a foreman.
    head.due=w.world+100
    local vacant=assert(B.base(w,S,C,Fronts,i))
    eq(vacant.statusKey,"vacant","vacant statusKey"); eq(vacant.manager.role,"Vacant","vacant role"); eq(vacant.manager.name,nil,"vacant name")
    eq(vacant.manager.wage,0,"vacant wage"); eq(vacant.manager.income,0,"vacant income"); eq(vacant.manager.defense,0,"vacant defense")
    eq(vacant.manager.trust,nil,"vacant trust"); eq(vacant.manager.trustMax,nil,"vacant trustMax")
    eq(vacant.defense,0,"vacant row defense"); eq(vacant.incomeBonus,0,"vacant bonus"); eq(vacant.rate,site.rate,"vacant rate base")
    eq(vacant.tone,"gold","vacant tone"); eq(vacant.priority,6,"vacant priority")
    eq(actionsOf(vacant),"gps:GPS site,history:Site history,manage:Assign Crew,home:Set as Home","vacant actions")
    head.due=nil
    head.fallen=true
    local fallen=assert(B.base(w,S,C,Fronts,i))
    eq(fallen.manager.role,"Vacant","fallen head is not a foreman")
    eq(fallen.manager.wage,0,"fallen head wage")
    head.fallen=nil
end)

test("Posted staff earn a wage but never add income or defense",function()
    local w=world(1004)
    local i=1
    local site=C.sites[i]
    local b=take(w,i)
    local p=recruit(w,"Nina Ellis")
    p.trait="Cautious"; p.trust=1; p.wins=0; p.hurtAt=nil; p.trustProgress=nil
    assert(M.assign(w,p.uid,i))
    local s1=recruit(w,"Omar Reyes")
    local s2=recruit(w,"Pia Laurent")
    s1.trait="Bold"; s2.trait="Resourceful"; s1.trust=2
    -- Move the two recruits from reserve to the owned base, as after arrival.
    for n=#w.crew,1,-1 do
        local q=w.crew[n]
        if q.uid==s1.uid or q.uid==s2.uid then table.remove(w.crew,n) end
    end
    b.staff={s1,s2}
    eq(#w.crew,0,"reserve empty")
    local budget=M.budget(w)
    eq(budget.count,3,"budget counts manager + 2 posted"); eq(budget.wages,24,"budget wages"); eq(budget.reserves,0,"reserves idle count")
    local row=assert(B.base(w,S,C,Fronts,i))
    eq(row.statusKey,"operating","statusKey"); eq(row.owned,true,"owned")
    local m=row.manager
    eq(m.role,"Manager","manager role"); eq(m.wage,8,"manager wage"); eq(m.income,10,"manager income"); eq(m.defense,4,"manager defense")
    eq(row.baseRate,site.rate,"baseRate"); eq(row.rate,site.rate+10,"rate"); eq(row.incomeBonus,10,"incomeBonus"); eq(row.defense,4,"defense")
    eq(row.defense,M.defense(w,i)+M.personal(w,b.head,true),"defense formula")
    eq(#row.posted,2,"posted count")
    for k,src in ipairs({s1,s2}) do
        local r=row.posted[k]
        eq(r.uid,src.uid,"posted uid"); eq(r.name,src.name,"posted name"); eq(r.trait,src.trait,"posted trait")
        eq(r.wage,budget.wage,"posted wage"); eq(r.wage,8,"wage value"); eq(r.income,0,"posted income"); eq(r.defense,0,"posted defense")
        eq(r.trust,nil,"posted entries carry no trust")
    end
    eq(#row.enRouteStaff,0,"no en route staff"); eq(row.etaSeconds,nil,"eta nil"); eq(row.etaMinutes,nil,"eta minutes nil")
    local proj=B.project(w,S,C,Fronts)
    eq(proj.count,1,"project count"); eq(proj.rows[1].id,i,"row id")
    local sum=proj.summary
    eq(sum.held,1,"held"); eq(sum.secured,0,"secured"); eq(sum.enRoute,0,"enRoute"); eq(sum.total,1,"total")
    eq(sum.gross,budget.gross,"gross"); eq(sum.wages,budget.wages,"wages"); eq(sum.net,budget.net,"net"); eq(sum.fees,budget.fees,"fees"); eq(sum.next,budget.next,"next")
    eq(sum.wage,budget.wage,"wage"); eq(sum.signing,budget.signing,"signing"); eq(sum.reserveCount,budget.reserves,"reserveCount")
    eq(sum.funds,w.families[crew].funds,"funds"); eq(sum.funds,700,"initial funds")
    assert(sum.reserves==nil,"budget head count is exposed only as reserveCount")
    -- Staff do not change the manager's rate or defense: only the wage bill grows.
    eq(sum.gross,site.rate+10,"gross only manager bonus"); eq(sum.wages,24,"wages include posted staff")
end)

test("A team en route lists its people, roles, ETA and no acquired income",function()
    local w=world(1005)
    local i=3
    local site=C.sites[i]
    local b=clear(w,i)
    local team={recruit(w,"Nina Ellis"),recruit(w,"Omar Reyes"),recruit(w,"Pia Laurent")}
    local cost=M.deployCost(w,i)
    eq(cost,4950,"deploy cost"); eq(M.staffNeed(i),3,"need")
    w.families[crew].funds=cost+77
    local ok=assert(M.deploy(w,team[1].uid,i))
    -- M.deploy stores a cloned base table in w.bases[i].
    b=w.bases[i]
    assert(ok and b.owner=="Vacant" and b.staffDue==w.world+cfg.staffDelay and #b.staff==3)
    eq(#w.crew,0,"reserve emptied")
    w.world=900
    local budget=M.budget(w)
    eq(budget.count,0,"en route not on payroll"); eq(budget.wages,0,"no wages before arrival"); eq(budget.gross,0,"no gross"); eq(budget.reserves,0,"no idle")
    local row=assert(B.base(w,S,C,Fronts,i))
    eq(row.statusKey,"staff_en_route","statusKey"); eq(row.status,"Staff en route","status"); eq(row.priority,5,"priority"); eq(row.tone,"blue","tone")
    eq(row.owned,false,"owned"); eq(row.secured,false,"secured"); eq(row.enRoute,true,"enRoute"); eq(row.home,false,"home"); eq(row.protected,false,"protected")
    eq(row.baseRate,site.rate,"baseRate"); eq(row.rate,0,"rate"); eq(row.incomeBonus,0,"bonus"); eq(row.defense,0,"defense")
    eq(row.manager.role,"None","manager role"); eq(row.manager.name,nil,"manager name"); eq(row.manager.wage,0,"manager wage"); eq(row.manager.income,0,"manager income"); eq(row.manager.defense,0,"manager defense")
    eq(row.manager.trust,nil,"manager trust"); eq(row.manager.trustNext,nil,"manager trustNext")
    eq(#row.posted,0,"posted empty while en route")
    eq(#row.enRouteStaff,3,"enRouteStaff count")
    local roles={"Manager","Staff","Staff"}
    for k,src in ipairs(b.staff) do
        local r=row.enRouteStaff[k]
        eq(r.uid,src.uid,"uid"); eq(r.name,src.name,"name"); eq(r.trait,src.trait,"trait"); eq(r.trust,src.trust,"trust")
        eq(r.wage,budget.wage,"wage"); eq(r.wage,8,"wage value"); eq(r.first,k==1,"first"); eq(r.futureRole,roles[k],"futureRole")
    end
    eq(row.enRouteStaff[1].name,"Nina Ellis","first name"); eq(row.enRouteStaff[2].name,"Omar Reyes","second name"); eq(row.enRouteStaff[3].name,"Pia Laurent","third name")
    eq(row.enRouteStaff[1].futureRole,"Manager","first futureRole"); eq(row.enRouteStaff[2].futureRole,"Staff","second futureRole"); eq(row.enRouteStaff[3].futureRole,"Staff","third futureRole")
    eq(row.etaSeconds,2700,"etaSeconds"); eq(row.etaMinutes,45,"etaMinutes")
    eq(row.vacancy,nil,"vacancy nil"); eq(row.homeBlock,nil,"homeBlock nil"); eq(row.homeWait,nil,"homeWait nil")
    eq(actionsOf(row),"gps:GPS site,history:Site history","actions en route")
    w.world=3600
    local at=assert(B.base(w,S,C,Fronts,i))
    eq(at.etaSeconds,0,"eta clamp zero"); eq(at.etaMinutes,0,"eta minutes zero")
    w.world=5000
    local late=assert(B.base(w,S,C,Fronts,i))
    eq(late.etaSeconds,0,"eta clamp late"); eq(late.etaMinutes,0,"eta minutes late")
    w.world=900
    local proj=B.project(w,S,C,Fronts)
    eq(proj.count,1,"project count"); eq(proj.summary.held,0,"held"); eq(proj.summary.secured,0,"secured"); eq(proj.summary.enRoute,1,"summary enRoute"); eq(proj.summary.total,1,"total")
    eq(proj.summary.wages,0,"summary wages"); eq(proj.summary.funds,77,"summary funds money after paying the team"); eq(proj.summary.reserveCount,0,"summary reserveCount")
    -- After the hour the same row becomes an owned base with posted staff.
    advance(w,cfg.staffDelay)
    assert(b.owner==crew and b.staffDue==nil and b.head.uid==team[1].uid and #b.staff==2)
    local arrived=assert(B.base(w,S,C,Fronts,i))
    eq(arrived.statusKey,"operating","arrived statusKey"); eq(arrived.owned,true,"arrived owned"); eq(arrived.enRoute,false,"arrived enRoute flag"); eq(arrived.secured,false,"arrived secured")
    eq(arrived.manager.role,"Manager","arrived manager role"); eq(arrived.manager.wage,8,"arrived manager wage")
    eq(#arrived.enRouteStaff,0,"arrived enRouteStaff empty"); eq(arrived.etaSeconds,nil,"arrived eta nil"); eq(arrived.etaMinutes,nil,"arrived eta minutes nil")
    eq(#arrived.posted,2,"arrived posted count")
    eq(arrived.posted[1].uid,team[2].uid,"posted first"); eq(arrived.posted[2].uid,team[3].uid,"posted second")
    eq(arrived.posted[1].wage,8,"posted wage"); eq(arrived.posted[1].income,0,"posted income"); eq(arrived.posted[1].defense,0,"posted defense")
    local _,bonus=M.role(team[1])
    eq(arrived.incomeBonus,bonus,"arrived manager bonus"); eq(arrived.rate,site.rate+bonus,"arrived rate")
    local after=M.budget(w)
    eq(after.count,3,"arrived payroll count"); eq(after.wages,24,"arrived wages")
end)

test("A secured site exposes its staffing plan, funds and only Send staff",function()
    local w=world(1006)
    local i=1
    local site=C.sites[i]
    clear(w,i)
    recruit(w,"Reserve One")
    recruit(w,"Reserve Two")
    w.families[crew].funds=1234
    eq(M.staffNeed(i),2,"need"); eq(M.deployEach(i),1400,"each"); eq(M.deployCost(w,i),2800,"total")
    local row=assert(B.base(w,S,C,Fronts,i,{distance=function() return "1.2 km" end}))
    eq(row.statusKey,"staff_needed","statusKey"); eq(row.status,"Staff needed","status"); eq(row.priority,4,"priority"); eq(row.tone,"gold","tone")
    eq(row.distance,"1.2 km","distance")
    eq(row.owned,false,"owned"); eq(row.secured,true,"secured"); eq(row.enRoute,false,"enRoute"); eq(row.home,false,"home"); eq(row.protected,false,"protected")
    eq(row.baseRate,site.rate,"baseRate"); eq(row.rate,0,"rate"); eq(row.incomeBonus,0,"bonus"); eq(row.defense,0,"defense")
    eq(row.manager.role,"None","manager role"); eq(row.manager.name,nil,"name"); eq(row.manager.wage,0,"wage"); eq(row.manager.income,0,"income"); eq(row.manager.defense,0,"defense")
    eq(#row.posted,0,"posted empty"); eq(#row.enRouteStaff,0,"enRouteStaff empty"); eq(row.etaSeconds,nil,"eta nil"); eq(row.etaMinutes,nil,"eta minutes nil")
    assert(row.vacancy,"vacancy present")
    eq(row.vacancy.need,2,"vacancy.need"); eq(row.vacancy.each,1400,"vacancy.each"); eq(row.vacancy.total,2800,"vacancy.total"); eq(row.vacancy.available,2,"vacancy.available"); eq(row.vacancy.funds,1234,"vacancy.funds")
    eq(#M.reserves(w),2,"reserves count"); eq(w.families[crew].funds,1234,"funds are money")
    eq(row.homeBlock,nil,"homeBlock nil"); eq(row.homeWait,nil,"homeWait nil")
    eq(actionsOf(row),"gps:GPS site,history:Site history,send_staff:Send staff","actions secured")
    local proj=B.project(w,S,C,Fronts)
    eq(proj.count,1,"project count"); eq(proj.summary.held,0,"held"); eq(proj.summary.secured,1,"secured"); eq(proj.summary.enRoute,0,"enRoute"); eq(proj.summary.total,1,"total")
    local budget=M.budget(w)
    eq(proj.summary.gross,budget.gross,"gross"); eq(proj.summary.wages,budget.wages,"wages"); eq(proj.summary.net,budget.net,"net"); eq(proj.summary.fees,budget.fees,"fees"); eq(proj.summary.next,budget.next,"next"); eq(proj.summary.reserveCount,budget.reserves,"reserveCount"); eq(proj.summary.wage,budget.wage,"wage"); eq(proj.summary.signing,budget.signing,"signing")
    eq(proj.summary.reserveCount,2,"two reserves counted"); eq(proj.summary.wages,16,"two idle wages"); eq(proj.summary.funds,1234,"summary funds")
end)

test("Project sorts by priority, rate descending, name then id, and matches M.budget",function()
    local w=world(1007)
    -- Owned: 1 Home, 7 under raid, 8 raid due, 3 and 18 vacant heads, the rest operating.
    for _,i in ipairs({1,2,3,4,5,6,7,8,9,18,20}) do take(w,i) end
    assert(M.home(w,1))
    -- Secured waiting: 13 and 15. En route: 16 with a paid team.
    clear(w,13); clear(w,15); clear(w,16)
    local team={recruit(w,"Alpha One"),recruit(w,"Beta Two"),recruit(w,"Gamma Three")}
    local cost=M.deployCost(w,16)
    w.families[crew].funds=cost+123
    assert(M.deploy(w,team[1].uid,16))
    -- Takeovers in progress: objectives on 10 and 11, claim pending on 12.
    w.bases[10].tasks="1/3"
    w.bases[11].tasks="2/4"
    w.claim={site=12,uid=w.bases[12].head.uid}
    -- Raid states and vacant heads.
    w.war={site=7}
    w.plan={site=8}
    w.bases[3].head.due=w.world+500
    w.bases[18].head.due=w.world+500

    local distanceCalls=0
    local opts={outlook={},distance=function(i) distanceCalls+=1 return i end}
    local proj=B.project(w,S,C,Fronts,opts)
    local expected={7,8,10,11,12,15,13,16,3,18,1,5,6,20,9,4,2}
    eq(table.concat(ids(proj.rows),","),table.concat(expected,","),"sorted ids")
    eq(proj.count,17,"count"); eq(proj.count,#proj.rows,"count equals #rows")
    eq(distanceCalls,17,"distance called once per row")
    local keys={"under_raid","raid_due","objectives","objectives","claim_pending","staff_needed","staff_needed","staff_en_route","vacant","vacant","home","operating","operating","operating","operating","operating","operating"}
    for k,row in ipairs(proj.rows) do
        eq(row.id,expected[k],"row "..k.." id")
        eq(row.statusKey,keys[k],"row "..k.." statusKey")
        eq(row.priority,assert(B.status(w,S,C,row.id)).priority,"row "..k.." priority")
        if k>1 then
            local prev=proj.rows[k-1]
            assert(prev.priority<=row.priority,"priorities ascending")
            if prev.priority==row.priority then
                assert(prev.rate>=row.rate,"rates descending inside a priority")
                if prev.rate==row.rate then
                    assert(prev.name<=row.name,"names ascending inside a priority and rate")
                    if prev.name==row.name then assert(prev.id<row.id,"ids ascending on a full tie") end
                end
            end
        end
    end
    -- Same-rate tie: Fishing Shacks (20) sorts before Saber Shipping Facility (9) by name.
    eq(proj.rows[14].id,20,"name tie first"); eq(proj.rows[15].id,9,"name tie second")
    eq(proj.rows[14].rate,100,"tie rate"); eq(proj.rows[15].rate,100,"tie rate second")
    -- Non-owned rows never advertise acquired income; owned rows do.
    for _,row in ipairs(proj.rows) do
        if row.owned then
            eq(row.rate,M.rate(w,row.id),"owned rate "..row.id)
            eq(row.baseRate,C.sites[row.id].rate,"owned baseRate "..row.id)
        else
            eq(row.rate,0,"non-owned rate "..row.id); eq(row.incomeBonus,0,"non-owned bonus "..row.id); eq(row.defense,0,"non-owned defense "..row.id)
        end
    end
    eq(proj.rows[1].id,7,"under raid first"); eq(proj.rows[2].id,8,"raid due second")
    local budget=M.budget(w)
    local sum=proj.summary
    eq(sum.held,11,"held"); eq(sum.secured,2,"secured"); eq(sum.enRoute,1,"enRoute"); eq(sum.total,17,"total")
    eq(sum.gross,budget.gross,"gross"); eq(sum.wages,budget.wages,"wages"); eq(sum.net,budget.net,"net"); eq(sum.fees,budget.fees,"fees"); eq(sum.next,budget.next,"next")
    eq(sum.reserveCount,budget.reserves,"reserveCount"); eq(sum.wage,budget.wage,"wage"); eq(sum.signing,budget.signing,"signing")
    eq(sum.funds,w.families[crew].funds,"funds"); eq(sum.funds,123,"funds are money after deployment")
    eq(sum.reserveCount,0,"no reserve heads"); eq(sum.gross,1090,"owned gross"); eq(sum.wages,0,"no paid head or posted staff yet"); eq(sum.fees,150,"three signing fees")
    -- A rival site that is merely known stays out of the Bases projection.
    S.discover(w,19)
    local again=B.project(w,S,C,Fronts,opts)
    eq(again.count,17,"known rival not listed")
    for _,row in ipairs(again.rows) do assert(row.id~=19,"rival 19 leaked") end
    -- Full tie on priority, rate and name falls back to the id ascending.
    local C2=table.clone(C)
    C2.sites=table.clone(C.sites)
    C2.sites[9]=table.clone(C.sites[9]); C2.sites[9].label="Twin Site"
    C2.sites[20]=table.clone(C.sites[20]); C2.sites[20].label="Twin Site"
    local tied=B.project(w,S,C2,Fronts,opts)
    local first,second
    for k,row in ipairs(tied.rows) do
        if row.name=="Twin Site" then
            if not first then first=k elseif not second then second=k end
        end
    end
    assert(first and second,"both twin rows present")
    eq(tied.rows[first].id,9,"id tie first"); eq(tied.rows[second].id,20,"id tie second")
    eq(tied.count,17,"clone count")
end)

test("The view never mutates the campaign, the options or missing fronts state",function()
    local w=world(1008)
    take(w,1)
    local p=recruit(w,"Nina Ellis")
    assert(M.assign(w,p.uid,1))
    w.fronts.stock[1]=250
    local opts={outlook={Resourceful="Favors income"},distance=function(i) return "D"..i end}
    local before,optsBefore=snapshot(w),snapshot(opts)
    local proj=B.project(w,S,C,Fronts,opts)
    assert(proj.count>=1,"rows built")
    local row=assert(B.base(w,S,C,Fronts,1,opts))
    eq(row.stock,250,"stock read")
    B.status(w,S,C,1)
    eq(snapshot(w),before,"campaign mutated by project/base/status")
    eq(snapshot(opts),optsBefore,"opts mutated")
    -- Missing fronts state stays missing: no F.ensure/F.stock side effect.
    w.fronts=nil
    local noFronts=snapshot(w)
    local bare=assert(B.base(w,S,C,Fronts,1,opts))
    eq(bare.stock,0,"stock without fronts"); eq(bare.stockCap,Fronts.baseCap(C.sites[1]),"stockCap without fronts")
    local proj2=B.project(w,S,C,Fronts,opts)
    assert(proj2.count>=1,"rows without fronts")
    eq(snapshot(w),noFronts,"campaign mutated without fronts")
    assert(w.fronts==nil,"F.ensure created w.fronts")
    w.fronts={}
    local emptyFronts=snapshot(w)
    local emptyRow=assert(B.base(w,S,C,Fronts,1,opts))
    eq(emptyRow.stock,0,"stock without stock table")
    B.project(w,S,C,Fronts,opts)
    assert(w.fronts.stock==nil,"F.ensure created w.fronts.stock")
    eq(snapshot(w),emptyFronts,"campaign mutated with empty fronts")
    -- Budget is evaluated once per project and once for a standalone B.base.
    local original=M.budget
    local budgetCalls=0
    M.budget=function(...)
        budgetCalls+=1
        return original(...)
    end
    local ok,err=pcall(function()
        B.project(w,S,C,Fronts,opts)
        eq(budgetCalls,1,"M.budget calls per project")
        B.base(w,S,C,Fronts,1,opts)
        eq(budgetCalls,2,"M.budget calls after one B.base")
    end)
    M.budget=original
    assert(ok,tostring(err))
end)

test("Missing heads and malformed entries stay pure and readable",function()
    local w=world(1009)
    local i=1
    take(w,i)
    local cand=S.identity(w,"Civilian")
    w.bases[i].head=nil
    w.fronts.stock[i]=77
    local opts={outlook={Resourceful="Favors income"},distance=function(k) return "D"..k end}
    local before=snapshot(w)
    local row=assert(B.base(w,S,C,Fronts,i,opts))
    assert(row.owned,"owned row with a missing head")
    eq(row.manager.role,"Vacant","missing head reads as a vacant post")
    eq(row.manager.name,nil,"vacant name"); eq(row.manager.wage,0,"vacant wage"); eq(row.manager.income,0,"vacant income"); eq(row.manager.defense,0,"vacant defense")
    eq(row.rate,row.baseRate,"missing head keeps the base rate"); eq(row.rate,M.rate(w,i),"missing head rate matches M.rate")
    eq(row.incomeBonus,0,"missing head no bonus"); eq(row.defense,0,"missing head no defense")
    eq(row.stock,77,"stock still read"); eq(#row.posted,0,"no posted"); eq(#row.enRouteStaff,0,"no en route")
    eq(actionsOf(row),"gps:GPS site,history:Site history,manage:Assign Crew,home:Set as Home","actions headless owned")
    local proj=B.project(w,S,C,Fronts,opts)
    eq(proj.count,1,"project includes the headless owned base"); eq(proj.rows[1].id,i,"row id"); eq(proj.summary.held,1,"held counts owned")
    local budget=M.budget(w)
    eq(budget.count,0,"no manager wage for a missing head"); eq(budget.gross,C.sites[i].rate,"base rate only on payroll")
    eq(proj.summary.wages,budget.wages,"summary wages"); eq(proj.summary.gross,budget.gross,"summary gross"); eq(proj.summary.net,budget.net,"summary net")
    eq(snapshot(w),before,"campaign untouched with a missing head")
    local rowDef={uid=cand.uid,name=cand.name,owner="Civilian",role="Local",status="Met"}
    local preview,why=M.offer(w,rowDef)
    assert(preview and why==nil,"offer preview works beside a headless base")
    eq(snapshot(w),before,"offer preview untouched")
    -- A non-table head is read like a missing one.
    w.bases[i].head="broken"
    before=snapshot(w)
    local oddHead=assert(B.base(w,S,C,Fronts,i,opts))
    eq(oddHead.manager.role,"Vacant","malformed head reads as a vacant post")
    eq(oddHead.rate,oddHead.baseRate,"malformed head keeps the base rate")
    eq(oddHead.defense,0,"malformed head adds no defense")
    eq(M.budget(w).count,0,"malformed head is not on payroll")
    assert(M.offer(w,rowDef),"offer preview tolerates a malformed head")
    eq(snapshot(w),before,"campaign untouched with a malformed head")
    -- A malformed staff list is read as empty by the view and the crew helpers.
    w.bases[i].staff="broken"
    before=snapshot(w)
    local bad=assert(B.base(w,S,C,Fronts,i,opts))
    eq(#bad.posted,0,"malformed staff not listed as posted"); eq(#bad.enRouteStaff,0,"malformed staff not travelling")
    eq(bad.manager.role,"Vacant","missing head still vacant")
    eq(B.project(w,S,C,Fronts,opts).count,1,"project tolerates malformed staff")
    local malformedBudget=M.budget(w)
    eq(malformedBudget.count,0,"budget ignores malformed staff"); eq(malformedBudget.wages,0,"no wage for malformed staff")
    assert(M.offer(w,rowDef),"offer preview tolerates malformed staff")
    eq(snapshot(w),before,"campaign untouched with malformed staff")
    -- Missing fronts, families and base slots are treated as absent, not written.
    local w2=world(1010)
    take(w2,1)
    w2.fronts="broken"
    w2.families=nil
    local row2=assert(B.base(w2,S,C,Fronts,1,opts))
    eq(row2.stock,0,"non-table fronts read as empty"); eq(row2.stockCap,Fronts.baseCap(C.sites[1]),"cap still computed")
    local proj2=B.project(w2,S,C,Fronts,opts)
    eq(proj2.summary.funds,0,"missing families funds read as zero"); eq(proj2.count,1,"project without families")
    eq(w2.fronts,"broken","malformed fronts left alone")
    local w3=world(1011)
    take(w3,2)
    local c3=S.identity(w3,"Civilian")
    w3.bases[2]=true
    eq(B.status(w3,S,C,2),nil,"malformed base slot has no status"); eq(B.base(w3,S,C,Fronts,2),nil,"malformed base slot has no row")
    local proj3=B.project(w3,S,C,Fronts)
    eq(proj3.count,0,"malformed base slot is not projected"); eq(proj3.summary.total,0,"no total for malformed base")
    eq(M.budget(w3).count,0,"malformed base slot is not on payroll")
    assert(M.offer(w3,{uid=c3.uid,name=c3.name,owner="Civilian",role="Local",status="Met"}),"offer preview tolerates a malformed base slot")
    -- A false tasks marker is not a takeover: the rival site stays out of scope.
    local w4=world(1012)
    local rival=1
    assert(w4.bases[rival].owner~=C.player and w4.bases[rival].owner~="Vacant","site 1 starts rival-owned")
    w4.bases[rival].tasks=false
    eq(assert(B.status(w4,S,C,rival)).key,"operating","false tasks is not objectives")
    eq(B.project(w4,S,C,Fronts).count,0,"rival with false tasks not listed")
end)

test("Vacancy availability mirrors M.reserves for bodyguards and fallen recruits",function()
    local w=world(1013)
    local i=1
    clear(w,i)
    local p1=recruit(w,"Reserve One")
    local p2=recruit(w,"Reserve Two")
    local p3=recruit(w,"Reserve Three")
    w.families[crew].funds=4321
    S.guard={active=function() return p1.uid end}
    local ok,err=pcall(function()
        eq(#M.reserves(w),2,"active bodyguard excluded from reserves")
        local row=assert(B.base(w,S,C,Fronts,i))
        assert(row.vacancy,"vacancy present")
        eq(row.vacancy.available,2,"vacancy excludes the active bodyguard"); eq(row.vacancy.available,#M.reserves(w),"vacancy matches M.reserves")
        eq(row.vacancy.funds,4321,"vacancy funds are money")
        local proj=B.project(w,S,C,Fronts)
        eq(proj.summary.reserveCount,M.budget(w).reserves,"reserveCount follows the payroll budget")
        eq(proj.summary.reserveCount,3,"budget still counts the bodyguard's place")
        -- A fallen recruit is gone from both the reserves and the budget.
        M.dead(w,p2.uid)
        eq(#M.reserves(w),1,"fallen recruit excluded")
        eq(assert(B.base(w,S,C,Fronts,i)).vacancy.available,1,"vacancy excludes the fallen recruit")
        eq(M.budget(w).reserves,2,"budget counts bodyguard and survivor")
        eq(B.project(w,S,C,Fronts).summary.reserveCount,2,"summary reserveCount follows budget after a death")
        S.guard=nil
        eq(assert(B.base(w,S,C,Fronts,i)).vacancy.available,2,"dismissed bodyguard is back in the reserves")
        eq(#M.reserves(w),2,"reserves after dismissal")
        eq(B.project(w,S,C,Fronts).summary.reserveCount,2,"summary reserveCount after dismissal")
    end)
    S.guard=nil
    assert(ok,tostring(err))
end)

print("PASS",passed,"basesview tests: pure Bases projection, statuses, rows, actions, sorting, summary and malformed state")
