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
assert(card.remaining==9 and card.wounded==0 and card.dead==0 and card.status=="Leader active" and card.breakdown)
local labels=labelsFor(card)
assert(labels["9 defenders left"] and labels["0 wounded"] and labels["0 guards dead"])
rt.actors[2].prone=true
card=read()
assert(card.remaining==8 and card.wounded==1 and card.dead==0 and card.status=="Leader active")
labels=labelsFor(card)
assert(labels["8 defenders left"] and labels["1 wounded"] and labels["0 guards dead"])
rt.actors[3].killed=true rt.actors[3].down=true
card=read()
assert(card.remaining==7 and card.wounded==1 and card.dead==1 and card.status=="Leader active")
labels=labelsFor(card)
assert(labels["7 defenders left"] and labels["1 wounded"] and labels["1 guard dead"])
head.killed=true head.down=true
card=read()
assert(card.remaining==6 and card.wounded==1 and card.dead==1 and card.status=="Leader dead")
rt.actors[2].prone=false
card=read()
assert(card.remaining==7 and card.wounded==0 and card.dead==1 and card.status=="Leader dead")
print("PASS defender breakdown: standing, wounded, guard dead and leader dead")
return true
