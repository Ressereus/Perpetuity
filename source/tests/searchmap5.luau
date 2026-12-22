-- Offline test of the 0.5 contract map. The target's old site, the red
-- dispute, the informed officer and the search area use separate positions.
local Markers=require("../src/markers")
local function run(modern,easy)
    local C={player="Crew",sites={},groups={M7={label="M7"},Crew={label="Our crew"}}}
    local w={bases={},options={sites=true},world=0,t=0}
    for i=1,3 do
        C.sites[i]={label="Base "..i,x=i*100,y=10,z=3}
        w.bases[i]={owner="M7",head={name="Officer "..i,uid=i}}
    end
    local S={informed=function(_,i) return i==3 end,located=function() return true end,
        displayName=function(p) return p.name end}
    local state={x=810,y=920,z=8,label="Foxtail Park",radius=240}
    local job={site=1,uid=1,name="Luca Reed",owner="M7",active=true,hunt=state}
    w.job=job
    w.war={site=2,ends=120}
    local nav={COLORS={RED=5,YELLOW=6}}
    local blips,words,styles={},{},{}
    local seq,created,moves,requests,clears=50,0,0,0,0
    local selected,custom,blocked,miss,stopped=nil,false,false,false,0
    local line,route=true,nil
    local function id() seq+=1 return seq end
    local function count(t)
        local n=0
        for _ in pairs(t) do n+=1 end
        return n
    end
    local function at(x,r)
        local found
        for key,b in pairs(blips) do
            if b.x==x and b.radius==r then assert(not found,"duplicate blip") found=key end
        end
        return found
    end
    local function text(key) return words[blips[key].key] end
    local function sprite(key)
        local opts=blips[key].opts
        return if modern then styles[opts.style].sprite else opts.sprite
    end
    local function add(x,y,z,r,opts)
        local key=id()
        blips[key]={x=x,y=y,z=z,radius=r,opts=opts}
        created+=1
        return key
    end
    local tracker={}
    function tracker:add_coord_blip(x,y,z,opts)
        if blocked then return nil end
        return add(x,y,z,nil,opts)
    end
    function tracker:add_radius_blip(x,y,z,r,opts)
        assert(opts.style==0x4A60B7C0)
        if miss then return nil end
        return add(x,y,z,r,opts)
    end
    function tracker:set_blip_coords(key,x,y,z)
        local b=assert(blips[key])
        b.x,b.y,b.z=x,y,z moves+=1 return true
    end
    function tracker:remove_blip(key)
        blips[key]=nil
        if selected==key then selected=nil end
    end
    function tracker:clear_waypoint() clears+=1 custom=false return true end
    function tracker:start_gps_route(slot,x,y,z,opts)
        assert(slot==2 and not route)
        route={x=x,y=y,z=z,entity=opts.entity}
        return true
    end
    function tracker:stop_gps_route(slot) assert(slot==2 and route) stopped+=1 route=nil end
    function tracker:tick() end
    function tracker:cleanup() assert(not next(blips),"marker left on shutdown") end
    nav.BlipTracker={new=function() return tracker end}
    local game={}
    if modern then
        game.map={
            style_add=function(_,opts) local key=id() styles[key]=opts return key end,
            style_remove=function(key) styles[key]=nil return true end}
        function game.text_set(key,value) words[key]=value return true end
        function game.text_clear(key) words[key]=nil return true end
    else
        function game.text_key(value) local key=id() words[key]=value return key end
        function game.text_key_release(key) words[key]=nil return true end
    end
    local function native(name,_,a,b)
        if name=="MAP::_BLIP_SET_TEXT_BY_HASH" then blips[a].key=b return end
        if name=="MAP::GET_BLIP_COORDS" then
            local p=blips[a]
            if p then return p.x,p.y,p.z end
            return 0,0,0
        end
        if name=="MAP::DOES_BLIP_EXIST" then return blips[a]~=nil end
        if name=="MAP::IS_WAYPOINT_ACTIVE" then return custom end
        if name=="PLAYER::GET_PLAYER_INDEX" then return 1 end
        if name=="MAP::_IS_STORED_ROUTE_TO_BLIP" then return selected==b end
        if name=="PATH::GET_GPS_BLIP_ROUTE_FOUND" then return line end
        if name=="PATH::_HAS_ROUTE_IN_GPS_SLOT" or name=="PATH::_IS_PENDING_ROUTE_IN_GPS_SLOT" then return false end
        if name=="MAP::_PLAYER_ADD_ROUTE_TO_BLIP" then requests+=1 selected=b return end
    end
    local vise={native={call=native},gameui=game,joaat=function(name) return 500+tonumber(name:match("(%d+)$")) end}
    local map=Markers(vise,nav,C,function() end,S,{radius=90})
    local actor=string.rep("z",16)
    local function tick(...)
        w.t+=.125
        map.update(w,nil,0,0,...)
        map.navigate(w)
    end
    if easy then
        w.options.easy=true
        job.active=false
        job.flags=table.freeze({identify=true})
        for _=1,8 do tick(actor,899,925,5) end
        assert(not map.destination(w) and not at(810) and not at(810,240) and not at(899))
        job.active=true
        tick()
        local pin,kind=map.destination(w)
        assert(kind=="Target" and pin.id==at(810) and pin.approximate and not pin.handle)
        assert(sprite(pin.id)==0xBC57CCC5 and text(pin.id):find("Target area",1,true) and not at(810,240))
        assert(map.navigate(w,job) and selected==pin.id and requests==1)
        tick(actor,899,925,5)
        assert(at(899)==pin.id and pin.handle==actor and not pin.approximate and text(pin.id):find(job.name,1,true))
        map.refreshTimers(w)
        assert(at(899)==pin.id and pin.handle==actor and not state.found)
        tick()
        assert(at(810)==pin.id and not pin.handle and pin.approximate and not text(pin.id):find("Last known",1,true))
        tick(actor,891,925,5)
        assert(at(891)==pin.id and selected==pin.id and requests==1)
        w.options.easy=false
        tick(actor,891,925,5)
        local area,role=map.destination(w)
        assert(role=="Search" and area.id==at(810) and selected==area.id and requests==2)
        assert(at(810,240) and not at(891) and not state.found and not state.lastX and not w.sightings)
        w.options.easy=true
        tick(actor,912,920,8)
        pin=map.destination(w)
        assert(pin.id==at(912) and pin.id==selected and requests==3 and not at(810,240))
        assert(not state.found and not state.lastX and not state.lastY and not state.lastZ and not w.sightings)
        state.found=true
        w.options.easy=false
        tick(actor,918,922,8)
        assert(pin.id==at(918) and requests==3 and not at(810,240),"real identification must survive disabling Easy contract mode")
        job.active=false
        tick(actor,918,922,8)
        assert(not map.destination(w) and not at(918) and at(200,90) and at(300))
        map.stop()
        assert(not next(words) and not next(styles) and not next(blips))
        return
    end
    map.refreshTimers(w)
    for _=1,80 do tick(actor,899,925,5) end
    local search,kind=map.destination(w)
    local base,red,lead=at(100),at(200,90),at(300)
    assert(kind=="Search" and search.id==at(810) and not search.handle)
    assert(at(810,240) and blips[at(810,240)].opts.color==nav.COLORS.YELLOW)
    assert(red and blips[red].opts.color==nav.COLORS.RED and map.kind(w,2)=="War")
    assert(map.kind(w,1)=="Operation" and text(base):find("Operation",1,true))
    assert(map.kind(w,3)=="Intel" and text(lead):find("Officer 3",1,true))
    assert(text(search.id):find(state.label,1,true) and not text(search.id):find(job.name,1,true))
    map.leader(w,actor,1,899,925,5)
    assert(not at(899) and count(blips)==6 and created==6)
    for key,b in pairs(blips) do
        if not b.radius then assert(sprite(key)~=0xBC57CCC5,"premature crosshair") end
    end
    assert(map.navigate(w,job) and selected==search.id and requests==1)
    -- The target's home changes hands while the search is live.
    w.bases[1].head.uid=55 w.bases[1].vacantUntil=5000
    state.radius=270
    tick(actor,899,925,5)
    assert(not at(810,240) and at(810,270) and selected==search.id)
    state.found=true
    tick(actor,899,925,5)
    local target,role=map.destination(w)
    assert(role=="Target" and target.id==at(899) and target.handle==actor)
    assert(sprite(target.id)==0xBC57CCC5 and text(target.id):find(job.name,1,true))
    assert(requests==2 and selected==target.id and not at(810,270) and not at(810) and at(200,90)==red)
    local serial=created
    for x=900,960 do tick(actor,x,930,6) end
    map.refreshTimers(w)
    assert(at(960)==target.id and selected==target.id and moves==61 and created==serial)
    state.lastX,state.lastY,state.lastZ=954,932,7
    tick()
    assert(at(954)==target.id and not target.handle and text(target.id):find("Last known",1,true))
    map.leader(w,string.rep("a",16),3,305,20,3)
    assert(at(305) and at(954) and text(at(305)):find("Leader",1,true))
    map.clearLeader()
    assert(not at(305) and at(954))
    state.lastX=nil
    tick()
    assert(at(810)==target.id and not at(810,270),"missing last fix should use the search center")
    -- A removed point and a declined ring recover independently.
    blips[target.id]=nil
    for _=1,20 do tick() end
    assert(at(810) and at(810)~=target.id and requests==2)
    state.found=false miss=true
    tick(actor,915,929,4)
    assert(at(810) and not at(810,270) and not at(915))
    miss=false
    for _=1,20 do tick() end
    assert(at(810,270) and map.navigate(w,job))
    custom=true state.found=true
    tick(actor,985,930,6)
    assert(custom and clears==0 and requests==3,"search transition stole the player's waypoint")
    w.job=nil
    tick()
    assert(not at(985) and not map.destination(w) and at(200,90)==red and at(300)==lead)
    custom=false w.job={active=true,site=1,uid=55}
    tick()
    assert(not map.destination(w) and not map.navigate(w,w.job) and requests==3,"routed to a base without a search")
    w.options.sites=false
    map.resetSites()
    state.found=false w.job=job job.site=nil blocked=true
    tick()
    assert(at(810,270) and not at(810))
    blocked=false
    for _=1,20 do tick() end
    line=false
    assert(at(810) and not at(100) and map.navigate(w,job) and selected==at(810))
    for _=1,14 do tick() end
    assert(route and route.x==810 and not route.entity)
    state.found=true
    for _=1,14 do tick(actor,980,930,5) end
    assert(stopped==1 and route and route.entity==actor)
    state.lastX=954
    for _=1,12 do tick() end
    assert(stopped==2 and route and route.x==954 and not route.entity)
    map.stop()
    assert(not next(words) and not next(styles) and not next(blips) and stopped==3 and not route)
end
run(true) run(false)
run(true,true) run(false,true)
print("PASS contract area, GPS, recognition, Easy contract mode before and after streaming, live toggles, last fix, retries and cleanup")
