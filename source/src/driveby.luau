-- A single pass. The visitor director owns the cast, this module owns the car.
local parking={}
local api={parking=parking}
local sedan="0xBF0A70C52349C98F" -- vise-validate: model-hash (VISE cookbook four-door)
local zero=string.rep("\0",16)
local required={
    "VISE::_CREATE_VEHICLE","STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED",
    "MISC::_GET_VEHICLE_FROM_INDEXED_ITEM","ENTITY::GET_ENTITY_MODEL","ENTITY::GET_ENTITY_HEADING",
    "VEHICLE::GET_PED_IN_VEHICLE_SEAT","VEHICLE::IS_VEHICLE_SEAT_FREE","ITEMSETS::DESTROY_ITEMSET",
    "ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET","ENTITY::GET_ENTITY_COORDS",
    "VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS","ENTITY::GET_ENTITY_SPEED",
    "ENTITY::DELETE_ENTITY","ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","ENTITY::SET_ENTITY_AS_MISSION_ENTITY"
}
function parking.available(c,extra)
    local native=c.vise and c.vise.native
    if not native or not native.resolve then return false end
    for _,list in ipairs({required,extra}) do
        for _,name in ipairs(list) do
            local ok,id=pcall(native.resolve,name)
            if not ok or not id then return false end
        end
    end
    return true
end
local function alive(c,h)
    return h and h~=c.rt.me and c.exists(h) and c.dead(h)==false
end
local function cast(c:any,v:any)
    if v.e.kind~="DriveBy" or not (v.e.rival or v.e.personal) or c.rt.driveCleanup or c.rt.ownershipCleanup then return end
    if not parking.available(c,{"PED::SET_PED_INTO_VEHICLE","TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2",
        "TASK::TASK_DRIVE_BY","TASK::TASK_VEHICLE_SHOOT_AT_PED"}) then return end
    local d={age=0,probe=0,driver=v.lead,rivals={}}
    local seen={}
    for _,a in ipairs(v.actors) do
        if not alive(c,a.h) or seen[a.h] or c.call("PED::IS_PED_A_PLAYER","h->b",a.h)~=false then return end
        seen[a.h]=true
        if a.other then table.insert(d.rivals,a)
        elseif a.kind=="lead" and a.h==v.lead then d.lead=a
        elseif not d.gunner then d.gunner=a.h
        else return end
    end
    if not d.lead or not d.gunner then return end
    if v.e.personal then
        -- The remembered driver is the encounter marker. The protagonist
        -- is never a cast member, a cleanup handle or a map marker.
        if d.rivals[1] or not v.e.z then return end
        d.target,d.victim=d.driver,c.rt.me
        d.x,d.y,d.z=v.e.x,v.e.y,v.e.z
        return d
    end
    if not d.rivals[1] then return end
    d.target=d.rivals[1].h
    local x,y,z=c.pos(d.target)
    if not z then return end
    d.x,d.y,d.z=x,y,z
    return d
end

-- Sample a short, continuous road tangent with the rival on the passenger
-- side. Use the same collision probes as the bodyguard and world_nav.
local height,normal,ped=buffer.create(4),buffer.create(16),buffer.create(16)
local function road(call,x,y,z)
    buffer.writef32(normal,8,0)
    if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+3,height,normal)~=true then return end
    local h=buffer.readf32(height,0)
    if math.abs(h-z)<3 and buffer.readf32(normal,8)>.92 and call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,h)==true then
        return {x=x,y=y,z=h}
    end
    return nil
end
local function clear(c,p)
    local r=c.rt
    local delta=(r.x-p.x)^2+(r.y-p.y)^2+(r.z-p.z)^2
    return delta>16^2 and delta<108^2
        and c.call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",p.x,p.y,p.z,7,0,0)==zero
        and c.call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",p.x,p.y,p.z,4,true,true,ped,true,true,true,true)==false
