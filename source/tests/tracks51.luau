-- Replay wildlife hit observations through capture, persistence and projection.
-- No real campaign data, game calls or external renderer required.
local F=require("../src/figure")
local Reports=require("../src/reports")
local Journal=require("../src/history")
local function project(frame,name,yaw,zoom,w,h)
    w,h=w or 504,h or 575
    local segments,points,diamond=0,0,0
    local function inside(x,y)
        assert(x>=0 and y>=0 and x<=w and y<=h,"track outside viewer")
    end
    local function line(x,y,u,v,c,t)
        inside(x,y) inside(u,v)
        if c[1]==1 and t==(if w>400 then 3 else 2) and (x-u)^2+(y-v)^2>1 then segments+=1 end
        if c[1]==1 and t==2.5 then diamond+=1 end
    end
    local function dot(x,y)
        inside(x,y)
        points+=1
        if zoom and zoom>=2 then assert(math.abs(x-w/2)+math.abs(y-h/2)<.01) end
    end
    local mode,bearing,located,estimate=F.draw(line,dot,function() end,0,0,w,h,frame,name,true,yaw or .38,zoom or 1)
    if bearing then assert(segments>=3,"bearing exists but the line was clipped") else assert(segments==0) end
    if estimate then assert(not located and points==0 and diamond==4,"an inferred anchor must be hollow") end
    if located then assert(points==3 and not estimate and diamond==0) end
    return {mode=mode,source=bearing,exact=located,estimated=estimate}
end

