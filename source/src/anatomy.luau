-- Fictional hit paths for the journal only. Work in the recorded actor's
-- frame, so the same hit stays on the same side when they turn or fall.
-- No damage, AI or saved journal data is changed by opening a report.
local boneNames={
    ["Left upper arm"]="Left humerus",["Right upper arm"]="Right humerus",
    ["Left forearm"]="Left radius and ulna",["Right forearm"]="Right radius and ulna",
    ["Left thigh"]="Left femur",["Right thigh"]="Right femur",
    ["Left calf"]="Left tibia and fibula",["Right calf"]="Right tibia and fibula",
    ["Left clavicle"]="Left clavicle",["Right clavicle"]="Right clavicle",
    ["Left hand"]="Left hand bones",["Right hand"]="Right hand bones",
    ["Left foot"]="Left foot bones",["Right foot"]="Right foot bones",
    Neck="Cervical spine",Head="Skull",Pelvis="Pelvis",
}
local function offset(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function unit(a)
    local d=math.sqrt(dot(a,a))
    if d>.001 then return {a[1]/d,a[2]/d,a[3]/d},d end
end
local function cross(a,b)
    return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]}
end
local function body(hit)
    if type(hit.pose)~="string" or #hit.pose>600 then return end
    local p={}
    for id,a,b,c in hit.pose:gmatch("(%d+),(%-?%d+),(%-?%d+),(%-?%d+)") do
        local v={tonumber(a),tonumber(b),tonumber(c)}
        if dot(v,v)<9000^2 then p[tonumber(id)]=v end
    end
    if not (p[1] and p[6] and p[9]) then return end
    local l,r=offset(p[6],p[1]),offset(p[9],p[1])
    local up,h=unit({l[1]+r[1],l[2]+r[2],l[3]+r[3]})
    local axis,w=unit(offset(l,r))
    if not up or not axis or h<480 or h>1600 or w<180 or w>780 then return end
    local front=unit(cross(axis,up))
    if not front then return end
    local side=cross(up,front)
    local function localPoint(v)
        return {dot(v,side)*394/w,dot(v,up)*980/h,dot(v,front)*394/w}
    end
    local from=p[22]
    local point=p[28] or p[hit.joint]
    if not point then return end
    local d=from and math.abs(dot(from,from)-1000000)<20000 and unit(localPoint(from)) or nil
    return localPoint(offset(point,p[1])),d,p[28]~=nil
end
-- Compact volumes in the viewer's neutral proportions. Intersect the
-- estimated path with each volume and list crossings nearest source first.
local volumes={
    {"Left lung",76,356,0,60,103,79},
    {"Right lung",-76,356,0,60,103,79},
    {"Heart",24,328,35,47,57,47},
    {"Liver",-53,228,8,77,52,71},
    {"Spleen",83,231,-11,34,46,47},
    {"Stomach",42,219,38,49,44,41},
    {"Left kidney",65,174,-50,30,50,31},
    {"Right kidney",-65,162,-50,30,50,31},
    {"Small intestine",0,127,21,86,62,58},
    {"Lower intestine",0,39,-18,84,62,51},
    {"Bladder",0,-13,32,43,35,40},
}
local function crossings(q,d,measured,grade,start)
    local dist=if grade==4 then 253 elseif grade==3 then 176 else 86
    local entry=if measured then 0 else 116
    local list={}
    for _,v in ipairs(volumes) do
        local a,b,c=0,0,-1
        for i=1,3 do
            local u=(q[i]-v[1+i])/v[4+i]
            local k=d[i]/v[4+i]
            a+=k*k b+=u*k c+=u*u
        end
        local det=b*b-a*c
        if det<0 then continue end
        local near=(-b+math.sqrt(det))/a
        local far=(-b-math.sqrt(det))/a
        if math.min(entry,near)-math.max(entry-dist,far)>6 then
            table.insert(list,{v[1],near})
        end
    end
    table.sort(list,function(a,b) return a[2]>b[2] end)
    local path={start}
    for i=1,math.min(#list,2) do table.insert(path,list[i][1]) end
    return table.concat(path,", ")
end
return function(hit)
    if not hit.region or not hit.projectile then return end
    local part=hit.part or hit.region
    local q,d,measured=body(hit)
    local low=hit.region=="Pelvis" or part:find("thigh") or part=="Lower spine"
    if low and measured and math.abs(q[1])<=61 and q[2]>=-149 and q[2]<=-18 and q[3]>=-24 then
        hit.part="Groin"
        hit.region="Pelvis"
        part="Groin"
    end
    local grade=hit.severity
    if not grade or grade<2 then return end
    if hit.region=="Torso" or hit.region=="Pelvis" then
        if not q or not d then return end
        local first=part
        if part~="Groin" then
            first=if q[2]<80 then "Pelvis" elseif q[2]<225 then "Abdomen"
                elseif q[2]<330 then "Lower ribs" else "Upper ribs"
        end
        hit.path=crossings(q,d,measured,grade,first)
    elseif grade>=3 then
        hit.path=boneNames[part]
        if part=="Head" and grade==4 then hit.path="Skull, Brain" end
    end
end