end
local function route(c,d)
    local a,r=d.probe*math.pi/16,6+6*math.floor(d.probe/32)
    d.probe+=1
    local u,v=math.cos(a),math.sin(a)
    local x,y=d.x-v*r,d.y+u*r
    if c.call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,d.z)~=true then return end
    local start=road(c.call,x-u*25,y-v*25,d.z)
    if not start or not clear(c,start) then return end
    local finish=road(c.call,x+u*46,y+v*46,d.z)
    if not finish then return end
    for _,t in ipairs({-13,0,12,24,36}) do
        if not road(c.call,x+u*t,y+v*t,d.z) then return end
    end
    for _,side in ipairs({-1,1}) do
        local edge=road(c.call,start.x-v*side,start.y+u*side,start.z)
        if not edge or math.abs(edge.z-start.z)>.25 then return end
    end
    d.start,d.finish,d.u,d.v,d.heading=start,finish,u,v,math.atan2(-u,v)
end

-- VISE returns a queue result, never a vehicle handle. Snapshot before
-- submitting and require one new, stationary, correctly aligned empty car.
local function nearby(c,p)
    local call=c.call
    local set=call("ITEMSETS::CREATE_ITEMSET","b->i32",true)
    if type(set)~="number" or set<0 then return end
    local ok,list=pcall(function()
        local n=call("ENTITY::_GET_ENTITIES_NEAR_POINT","v3,f32,i32,i32->i32",p.x,p.y,p.z,18,set,2)
        if type(n)~="number" or n<0 or n>24 or n~=call("ITEMSETS::GET_ITEMSET_SIZE","i32->i32",set) then return end
        local cars={}
        for i=0,n-1 do
            local item=call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET","i32,i32->i32",i,set)
            if type(item)~="number" then return end
            local h=call("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM","i32->h",item)
            if not c.exists(h) then return end
            cars[h]=true
        end
        return cars
    end)
    call("ITEMSETS::DESTROY_ITEMSET","i32->",set)
    return if ok then list else nil
end
local function same(c,h,model)
    local id=c.exists(h) and c.call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(id)=="string" and id:upper()==(model or sedan):upper()
end
local function occupant(c,h,seat)
    return c.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",h,seat)
end
local function vacant(c,h)
    if h==c.rt.car then return false end
    if c.call("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS","h->i32",h)~=3 then return nil end
    for i=-1,2 do
        local who=occupant(c,h,i)
        if who==nil then return nil end
        if who~=zero then return false end
        local free=c.call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",h,i)
        if free~=true then return free end
    end
    return true
end
local function match(c:any,d:any)
    local p,found=d.start,nil
    local cars=nearby(c,p)
    if not cars then return end
    for h in pairs(cars) do
        if not d.before[h] and same(c,h,d.model) then
            local x,y,z=c.pos(h)
            local a=c.call("ENTITY::GET_ENTITY_HEADING","h->f32",h)
            local speed=c.call("ENTITY::GET_ENTITY_SPEED","h->f32",h)
            if z and ((x-p.x)^2+(y-p.y)^2>=1.5^2 or math.abs(z-p.z)>=1.7) then
                d.before[h]=true
                continue
            end
            local empty=vacant(c,h)
            if empty==false then d.before[h]=true end
            if empty and z and a and math.cos(a-d.heading)>.96 and speed and speed<1.5 then
                if found then
                    d.ambiguous=true
                    return
                end
                found=h
            end
        end
    end
    return found
end
local function release(c,d)
    if d.loading then
        c.call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",d.model)
        d.loading=nil
    end
end

-- Shared by street passes and the stationary, visit-scoped motor pool.
-- The caller supplies a checked ground position and a heading in radians.
function parking.prepare(c:any,d:any)
    local call=c.call
    if not d.loading then
        call("STREAMING::REQUEST_MODEL","u64->",d.model)
        d.loading=true
        d.limit=d.age+5
    end
    if not d.queued then
        if d.age>d.limit then return "failed","vehicle unavailable" end
        if call("STREAMING::HAS_MODEL_LOADED","u64->b",d.model)~=true then return "pending" end
        if call("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS","u64->i32",d.model)~=4 then return "failed","four seats required" end
        local p=d.start
        if not clear(c,p) then return "failed","space occupied" end
        d.before=nearby(c,p)
        if not d.before then return "failed","traffic index unavailable" end
        local result=call("VISE::_CREATE_VEHICLE","u64,v3,f32->i32",d.model,p.x,p.y,p.z+.5,d.heading)
        if result==0 then return "pending" end
        if result~=1 then return "failed","request declined" end
        d.queued=d.age
        return "pending"
    end
    d.car=match(c,d)
    if d.ambiguous or d.age-d.queued>3 then return "failed","vehicle unconfirmed" end
    if not d.car then return "pending" end
    release(c,d)
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",d.car,true,true)
    return "ready"
