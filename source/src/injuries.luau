-- Fictional, deterministic encounter notes. Never update health or campaign
-- outcomes here. Legacy hits have no severity and stay explicitly unspecific.
local trace=Anatomy or require("./anatomy")
local function side(pose)
    if not pose or #pose>600 then return end
    local points={}
    for i,x,y,z in pose:gmatch("(%d+),(%-?%d+),(%-?%d+),(%-?%d+)") do
        i=tonumber(i)
        if i==6 or i==9 or i==22 then points[i]={tonumber(x),tonumber(y),tonumber(z)} end
    end
    local left,right,toward=points[6],points[9],points[22]
    if not left or not right or not toward then return end
    local dot,n,m=0,0,0
    for k=1,3 do
        local a,b=left[k]-right[k],toward[k]
        dot+=a*b n+=a*a m+=b*b
    end
    if n<10000 or n>1100000 or m<980000 or m>1020000 then return end
    local lateral=dot/math.sqrt(n*m)
    if math.abs(lateral)>.47 then return if lateral>0 then "left" else "right" end
end
local function animal(part,strong,species)
    if species=="Jellyfish" then return if strong then "Torn bell tissue" else "Surface damage" end
    if part=="Shell" then return if strong then "Cracked shell" else "Chipped shell" end
    if part:find("wing") then return if strong then "Broken wing" else "Wing injury" end
    if part:find("fin") or part:find("flipper") then return if strong then "Torn swimming tissue" else "Surface wound" end
    if part=="Tail" then return if strong then "Severe tail injury" else "Tail wound" end
    if part:find("claw") then return if strong then "Crushed claw" else "Claw damage" end
    if part:find("leg") then return if strong then "Leg fracture" else "Soft tissue injury" end
    if part=="Head" then return if strong then "Severe head trauma" else "Head wound" end
    if part=="Pelvis" then return if strong then "Pelvic fracture" else "Hip injury" end
    return if strong then "Internal injury" else "Surface wound"
end
local function estimate(hit,pet)
    local part=hit.part or hit.region
    if not part or not hit.region then return end
    local grade=hit.severity
    local severe=grade and grade>=3
    local light=grade==1
    local item=hit.caption or ""
    local sharp=item:find("Knife") or item:find("blade") or item=="Cleaver" or item=="Machete"
    local blunt=item:find("Bat") or item:find("Hammer") or item:find("Wrench") or item=="Crowbar" or item=="Mallet"
    if item=="Molotov" then return if severe then "Deep burns" else "Burn injury" end
    if pet and not grade then return "Severity unknown" end
    if pet and part:find("spine") then
        if not severe then return if light then "Soft tissue wound" else "Torso wound" end
        return if part=="Upper spine" then "Rib damage and chest trauma" elseif part=="Lower spine" then "Lower back trauma" else "Internal injury"
    end
    if pet then return animal(part,severe,pet) end
    if part=="Neck" then return if severe then "Neck trauma with internal bleeding" else "Neck wound" end
    if hit.region=="Head" then
        if sharp then return "Scalp laceration" end
        return if severe then "Skull fracture and brain trauma" elseif light then "Scalp wound" else "Concussion"
    end
    if hit.region=="Pelvis" then
        if sharp then return if severe then "Deep pelvic wound" else "Hip laceration" end
        return if grade==4 then "Shattered pelvis" elseif severe then "Pelvic fracture" elseif blunt then "Bruised hip" else "Hip and soft tissue injury"
    end
    if hit.region=="Torso" then
        if light then return if sharp then "Shallow cut" elseif blunt then "Bruising" else "Soft tissue wound" end
        local flank=side(hit.pose)
        if part=="Upper spine" then
            if severe then
                if flank then return "Rib damage and "..flank.." lung injury" end
                return "Broken ribs and lung trauma"
            end
            return if blunt then "Bruised ribs" else "Chest wall injury"
        end
        if part=="Mid spine" or part=="Lower spine" then
            if severe and flank=="left" then return "Spleen injury and internal bleeding" end
            if severe and flank=="right" then return "Liver injury and internal bleeding" end
            if severe then return "Internal abdominal bleeding" end
            return if sharp then "Abdominal laceration" else "Abdominal wall injury"
        end
        return if severe then "Internal bleeding" else "Torso wound"
    end
    if hit.region=="Tail" then return "Tail injury" end
    if sharp then return if severe then "Tendon and muscle damage" else "Laceration" end
    if not severe then return if blunt then "Deep bruising" elseif light then "Surface wound" else "Muscle injury" end
    if part:find("finger") then return "Finger fracture" end
    if part:find("hand") then return "Fractured hand" end
    if part:find("forearm") then return "Forearm fracture" end
    if part:find("upper arm") then return "Fractured upper arm" end
    if part:find("clavicle") then return "Broken collarbone" end
    if part:find("thigh") then return "Fractured femur" end
    if part:find("calf") then return "Broken lower leg" end
    if part:find("foot") or part:find("toes") then return "Foot fracture" end
    return "Deep muscle damage"
end
return function(report,pet)
    if not report then return end
    local r=table.clone(report)
    if r.frames then
        r.frames=table.clone(r.frames)
        for k,item in ipairs(r.frames) do
            local hit=table.clone(item)
            hit.injury=estimate(hit,pet)
            if not pet then trace(hit) end
            r.frames[k]=hit
        end
    end
    r.injury=estimate(r,pet)
    if not pet then trace(r) end
    return r
end
