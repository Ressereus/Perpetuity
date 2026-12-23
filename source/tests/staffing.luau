-- Standalone Luau CLI. Staffing of cleared sites never touches a game save.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.fronts=false
cfg.wars=false
cfg.encounters=false
cfg.firstText=1e9
local S=require("../src/sim")(C,cfg)
local M=S.crew
local orders=require("../src/orders")
local Mail=require("../src/mail")
local crew=C.player
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end
local siteIndex,pos
for i,site in ipairs(C.sites) do if site.label=="Illegal Sneaker Trade" then siteIndex,pos=i,site end end
local function world(seed)
    local w=S.new(seed)
    w.news={}
    w.options={alerts=false}
    w.offerAt=1e9
    return w
end
local function clear(w,i)
    i=i or siteIndex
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
    return p
end
local function saved(w) return w.crew and #w.crew or 0 end
local function advance(w,dt) S.update(w,dt,0,0) end

test("A secured site never fills itself, even after many days and calendar jumps",function()
    local w=world(101)
    S.update(w,0,0,0,1000)
    local b=clear(w)
    local wins=w.families[crew].wins
    S.update(w,10*86400,0,0,1000+10*86400)
    assert(w.world>=10*86400 and w.bases[siteIndex]==b)
    assert(b.owner=="Vacant" and #S.land(w,crew)==0 and w.takes==0 and w.pending==0 and w.banked==0)
    assert(w.families[crew].wins==wins and S.valid(w))
    -- A pending handoff stored by an older version is not granted for free either.
    local old=world(102)
    local ob=clear(old)
    ob.vacantUntil=old.world+86400
    S.update(old,86401,0,0)
    assert(ob.owner=="Vacant" and old.takes==0 and #S.land(old,crew)==0 and S.valid(old))
end)

test("The staff requirement scales from one to three people with site size",function()
    local byNeed={}
    for i,site in ipairs(C.sites) do
        if site.retired then continue end
        local need=M.staffNeed(i)
        local expected=if site.rate<=85 then 1 elseif site.rate<=105 then 2 else 3
        assert(need==expected,"wrong requirement for "..site.label)
        assert(M.deployEach(i)==math.floor(site.rate*15/50)*50)
        assert(M.deployCost({},i)==M.deployEach(i)*need)
        if not byNeed[need] then byNeed[need]=i end
    end
    assert(byNeed[1] and byNeed[2] and byNeed[3])
    for need=1,3 do
        local w=world(200+need)
        local i=byNeed[need]
        clear(w,i)
        local team={}
        for n=1,need-1 do team[n]=recruit(w,"Short "..n) end
        if need>1 then
            local ok,why=M.deploy(w,team[1].uid,i)
            assert(not ok and why:find("Need "..need.." staff in reserve ("..(need-1).." available)",1,true))
            assert(w.bases[i].owner=="Vacant" and not w.bases[i].staffDue and saved(w)==need-1)
        end
        table.insert(team,recruit(w,"Last "..need))
        w.families[crew].funds=M.deployCost(w,i)
        local ok,msg=M.deploy(w,team[1].uid,i)
        assert(ok and msg:find("dispatched",1,true))
        advance(w,cfg.staffDelay)
        local b=w.bases[i]
        assert(b.owner==crew and b.head.uid==team[1].uid and #(b.staff or {})==need-1 and w.takes==1)
        assert(saved(w)==0 and S.valid(w))
    end
end)

test("Deployment needs funds, arrives after one game hour and returns staff on loss",function()
    local w=world(210)
    local old=w.bases[siteIndex].owner
    clear(w)
    local ok,why=M.deploy(w,nil,siteIndex)
    assert(not ok and why:find("No staff in reserve",1,true))
    local team={recruit(w,"Nina Ellis"),recruit(w,"Omar Reyes"),recruit(w,"Pia Laurent")}
    local cost=M.deployCost(w,siteIndex)
    assert(M.staffNeed(siteIndex)==3 and M.deployEach(siteIndex)==1650 and cost==4950)
    local f=w.families[crew]
    f.funds=cost-1
    ok,why=M.deploy(w,team[1].uid,siteIndex)
    assert(not ok and why:find("Short by $1",1,true))
    assert(w.bases[siteIndex].owner=="Vacant" and not w.bases[siteIndex].staffDue and f.funds==cost-1 and saved(w)==3 and w.takes==0)
    f.funds=cost
    local wins,start=f.wins,w.world
    ok,why=M.deploy(w,team[2].uid,siteIndex)
    local b=w.bases[siteIndex]
    assert(ok and b.owner=="Vacant" and b.staffDue==start+cfg.staffDelay and #b.staff==3)
    assert(b.staff[1].uid==team[2].uid and b.staff[2].uid==team[3].uid and b.staff[3].uid==team[1].uid)
    assert(f.funds==0 and f.change==-cost and f.reason=="Staff deployment" and w.takes==0 and f.wins==wins)
    assert(saved(w)==0 and w.feed[1].who=="Crew" and w.feed[1].text:find("Omar Reyes and 2 more",1,true))
    assert(w.feed[1].text:find("Arrival in 1 game hour",1,true) and S.valid(w))
    f.funds=cost
    ok,why=M.deploy(w,team[1].uid,siteIndex)
    assert(not ok and why:find("already on their way",1,true) and f.funds==cost)
    f.funds=0
    advance(w,cfg.staffDelay-1)
    assert(b.owner=="Vacant" and w.takes==0 and #S.land(w,crew)==0 and w.pending==0)
    advance(w,1)
    assert(b.owner==crew and not b.vacantUntil and not b.staffDue and b.head.uid==team[2].uid and #b.staff==2)
    assert(b.staff[1].uid==team[3].uid and b.staff[2].uid==team[1].uid)
    assert(w.takes==1 and f.wins==wins+1 and S.valid(w))
    assert(M.find(w,team[2].uid)==b.head and select(2,M.find(w,team[2].uid))==siteIndex)
    local budget=M.budget(w)
    assert(budget.count==3 and budget.wages==24 and M.rate(w,siteIndex)>=pos.rate)
    local arrival
    for _,e in ipairs(w.news) do if e.who=="Crew arrival" then arrival=e break end end
    assert(arrival and arrival.text:find("taken charge",1,true))
    ok,why=M.deploy(w,team[1].uid,siteIndex)
    assert(not ok and why:find("not waiting for staff",1,true) and w.takes==1)
    local packed=Mail.storage(w)
    assert(S.valid(packed))
    Mail.restore(packed)
    Mail.init(packed)
    assert(S.valid(packed) and packed.bases[siteIndex].owner==crew and packed.bases[siteIndex].head.uid==team[2].uid)
    assert(#packed.bases[siteIndex].staff==2 and M.find(packed,team[2].uid)==packed.bases[siteIndex].head)
    assert(S.change(packed,siteIndex,old,packed.bases[siteIndex].head.uid))
    assert(packed.bases[siteIndex].owner==old and #packed.crew==3)
    for _,p in ipairs(packed.crew) do assert(p.uid==team[1].uid or p.uid==team[2].uid or p.uid==team[3].uid) end
end)

test("Only a secured site takes staff and the active bodyguard is excluded",function()
    local w=world(220)
    local other=if siteIndex==1 then 2 else 1
    local p=recruit(w,"Reserve One")
    w.families[crew].funds=9000
    local ok,why=M.deploy(w,p.uid,other)
    assert(not ok and why:find("not waiting for staff",1,true) and w.families[crew].funds==9000)
    clear(w)
    recruit(w,"Reserve Two") recruit(w,"Reserve Three")
    S.guard={active=function() return p.uid end}
    assert(#M.reserves(w)==2)
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("Dismiss this bodyguard",1,true) and w.families[crew].funds==9000)
    S.guard=nil
    assert(#M.reserves(w)==3)
    local second=M.reserves(w)[2]
    S.stillHere=function(id) return id==second.uid end
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("leave the scene",1,true) and w.families[crew].funds==9000)
    S.stillHere=nil
    w.claim={site=siteIndex}
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("Finish your current takeover",1,true))
    w.claim=nil
    w.war={site=siteIndex,attacker="M7",ends=w.t+30}
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("fighting here ends",1,true))
    w.war=nil
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(ok and w.families[crew].funds==9000-M.deployCost(w,siteIndex) and w.bases[siteIndex].owner=="Vacant")
    assert(w.bases[siteIndex].staffDue and #w.bases[siteIndex].staff==3 and saved(w)==0)
end)

test("Staff orders quote, cycle a team and commit atomically with rollback on a failed save",function()
    local w=world(230)
    clear(w)
    local p1=recruit(w,"First Reserve")
    local p2=recruit(w,"Second Reserve")
    local p3=recruit(w,"Third Reserve")
    local p4=recruit(w,"Fourth Reserve")
    local cost=M.deployCost(w,siteIndex)
    local f=w.families[crew]
    f.funds=cost+100
    local rt={}
    local dist=function() return "1.2 km" end
    local q=assert(orders.staffQuote(w,S,C,siteIndex))
    assert(q.kind=="staff" and q.i==siteIndex and q.cost==cost and q.need==3 and q.each==1650 and q.uid==p1.uid)
    local v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.order.kind=="staff" and v.primary=="Send staff" and v.back=="Cancel")
    assert(v.order.site==pos and v.order.distance=="1.2 km" and v.order.price==cost and v.order.funds==cost+100)
    assert(v.order.need==3 and v.order.count==4 and v.order.index==1 and #v.order.team==3 and not v.order.message)
    assert(v.order.team[1].uid==p1.uid and v.order.team[2].uid==p2.uid and v.order.team[3].uid==p3.uid)
    orders.cycle(q,w,S,C,1)
    assert(q.uid==p2.uid)
    v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.order.index==2 and v.order.team[1].uid==p2.uid and v.order.team[2].uid==p3.uid and v.order.team[3].uid==p4.uid)
    orders.cycle(q,w,S,C,1)
    assert(q.uid==p3.uid)
    orders.cycle(q,w,S,C,-1)
    assert(q.uid==p2.uid)
    orders.cycle(q,w,S,C,-1)
    assert(q.uid==p1.uid and q.error==nil)
    f.funds=0
    v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.order.message:find("Short by",1,true) and not v.primary)
    f.funds=cost+100
    v={}
    orders.view(v,q,w,S,C,rt,dist)
    -- Rendering uses the staff layout, not the raid layout.
    local labels,paragraphs={},{}
    local function noop() end
    local function label(text) table.insert(labels,text) end
    local function paragraph(text) table.insert(paragraphs,text) end
    local function face() return noop end
    orders.draw(v.order,noop,noop,noop,label,paragraph,face,noop,{Crew={1,1,1}},function() return function() return 10,20 end end,
        noop,noop,noop,noop,noop,noop,noop,noop,noop)
    assert(table.find(labels,"Send staff") and table.find(labels,"Secured   /   waiting for staff"))
    assert(table.find(labels,"Deployment (3 staff)") and table.find(labels,p1.name) and table.find(labels,p2.name) and table.find(labels,p3.name))
    assert(not table.find(labels,p4.name))
    assert(table.find(paragraphs,"The team leaves your reserve and takes charge after 1 game hour. Left / Right changes the starting recruit."))
    -- A save failure rolls back the balance, the base and the whole team.
    local ui={raidOrder=q}
    local calls,allow=0,false
    local function save()
        calls+=1
        local b=w.bases[siteIndex]
        assert(b.owner=="Vacant" and b.staffDue and #b.staff==3 and f.funds==100 and w.takes==0 and saved(w)==1 and S.valid(w))
        return allow
    end
    assert(not orders.commit(ui,w,S,C,rt,save))
    assert(calls==1 and ui.raidOrder==q and q.error:find("Could not save",1,true))
    assert(w.bases[siteIndex].owner=="Vacant" and w.bases[siteIndex].vacantUntil and not w.bases[siteIndex].staffDue and not w.bases[siteIndex].staff)
    assert(f.funds==cost+100 and f.change==nil and f.reason==nil and w.takes==0 and saved(w)==4 and S.valid(w))
    v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.primary=="Send staff" and v.order.message:find("Could not save",1,true))
    allow=true
    assert(orders.commit(ui,w,S,C,rt,save))
    assert(calls==2 and not ui.raidOrder and w.bases[siteIndex].owner=="Vacant" and w.bases[siteIndex].staffDue)
    assert(f.funds==100 and w.takes==0 and saved(w)==1 and S.valid(w))
    advance(w,cfg.staffDelay)
    local b=w.bases[siteIndex]
    assert(b.owner==crew and b.head.uid==p1.uid and #b.staff==2 and b.staff[1].uid==p2.uid and b.staff[2].uid==p3.uid)
    assert(f.funds==100 and w.takes==1 and saved(w)==1 and w.crew[1].uid==p4.uid and S.valid(w))
    assert(not orders.staffQuote(w,S,C,siteIndex))
    local other=if siteIndex==1 then 2 else 1
    clear(w,other)
    local nextQuote=assert(orders.staffQuote(w,S,C,other))
    assert(nextQuote.uid==p4.uid and nextQuote.cost==M.deployCost(w,other) and nextQuote.need==M.staffNeed(other))
end)
print("PASS",passed,"staffing tests: cleared sites wait for a paid reserve team of the required size")
