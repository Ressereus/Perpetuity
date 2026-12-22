-- 1.0.2.1 exposes the tool and the camera separately. "Binoculars" is
-- also a timecycle preset, so a visual effect alone cannot prove use.
local binoculars=0x9B1C613C -- weaponspec_tool_binoculars_default
local empty=string.rep("\0",16)
local function yes(value)
    return value==true or value==1
end
local function validFov(value)
    return type(value)=="number" and value>=1 and value<180
end
local base=150*math.tan(math.rad(12))
return function(call)
    local item=buffer.create(16)
    local previous,equipped
    local actor,sampled,raised,reach,fov
    return function(me,now)
        if type(me)~="string" or #me~=16 or me==empty then actor=nil return false end
        -- One equipment query per sample in normal play. Refresh faster
        -- with binoculars in hand and immediately on a character switch.
        if actor==me and now>=sampled and now-sampled<(if equipped then 40 else 75) then return raised,reach,fov end
        actor,sampled,raised,reach,fov=me,now,false,nil,nil
        buffer.fill(item,0,0)
        if not yes(call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",me,item,0,false)) then return false end
        local hash=buffer.readu32(item,0)
        if hash~=previous then
            local group=hash==binoculars or (hash~=0 and call("WEAPON::_IS_WEAPON_BINOCULARS","u32->b",hash))
            -- Don't permanently cache a failed native lookup as a non-tool.
            previous=if group~=nil then hash else nil
            equipped=yes(group)
        end
        if not equipped then return false end
        fov=call("CAMERA::GET_FINAL_RENDERED_CAM_FOV","->f32")
        if not validFov(fov) then fov=call("CAMERA::GET_GAMEPLAY_CAM_FOV","->f32") end
        if not validFov(fov) then fov=nil end
        raised=(fov and fov<35) or yes(call("CAMERA::IS_FIRST_PERSON_AIM_CAM_ACTIVE","->b"))
            or yes(call("CAMERA::IS_AIM_CAM_ACTIVE","->b"))
        -- Equal apparent size at 150 m / 24 degrees. Wider or unreported
        -- binocular views keep the base distance. Limit maximum zoom to 300 m.
        if raised then reach=if fov then math.clamp(math.floor(base/math.tan(math.rad(fov/2))+.5),150,300) else 150 end
        return raised,reach,fov
    end
end
