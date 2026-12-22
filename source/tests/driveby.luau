-- Standalone Luau. Simulate the queue, world index, driver and passenger.
local Drive=require("../src/driveby")
local function id(k) return string.rep(k,16) end
local lead,gun,target,me,car,traffic,zero=id("A"),id("B"),id("R"),id("P"),id("C"),id("T"),id("\0")
local function scene()
    local v={e={kind="DriveBy",rival="Other"},lead=lead,actors={
        {h=lead,kind="lead",other=false},{h=gun,kind="walker",other=false},{h=target,kind="walker",other=true}
    }}
    local m:any={road=true,alive={[lead]=true,[gun]=true,[target]=true,[me]=true},seats={},cars={},
        requests=0,loads=0,releases=0,boards=0,visible=0,drives=0,passes=0,shots=0,answers=0,
        deletes=0,relinquished=0,sets=0,vel=0,angle=0,logs={},v=v}
    local c:any={rt={me=me,x=-9,y=34,z=1},w={t=0},dt=.1}
    m.c=c
    c.log=function(s) table.insert(m.logs,s) end
    c.vise={native={resolve=function(name) return name~=m.unsupported and "available" or nil end}}
    c.exists=function(h) return m.alive[h]==true end
    c.dead=function(h) return m.dead==h end
    c.pos=function(h)
        assert(c.exists(h),"stale entity")
        if h==car or h==traffic then return m.x,6,1 end
        if h==target then return m.drift or 0,0,1 end
        return 13,12,1
    end
    c.engage=function(a,h)
        assert(a.h==target and h==gun and m.passes==1)
        m.answers+=1
    end
    c.NPC={LOADOUTS={POLICE_OFFICER=11},give_loadout=function(h,loadout)
        assert(h==gun and loadout==11)
        return not m.unarmed
    end}
    function m.arrive(h)
        m.alive[h]=true
        m.x=-25
        table.insert(m.cars,h)
    end
    c.call=function(name,sig,a:any,b,d,e,f,g,i,j,k,l)
        if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return not m.wall end
        if name=="PED::IS_PED_A_PLAYER" then return a==me
        elseif name=="PATH::IS_POINT_ON_ROAD" then
            return m.road and math.abs(b-6)<2 and not (m.gap and a>=12)
        elseif name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            buffer.writef32(e,0,1)
            buffer.writef32(f,8,if m.steep then .55 else 1)
            return true
        elseif name=="VEHICLE::GET_CLOSEST_VEHICLE" then return if m.blocked then traffic else zero
        elseif name=="PED::GET_CLOSEST_PED" then return m.ped==true
        elseif name=="STREAMING::REQUEST_MODEL" then
            assert(sig=="u64->" and not m.model)
            m.model=a
            m.loads+=1
        elseif name=="STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED" then
            assert(a==m.model and m.releases==0)
            m.releases+=1
        elseif name=="STREAMING::HAS_MODEL_LOADED" then return not m.cold
        elseif name=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return 4
        elseif name=="ITEMSETS::CREATE_ITEMSET" then
            assert(m.sets==0)
            m.sets+=1
            return 18
        elseif name=="ENTITY::_GET_ENTITIES_NEAR_POINT" then
            assert(f==18 and g==2)
            return if m.badIndex then nil else #m.cars
        elseif name=="ITEMSETS::GET_ITEMSET_SIZE" then return #m.cars
        elseif name=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then return a+1
        elseif name=="MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" then return m.cars[a]
        elseif name=="ITEMSETS::DESTROY_ITEMSET" then m.sets-=1
        elseif name=="VISE::_CREATE_VEHICLE" then
            assert(sig=="u64,v3,f32->i32" and m.sets==0 and a==m.model and b==-25 and d==6 and e==1.5)
            assert(math.abs(f+math.pi/2)<.001 and not m.accepted)
            m.requests+=1
            m.angle=f
            if m.refused then return -1 end
            if m.busy or m.requests<2 then return 0 end
            m.accepted=true
            return 1
        elseif name=="ENTITY::GET_ENTITY_MODEL" then return if m.changed then "other" else m.model:lower()
        elseif name=="ENTITY::GET_ENTITY_HEADING" then return if m.wrongWay then 0 else m.angle
        elseif name=="ENTITY::GET_ENTITY_SPEED" then return m.vel
        elseif name=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return 3
        elseif name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
            assert(b>=-1 and b<=2)
            if m.unknown and b==1 then return nil end
            return m.seats[b] or zero
        elseif name=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return not m.seats[b] and not m.reserved
        elseif name=="ENTITY::SET_ENTITY_AS_MISSION_ENTITY" then assert(a==car and m.accepted)
        elseif name=="PED::IS_PED_IN_ANY_VEHICLE" then return false
        elseif name=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" or name=="TASK::CLEAR_PED_TASKS" then
            assert(a==gun or a==lead)
        elseif name=="PED::SET_PED_INTO_VEHICLE" then
            assert(b==car and ((a==gun and d==0) or (a==lead and d==-1)) and not m.seats[d])
            m.boards+=1
            if not m.noSeats then m.seats[d]=a end
        elseif name=="ENTITY::SET_ENTITY_ALPHA" then assert((a==lead or a==gun) and b==255)
        elseif name=="ENTITY::SET_ENTITY_VISIBLE" then
            assert(b and (a==gun or a==lead) and m.seats[-1]==lead and m.seats[0]==gun)
            m.visible+=1
        elseif name=="VEHICLE::SET_VEHICLE_ENGINE_ON" then assert(a==car and b)
        elseif name=="TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2" then
            assert(sig=="h,v3,f32,i32,i32,f32,f32->" and a==car and b>35 and d==6 and e==1)
            assert(m.seats[-1]==lead and m.seats[0]==gun and g==0 and i==0x104083)
            m.drives+=1
            assert(f==(if m.drives==1 then 10 else 18))
        elseif name=="TASK::TASK_DRIVE_BY" then
            assert(sig=="h,h,h,v3,f32,i32,b,u32->" and a==gun and b==(if v.e.personal then me else target) and d==zero)
            assert(m.vel>1 and m.seats[0]==gun and m.seats[-1]==lead and m.drives==1 and m.committed)
            assert(e==0 and f==0 and g==1 and i==30 and j==45 and k==false and l==0)
            m.passes+=1
        elseif name=="PED::IS_PED_DOING_DRIVEBY" or name=="PED::IS_PED_SHOOTING" then return not m.missed
        elseif name=="TASK::TASK_VEHICLE_SHOOT_AT_PED" then
            assert(sig=="h,h,f32->" and a==gun and b==(if v.e.personal then me else target) and m.missed and m.passes==1)
            m.shots+=1
        elseif name=="ENTITY::DELETE_ENTITY" then
            assert(sig=="buf->" and buffer.readstring(a,0,16)==car and not next(m.seats) and not c.rt.car)
            m.deletes+=1
            if not m.ignoreDelete then m.alive[car]=nil end
        elseif name=="ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED" then
            assert(buffer.readstring(a,0,16)==car)
            m.relinquished+=1
        else error("unhandled native "..name) end
        return nil
    end
    function m.waitFor(status)
        for _=1,135 do
            c.w.t+=c.dt
            local r=Drive.prepare(c,v)
            if (status=="queued" and m.accepted) or (status=="rolling" and m.drives>0) then
                assert(r=="pending")
                return
            end
            if r~="pending" then
                assert(r==status,"expected "..status..", got "..r)
                return
            end
        end
        error("unbounded wait")
    end
    function m.clean()
        Drive.clear(c,v)
        Drive.clear(c,v)
        for _=1,35 do Drive.sweep(c) end
        assert(m.sets==0 and not c.rt.driveCleanup and m.loads==m.releases)
    end
    return m
