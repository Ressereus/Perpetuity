-- Preview and combat use the same rank floor. A job does not confer a
-- permanent rivalry, and a personal rival never gets two sets of bonuses.
local Armor=Armor or require("./armor")
local function targetTier(j,p)
    if not j or not p or not p.uid or p.uid~=j.uid or p.fallen or p.due then return end
    local rank=if j.rank=="Boss" then 3 elseif j.rank=="Captain" then 2 else 1
    return math.clamp(math.max(rank,p.tier or 0),1,3)
end
local function rivals(call,exists,NPC,rt)
    local seen={}
    local function prepare(a,hurt,job)
        local h,p=a.h,a.identity
        if not p or p.fallen or p.due or a.checked==p.uid then return end
        -- An officer may already be on screen when the player accepts.
        -- Seeing an ordinary officer during the offer consumes no attempt.
        local strength=(job and job.active and targetTier(job,p)) or p.tier
        if not strength or not h or not exists(h) then return end
        a.checked=p.uid
        if seen[h] then return end
        for key in pairs(seen) do if not exists(key) then seen[key]=nil end end
        seen[h]=true
        if hurt or a.down or a.prone or a.hitActive or a.lastState=="Wounded" or (a.observation and a.observation.hurt)
            or h==rt.me or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=true then return end
        local max=call("PED::GET_PED_MAX_HEALTH","h->i32",h)
        local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        if type(max)~="number" or max<=0 or hp~=max then return end
        local tier=math.clamp(strength,1,3)
        -- The same tier should feel different after a personality change.
        -- Preserve a better stock marksman and don't reset an ongoing task.
        local accuracy=28+14*tier+(if p.trait=="Bold" then 10 elseif p.trait=="Resourceful" then 5 else 0)
        local prior=call("PED::GET_PED_ACCURACY","h->i32",h)
        if type(prior)~="number" or prior<accuracy then
            call("PED::SET_PED_ACCURACY","h,i32->",h,accuracy)
        end
        call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,if tier==1 then 1 else 2)
        -- Durability comes from a finite vest, never from extra health.
        local protected=Armor.apply(call,h,Armor.RIVAL[tier])
        if not protected then
            call("PED::_SET_TOTAL_PED_DAMAGE_MODIFIER","h,f32->",h,1-(.05+.04*tier))
        end
        call("PED::_SET_STAMINA_DEPLETION_MULTIPLIER","h,f32->",h,1-.1*tier)
        call("PED::_SET_STAMINA_RECHARGE_MULTIPLIER","h,f32->",h,1+.1*tier)
        -- A supported NPC inventory preset. No model, faction or behavior swap.
        local preset=NPC and NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
        if preset and NPC.give_loadout then pcall(NPC.give_loadout,h,preset) end
    end
    return prepare,targetTier
end
return rivals
