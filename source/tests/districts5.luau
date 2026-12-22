-- Standalone Luau check. Compare horizontal distances even on a hillside.
local areas=require("../src/districts")
local sites=require("../src/catalog").sites
local function distance(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
local labels={}
local west,east,south,north=math.huge,-math.huge,math.huge,-math.huge
local nearest,edge,spacing=math.huge,math.huge,math.huge
assert(#areas==50 and #sites>0)
for i=1,50 do
    local a=assert(areas[i])
    local label=string.lower(a.label)
    assert(label:match("%S") and not labels[label],"Duplicate or blank landmark "..a.label)
    labels[label]=true
    assert(math.abs(a.x)<10000 and math.abs(a.y)<10000 and a.z>0 and a.z<300,a.label)
    assert(a.radius>=127.5 and a.radius<=217.5,a.label)
    west,east=math.min(west,a.x),math.max(east,a.x)
    south,north=math.min(south,a.y),math.max(north,a.y)
    for _,s in ipairs(sites) do
        local d=distance(a,s)
        assert(d>500 and d-a.radius/1.5>400 and d-a.radius>320,a.label.." too close to "..s.label)
        nearest,edge=math.min(nearest,d),math.min(edge,d-a.radius)
    end
    for j=1,i-1 do
        local b=areas[j]
        local d=distance(a,b)
        assert(d>400 and d-(a.radius+b.radius)/1.5>240 and d-a.radius-b.radius>95,a.label.." too close to "..b.label)
        spacing=math.min(spacing,d)
    end
end
assert(east-west>8000 and north-south>13000,"Searches clustered in one region")
print(string.format("PASS 50 hunt areas, closest operation %.1f m from center and %.1f m from edge, nearest other hunt %.1f m",nearest,edge,spacing))
