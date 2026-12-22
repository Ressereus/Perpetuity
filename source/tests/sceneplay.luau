-- Standalone Luau CLI. Exercise the real campaign, news and relationship
-- code with synthetic visitor actors. Reject any order outside that cast.
local scene=require("../src/sceneplay")
local campaign=require("../src/sim")
local C=require("../src/catalog")
local cfg=require("../src/config")
local connections=require("../src/connections")
local function visit(kind,manual)
    local S=campaign(C,cfg)
    local w=S.new(175)
    w.news={}
    w.options={alerts=true}
    local b=w.bases[1]
    local p=b.head
    p.grudge=2
    local mem=connections(C,S,w)
    local rt={me="player",x=20,y=0,z=0,notices={{title="Existing"}}}
    local e={site=1,owner=b.owner,name=p.name,person=p.uid,uid=p.uid,kind=kind}
    w.event=e
    local v={lead="lead",actors={},e=e}
    local c={S=S,C=C,w=w,rt=rt,NPC={LOADOUTS={POLICE_OFFICER=12}},people={memory=mem}}
    local f={c=c,v=v,rt=rt,w=w,actors={},mem=mem,person=p,orders=0,hpWrites=0}
    local function add(h,role,x)
        local row={h=h,p={x=x,y=0,z=0},kind=role,hp=200}
        row.identity=if role=="lead" then p else S.identity(w,if role=="contact" then "Civilian" else b.owner)
        f.actors[h]=row
        table.insert(v.actors,row)
        return row
    end
    f.lead=add("lead","lead",0)
    if kind=="Defection" then
        f.walker=add("walker","walker",-12)
        add("second","walker",-15)
    elseif kind~="Wounded" then
        f.contact=add("contact","contact",3.5)
        if kind=="Extortion" then f.walker=add("walker","walker",-5) end
    end
    local serial,rng,funds,owner=w.serial,w.rng,w.families[b.owner].funds,b.owner
    local function row(h)
        local a=f.actors[h]
        assert(a and not a.missing,"Unauthorized or missing actor "..tostring(h))
        return a
    end
    function c.exists(h)
        return h==rt.me or (f.actors[h] and not f.actors[h].missing) or false
    end
    function c.dead(h) return row(h).dead==true end
    function c.hit(h,a) return row(h).by==a end
    function c.inCombat(h) return row(h).against==rt.me end
    function c.pos(h)
        local a=row(h)
        if a.noPosition then return nil end
        return a.p.x,a.p.y,a.p.z
    end
    function c.notify(title,body,seconds)
        table.insert(rt.notices,{title=title,body=body,remaining=seconds})
    end
    function c.pressed(key,button)
        assert(key=="H" and button=="DPAD_LEFT")
        return f.press and not f.menu
    end
    function c.engage(a,h)
        assert(a==row(a.h) and not a.dead and not a.down and a.h~=h)
        assert(h==rt.me or not row(h).dead)
        if h==rt.me then assert(kind=="Execution" and v.play.warned) end
        a.against=h
        f.orders+=1
    end
    function c.NPC.set_scenario(h,pose,opts)
        assert(opts.keep_blocking and row(h).blocked)
        if f.noPose then return false end
        row(h).pose=pose
        return true
    end
    function c.NPC.give_loadout(h,preset)
        assert(kind=="Execution" and h==v.lead and preset==12)
        row(h).armed=true
    end
    function c.NPC.set_flee_from_player(h,threat)
        assert(not row(h).dead and c.exists(threat))
        row(h).flee=threat
        return true
    end
    function c.NPC.set_ambient_wander(h) row(h).wander=true end
    function c.call(name,sig,h,a,d,x,y,z)
        if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then
            assert(sig=="h,h,b,b->b" and h==rt.me and row(a) and d==true and x==false)
            return not f.wall
        end
        local actor=row(h)
        if name=="PED::GET_PED_SOURCE_OF_DEATH" then return actor.source end
        assert(not actor.dead,"Task on a dead visitor")
        if name=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then
            assert(sig=="h,b->")
            actor.blocked=a
        elseif name=="TASK::TASK_STAND_STILL" then
            assert(sig=="h,i32->")
            actor.still=a
        elseif name=="TASK::TASK_GO_TO_ENTITY" then
            assert(sig=="h,h,i32,f32,f32->" and c.exists(a) and d>0 and x>0 and y>0)
            actor.follow=a
        elseif name=="TASK::CLEAR_PED_TASKS" then
            assert(sig=="h,b->")
            actor.against=nil
            actor.cleared=true
        elseif name=="PED::IS_PED_INCAPACITATED" then return actor.down==true
        elseif name=="TASK::IS_PED_IN_WRITHE" then return actor.down==true
        elseif name=="ENTITY::GET_ENTITY_HEALTH" then return actor.hp
        elseif name=="PED::GET_PED_MAX_HEALTH" then return 200
        elseif name=="ENTITY::SET_ENTITY_HEALTH" then
            assert(kind=="Wounded" and h==v.lead and actor.hp>0 and a>0)
            assert(sig=="h,i32,u64,u64,b,b->" and d=="0x0000000000000000" and x==d and y==false and z==false)
            if not f.fail then actor.hp=a end
            f.hpWrites+=1
        elseif name=="PED::REVIVE_INJURED_PED" then
            assert(kind=="Wounded" and h==v.lead and actor.down and actor.hp>0)
            actor.revived=true
            if not f.fail then actor.down=false end
        else error("Unexpected native "..name) end
        return nil
    end
    function f.start() scene.start(c,v) end
    function f.approach()
        e.approached=true
        scene.approach(c,v)
    end
    function f.step(t,press)
        w.t=t
        f.press=press
        local done=scene.tick(c,v)
        assert(w.rng==rng and w.serial==serial and b.head==p and b.owner==owner)
        assert(not w.crew and w.pending==0 and w.banked==0 and w.families[owner].funds==funds)
        assert(rt.notices[1].title=="Existing")
        return done
    end
    function f.result(fragment)
        assert(#w.news==1 and w.news[1].who==kind and w.news[1].text:find(fragment,1,true),
            (w.news[1] and w.news[1].text or "No story").." / wanted "..fragment)
        assert(S.valid(w))
    end
    function f.clear() scene.clear(c,v) end
    if not manual then
        f.start()
        assert(#rt.notices==1 and f.lead.pose and not f.step(0,true))
        f.approach()
        assert(#rt.notices==2 and #w.news==0)
    end
    return f
end

do
    local f=visit("Extortion")
    assert(f.lead.follow=="contact" and f.contact.pose=="stand_stressed")
    f.step(1,true)
    f.rt.x=8
    f.rt.car="sedan"
    f.step(2,true)
    f.rt.car=nil
    f.wall=true
    f.step(3,true)
    f.wall=false
    f.menu=true
    f.step(4,true)
    f.menu=false
    assert(#f.w.news==0)
    f.step(5,true)
    f.result("before the victim paid")
    assert(f.contact.flee=="lead" and f.lead.flee=="player" and f.walker.flee=="player" and f.orders==0)
    f.step(6,true)
    assert(f.step(20) and #f.rt.notices==2 and #f.w.news==1)
    f.clear()
    assert(#f.rt.notices==2)
    local ignored=visit("Extortion")
    ignored.step(16)
    ignored.result("collected")
end
do
    local f=visit("Deal")
    f.rt.x=7
    f.contact.p.x=2
    f.step(1)
    assert(f.lead.pose=="stand_checkmap" and f.contact.pose=="stand_cellphone")
    f.wall=true
    f.step(3)
    f.wall=false
    f.step(4)
    f.step(6)
    assert(not f.rt.pin)
    f.step(7)
    f.result(C.sites[1].label)
    assert(f.rt.pin==1 and f.lead.wander and f.contact.wander)
    local other=visit("Deal")
    other.rt.x,other.rt.pin=6,17
    other.step(1)
    other.step(4)
    assert(other.rt.pin==17)
    local broken=visit("Deal")
    broken.rt.x=2
    broken.step(1)
    broken.result("broke off")
    assert(not broken.rt.pin)
end
print("PASS shakedown intervention, proximity, uninterrupted eavesdropping, stable map pins")
do
    local f=visit("Execution")
    assert(f.lead.armed)
    f.step(11)
    assert(f.orders==0)
    f.step(12)
    assert(f.lead.against=="contact" and not f.contact.dead)
    f.rt.x=11
    f.step(13,true)
    assert(f.contact.flee=="lead" and f.lead.against=="player" and f.lead.cleared and #f.w.news==0)
    f.contact.noPosition=true
    f.step(14)
    assert(#f.w.news==0)
    f.contact.noPosition=false
    f.contact.p.x=16
    f.step(15)
    f.result("saved")
    assert(f.w.links[1].uid==f.contact.identity.uid and f.person.grudge==2)
    local killed=visit("Execution")
    killed.step(12)
    killed.contact.dead=true
    assert(killed.step(13,true))
    killed.result("died")
    assert(not killed.w.links)
    local stopped=visit("Execution")
    stopped.lead.dead,stopped.lead.by=true,"player"
    stopped.step(3)
    stopped.result("saved")
    local lethal=visit("Execution")
    lethal.lead.dead,lethal.lead.source=true,"player"
    lethal.step(4)
    lethal.result("saved")
    local missed=visit("Execution")
    missed.step(12)
    missed.step(33)
    missed.result("still alive")
    assert(missed.lead.cleared and not missed.lead.against and not missed.w.links)
    local harm=visit("Execution")
    harm.lead.by="player"
    harm.contact.by="player"
    harm.step(5,true)
    harm.result("hit the civilian")
    assert(not harm.w.links and harm.orders==0)
end
print("PASS live attack, warning, escape confirmation, death and civilian harm")
do
    local f=visit("Defection")
    assert(f.lead.follow=="player" and f.walker.follow=="lead")
    f.rt.x=3
    f.step(1,true)
    f.rt.x=8
    f.step(6)
    f.step(14)
    assert(f.orders==2 and f.walker.against=="lead" and not f.w.links)
    f.rt.x=3
    f.step(15,true)
    f.step(21)
    f.result("sheltered")
    assert(f.mem.status(f.person.uid)=="Truce" and f.person.grudge==1 and f.person.metAt==21)
    assert(f.lead.wander and f.walker.cleared and not f.walker.against and f.walker.flee=="player")
    f.step(22,true)
    assert(f.person.grudge==1)
    local betrayed=visit("Defection")
    betrayed.rt.x=2
    betrayed.step(1,true)
    betrayed.lead.by="player"
    betrayed.step(7)
    assert(not betrayed.w.links and betrayed.person.grudge==2)
end
do
    local f=visit("Wounded")
    assert(f.lead.pose=="sit_ground_exhausted" and f.lead.hp==160)
    f.rt.x=2
    f.step(1,true)
    f.wall=true
    f.step(2)
    f.wall=false
    f.step(4)
    assert(f.lead.hp==160 and not f.w.links)
    f.step(5,true)
    f.step(7)
    assert(f.lead.hp==200 and not f.w.links)
    f.step(7.1)
    f.result("treated")
    assert(f.mem.status(f.person.uid)=="Truce" and f.w.links[1].turn:find("back on their feet",1,true))
    assert(f.hpWrites==2 and f.orders==0)
    local failed=visit("Wounded")
    failed.rt.x,failed.fail=2,true
    failed.step(1,true)
    failed.step(3)
    failed.step(8)
    failed.result("No recovery")
    assert(not failed.w.links and failed.hpWrites==2)
    local down=visit("Wounded")
    down.rt.x,down.lead.down=2,true
    down.step(1,true)
    down.step(3)
    down.step(3.1)
    down.result("treated")
    assert(down.lead.revived and down.hpWrites==1)
    local injured=visit("Wounded")
    injured.rt.x=2
    injured.step(1,true)
    injured.lead.by="van"
    injured.rt.car="van"
    injured.step(3)
    assert(injured.hpWrites==1 and not injured.w.links)
end
print("PASS interrupted protection, truce, disarming pursuit, health verification and harm")
do
    local f=visit("Execution",true)
    f.contact.missing=true
    f.start()
    f.approach()
    assert(f.step(0) and #f.w.news==0 and not f.lead.pose)
    local g=visit("Execution")
    g.contact.missing=true
    assert(g.step(4,true))
    g.clear()
    assert(#g.rt.notices==1 and #g.w.news==0 and not g.v.play)
    local mute=visit("Extortion",true)
    mute.noPose,mute.w.options.alerts=true,false
    mute.start()
    mute.approach()
    mute.step(16)
    assert(mute.contact.still and #mute.rt.notices==1)
    mute.result("collected")
end
print("PASS incomplete casts, scenario fallback, muted notices and prompt cleanup")
