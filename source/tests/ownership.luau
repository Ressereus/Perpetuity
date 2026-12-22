-- Standalone Luau. Exercise the site scheduler without loading a game or save.
local Ownership=require("../src/ownership")
local C=require("../src/catalog")
local function id(c) return string.rep(c,16) end
local guard,head,car,me,zero=id("G"),id("H"),id("V"),id("P"),id("\0")
local function site(owner)
    local w:any={t=0,bases={{owner=owner,head={uid=11}}}}
    local s:any={i=1,owner=owner,uid=11,center={x=0,y=0,z=2,label="Test"},roster={},guest={},since=0}
    local r:any={ready=true,x=-27,y=0,z=2,me=me,scene=s,actors={},focus=head}
    local m:any={w=w,s=s,r=r,owner=owner,created=0,deleted=0,loaded=0,released=0,
        unclaimed=0,look=0,sets=0,walk={},gestures={},gX=4}
    local c:any={rt=r,w=w,C=C,dt=.1,ui={},NPC={},log=function() end}
    m.c=c
    c.vise={native={resolve=function(name) return name~=m.unsupported and "ok" or nil end}}
    for n,h in ipairs({head,guard}) do
        local row={h=h,owner=owner,role=if n==1 then "head" else "guard",identity={uid=10+n},
            model=C.groups[owner].models[n]:upper(),site=1,group=14,onDuty=owner==C.player,resident=owner~=C.player}
        s.roster[h]=row
        table.insert(r.actors,row)
    end
    c.exists=function(h) return h==guard or h==head or h==me or h==car and m.here end
    c.dead=function(h) return h==m.dead end
    c.pos=function(h)
        if h==car then return m.cx or 12,0,2 end
        if h==guard then return m.gX,0,2 end
        return 0,0,2
    end
    c.NPC.set_scenario=function(h,name,opt)
        assert((h==guard or h==head) and opt.keep_blocking and opt.duration_ms==6000)
        table.insert(m.gestures,name)
        return true
    end
    c.call=function(name,sig,a:any,b,d,e,f,g,...)
        if name=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return m.wanted or 0
        elseif name=="PED::IS_PED_IN_COMBAT" then return m.combat==a
        elseif name=="PED::IS_PED_SHOOTING" or name=="PED::IS_PED_A_PLAYER" or name=="PED::_IS_PED_A_COP"
            or name=="PED::IS_PED_INCAPACITATED" or name=="PED::IS_PED_RAGDOLL" or name=="PED::IS_PED_FLEEING"
            or name=="PED::IS_PED_FALLING" or name=="ENTITY::IS_ENTITY_IN_WATER"
            or name=="PED::IS_PED_IN_ANY_VEHICLE" or name=="PED::IS_PED_USING_ANY_SCENARIO" then return false
        elseif name=="PED::IS_PED_HUMAN" or name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true
        elseif name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return m.scripted==true
        elseif name=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return if m.wrongGroup then 20 else 14
        elseif name=="ENTITY::GET_ENTITY_MODEL" then
            if a==car then return m.model end
            return if m.stale then "stranger" else s.roster[a].model
        elseif name=="ENTITY::GET_ENTITY_SPEED" then return 0
        elseif name=="TASK::TASK_GO_TO_ENTITY" then
            assert(a==guard and (b==head or b==car) and d<=9000)
            table.insert(m.walk,b)
            m.gX=if b==car then 9 else 2
        elseif name=="TASK::TASK_TURN_PED_TO_FACE_COORD" then
            assert((a==guard and b==0 or a==head and b==m.gX) and e==2 and f==1200)
            m.look+=1
        elseif name=="PATH::IS_POINT_ON_ROAD" then return not m.noRoad and math.abs(a-18)<.1 and math.abs(b)<1
        elseif name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            buffer.writef32(e,0,2)
            buffer.writef32(f,8,if m.slope then .6 else 1)
            return true
        elseif name=="INTERIOR::GET_INTERIOR_AT_COORDS" then return if m.indoor then 55 else 0
        elseif name=="WATER::GET_WATER_HEIGHT_NO_WAVES" then return m.wet==true
        elseif name=="SHAPETEST::START_SHAPE_TEST_BOX" then
            assert(sig=="v3,v3,v3,i32,i32,h,i32->i32" and a==12 and b==0 and e==6)
            return 33
        elseif name=="SHAPETEST::GET_SHAPE_TEST_RESULT" then
            if m.pendingBox then return 1 end
            buffer.writei32(b,0,if m.wall then 1 else 0)
            return 2
        elseif name=="VEHICLE::GET_CLOSEST_VEHICLE" then return if m.traffic then id("T") else zero
        elseif name=="PED::GET_CLOSEST_PED" then return m.bystander==true
        elseif name=="STREAMING::REQUEST_MODEL" then
            m.model=a
            m.loaded+=1
        elseif name=="STREAMING::HAS_MODEL_LOADED" then return not m.stalled
        elseif name=="STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED" then
            assert(a==m.model)
            m.released+=1
        elseif name=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return 4
        elseif name=="ITEMSETS::CREATE_ITEMSET" then
            m.sets+=1
            return 7
        elseif name=="ENTITY::_GET_ENTITIES_NEAR_POINT" or name=="ITEMSETS::GET_ITEMSET_SIZE" then return if m.here then 1 else 0
        elseif name=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then return 1
        elseif name=="MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" then return car
        elseif name=="ITEMSETS::DESTROY_ITEMSET" then m.sets-=1
        elseif name=="VISE::_CREATE_VEHICLE" then
            assert(a==m.model and b==12 and d==0 and e==2.5 and f==0 and m.loaded==1)
            m.created+=1
            m.here=not m.late
            return 1
        elseif name=="ENTITY::GET_ENTITY_HEADING" then return 0
        elseif name=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return 3
        elseif name=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return not m.taken
        elseif name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return if m.taken and b==-1 then me else zero
        elseif name=="ENTITY::SET_ENTITY_AS_MISSION_ENTITY" then assert(a==car and m.created==1)
        elseif name=="ENTITY::DELETE_ENTITY" then
            assert(buffer.readstring(a,0,16)==car and not m.taken and not r.car)
            m.deleted+=1
            m.here=false
        elseif name=="ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED" then m.unclaimed+=1
        else error("Unexpected operation "..name) end
        return nil
    end
    function m.untilTime(t)
        while w.t<t do
            w.t+=c.dt
            Ownership.sweep(c)
            Ownership.tick(c,s)
        end
    end
    function m.close()
        Ownership.clear(c,s)
        Ownership.clear(c,s)
        for _=1,35 do Ownership.sweep(c) end
        assert(not s.ownership and not r.ownershipCleanup and m.loaded==m.released and m.sets==0)
    end
    return m
