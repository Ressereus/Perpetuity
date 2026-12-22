-- Standalone Luau CLI. Exercise stored impacts through the same decoder
-- and presentation-only estimates used when opening a People report.
local F=require("../src/figure")
local estimate=require("../src/injuries")
local function freeze(v)
    if type(v)~="table" then return v end
    for _,x in pairs(v) do freeze(x) end
    return table.freeze(v)
end
local function view(record,animal)
    local raw=record.track
    local details=freeze(F.details(record,animal))
    local pet=animal and (F.species(animal) or "Animal")
    local a,b=estimate(details,pet),estimate(details,pet)
    assert(a~=details and a~=b and a.track==raw and record.track==raw)
    assert(not details.injury and a.injury==b.injury and a.severity==details.severity)
    if details.frames then
        assert(a.frames~=details.frames and a.frames~=b.frames and #a.frames==#details.frames)
        for k,src in ipairs(details.frames) do
            local d=a.frames[k]
            assert(d~=src and not src.injury and d.injury==b.frames[k].injury)
            assert(d.pose==src.pose and d.bone==src.bone and d.t==src.t and d.severity==src.severity)
        end
        if a.frames[1] then assert(a.injury==a.frames[1].injury and a.severity==a.frames[1].severity) end
    end
    return a
end
local function one(region,bone,grade,pose,animal)
    local r={}
    F.append(r,region,bone,pose,12,nil,false,grade)
    return view(table.freeze(r),animal)
end
-- Shoulder axis and source in the recorded coordinate system. Turning
-- the actor reverses left/right even when the source hasn't moved.
local shoulders="6,220,410,10 9,-220,410,10 "
local left=shoulders.."22,1000,0,0"
local right=shoulders.."22,-1000,0,0"
local turned="6,-220,410,10 9,220,410,10 22,1000,0,0"
local r={}
F.append(r,"Torso",24818,left,10,nil,false,1)
F.append(r,"Torso",24818,left,11,nil,false,2)
F.append(r,"Torso",24818,left,12,nil,false,3)
F.append(r,"Torso",24818,right,13,nil,false,4)
F.append(r,"Torso",24818,turned,14,nil,false,3)
local track=r.track
local report=view(table.freeze(r))
assert(report.track==track and #report.frames==5 and not r.frames and not r.injury)
local expected={"Rib damage and right lung injury","Rib damage and right lung injury",
    "Rib damage and left lung injury","Chest wall injury","Soft tissue wound"}
for k,hit in ipairs(report.frames) do
    assert(hit.injury==expected[k] and hit.t==15-k and hit.severity==({3,4,3,2,1})[k])
end
assert(one("Torso",24817,3,left).injury=="Spleen injury and internal bleeding")
assert(one("Torso",23553,3,right).injury=="Liver injury and internal bleeding")
assert(one("Torso",24817,2,right).injury=="Abdominal wall injury")
-- Frontal direction, no source, invalid vectors and coincident shoulders
-- all leave the side unspecified. Avoid inventing lateral information.
for _,pose in ipairs({shoulders.."22,0,0,1000",shoulders,shoulders.."22,52,0,0",
        "6,50,410,10 9,50,410,10 22,1000,0,0",left..string.rep(" ",610),"bad"}) do
    assert(one("Torso",24818,3,pose).injury=="Broken ribs and lung trauma")
    assert(one("Torso",24817,4,pose).injury=="Internal abdominal bleeding")
end
assert(one("Pelvis",11816,3).injury=="Pelvic fracture")
assert(one("Pelvis",11816,4).injury=="Shattered pelvis")
assert(one("Left arm",61163,3).injury=="Forearm fracture")
assert(one("Right leg",51826,4).injury=="Fractured femur")
assert(one("Head",39317,3).injury=="Neck trauma with internal bleeding")
assert(one("Head",31086,1).injury=="Scalp wound")
assert(view({region="Torso",part="Upper spine",caption="Baseball Bat",severity=2}).injury=="Bruised ribs")
assert(view({region="Left arm",caption="Knife",severity=3}).injury=="Tendon and muscle damage")
assert(view({region="Torso",caption="Molotov",severity=3}).injury=="Deep burns")
-- A pre-grade history has no severity. An unknown impact has no region,
-- even if an earlier impact in that same report was located precisely.
local legacy=view({track="Torso/24818/97/"..left.."|Left arm/61163/65/"})
assert(not legacy.severity and not legacy.frames[2].severity)
assert(legacy.injury=="Chest wall injury" and legacy.frames[2].injury=="Muscle injury")
local unknown=view({track="/0/100//s4|Head/31086/97//s1",outcome="Dead"})
assert(not unknown.region and not unknown.injury and unknown.frames[2].injury=="Scalp wound")
assert(not estimate(nil) and not view({}).injury and not view({track="malformed"}).injury)
assert(not view({outcome="Dead",part="Head",severity=4}).injury)
assert(not one("Torso",24818,9,left).severity)
-- The same limb tags have distinct meanings on each animal rig.
local function animal(name,region,bone,part,label)
    local hit=one(region,bone,3,left,name)
    assert(hit.part==part and hit.injury==label,name.." / "..tostring(hit.part).." / "..tostring(hit.injury))
end
animal("German Shepherd","Left arm",61163,"Left foreleg","Leg fracture")
animal("American Alligator","Right leg",51826,"Right hind leg","Leg fracture")
animal("Mockingbird","Left arm",61163,"Left wing","Broken wing")
animal("Hammerhead Shark","Left arm",61163,"Left fin","Torn swimming tissue")
animal("Dolphin","Left arm",61163,"Left flipper","Torn swimming tissue")
animal("Crab","Right arm",28252,"Right claw","Crushed claw")
animal("Turtle","Torso",24818,"Shell","Cracked shell")
animal("Jellyfish","Torso",24818,"Body","Torn bell tissue")
animal("Snake","Torso",24818,"Body","Internal injury")
assert(not one(nil,0,4,nil,"Rottweiler").injury)
animal("Rottweiler","Torso",24818,"Upper spine","Rib damage and chest trauma")
local archived=view({track="Torso/24817/17/|Torso/24818/14/"},"Rottweiler")
assert(archived.part=="Mid spine" and archived.frames[2].part=="Upper spine")
assert(archived.injury=="Severity unknown" and not archived.frames[2].severity)
print("PASS immutable five-impact estimates, source side, grades, legacy and unknown impacts, nine animal rigs")
