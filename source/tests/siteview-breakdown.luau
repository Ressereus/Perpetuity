local view=require("../src/siteview")
local site={label="Saber Shipping Yard",x=0,y=0,z=0,owner="Guardia"}
local w={bases={{owner="Guardia",head={uid=20}}},claim=nil,war=nil}
local rt={scene={i=1,owner="Guardia",uid=20,center=site,roster={}},actors={}}
local C={groups={Guardia={label="Guardia"}},player="Crew"}
local S={}
local cfg={countIncapacitated=true,radius=62,spawnRange=170,exitRange=185}
local function read() return view.card(w,rt,C,S,cfg,20) end
local function labelsFor(card)
    local labels={}
    local function noop() end
    view.draw(card,function(n) return n end,function(s) return #s*8 end,noop,noop,noop,
        function(s) if s then labels[s]=true end end,{draw=noop},{})
    return labels
end
local head={role="head",owner="Guardia"}
rt.actors={head}
for uid=101,108 do rt.actors[#rt.actors+1]={role="guard",owner="Guardia",identity={uid=uid}} end
local card=read()
assert(card.remaining==9 and card.wounded==0 and card.unconscious==0 and card.dead==0 and card.status=="Leader active" and card.breakdown)
local labels=labelsFor(card)
assert(labels["9 defenders left"] and labels["0 wounded"] and labels["0 unconscious"] and labels["0 guards dead"])
rt.actors[2].wound=true
card=read()
assert(card.remaining==8 and card.wounded==1 and card.unconscious==0 and card.dead==0 and card.status=="Leader active")
labels=labelsFor(card)
assert(labels["8 defenders left"] and labels["1 wounded"] and labels["0 unconscious"] and labels["0 guards dead"])
rt.actors[2].wound=nil rt.actors[2].unconscious=true
card=read()
assert(card.remaining==8 and card.wounded==0 and card.unconscious==1 and card.dead==0 and card.status=="Leader active")
labels=labelsFor(card)
assert(labels["8 defenders left"] and labels["0 wounded"] and labels["1 unconscious"] and labels["0 guards dead"])
rt.actors[3].killed=true rt.actors[3].down=true
card=read()
assert(card.remaining==7 and card.wounded==0 and card.unconscious==1 and card.dead==1 and card.status=="Leader active")
labels=labelsFor(card)
assert(labels["7 defenders left"] and labels["0 wounded"] and labels["1 unconscious"] and labels["1 guard dead"])
head.unconscious=true
card=read()
assert(card.remaining==6 and card.wounded==0 and card.unconscious==2 and card.dead==1 and card.status=="Leader unconscious")
head.killed=true head.down=true head.unconscious=nil
card=read()
assert(card.remaining==6 and card.wounded==0 and card.unconscious==1 and card.dead==1 and card.status=="Leader dead")
rt.actors[2].unconscious=nil
card=read()
assert(card.remaining==7 and card.wounded==0 and card.unconscious==0 and card.dead==1 and card.status=="Leader dead")
rt.noteLift=true
assert(read().lift==104)
rt.noteLift=false
assert(read().lift==nil)
rt.focusHud=true
card=read()
assert(card.hidden and card.lift==80)
assert(next(labelsFor(card))==nil)
rt.noteLift=true
card=read()
assert(card.hidden and card.lift==104)
rt.noteLift=false
rt.focusHud=false
card=read()
assert(not card.hidden and card.lift==nil)
assert(labelsFor(card)["7 defenders left"])
print("PASS defender breakdown: standing, wounded, unconscious, guard dead and leader states")
return true