end

local vehicles,routines={},{}
for _,owner in ipairs({"Crew",table.unpack(C.rivals)}) do
    local m=site(owner)
    m.untilTime(3)
    assert(m.created==0)
    m.untilTime(34)
    assert(m.created==1 and m.walk[1]==car and m.walk[2]==head and #m.walk==2,owner)
    assert(m.look==2 and #m.gestures==2 and not vehicles[m.model],owner)
    vehicles[m.model]=owner
    local pair=table.concat(m.gestures,"/")
    assert(not routines[pair],owner)
    routines[pair]=owner
    m.w.bases[1].owner="Vacant"
    m.untilTime(35)
    assert(not m.s.ownership and m.deleted==1)
    m.close()
end
for _,key in ipairs({"wall","slope","indoor","noRoad","wet","traffic","bystander","pendingBox","stalled","unsupported"}) do
    local m=site("Crew")
    m[key]=if key=="unsupported" then "VISE::_CREATE_VEHICLE" else true
    m.untilTime(30)
    assert(m.created==0 and #m.gestures==2,key)
    m.close()
end
for _,key in ipairs({"raid","claim","contract","battle","retired","vacancy","handoff","alert","wanted","playerCombat"}) do
    local m=site("Crew")
    if key=="raid" then m.w.war={site=1}
    elseif key=="claim" then m.w.claim={}
    elseif key=="contract" then m.w.job={active=true,site=1}
    elseif key=="retired" then m.s.center.retired=true
    elseif key=="vacancy" then m.w.bases[1].vacantUntil=6
    elseif key=="wanted" then m.wanted=2
    elseif key=="playerCombat" then m.combat=me
    else m.s[key]=true end
    m.untilTime(25)
    assert(m.created==0 and #m.gestures==0 and #m.walk==0,key)
    m.close()
end
for _,key in ipairs({"staff","transferred","prone","against","stale","wrongGroup","intruder","scripted","raider","removed"}) do
    local m=site(if key=="scripted" then "M7" else "Crew")
    m[key]=true
    for _,row in ipairs(m.r.actors) do
        if key=="raider" then row.role="raider"
        elseif key=="removed" then m.s.roster[row.h]=nil
        else row[key]=true end
    end
    m.untilTime(20)
    assert(#m.walk==0 and #m.gestures==0 and m.look==0,key)
    m.close()
end
do
    local m=site("Crew")
    m.late=true
    m.untilTime(4.4)
    assert(m.created==1)
    Ownership.clear(m.c,m.s)
    assert(m.r.ownershipCleanup)
    m.here=true
    m.close()
    assert(m.deleted==1)
end
for _,key in ipairs({"taken","moved"}) do
    local m=site("Crew")
    m.untilTime(6)
    if key=="taken" then
        m.taken=true
        m.r.car=car
    else m.cx=24 end
    m.untilTime(8)
    m.close()
    assert(m.created==1 and m.deleted==0 and m.unclaimed==1)
end
do
    local m=site("Crew")
    m.noRoad=true
    local loop=0
    m.c.NPC.set_ambient_wander=function(h,o)
        assert(h==guard and o.keep_blocking and o.radius==6)
        m.gX=5
        loop+=1
        return true
    end
    m.untilTime(32)
    assert(loop==1 and m.walk[1]==head and m.look==2 and #m.gestures==2)
    m.close()
end
do
    local m=site("M7")
    m.untilTime(11)
    assert(m.created==1 and #m.walk==1)
    m.s.battle="S4S"
    m.untilTime(30)
    assert(m.deleted==1 and #m.walk==1 and m.look==0 and #m.gestures==0)
    m.close()
end
print("Ownership OK / 10 fleets and paired routines, patrols, takeover, alerts, protected residents and cleanup")
