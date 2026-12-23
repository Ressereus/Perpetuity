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

test("A secured site never fills itself, even after many days and calendar jumps",function()
    local w=world(101)
    S.update(w,0,pos.x,pos.y,1000)
    local b=clear(w)
    local wins=w.families[crew].wins
    S.update(w,10*86400,pos.x,pos.y,1000+10*86400)
    assert(w.world>=10*86400 and w.bases[siteIndex]==b)
    assert(b.owner=="Vacant" and #S.land(w,crew)==0 and w.takes==0 and w.pending==0 and w.banked==0)
    assert(w.families[crew].wins==wins and S.valid(w))
    -- A pending handoff stored by an older version is not granted for free either.
    local old=world(102)
    local ob=clear(old)
    ob.vacantUntil=old.world+86400
    S.update(old,86401,pos.x,pos.y)
    assert(ob.owner=="Vacant" and old.takes==0 and #S.land(old,crew)==0 and S.valid(old))
end)

test("Deployment needs a reserve recruit and enough crew reserves",function()
    local w=world(103)
    clear(w)
    local ok,why=M.deploy(w,nil,siteIndex)
    assert(not ok and why:find("No staff in reserve",1,true))
    local p=recruit(w,"Nina Ellis")
    local cost=M.deployCost(w,siteIndex)
    assert(cost==math.floor(pos.rate*15/50)*50)
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("Short by",1,true))
    local f=w.families[crew]
    f.funds=cost-1
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("Short by $1",1,true))
    assert(w.bases[siteIndex].owner=="Vacant" and f.funds==cost-1 and saved(w)==1 and w.takes==0)
    f.funds=cost
    local wins=f.wins
    ok,why=M.deploy(w,p.uid,siteIndex)
    local b=w.bases[siteIndex]
    assert(ok and b.owner==crew and b.head.uid==p.uid and not b.vacantUntil and b.paidAt==w.t and b.since==w.t)
    assert(f.funds==0 and f.change==-cost and f.reason=="Staff deployment")
    assert(w.takes==1 and f.wins==wins+1 and saved(w)==0)
    assert(M.find(w,p.uid)==b.head and select(2,M.find(w,p.uid))==siteIndex)
    assert(M.rate(w,siteIndex)>=pos.rate and S.valid(w))
    assert(w.feed[1].who=="Crew" and w.feed[1].text:find("Nina Ellis",1,true) and w.feed[1].text:find("deployed",1,true))
    local arrival
    for _,e in ipairs(w.news) do if e.who=="Crew arrival" then arrival=e break end end
    assert(arrival and arrival.text:find("taken charge",1,true))
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("not waiting for staff",1,true) and f.funds==0 and w.takes==1)
    local packed=Mail.storage(w)
    assert(S.valid(packed))
    Mail.restore(packed)
    Mail.init(packed)
    assert(S.valid(packed) and packed.bases[siteIndex].owner==crew and packed.bases[siteIndex].head.uid==p.uid)
    assert(M.find(packed,p.uid)==packed.bases[siteIndex].head and #M.list(packed)==1)
end)

test("Only a secured site takes staff and the active bodyguard is excluded",function()
    local w=world(104)
    local p=recruit(w)
    w.families[crew].funds=5000
    local ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("not waiting for staff",1,true) and w.families[crew].funds==5000)
    clear(w)
    S.guard={active=function() return p.uid end}
    assert(#M.reserves(w)==0)
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("Dismiss this bodyguard",1,true) and w.families[crew].funds==5000)
    S.guard=nil
    assert(#M.reserves(w)==1)
    S.stillHere=function(id) return id==p.uid end
    ok,why=M.deploy(w,p.uid,siteIndex)
    assert(not ok and why:find("leave the scene",1,true) and w.families[crew].funds==5000)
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
    assert(ok and w.families[crew].funds==5000-M.deployCost(w,siteIndex) and w.bases[siteIndex].owner==crew)
end)

test("Staff orders quote, cycle and commit atomically with rollback on a failed save",function()
    local w=world(105)
    clear(w)
    local p1=recruit(w,"First Reserve")
    local p2=recruit(w,"Second Reserve")
    local cost=M.deployCost(w,siteIndex)
    local f=w.families[crew]
    f.funds=cost+100
    local rt={}
    local dist=function() return "1.2 km" end
    local q=assert(orders.staffQuote(w,S,C,siteIndex))
    assert(q.kind=="staff" and q.i==siteIndex and q.cost==cost and q.uid==p1.uid)
    local v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.order.kind=="staff" and v.primary=="Send staff" and v.back=="Cancel")
    assert(v.order.site==pos and v.order.distance=="1.2 km" and v.order.price==cost and v.order.funds==cost+100)
    assert(v.order.staff.uid==p1.uid and v.order.count==2 and v.order.index==1 and not v.order.message)
    orders.cycle(q,w,S,C,1)
    assert(q.uid==p2.uid)
    v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.order.staff.uid==p2.uid and v.order.index==2)
    orders.cycle(q,w,S,C,1)
    assert(q.uid==p1.uid and q.error==nil)
    orders.cycle(q,w,S,C,-1)
    assert(q.uid==p2.uid)
    orders.cycle(q,w,S,C,-1)
    assert(q.uid==p1.uid)
    -- Insufficient reserves refuse the order without touching the roster.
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
    assert(table.find(labels,p1.name) and not table.find(labels,p2.name))
    assert(table.find(paragraphs,"The recruit leaves your reserve and takes charge. Left / Right changes the recruit."))
    -- A save failure rolls back the balance, the base and the recruit.
    local ui={raidOrder=q}
    local calls,allow=0,false
    local function save()
        calls+=1
        assert(w.bases[siteIndex].owner==crew and f.funds==100 and w.takes==1 and saved(w)==1 and S.valid(w))
        return allow
    end
    assert(not orders.commit(ui,w,S,C,rt,save))
    assert(calls==1 and ui.raidOrder==q and q.error:find("Could not save",1,true))
    assert(w.bases[siteIndex].owner=="Vacant" and w.bases[siteIndex].vacantUntil and f.funds==cost+100)
    assert(f.change==nil and f.reason==nil and w.takes==0 and saved(w)==2 and S.valid(w))
    v={}
    orders.view(v,q,w,S,C,rt,dist)
    assert(v.primary=="Send staff" and v.order.message:find("Could not save",1,true))
    allow=true
    assert(orders.commit(ui,w,S,C,rt,save))
    assert(calls==2 and not ui.raidOrder and w.bases[siteIndex].owner==crew and w.bases[siteIndex].head.uid==p1.uid)
    assert(f.funds==100 and w.takes==1 and saved(w)==1 and S.valid(w))
    assert(not orders.staffQuote(w,S,C,siteIndex))
    -- The second recruit is still available for the next cleared site.
    local other=if siteIndex==1 then 2 else 1
    clear(w,other)
    local nextQuote=assert(orders.staffQuote(w,S,C,other))
    assert(nextQuote.uid==p2.uid and nextQuote.cost==M.deployCost(w,other))
end)
print("PASS",passed,"staffing tests: cleared sites wait for a paid reserve recruit")
