-- Standalone Luau. A rival holding a base it did not start with gets its own
-- red-tile crest; normal holdings keep the original gold asset namespace.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
local S=require("../src/sim")(C,cfg)
local make=require("../src/markers")
local tiles={S4S="s4s",M7="m7",Kingfishers="kingfishers",FinalChapter="finalchapter",Kolt="kolt",
    Polilla="polilla",PTT="ptt",Guardia="guardia",Independent="independent"}

local w=S.new(404)
w.job,w.war,w.plan,w.claim=nil,nil,nil,nil
w.options={sites=true}
local active={}
for i,p in ipairs(C.sites) do if not p.retired then table.insert(active,i) end end

local nextId,rows,styles,sprites,names,blips=10,{},{},{},{},{}
local function id() nextId+=1 return nextId end
local api={}
function api.row_add(name,opts) rows[id()]={name=name,opts=opts} return nextId end
function api.row_remove(h) rows[h]=nil return true end
function api.style_add(name,opts) local h=id() names["style:"..name]=h styles[h]={name=name,opts=opts} return h end
function api.style_remove(h) styles[h]=nil return true end
function api.sprite_add(name,opts) local h=id() names["sprite:"..name]=h sprites[h]={name=name,opts=opts} return h end
function api.sprite_remove(h) sprites[h]=nil return true end

local tracker={}
function tracker:add_coord_blip(x,y,z,opts) local h=id() blips[h]={x=x,y=y,z=z,style=opts.style} return h end
function tracker:remove_blip(h) blips[h]=nil end
function tracker:tick() end
function tracker:cleanup() assert(not next(blips),"leaked blip") end
local function native(name,sig,h)
    if name=="MAP::GET_BLIP_COORDS" then local b=blips[h] if b then return b.x,b.y,b.z end
    elseif name=="MAP::DOES_BLIP_EXIST" then return blips[h]~=nil end
end
local nav={BlipTracker={new=function() return tracker end},COLORS={RED=1,YELLOW=2,WHITE=3}}
local map=make({gameui={map=api},native={call=native}},nav,C,function()end,S,cfg)
local function spin(n) for _=1,n or 1 do w.t+=.02 map.update(w,nil,0,0) end end
local function count(t) local n=0 for _ in pairs(t) do n+=1 end return n end

local s4sSite
for _,i in ipairs(active) do if w.bases[i].owner=="S4S" then s4sSite=i break end end
assert(s4sSite)
local other
for _,i in ipairs(active) do if w.bases[i].owner~="S4S" and w.bases[i].owner~="Kolt" then other=i break end end
assert(other)

-- S4S's usual base stays hidden and never requests the stolen artwork.
spin(30)
assert(count(blips)==0 and names["style:gang_tile_stolen_v1_S4S"]==nil)

-- Every rival organization has a dedicated red-tile crest for a stolen base.
for owner,tile in pairs(tiles) do
    if owner=="S4S" then
        w.bases[other].owner=owner
        w.bases[s4sSite].owner=if w.bases[s4sSite].owner=="S4S" then "M7" else w.bases[s4sSite].owner
    else
        w.bases[other].owner=w.bases[other].owner
        w.bases[s4sSite].owner=owner
    end
    spin(30)
    local styleName="gang_tile_stolen_v1_"..owner
    local spriteName=styleName
    assert(names["style:"..styleName],"missing stolen style for "..owner)
    assert(names["sprite:"..spriteName],"missing stolen sprite for "..owner)
    local sprite=sprites[names["sprite:"..spriteName]].opts
    assert(sprite.image=="perpetuity/gangicons/stolen/"..tile..".png",sprite.image)
    assert(sprite.shape=="rounded" and sprite.fit=="inside")
    assert(sprite.rim_color==0xFF8A7A and sprite.ground==0xB63A48,"wrong stolen tile colours for "..owner)
    local style=styles[names["style:"..styleName]].opts
    assert(style.sprite==names["sprite:"..spriteName])
    assert(style.parent==0xFA79D23F,"stolen crest must stay on the property map layer")
    local found
    for _,b in pairs(blips) do if b.style==names["style:"..styleName] then found=b end end
    assert(found,"stolen base is not drawn with "..styleName)
    assert(names["sprite:gang_tile_v1_"..owner]==nil,"stolen base requested the normal gold tile")
    w.bases[other].owner=C.sites[other].owner
end

-- A crew-owned base still uses the crew clock, never a clan's stolen crest.
local crewSite=active[1]
assert(S.change(w,crewSite,"Crew",w.bases[crewSite].head.uid,"Takeover"))
spin(30)
assert(names["style:role_tile_v1_Takeover"])
assert(names["style:gang_tile_stolen_v1_Crew"]==nil)
map.stop()
assert(not next(rows) and not next(styles) and not next(sprites) and not next(blips))
print("PASS nine red stolen crests, isolated namespace, property layer and crew takeover untouched")
