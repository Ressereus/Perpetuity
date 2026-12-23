local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
cfg.fronts=false -- Clean-payout crew payroll suite; dirty base income is covered by fronts.luau.
local S=require("../src/sim")(C,cfg)
local M=assert(S.crew)
local Mail=require("../src/mail")
local Journal=require("../src/history")
local Connections=require("../src/connections")
local w=S.new(919)
w.news={}
w.offerAt=1e8
local active={}
local memory=Connections(C,S,w,active)
local observed={}
S.stillHere=function(id) return observed[id] end
local journal=Journal.new({get=function() end})
S.onCrew=function(p,i,action)
    local role=if action=="Released" then "Former crew" elseif i>0 then "Foreman" else "Reserve"
    local state=if action=="Released" then "Departed" elseif i>0 then "Promoted" else "Met"
    assert(journal:record({uid=p.uid,name=p.name,owner=C.player,role=role,site=i,status=state,t=math.floor(w.t)}))
end
local function person(name)
    local p=S.identity(w,"Civilian")
    return {uid=p.uid,name=name or p.name,owner="Civilian",role="Local",status="Met",site=0,t=0}
end
local function take(s,world,i)
    local uid=world.bases[i].head.uid
    assert(s.change(world,i,C.player,uid,"Dispute"))
    local b=world.bases[i]
    b.owner,b.vacantUntil=C.player,nil
    b.head=s.newMember(world,C.player)
    b.paidAt,b.since=world.t,world.t
    s.city.track(world,i)
    return b
end
local function owns(i) return take(S,w,i) end
local function dupes()
    local seen={}
    local function check(p)
        assert(not seen[p.uid],p.name)
        seen[p.uid]=true
    end
    for _,b in ipairs(w.bases) do
        check(b.head)
        assert(not b.next,"unexpected backup officer")
        for _,p in ipairs(b.vets or {}) do check(p) end
    end
    for _,p in ipairs(w.crew or {}) do check(p) end
    for _,p in ipairs(w.displaced or {}) do check(p) end
end

-- Meet a named local through the real journal. Repeated previews are read-only.
local r=person("Gwen Ramos")
r.uid=4294967296+93832
assert(journal:record(r))
r=journal:page("Civilian",1,1)[1]
local rng,serial=w.rng,w.serial
for _=1,10 do
    local preview=assert(M.offer(w,r))
    assert(preview.name==r.name and preview.uid==r.uid)
    assert(w.rng==rng and w.serial==serial and not w.crew)
end
for key,values in pairs({name={"Stranger","Club dancer"},owner={"Animal","Crew"},role={"Police officer"},
    status={"Dead","Wounded","Seen"},waiting={"Down"}}) do
    for _,v in ipairs(values) do
        local denied=table.clone(r)
        denied[key]=v
        assert(not M.hire(w,denied))
    end
