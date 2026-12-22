local H=require("../src/hunts")
local places=require("../src/venues")
local files=require("../src/cases")
local w={rng=12345,t=1,dogSent=1,rep=12,serial=50}
local seen,lines={},{}
for ch=1,50 do
    local j=H.make(w,ch)
    local h=j.hunt
    local tip=assert(places[h.index].tip)
    assert(h.edition==2 and h.limit==places[h.index].limit and h.tip==nil)
    assert(not seen[h.index] and not lines[tip])
    seen[h.index]=true lines[tip]=true
    local function letter()
        local text=H.brief(h,ch)
        for _,part in ipairs({j.name,h.label,tip,files[ch].life,files[ch].lie}) do
            assert(text:find(part,1,true),part)
        end
        assert(h.radius==places[h.index].radius and not h.found and not h.lastX)
        return text
    end
    assert(letter():find("I'd start",1,true))
    for i,dir in ipairs({"east","northeast","north","northwest","west","southwest","south","southeast"}) do
        local r=h.radius*.5
        local a=(i-1)*math.pi/4
        h.field=H.sector(h,h.x+math.cos(a)*r,h.y+math.sin(a)*r)
        assert(letter():find("Look "..dir.." of "..h.label..", about halfway out.",1,true))
    end
    h.street="Example Lane"
    assert(letter():find(h.street,1,true))
    H.restoreRadius(j)
    assert(not h.street and not h.field)
    assert(H.sector(h,h.x,h.y)=="right by the pin")
    assert(H.sector(h,h.x+22,h.y):find("close in"))
    assert(H.sector(h,h.x,h.y-h.radius*.9):find("toward the edge"))
end
local h=table.clone(places[43])
assert(h.label=="Leonida Truck Stop")
h.index,h.edition,h.tip=43,2,nil
h.field=H.sector(h,-3188.1,-2962.9)
assert(H.brief(h,1):find("east of Leonida Truck Stop, about halfway out. Try the tree line",1,true))
print("PASS 50 unique directions, 400 bearings, street and alternate landing hints, journal and search zone retained")