-- Prior reports can include a Spine2 tag, shoulder and hip samples, and
-- a source bearing without a separate Spine2 sample in slot 23.
local core="1,0,0,0 2,20,55,-102 3,84,74,-311 4,188,32,-420 5,340,42,-520"
local legacy=table.freeze({track="Torso/4064425807/17/"..core.." 22,-201,44,-979/c908866430/s3|Torso/725592405/14/"..core.." 22,143,38,-989"})
local old=F.details(legacy,"Rottweiler")
assert(old.frames[1].severity==3 and #old.frames==2)
for _,yaw in ipairs({0,.38,1.57,3.14,4.7,5.8}) do
    for _,zoom in ipairs({1,1.4,2.25}) do
        local a=project(old.frames[1],"Rottweiler",yaw,zoom)
        local b=project(old.frames[2],"Rottweiler",yaw,zoom)
        assert(a.estimated and a.source and b.exact and b.source)
    end
end
assert(project(old,"Rottweiler",.38,1,244,280).estimated)
for _,p in ipairs({core,core.." 22,0,0,0",core.." 22,12,0,1",core.." 22,8088,360,0"}) do
    local no=project({region="Torso",bone=4064425807,pose=p},"Rottweiler")
    assert(not no.source and not no.exact and not no.estimated)
end
assert(not project({pose=core.." 22,1000,0,0"},"Rottweiler").source)
assert(not project({region="Torso",bone=4064425807},"Rottweiler").source)
print("PASS legacy partial Spine2 and recorded Spine3, six view rotations, zoom, thumbnail, invalid bearings")

local w={t=37}
local rt={me="player",car="car"}
local tag,source,final,heading,count=0xF242374F,"player",nil,{1,0},1
local joints={}
local function coord(h)
    if h=="player" then return 22,80,8 end
    return 30,60,7
end
local function call(method,_,h,id)
    if method=="PED::GET_PED_LAST_DAMAGE_BONE" then
        if not tag then return false end
        buffer.writeu32(id,0,tag)
        return true
    elseif method=="MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY" then return count
    elseif method=="PED::GET_PED_BONE_INDEX" then return if joints[id] then id%4096 else -1
    elseif method=="PED::GET_PED_BONE_COORDS" then return table.unpack(joints[id])
    elseif method=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return table.unpack(heading)
    elseif method=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then return source
    elseif method=="PED::GET_PED_SOURCE_OF_DEATH" then return final end
end
local journal=Journal.new({get=function() end})
local r=Reports(w,journal,rt,call,coord,function(_,h) return h=="player" end)
local function sample(id,killed,hurt,a)
    w.t+=.1
    a=a or {identity={uid=id},owner="Animal"}
    r.observe("animal",a,killed,hurt)
    local record=journal:detail(id)
    local frame=F.details(record,"Rottweiler")
    return frame,project(frame,"Rottweiler"),a
end
local first,m,a=sample(1,false,true)
assert(m.mode=="Reference pose" and m.source and m.estimated and not m.exact)
assert(first.pose:sub(1,3)=="27," and not first.joint and not first.personal)
assert(not first.track:find("player") and not first.track:find("animal"))
count+=2
joints={[11816]={30,60,7},[31086]={30.5,59.9,7.03}}
tag=31086
local second,p=sample(1,false,true,a)
assert(p.mode=="Partial pose" and p.source and p.exact and #second.frames==2)
assert(project(second.frames[2],"Rottweiler").estimated)
local same=sample(1,false,true,a)
assert(#same.frames==2)
tag=0xF242374F
joints[tag-0x100000000]={30.29,59.95,7}
local measured,q=sample(2,false,true)
assert(measured.joint==23 and q.exact and q.source)
source="other"
local _,otherBone=sample(9,true,true)
assert(otherBone.exact and not otherBone.source and not otherBone.estimated)
joints={}
local _,other=sample(3,true,true)
assert(not other.source)
source=nil final="player"
local _,late,animal=sample(4,true,false)
assert(late.source and animal.observation.final)
source="player" final="other"
local _,crossfire=sample(5,true,true)
assert(not crossfire.source)
source="car" final=nil
local _,car=sample(6,true,true)
assert(not car.source)
source="player" heading={0,0}
local _,bad=sample(7,false,true)
assert(not bad.source)
heading={0,-1} tag=nil
local _,unknown,active=sample(8,true,true)
assert(not unknown.source and not active.observation.final)
tag=31086
local delayed,d=sample(8,true,true,active)
assert(d.source and d.estimated and #delayed.frames==1 and active.observation.final)
assert(not project({region="Head",bone=31086,pose=delayed.pose},false).source)
print("PASS sparse and absent animal skeletons, body heading, source ownership, delayed death tag and immutable history")
-- Source lies on the old .38-radian camera axis. The initial view should
-- expose it. Holding a view must not accumulate transforms or change ink.
local facing=" 22,-367,148,918"
local person="1,0,0,0 2,0,170,0 3,0,380,0 4,0,550,0 5,0,695,20 6,197,490,0 7,270,205,-30 8,352,-58,44 9,-197,490,0 10,-270,205,-30 11,-352,-58,44 12,102,-37,0 13,131,-464,30 14,164,-872,-18 15,196,-940,137 16,-102,-37,0 17,-131,-464,30 18,-164,-872,-18 19,-196,-940,137"
for _,animal in ipairs({"Rottweiler",false}) do
    local pose=(if animal then "1,0,0,0 3,450,14,0 5,770,45,0" else person)..facing
    local f={region="Head",bone=31086,pose=pose}
    local a=F.openAngle(f,animal)
    assert(math.abs(a-.38)>.4)
    local function render(yaw)
        local lines,length={},0
        local no=function()end
        F.draw(function(x,y,u,v,c,t)
            table.insert(lines,("%g,%g,%g,%g"):format(x,y,u,v))
            if t==3 then length+=math.sqrt((x-u)^2+(y-v)^2) end
        end,no,no,0,0,782,575,f,animal,true,yaw,1)
        return table.concat(lines," "),length
    end
    local before,stroke=render(a)
    assert(stroke>48 and render(a)==before,"path or static cache")
    assert(render(a+.5)~=before and render(a)==before,"camera rotation cache")
end
print("PASS animal and human opening angles, static redraw and rotation")
