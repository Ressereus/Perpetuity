-- Standalone Luau test with a synthetic actor per tier.
local rivals=require("../src/rivals")
local rows={}
local function call(k,s,h,a)
    local row=rows[h]
    if k=="PED::IS_PED_HUMAN" then return true end
    if k=="PED::IS_PED_A_PLAYER" then return h=="player" end
    if k=="PED::IS_PED_INCAPACITATED" then return false end
    if k=="PED::GET_PED_MAX_HEALTH" then return row.max end
    if k=="ENTITY::GET_ENTITY_HEALTH" then return row.hp end
    if k=="PED::GET_PED_ACCURACY" then return row.aim end
    if k=="PED::SET_PED_MAX_HEALTH" then row.max=a end
    if k=="ENTITY::SET_ENTITY_HEALTH" then row.hp=a end
    if k=="PED::SET_PED_ACCURACY" then assert(s=="h,i32->") row.aim=a end
    if k=="PED::SET_PED_COMBAT_ABILITY" then assert(s=="h,i32->") row.ability=a end
    assert(k~="PED::SET_PED_COMBAT_ATTRIBUTES")
end
local apply=rivals(call,function(h) return rows[h]~=nil end,nil,{me="player"})
local function person(id,tier,trait,aim,hurt)
    local row={hp=100,max=100,aim=aim}
    rows[id]=row
    local a={identity={uid=id,tier=tier,trait=trait},h=id}
    apply(a,hurt)
    return row,a
end
local one=person(1,1,"Cautious")
local two=person(2,2,"Resourceful")
local three,a=person(3,3,"Bold")
assert(one.aim==42 and one.ability==1 and one.max==200)
assert(two.aim==61 and two.ability==2 and two.max==300)
assert(three.aim==80 and three.ability==2 and three.max==400)
three.hp=3
apply(a,false)
assert(three.hp==3)
assert(person(4,1,"Bold",93).aim==93)
assert(not person(5,2,"Bold",nil,true).ability)
assert(not person("player",3,"Bold").ability)
assert(not person(7,nil,"Bold").ability)
print("PASS tiered rival ability and aim, preserved marksmanship, no restacking or player buffs")