end

-- An undiscovered street scene can wait longer than the driving timeout.
do
    local m=scene()
    m.v.e.visiting=true
    m.waitFor("queued") m.arrive(car)
    for _=1,200 do assert(Drive.prepare(m.c,m.v)=="pending") end
    assert(m.v.drive.waiting and m.drives==0)
    m.c.rt.y=12
    m.wall=true assert(Drive.prepare(m.c,m.v)=="pending" and m.drives==0)
    m.wall=false
    m.waitFor("rolling")
    m.x,m.vel=-21,10 m.waitFor("ready")
    m.seats={} m.clean()
end

do
    local m=scene()
    m.v.e={kind="DriveBy",personal=true,visiting=true,x=0,y=0,z=1}
    table.remove(m.v.actors)
    m.waitFor("queued") m.arrive(car)
    for _=1,30 do assert(Drive.prepare(m.c,m.v)=="pending") end
    assert(m.v.drive.waiting and m.v.drive.target==lead and m.v.drive.victim==me)
    m.c.rt.x,m.c.rt.y=0,0
    m.waitFor("rolling")
    m.x,m.vel=-21,10 m.waitFor("ready")
    m.committed=true m.missed=true
    Drive.tick(m.c,m.v) assert(m.passes==0,"fired before discovery")
    m.v.e.approached=true
    for _=1,15 do Drive.tick(m.c,m.v) end
    assert(m.passes==1 and m.shots==1 and m.answers==0)
    m.seats={} m.clean()
