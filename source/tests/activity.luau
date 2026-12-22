-- Standalone Luau CLI. Exercises the scheduler with fixed clocks and a fake director.
local activity=require("../src/activity")
local C=require("../src/catalog")
local function visit(i,hour)
    local c=C.sites[i]
    local w={t=5,lastCalendar=(hour or 11)*3600,bases={[i]={owner=C.player,head={uid=14}}}}
    local s={owner=C.player,uid=14,center=c,i=i,since=0,guest={},roster={}}
    local rt={scene=s,ready=true,me="player",focus="manager",x=c.x+15,y=c.y,z=c.z,actors={}}
    local function post(role,h)
        local a={h=h,role=role,identity={uid=if role=="head" then 14 else 15},
            onDuty=true,site=i,group=45,model="0X4A",owner=C.player}
        s.roster[h]=a
        table.insert(rt.actors,a)
        return a
    end
    local p=post("head","manager")
    local g=post("guard","guard")
    local starts={}
    local env={w=w,s=s,rt=rt,p=p,g=g,starts=starts}
    local function call(k,sig,h)
        if env.missing==k then return nil end
        if env.danger==k then return true end
        if k=="ENTITY::GET_ENTITY_COORDS" then return c.x+3,c.y,c.z end
        if k=="ENTITY::GET_ENTITY_MODEL" then return "0x4a" end
        if k=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return 45 end
        if k=="PED::IS_PED_HUMAN" then return true end
        if k=="PED::IS_PED_USING_ANY_SCENARIO" then return env.busy==h end
        if k=="ENTITY::GET_ENTITY_SPEED" then return env.speed or 0 end
        if k=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return env.wanted or 0 end
        assert(sig:sub(-3)=="->b","Unexpected action "..k)
        return false
    end
    local NPC={}
    function NPC.set_scenario(h,name,opt)
        table.insert(starts,{h=h,name=name,options=opt})
        if env.reject=="throw" then error("Unsupported helper") end
        if env.reject then return false end
        if not env.ignored then env.busy=h end
        return true
    end
    env.NPC=NPC
    function env.tick(t)
        w.t=t
        activity(w,s,rt,NPC,call,function(h) return h~=env.gone end,function(h) return h==env.killed end)
    end
    return env
end
local visited=0
for i,c in ipairs(C.sites) do
    local v=visit(i)
    v.tick(2)
    assert(#v.starts==0,"Too early")
    v.tick(5)
    if c.retired then assert(#v.starts==0) continue end
    visited+=1
    assert(v.starts[1].h=="manager" and v.starts[1].options.duration_ms==7000 and v.starts[1].options.keep_blocking)
    for n=51,159 do v.tick(n/10) end
    assert(#v.starts==1,"Duplicate from near-frame or stale clock")
    v.busy=nil
    v.tick(16)
    assert(v.starts[2].h=="guard" and v.starts[2].options.duration_ms==5500)
    v.tick(18)
    v.busy=nil
    v.tick(26)
    assert(v.starts[3].h=="manager" and v.starts[3].name~=v.starts[1].name)
    assert(v.w.bases[i].shift==nil and v.w.bases[i].head.shift==nil)
end
assert(visited==38)
print("PASS",visited,"operations, staggered manager and guard routines, retired site excluded")
local function first(i,hour,plan)
    local v=visit(i,hour)
    v.w.plan=plan
    v.tick(5)
    return v.starts[1].name
end
assert(first(7)=="stand_clipboard_inventory")
assert(first(4)=="stand_inspect")
assert(first(34)=="stand_inspect")
assert(first(15)=="stand_checkmap")
assert(first(7,2)=="stand_cellphone_gangvibe")
assert(first(7,11,{site=7,uid=14,at=11.5*3600})=="stand_checkmap")
assert(first(7,11,{site=7,uid=98,at=11.5*3600})=="stand_clipboard_inventory")
assert(first(7,11,{site=4,uid=14,at=11.5*3600})=="stand_clipboard_inventory")
print("PASS business type, night work and real advance raid warning")
for _,change in ipairs({
    function(v) v.rt.scene=nil end,
    function(v) v.rt.me=v.p.h end,
    function(v) v.rt.guard={h=v.p.h} end,
    function(v) v.rt.ready=false end,
    function(v) v.s.roster[v.p.h]=nil end,
    function(v) v.s.handoff=true end,
    function(v) v.s.alert=true end,
    function(v) v.s.battle=true end,
    function(v) v.w.war={site=7} end,
    function(v) v.w.claim={} end,
    function(v) v.w.bases[7].owner="M7" end,
    function(v) v.w.bases[7].head.uid=17 end,
    function(v) v.p.onDuty=nil end,
    function(v) v.p.resident=true end,
    function(v) v.p.model="0XBEEF" end,
    function(v) v.p.group=188 end,
    function(v) v.p.prone=true end,
    function(v) v.p.against="attacker" end,
    function(v) v.p.down=true end,
    function(v) v.p.staff=true end,
    function(v) v.p.identity.uid=198 end,
    function(v) v.gone=v.p.h end,
    function(v) v.killed=v.p.h end,
    function(v) v.speed=1 end,
    function(v) v.wanted=2 end,
    function(v) v.busy=v.p.h end,
    function(v) v.rt.x=v.rt.x-12 end,
    function(v) v.rt.x=v.rt.x+100 end,
    function(v) v.NPC.set_scenario=nil end,
}) do
    local v=visit(7)
    v.g.resident=true
    change(v)
    v.tick(5)
    assert(#v.starts==0,"Replaced a protected actor's task")
end
for _,key in ipairs({"PED::IS_PED_A_PLAYER","PED::_IS_PED_A_COP","PED::IS_PED_IN_ANY_VEHICLE",
    "PED::IS_PED_FLEEING","PED::IS_PED_IN_COMBAT","PED::IS_PED_INCAPACITATED",
    "PED::IS_PED_FALLING","PED::IS_PED_RAGDOLL","PED::IS_PED_SHOOTING","ENTITY::IS_ENTITY_IN_WATER"}) do
    for _,cause in ipairs({"danger","missing"}) do
        local v=visit(7)
        v[cause]=key
        v.tick(5)
        assert(#v.starts==0,key)
    end
end
print("PASS no tasks for residents, player, bodyguard, stale handles, combat or unknown state")
for _,failure in ipairs({"refused","throw","silent"}) do
    local v=visit(7)
    v.g.resident=true
    v.ignored=failure=="silent"
    v.reject=not v.ignored and failure
    for t=5,100 do v.tick(t) end
    assert(#v.starts==3,"Repeated unavailable activity "..failure)
end
local interrupted=visit(7)
interrupted.tick(5)
interrupted.p.onDuty=nil
interrupted.w.war={site=7}
for t=6,26 do interrupted.tick(t) end
assert(#interrupted.starts==1)
print("PASS no reissues during a raid or after repeated rejection")
