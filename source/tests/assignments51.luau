-- Synthetic campaign only. Exercise the actual Team keyboard/controller path.
local Systems,C,settings=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Team=require("../src/team")
local S=Systems(C,settings)
local w=S.new(518)
-- Fixture: these sites are already staffed before the assignment tests start.
local function own(w,i)
    assert(S.change(w,i,C.player,w.bases[i].head.uid,"Dispute"))
    local b=w.bases[i]
    b.owner,b.vacantUntil=C.player,nil
    b.head=S.newMember(w,C.player)
    b.paidAt,b.since=w.t,w.t
    S.city.track(w,i)
end
local journal={introductions=function() return {} end}
local t=Team.open(w,S,C,journal)
local function press(dx,dy,enter)
    return Team.input(t,w,S,C,journal,dx,dy,enter==true)
end
local function view()
    local v={}
    Team.view(v,t,w,S,C,journal)
    return v
end
local function selected(site)
    local v=view()
    local row=assert(t.rows[t.at],"missing assignment")
    assert(row.site==site and row.id==site,"selection moved to a different property")
    local shown=assert(v.team.rows[t.at-v.team.first+1],"selected property outside the viewport")
    assert(shown.active and shown.label==C.sites[site].label)
    assert(v.team.site==site and v.team.sites[site]==C.sites[site],"wrong location on the locator")
    assert(#v.team.owned==#t.rows and table.find(v.team.owned,site),"pins were limited to visible rows")
    for _,n in ipairs(v.team.owned) do
        assert(w.bases[n].owner==C.player and not C.sites[n].retired)
    end
    return v
end
local function pick(site)
    view()
    for n,row in ipairs(t.rows) do
        if row.site~=site then continue end
        local step=if t.at<n then 1 else -1
        for _=1,math.abs(t.at-n) do press(0,step) end
        return selected(site)
    end
    error("missing property "..site)
end
local function order(expected)
    view()
    local sites={}
    for k,r in ipairs(t.rows) do sites[k]=r.site end
    assert(table.concat(sites,",")==expected,"expected "..expected..", got "..table.concat(sites,","))
end
local function manage(site)
    pick(site)
    local previous=w.hq
    press(0,0,true)
    local v=view()
    assert(t.manage==site and v.team.manage==C.sites[site].label and w.hq==previous)
    return v
end

-- Start from Recruit. An empty tab must never commit a Home change.
press(1,0) press(1,0) press(0,0,true)
assert(t.tab==3 and #t.rows==0 and not view().primary)
assert(not press(0,0,true) and not w.hq)
for _,i in ipairs({2,3,4,5,7,8,10,11,16}) do
    own(w,i)
end
view()
assert(manage(4).primary and t.rows[t.at].kind=="Home")
assert(not S.crew.homeBlock(w,4) and press(0,0,true))
assert(w.hq==4 and selected(4).team.held and S.crew.homeBlock(w,4))
pick(8)
assert(S.crew.homeBlock(w,8) and not S.crew.home(w,8) and w.hq==4)
w.world=w.homeMoveAt

-- The low earners need attention first. Site 16 (June) precedes 5 (Kamar)
-- at $125 even though their catalogue ids are in the opposite order.
w.war={site=2,attacker="M7",ends=w.t+60}
w.plan={site=10,attacker="S4S",at=w.world+7200}
w.bases[7].head.due=w.world+14400
w.seq+=1
order("2,10,7,4,16,5,8,11,3")
selected(8)
for _,raid in ipairs({2,10}) do
    assert(not manage(raid).primary and t.rows[t.at].kind=="Home")
    assert(S.crew.homeBlock(w,raid) and not S.crew.home(w,raid) and w.hq==4)
    assert(Team.back(t))
    selected(raid)
end
assert(pick(7).team.foreman=="Vacant")

-- A manager raises the selected operation above both $125 sites. This
-- catches sorting on base income and losing focus when refreshing the list.
pick(11)
local head=w.bases[11].head
head.originCrew="Civilian" head.trait="Resourceful" head.trust=1
w.seq+=1
assert(S.crew.rate(w,11)==130)
order("2,10,7,4,11,16,5,8,3")
selected(11)

-- Pull the last row to the top and back while the pane stays open.
pick(3)
w.war.site=3 w.seq+=1
order("3,10,7,4,11,16,5,8,2")
selected(3)
w.war=nil w.plan=nil w.bases[7].head.due=nil w.seq+=1
order("4,11,16,5,8,3,7,10,2")
selected(3)
assert(not S.crew.homeBlock(w,3) and S.crew.home(w,3))
assert(w.hq==3 and selected(3).team.held and S.crew.homeBlock(w,3))
order("3,11,16,5,8,4,7,10,2")
pick(4)
assert(S.crew.homeBlock(w,4) and not S.crew.home(w,4) and w.hq==3)
print("PASS assignment urgency, effective income, label ties, selection, Home moves and cooldown")

-- Only someone in reserve can take a post. The manager and original
-- foreman should trade places without losing the selected operation.
local p=S.identity(w,"Civilian")
assert(S.crew.hire(w,{uid=p.uid,name="Nina Ellis",owner="Civilian",role="Local",status="Met",site=0,t=0}))
local before=w.bases[4].head.uid
S.guard={active=function() return p.uid end}
manage(4)
assert(#t.rows==1 and t.rows[1].kind=="Home","active guard was offered a post")
assert(Team.back(t))
S.guard=nil
local assign=manage(4)
assert(assign.primary=="Assign" and assign.team.compare and t.rows[t.at].id==p.uid)
assert(press(0,0,true) and w.bases[4].head.uid==p.uid)
selected(4)
local recall=manage(4)
assert(recall.primary=="Recall" and recall.team.compare)
assert(press(0,0,true) and w.bases[4].head.uid==before)
selected(4)
local person,post=S.crew.find(w,p.uid)
assert(person and post==0 and w.hq==3)
print("PASS manage choices, active bodyguard exclusion, staffing, recall and foreman restoration")

-- The roster shows automatic foremen without assigning them a crew slot.
t=Team.open(w,S,C,journal)
local hired=#S.crew.list(w)
local seen=0
for _,r in ipairs(t.rows) do
    if r.localStaff then
        seen+=1
        assert(not S.crew.find(w,r.id))
    end
end
assert(seen>0 and #t.rows==hired+seen and view().team.budget.count==hired)
for n,r in ipairs(t.rows) do
    if r.id~=before then continue end
    for _=2,n do press(0,1) end
    local staff=view()
    assert(staff.primary=="View site" and staff.team.localSite==C.sites[4].label)
    local seq=w.seq
    assert(not press(0,0,true))
    local page=selected(4).team
    assert(page.position=="Foreman" and page.rows[page.at-page.first+1].position=="Foreman")
    assert(not t.posting and not t.manage and w.seq==seq and w.bases[4].head.uid==before)
    assert(not S.crew.assign(w,before,3) and #S.crew.list(w)==hired)
    break
end
assert(t.tab==3)
print("PASS foremen visible in Roster, jump to site, no payroll or transfer access")