end
local function moving()
    local m=scene()
    m.waitFor("queued")
    assert(m.requests==2)
    m.arrive(car)
    m.waitFor("rolling")
    assert(m.boards==2 and m.visible==2 and m.passes==0)
    assert(Drive.prepare(m.c,m.v)=="pending")
    m.x,m.vel=-21,10
    m.waitFor("ready")
    m.committed=true
    return m
end
for _,missed in ipairs({true,false}) do
    local m=moving()
    m.missed=missed
    for i=-21,36 do
        m.x=i
        assert(not Drive.tick(m.c,m.v))
    end
    m.x=39
    assert(Drive.tick(m.c,m.v))
    assert(m.drives==2 and m.passes==1 and m.answers==1 and m.shots==(if missed then 1 else 0))
    -- Director frees the seats one frame after clear.
    Drive.clear(m.c,m.v)
    assert(m.deletes==0)
    m.seats={}
    m.clean()
    assert(m.deletes==1)
end
for _,key in ipairs({"unsupported","road","gap","steep","ped","blocked","badIndex","cold","busy","refused","missing","player"}) do
    local m=scene()
    m[key]=true
    if key=="unsupported" then m.unsupported="TASK::TASK_DRIVE_BY"
    elseif key=="road" then m.road=false
    elseif key=="missing" then table.remove(m.v.actors,2)
    elseif key=="player" then m.v.actors[3].h=me end
    m.waitFor("failed")
    m.clean()
    assert(not m.accepted and m.passes==0 and m.deletes==0)
end
for _,key in ipairs({"occupied","unknown","reserved","wrongWay","changed","existing","ambiguous","absent"}) do
    local m=scene()
    if key=="existing" then m.arrive(traffic) end
    m.waitFor("queued")
    if key~="existing" and key~="absent" then m.arrive(car) end
    if key=="ambiguous" then m.arrive(traffic) end
    if key=="occupied" then m.seats[2]=me end
    m[key]=true
    m.waitFor("failed")
    m.clean()
    assert(m.boards==0 and m.deletes==0 and m.relinquished==0)
end
for _,key in ipairs({"unarmed","noSeats","stalled"}) do
    local m=scene()
    m.waitFor("queued")
    m.arrive(car)
    m[key]=true
    m.waitFor("failed")
    m.seats={}
    m.clean()
    assert(m.passes==0 and m.deletes==1)
end
do
    local m=scene()
    m.waitFor("queued")
    Drive.clear(m.c,m.v)
    assert(m.releases==0 and m.c.rt.driveCleanup)
    m.arrive(car)
    m.clean()
    assert(m.deletes==1 and m.boards==0)
end
do
    local m=scene()
    m.waitFor("queued")
    m.arrive(car)
    m.seats[-1]=me
    assert(Drive.prepare(m.c,m.v)=="pending")
    m.seats={}
    m.waitFor("failed")
    m.clean()
    assert(m.boards==0 and m.deletes==0)
end
do
    local m=scene()
    m.waitFor("queued")
    m.arrive(car)
    m.waitFor("rolling")
    m.drift,m.x,m.vel=15,-20,10
    m.waitFor("failed")
    m.seats={}
    m.clean()
    assert(m.passes==0 and m.deletes==1)
end
do
    local m=moving()
    m.seats={}
    m.ignoreDelete=true
    m.clean()
    assert(m.deletes==1 and m.relinquished==1)
end
do
    local m=moving()
    m.c.rt.car=car
    m.seats[-1]=me
    assert(Drive.tick(m.c,m.v))
    m.clean()
    assert(m.deletes==0 and m.relinquished==1)
end
do
    local m=moving()
    m.dead=lead
    assert(Drive.tick(m.c,m.v) and m.passes==0)
    m.seats={}
    m.clean()
    assert(m.deletes==1)
end
do
    local m=moving()
    m.vel=0
    for _=1,165 do if Drive.tick(m.c,m.v) then break end end
    assert(Drive.tick(m.c,m.v) and m.passes==0)
    m.seats={}
    m.clean()
end
print("Drive-by OK / moving pass, fallback, async cleanup, traffic ownership and bounded failures")