end

function parking.still(c:any,d:any)
    if not same(c,d.car,d.model) or not vacant(c,d.car) or c.dead(d.car)~=false then return false end
    local x,y,z=c.pos(d.car)
    local p=d.start
    return z and (p.x-x)^2+(p.y-y)^2+(p.z-z)^2<3^2
        and (c.call("ENTITY::GET_ENTITY_SPEED","h->f32",d.car) or 10)<1
end
local function seated(c,d)
    return d.car~=c.rt.car and occupant(c,d.car,-1)==d.driver and occupant(c,d.car,0)==d.gunner
        and occupant(c,d.car,1)==zero and occupant(c,d.car,2)==zero
end
local function drive(c,d,speed)
    local p=d.finish
    -- VISE vise_helpers.drive_vehicle_to_coord uses the vehicle-only ABI.
    c.call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",d.car,p.x,p.y,p.z,speed,0,0x104083,5,8)
end
local function progress(c,d)
    local x,y,z=c.pos(d.car)
    if not z or math.abs(z-d.z)>5 then return end
    return (x-d.x)*d.u+(y-d.y)*d.v,x,y
end
local function roadside(c,d)
    if d.victim then
        if d.victim~=c.rt.me or c.dead(d.victim)~=false then return end
        local r=c.rt
        if (r.x-d.x)^2+(r.y-d.y)^2<32^2 and math.abs(r.z-d.z)<5 then return r.x,r.y,r.z end
        return
    end
    if not alive(c,d.target) or c.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",d.target,true,false,false)~=false then return end
    local x,y,z=c.pos(d.target)
    if z and (x-d.x)^2+(y-d.y)^2<9^2 and math.abs(z-d.z)<4 then return x,y,z end
    return nil
end
local function fail(c,reason)
    c.log("Drive-by cancelled / "..reason)
    return "failed"
end

