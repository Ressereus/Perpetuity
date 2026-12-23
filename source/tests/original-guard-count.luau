local Systems,World,Settings=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local peopleLib=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local LocalSpawns=peopleLib.localSpawns
local Residents=require("../src/residents")
local siteId=10
local site=World.sites[siteId]
assert(site.label=="Saber Shipping Yard" and site.owner=="Guardia")
local model,offs=next(Residents[siteId])
local roles={}
for slot,id in ipairs(World.groups.Guardia.models) do roles[string.upper(id)]={owner="Guardia",slot=math.min(3,slot)} end
assert(roles[string.upper(model)] and roles[string.upper(model)].owner=="Guardia")
local base={x=site.x+offs[1]/10,y=site.y+offs[2]/10,z=site.z+offs[3]/10,model=model,group=0x2B2C5C38,scripted=true}
local handle="0000000000000001"

local function attempt(opts)
 local state={x=base.x,y=base.y,z=base.z,model=base.model,group=base.group,scripted=base.scripted}
 for k,v in pairs(opts or {}) do state[k]=v end
 local registered={}
 local function call(name,sig,...)
  if name=="ENTITY::GET_ENTITY_MODEL" then return state.model end
  if name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return state.scripted end
  if name=="PED::IS_PED_HUMAN" then return true end
  if name=="PED::IS_PED_A_PLAYER" or name=="PED::_IS_PED_A_COP" then return false end
  if name=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" or name=="PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then return state.group end
  return nil
 end
 local function exists(h) return h==handle end
 local function dead(h) return false end
 local function pos(h) return state.x,state.y,state.z end
 local function closest() return nil end
 local function norm(v) return string.upper(v) end
 local function log() end
 local loaded={}
 local rt={me=string.rep("p",16),x=site.x,y=site.y,z=site.z,actors={},scene=nil}
 local s={i=siteId,owner="Guardia",center=site,roster={},since=0}
 rt.scene=s
 local function register(scene,h,owner,role,resident,confirmed)
  registered[#registered+1]={h=h,owner=owner,role=role,resident=resident,confirmed=confirmed}
  local row={h=h,owner=owner,role=role,resident=resident,confirmed=confirmed}
  scene.roster[h]=row; rt.actors[#rt.actors+1]=row
  return row
 end
 local L=LocalSpawns(World,loaded,call,exists,dead,pos,closest,norm,log)
 L.posts(s,rt,roles,register,function(h) return state.named and "Named" or nil end)
 s.bind(handle,state.model,state.x,state.y,state.z)
 return registered,s,rt
end

local r=attempt()
print("scripted original guard at authored post -> registered",#r)
for i,x in ipairs(r) do print(" ",x.role,x.owner,x.resident,x.confirmed) end
assert(#r==1 and r[1].role=="guard" and r[1].owner=="Guardia")
local r2=attempt({x=base.x+100,y=base.y})
assert(#r2==0,"guard far from any authored post must not register")
local r3=attempt({scripted=false})
assert(#r3==0,"unscripted original guard must not register")
local r4=attempt({group=0x35ABD691})
assert(#r4==0,"guard of another faction must not register")
local r5=attempt({named=true})
assert(#r5==0,"named resident must not register")
print("PASS original-owner authored guard registration; lookalikes rejected")
return true
