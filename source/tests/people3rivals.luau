-- Standalone Luau CLI with synthetic actors, per-part armour and health writes.
local rivals=require("../src/rivals")
local rows={}
local function armourTotal(row)
    local sum=0
    for _,value in pairs(row.armour or {}) do sum+=value end
    return sum
end
local function call(k,s,h,a,b,c)
    local row=rows[h]
    if k=="PED::IS_PED_HUMAN" then return row.human~=false end
    if k=="PED::IS_PED_A_PLAYER" then return h=="player" end
    if k=="PED::IS_PED_INCAPACITATED" then return false end
    if k=="PED::GET_PED_MAX_HEALTH" then return row.max end
    if k=="ENTITY::GET_ENTITY_HEALTH" then return row.hp end
    if k=="PED::GET_PED_ACCURACY" then return row.aim end
    if k=="PED::SET_PED_MAX_HEALTH" then row.max=a row.boosts=(row.boosts or 0)+1 return end
    if k=="ENTITY::SET_ENTITY_HEALTH" then row.hp=a row.writes=(row.writes or 0)+1 return end
    if k=="PED::SET_PED_ACCURACY" then assert(s=="h,i32->") row.aim=a return end
    if k=="PED::SET_PED_COMBAT_ABILITY" then assert(s=="h,i32->") row.ability=a return end
    if k=="PED::_GET_PED_TOTAL_ARMOUR" then
        assert(s=="h->f32")
        if row.armourDown then return nil end
        return armourTotal(row)
    end
    if k=="PED::_GET_PED_MAX_ARMOUR_ON_BODY_PART" then
        assert(s=="h,i32->f32")
        if row.armourDown then return 0 end
        return (row.caps or {})[a] or 0
    end
    if k=="PED::_GET_PED_ARMOUR_ON_BODY_PART" then
        assert(s=="h,i32->f32")
        return (row.armour or {})[a] or 0
    end
    if k=="PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART" then
        assert(s=="h,f32,i32,b->")
        row.armour=row.armour or {}
        row.armour[b]=a
        row.armourWrites=(row.armourWrites or 0)+1
        return
    end
    if k=="PED::_SET_TOTAL_PED_DAMAGE_MODIFIER" then assert(s=="h,f32->") row.resist=a return end
    if k=="PED::_SET_STAMINA_DEPLETION_MULTIPLIER" or k=="PED::_SET_STAMINA_RECHARGE_MULTIPLIER" then return end
    error("unexpected native "..k)
end
local apply=rivals(call,function(h) return rows[h]~=nil end,nil,{me="player"})
local function person(id,tier,trait,aim,hurt,setup)
    local row={hp=100,max=100,aim=aim,armour={},caps={[0]=25,[1]=25,[2]=25,[3]=25,[4]=25,[5]=25}}
    if setup then setup(row) end
    rows[id]=row
    local a={identity={uid=id,tier=tier,trait=trait},h=id}
    apply(a,hurt)
    return row,a
end
local one,oneActor=person(1,1,"Cautious")
local two=person(2,2,"Resourceful")
local three,threeActor=person(3,3,"Bold")
assert(one.aim==42 and one.ability==1 and one.max==100 and one.hp==100 and not one.boosts and not one.writes)
assert(two.aim==61 and two.ability==2 and two.max==100 and two.hp==100)
assert(three.aim==80 and three.ability==2 and three.max==100 and three.hp==100)
assert(math.abs(armourTotal(one)-30)<.001 and not one.resist)
assert(math.abs(armourTotal(two)-55)<.001 and not two.resist)
assert(math.abs(armourTotal(three)-85)<.001 and not three.resist)
-- The same actor is never topped up or boosted twice.
apply(oneActor,false)
assert(math.abs(armourTotal(one)-30)<.001 and not one.boosts and not one.writes)
three.hp=3
apply(threeActor,false)
assert(three.hp==3 and math.abs(armourTotal(three)-85)<.001)
-- Stronger stock equipment is preserved; partial armour is topped up to budget.
local heavy=person(6,1,"Cautious",nil,nil,function(row) row.armour={[0]=25,[1]=25,[2]=25,[3]=25,[4]=25,[5]=25} end)
assert(math.abs(armourTotal(heavy)-150)<.001 and not heavy.armourWrites and not heavy.resist)
local partial=person(7,2,"Resourceful",nil,nil,function(row) row.armour={[0]=10} end)
assert(math.abs(armourTotal(partial)-55)<.001 and not partial.resist)
assert(math.abs(partial.armour[0]-17.5)<.001 and math.abs(partial.armour[5]-7.5)<.001)
-- A vest is capped by what the body parts can carry, never by extra health.
local capped=person(16,3,"Bold",nil,nil,function(row) row.caps={[0]=10,[1]=10,[2]=10,[3]=10,[4]=10,[5]=10} end)
assert(math.abs(armourTotal(capped)-60)<.001 and not capped.resist and not capped.boosts)
-- If the armour natives fail, the small incoming-damage fallback still applies.
local fallbackResists={.91,.87,.83}
for tier=1,3 do
    local fallback=person(7+tier,tier,"Bold",nil,nil,function(row) row.armourDown=true end)
    assert(fallback.max==100 and fallback.hp==100 and armourTotal(fallback)==0 and not fallback.boosts and not fallback.writes)
    assert(math.abs(fallback.resist-fallbackResists[tier])<.001)
end
assert(person(11,1,"Bold",93).aim==93)
local hurt=person(12,2,"Bold",nil,true)
assert(not hurt.ability and not hurt.aim and not hurt.resist and armourTotal(hurt)==0)
local player=person("player",3,"Bold")
assert(not player.ability and not player.resist and armourTotal(player)==0)
local untiered=person(14,nil,"Bold")
assert(not untiered.ability and not untiered.resist and armourTotal(untiered)==0)
local animal=person(15,3,"Bold",nil,nil,function(row) row.human=false end)
assert(not animal.ability and not animal.resist and armourTotal(animal)==0)
print("PASS tiered rival aim and ability, armour only without health boosts, stronger kit preserved, fallback and exclusions")