function api.prepare(c:any,v:any)
    local d=v.drive or cast(c,v)
    if not d then return fail(c,"cast or native unavailable") end
    v.drive=d
    d.age+=c.dt
    local call=c.call
    if d.age>12 then return fail(c,"setup timeout") end
    if not alive(c,d.driver) or not alive(c,d.gunner) or not alive(c,d.target) then return fail(c,"actor lost") end
    if not d.start then
        for _=1,4 do
            route(c,d)
            if d.start then break end
        end
        if not d.start then return if d.probe>=96 then fail(c,"no clear road") else "pending" end
        d.model=sedan
    end
    if not d.car then
        local state,why=parking.prepare(c,d)
        if state=="failed" then return fail(c,why) end
        if state=="pending" then return state end
        local npc=c.NPC
        local preset=npc.LOADOUTS and npc.LOADOUTS.POLICE_OFFICER
        if not preset or not npc.give_loadout or not npc.give_loadout(d.gunner,preset) then return fail(c,"loadout unavailable") end
        for _,h in ipairs({d.driver,d.gunner}) do
            if call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,true,false,false)~=false then return fail(c,"actor moved") end
            call("TASK::CLEAR_PED_TASKS","h,b->",h,true)
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
            call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",h,d.car,if h==d.driver then -1 else 0)
        end
        d.limit=d.age+1.5
        return "pending"
    end
    if not same(c,d.car) or c.dead(d.car)~=false then return fail(c,"car lost") end
    if d.age>d.limit then return fail(c,"boarding or motion unconfirmed") end
    if not seated(c,d) then return "pending" end
    if not d.rolling then
        -- An actual car with both seats occupied can wait at the curb.
        -- Do not start the single pass while the player is still far away.
        if v.e and v.e.visiting and c.rt and c.rt.x then
            local fast=c.rt.car and (call("ENTITY::GET_ENTITY_SPEED","h->f32",c.rt.car) or 0)>8
            local gap=(c.rt.x-d.x)^2+(c.rt.y-d.y)^2+((c.rt.z or d.z)-d.z)^2
            if gap>24^2 or fast or (not d.victim and gap>8^2 and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",c.rt.me,d.target,true,false)==false) then
                if not d.victim and not roadside(c,d) then return fail(c,"rival moved") end
                d.waiting=true
                d.age-=c.dt
                return "pending"
            end
            d.waiting=nil
        end
        for _,h in ipairs({d.driver,d.gunner}) do
            call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
            call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",h,255,false)
        end
        call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",d.car,true,true,false)
        drive(c,d,10)
        d.rolling=true
        d.limit=d.age+4
        return "pending"
    end
    local t=progress(c,d)
    if t and t>-23 and t<0 and (call("ENTITY::GET_ENTITY_SPEED","h->f32",d.car) or 0)>1 then
        if not roadside(c,d) then return fail(c,"rival moved") end
        d.elapsed=0
        return "ready"
    end
    return "pending"
end

function api.tick(c:any,v:any)
    local d=v.drive
    if not d or not d.elapsed or not same(c,d.car) or c.dead(d.car)~=false or not alive(c,d.driver)
        or not alive(c,d.gunner) or not seated(c,d) then return true end
    d.elapsed+=c.dt
    local t,cx,cy=progress(c,d)
    if not t or t>36 or d.elapsed>16 then return true end
    if d.leaving then return false end
    local x,y,z=roadside(c,d)
    if not z or t>10 or d.elapsed>7 then
        if d.fired then c.call("TASK::CLEAR_PED_TASKS","h,b->",d.gunner,true) end
        d.leaving=true
        drive(c,d,18)
    elseif (not d.victim or v.e.approached) and (cx-x)^2+(cy-y)^2<25^2 and (c.call("ENTITY::GET_ENTITY_SPEED","h->f32",d.car) or 0)>1 then
        if not d.fired then
            -- The passenger has a ped target and no vehicle target. Keep
            -- the driver's route independent from this combat task.
            c.call("TASK::TASK_DRIVE_BY","h,h,h,v3,f32,i32,b,u32->",d.gunner,d.victim or d.target,zero,x,y,z,30,45,false,0)
            d.fired=d.elapsed
            for _,a in ipairs(d.rivals) do
                if alive(c,a.h) then c.engage(a,d.gunner) end
            end
        elseif not d.checked and d.elapsed-d.fired>1.1 then
            d.checked=true
            if c.call("PED::IS_PED_DOING_DRIVEBY","h->b",d.gunner)==false and
                c.call("PED::IS_PED_SHOOTING","h->b",d.gunner)==false then
                c.call("TASK::TASK_VEHICLE_SHOOT_AT_PED","h,h,f32->",d.gunner,d.victim or d.target,1.0)
            end
        end
    end
    return false
end

-- A cancelled, accepted request can arrive after visitors:cleanup(). Keep
-- polling briefly. Never remove a car with a reserved seat or an occupant.
function parking.sweep(c:any,key:string)
    local d=c.rt[key]
    if not d then return end
    d.waited+=c.dt or 0
    if not d.car and not d.ambiguous then d.car=match(c,d) end
    if d.car and same(c,d.car,d.model) then
        local b=buffer.create(16)
        buffer.writestring(b,0,d.car,16)
        if not d.releaseOnly and not d.deleted and vacant(c,d.car) and d.waited<3 then
            c.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",d.car,true,true)
            c.call("ENTITY::DELETE_ENTITY","buf->",b)
            d.deleted=true
            if c.exists(d.car) then return end
        elseif not d.releaseOnly and d.waited<2 and d.car~=c.rt.car then return
        else
            c.call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",b)
        end
    elseif not d.ambiguous and d.waited<3 then return end
    release(c,d)
    c.rt[key]=nil
end
function parking.clear(c:any,d:any,key:string)
    if not d then return end
    if not d.queued then
        release(c,d)
        return
    end
    d.waited=0
    c.rt[key]=d
    parking.sweep(c,key)
end
function api.sweep(c:any)
    parking.sweep(c,"driveCleanup")
end
function api.clear(c:any,v:any)
    parking.clear(c,v.drive,"driveCleanup")
    v.drive=nil
end
return api
