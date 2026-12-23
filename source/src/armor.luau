-- Shared body-armour grants. Armour absorbs damage before health and is
-- finite. Combat bonuses never raise a ped's health or maximum health.
local Armor={}

-- Nominal armour points granted to rivals and contract targets by tier 1..3.
Armor.RIVAL={30,55,85}

-- Bodyguard vest: standard issue plus Trust, with heavier vests for the
-- Loyal and Cautious traits.
Armor.GUARD={base=45,trust=10,Loyal=75,Cautious=65}

local EPSILON=1e-4

local function total(call,h)
    local value=call("PED::_GET_PED_TOTAL_ARMOUR","h->f32",h)
    if type(value)~="number" or value~=value or value<0 or value==math.huge then return nil end
    return value
end

-- Adds armour up to budget, spread evenly across the body parts that can
-- still take some. Existing armour above the budget is left untouched.
-- Returns whether the ped is protected and its total armour after the call.
function Armor.apply(call,h,budget)
    if type(budget)~="number" or budget~=budget or budget<=0 then return false,0 end
    local before=total(call,h)
    if not before then return false,0 end
    if before>=budget then return true,before end
    local slots={}
    for z=0,5 do
        local cap=call("PED::_GET_PED_MAX_ARMOUR_ON_BODY_PART","h,i32->f32",h,z)
        if type(cap)=="number" and cap==cap and cap>0 and cap<math.huge then
            local equipped=if before>0 then call("PED::_GET_PED_ARMOUR_ON_BODY_PART","h,i32->f32",h,z) else 0
            if type(equipped)=="number" and equipped==equipped and equipped>=0 and equipped<math.huge and cap>equipped then
                table.insert(slots,{z=z,cap=cap,now=equipped,room=cap-equipped})
            end
        end
    end
    if #slots==0 then return before>0,before end
    local remaining=budget-before
    while remaining>EPSILON do
        local active=0
        for _,slot in ipairs(slots) do if slot.room>EPSILON then active+=1 end end
        if active==0 then break end
        local share=remaining/active
        for _,slot in ipairs(slots) do
            if slot.room>EPSILON then
                local added=math.min(share,slot.room)
                slot.room-=added
                remaining-=added
            end
        end
    end
    for _,slot in ipairs(slots) do
        local target=slot.cap-slot.room
        if target>slot.now+EPSILON then
            call("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART","h,f32,i32,b->",h,target,slot.z,false)
        end
    end
    local after=total(call,h)
    return after~=nil and after>0,after or 0
end

return Armor