end
S.localSurvivor(w,r,C.sites[1].x,C.sites[1].y)
assert(w.locals and M.hire(w,r) and not w.locals)
assert(not M.hire(w,r) and #M.list(w)==1)
local localHire=M.find(w,r.uid)
assert(localHire.name==r.name and localHire.trust==1)
assert(journal:page("Gang",1,1)[1].uid==r.uid)
assert(not M.home(w,1) and not M.assign(w,r.uid,1))

-- A real reunion qualifies a rival member. No targeting a boss or live actor.
local i=3
local b=w.bases[i]
local function meet(p)
    memory.peace(p)
    return {uid=p.uid,owner=b.owner,role="Member",status="Met",name=p.name}
end
assert(not M.hire(w,meet(b.head)))
local a=S.identity(w,b.owner)
S.contact(w,i,a)
assert(not M.hire(w,{uid=a.uid,owner=b.owner,role="Member",status="Met",name=a.name}))
a.tier=1
a.escaped=2
a.wins=2
S.survived(a,i)
local row=meet(a)
assert(M.offer(w,row).trust==1)
assert(memory.peace(a))
assert(active[a.uid] and M.offer(w,row).trust==2)
observed[a.uid]=true
assert(not M.hire(w,row))
observed[a.uid]=nil
w.event={friend=a.uid}
assert(not M.hire(w,row))
w.event=nil
w.job={uid=a.uid}
assert(not M.hire(w,row))
w.job=nil
w.claim={site=i}
assert(not M.hire(w,row))
w.claim=nil
local trait=a.trait
assert(M.hire(w,row))
assert(M.find(w,a.uid)==a and a.trait==trait and a.wins==2 and a.trust==2)
assert(not active[a.uid] and not a.tier and not S.roster(w,i,a.uid) and not S.peaceful(a.uid))
assert(not M.hire(w,row))
local former=S.identity(w,b.owner)
S.displace(w,i,former,b.owner)
local displaced=w.displaced[1]
assert(M.hire(w,meet(displaced)) and not w.displaced)
assert(M.find(w,former.uid)==displaced and not displaced.family)
dupes()

-- Home, appointments, boosted payouts, remote defense, and a transfer.
local one,two=owns(1),owns(2)
local h1,h2=one.head,two.head
assert(M.home(w,1) and w.hq==1 and M.defense(w,1)==4)
assert(M.rate(w,1)==C.sites[1].rate and M.defense(w,3)==0)
observed[h1.uid]=true
assert(not M.assign(w,r.uid,1))
observed[h1.uid]=nil
assert(M.assign(w,r.uid,1) and one.head==localHire)
assert(not M.assign(w,r.uid,1) and not M.hire(w,r))
assert(S.city.timeline(w,1)[1].uid==r.uid)
assert(S.city.timeline(w,1)[2].uid==h1.uid)
local _,money,defense=M.role(localHire)
assert(M.rate(w,1)==C.sites[1].rate+money and M.defense(w,1)==defense+4)
local income=M.rate(w,1)+M.rate(w,2)
assert(select(2,S.land(w,C.player))==income)
local firstBudget=M.budget(w)
assert(firstBudget.gross==income and firstBudget.wages==24 and firstBudget.fees==150)
S.update(w,cfg.payEvery,0,0)
assert(w.pending==math.max(0,income-24-150) and w.pending==firstBudget.next)
assert(localHire.trust==1 and localHire.trustProgress==2)
assert(M.rate(w,1)==C.sites[1].rate+money and M.defense(w,1)==defense+4)
assert(M.assign(w,a.uid,2))
M.paid(w,2,3)
assert(a.trust==2 and a.trustProgress==3)
w.plan={site=2}
assert(not M.assign(w,r.uid,2) and not M.recall(w,2) and not M.home(w,2))
w.plan=nil
w.war={site=1}
assert(not M.assign(w,r.uid,2) and not M.recall(w,1) and not M.home(w,2))
w.war=nil
assert(one.head==localHire and two.head==a)
assert(M.assign(w,r.uid,2) and one.head==h1 and two.head==localHire)
assert(select(2,M.find(w,a.uid))==0)
assert(localHire.trustProgress==2 and a.trustProgress==3)
M.paid(w,2,1)
assert(localHire.trust==1 and localHire.trustProgress==3)
assert(M.recall(w,2) and two.head==h2)
assert(not M.recall(w,2))
M.paid(w,2,10)
assert(localHire.trustProgress==3 and a.trustProgress==3)
assert(M.assign(w,r.uid,2))
M.paid(w,2,1)
assert(localHire.trust==2 and localHire.trustProgress==nil)
assert(M.rate(w,2)==C.sites[2].rate+money+1 and M.defense(w,2)==defense+1)
M.paid(w,2,9)
assert(localHire.trust==4 and localHire.trustProgress==1)
assert(M.assign(w,r.uid,1))
assert(localHire.trustProgress==1 and a.trustProgress==3)
dupes()

-- Compact snapshots and campaign changes must not copy or revive anyone.
for _=#M.list(w)+1,M.limit do assert(M.hire(w,person())) end
assert(not M.hire(w,person()))
assert(not M.release(w,r.uid))
observed[displaced.uid]=true
assert(not M.release(w,displaced.uid))
observed[displaced.uid]=nil
assert(M.release(w,displaced.uid))
local released=journal:page("Gang",1,1)[1]
assert(released.status=="Departed" and released.uid==displaced.uid and not M.hire(w,released))
assert(not M.find(w,displaced.uid) and not w.displaced)
assert(M.hire(w,person()))
for k=4,#w.bases do
    for _=1,4 do S.contact(w,k,S.identity(w,w.bases[k].owner)) end
end
local saved=Mail.storage(w)
assert(saved.memory18)
local function nodes(t)
    local n=1
    for _,v in pairs(t) do n+=if type(v)=="table" then nodes(v) else 1 end
    return n
end
assert(nodes(saved)<1024)
Mail.restore(saved)
w=saved
assert(S.valid(w))
assert(#M.list(w)==M.limit and w.hq==1)
localHire=M.find(w,r.uid)
assert(w.bases[1].head.uid==r.uid and localHire.trust==4 and localHire.trustProgress==1)
assert(M.find(w,a.uid).trust==2 and M.find(w,a.uid).trustProgress==3)
M.paid(w,1,1)
assert(localHire.trust==4 and localHire.trustProgress==3)
M.paid(w,1,1)
assert(localHire.trust==5 and localHire.trustProgress==nil)
M.paid(w,1,100)
assert(localHire.trust==5 and localHire.trustProgress==nil)
assert(M.find(w,a.uid).wins==2 and M.find(w,a.uid).originCrew==b.owner)
dupes()
assert(S.change(w,1,b.owner,r.uid,"Dispute"))
assert(not w.hq and select(2,M.find(w,r.uid))==0)
M.dead(w,r.uid)
assert(not M.find(w,r.uid))
assert(M.assign(w,a.uid,2))
M.paid(w,2,1)
assert(M.find(w,a.uid).trust==3 and M.find(w,a.uid).trustProgress==nil)
M.dead(w,a.uid)
assert(not M.find(w,a.uid) and M.rate(w,2)==C.sites[2].rate)
assert(S.change(w,2,b.owner,a.uid,"Dispute"))
assert(#M.list(w)==M.limit-2)
dupes()
print("PASS crew recruitment, transfers, income, trust, history, compact saves, loss and death")

-- A manager at a regular operation can change a remote result for some
-- seeds but can never overturn an explicit win or loss in a live raid.
local sim=require("../src/sim")(C,cfg)
local world=sim.new(1234)
take(sim,world,1)
local defender=world.bases[1].head
defender.trait="Bold"
local function raid(seed,managed,result)
    local state=table.clone(world)
    state.bases=table.clone(world.bases)
    local base=table.clone(world.bases[1])
    state.bases[1]=base
    base.head=table.clone(defender)
    state.families={}
    for name,f in pairs(world.families) do state.families[name]=table.clone(f) end
    state.relations={}
    state.feed={}
    if managed then
        base.head.originCrew=world.bases[3].owner
        base.head.trust=5
        assert(sim.crew.defense(state,1)==12)
    end
    state.rng=seed
    state.war={site=1,uid=base.head.uid,attacker=state.bases[3].owner,lost=0,defeated=0}
    return sim.resolve(state,result)
end
local changed=0
for seed=1,100 do
    local plain=raid(seed,false)
    local managed=raid(seed,true)
    if managed~=plain then
        assert(managed=="held")
        changed+=1
    end
    assert(raid(seed,true,true)=="taken" and raid(seed,true,false)=="held")
end
assert(changed>0)
print("PASS manager affected",changed,"of 100 off-screen raids and no live outcomes")

-- A crew member leaving must not change the operation's owner, manufacture
-- a victory or escape, or briefly put the defector back into reserve.
do
    w=S.new(117)
    memory=Connections(C,S,w,{})
    local changes=0
    S.onCrew=function() changes+=1 end
    local at=4
    local site=C.sites[at]
    local base=owns(at)
    local original=base.head
    assert(M.home(w,at))
    local function flag(p)
        memory.hurt(p,at)
        local link=w.links[1]
        assert(link.uid==p.uid and S.hostile(p.uid))
        link.leaveSite,link.leaveTrait,link.leaveModel=at,p.trait,C.groups.S4S.models[3]
        return link
    end
    local function move(link)
        local seq,actions=w.seq,changes
        local moved,to=M.defect(w,link)
        assert(moved and moved.uid==link.uid and moved.name==link.name and moved.trait==link.leaveTrait)
        assert(moved.look==link.leaveModel and moved.grudge>=1 and not moved.trust and not moved.originCrew)
        assert(moved.trustProgress==nil)
        assert(not moved.tier and not moved.escaped and moved.wins==0)
        assert(S.roster(w,to,moved.uid)==moved and not M.find(w,moved.uid))
        assert(w.bases[at].owner==C.player and w.hq==at and w.bases[to].owner~=C.player)
        assert(changes==actions and w.seq==seq+1 and w.feed[1].text:find(moved.name,1,true))
        assert(M.defect(w,link)==false and w.seq==seq+1)
        assert(S.valid(w))
        dupes()
        return moved,to
    end
    local manager=S.identity(w,"M7")
    local home=S.home(w,"M7",site.x,site.y)
    S.contact(w,home,manager)
    memory.peace(manager)
    assert(M.hire(w,{uid=manager.uid,name=manager.name,owner="M7",status="Met"}))
    assert(M.assign(w,manager.uid,at))
    M.paid(w,at,1)
    assert(manager.trustProgress==2)
    local link=flag(manager)
    observed[manager.uid]=true
    assert(M.defect(w,link)==nil)
    observed[manager.uid]=nil
    w.war={site=at}
    assert(M.defect(w,link)==nil and base.head==manager)
    w.war=nil
    local moved,to=move(link)
    assert(moved==manager and to==home and base.head==original and #M.list(w)==0)
    assert(S.city.timeline(w,at)[1].uid==original.uid)

    local resident=person("Rhea Jones")
    assert(M.hire(w,resident))
    local spare=M.find(w,resident.uid)
    link=flag(spare)
    link.leaveSite=0
    moved,to=move(link)
    assert(moved==spare and moved.recruited and #M.list(w)==0)
    for i,b in ipairs(w.bases) do
        if b.owner==C.player or b.vacantUntil then continue end
        local function distance(j) return (C.sites[j].x-site.x)^2+(C.sites[j].y-site.y)^2 end
        assert(distance(to)<=distance(i))
    end
    local _,reason=M.offer(w,resident)
    assert(reason=="They still hold a grudge.")

    local veteran=S.identity(w,C.player)
    S.contact(w,at,veteran)
    moved,to=move(flag(veteran))
    assert(moved==veteran and not S.roster(w,at,veteran.uid) and w.bases[to].owner==site.owner)
    local guest=S.identity(w,C.player)
    guest.name="Temporary member"
    flag(guest)
    w=Mail.storage(w) Mail.restore(w)
    memory=Connections(C,S,w,{})
    local serial=w.serial
    moved,to=move(w.links[1])
    assert(moved.uid==guest.uid and w.serial==serial and w.bases[to].owner==site.owner)
    assert(not w.displaced and #M.list(w)==0)
    local dead=S.identity(w,C.player)
    link=flag(dead)
    memory.death(dead,false,at)
    assert(M.defect(w,link)==false and not S.roster(w,to,dead.uid))
    print("PASS manager, reserve, veteran and temporary defection preserve identity, posts and history")

    -- A full receiving pool must never displace a different saved contact.
    local guard=S.identity(w,C.player)
    S.contact(w,at,guard)
    link=flag(guard)
    for _,i in ipairs(S.land(w,site.owner)) do
        while #(w.bases[i].vets or {})<8 do S.contact(w,i,S.identity(w,site.owner)) end
    end
    for _=1,18 do S.displace(w,at,S.identity(w,site.owner),site.owner) end
    local first=w.displaced[1]
    assert(M.defect(w,link)==nil and S.roster(w,at,guard.uid)==guard and #w.displaced==18)
    table.remove(w.displaced)
    moved,to=move(link)
    assert(w.displaced[1]==first and #w.displaced==18 and w.displaced[18]==moved)
    assert(moved.family==site.owner and not S.roster(w,at,guard.uid))
    print("PASS full family waits for safe overflow capacity and keeps existing contacts")
end
