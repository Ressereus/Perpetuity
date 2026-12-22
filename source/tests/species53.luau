-- Run directly with the Luau CLI. Neither the profile nor game natives are needed.
local F=require("../src/figure")
local Journal=require("../src/history")
local models=require("../src/species")
-- The two reports were ordinary sightings. The journal stores the native name,
-- without a model hash, pose, or damage. Retain those rows on a later save.
local first="~658|AS|26642|0|Animal|Leonida Wild Hen|Wildlife~657|AS|26634|0|Animal|Juvenile American Alligator|Wildlife"
local storage={inPerpetuityJournalV1={first}}
local disk={
    get=function(k) return storage[k] end,
    set=function(k,v) storage[k]=v return true end,
}
local journal=Journal.new(disk)
assert(journal.total==2 and not journal.locked and not journal.dirty)
local encounters={
    [658]={"Leonida Wild Hen","TurkeyHen"},[657]={"Juvenile American Alligator","Alligator"},
    [594]={"Rottweiler","Dog"},[479]={"Leonida Wild Tom","Turkey"},[478]={"Gopher Tortoise","Tortoise"},
    [189]={"American Pit Bull Terrier","Dog"},[178]={"Bombay","Cat"},[146]={"American Foxhound","Dog"},
    [127]={"House Sparrow","Sparrow"},[120]={"Catahoula Cur","Dog"},
}
for id,e in pairs(encounters) do
    if id<657 then
        assert(journal:record({uid=id,name=e[1],site=0,t=28000+id,owner="Animal",role="Wildlife",status="Seen"}))
    end
end
assert(journal:save() and storage.inPerpetuityJournalV1[1]:find(first,1,true))
journal=Journal.new(disk)
local function reference(label)
    local lines,shape=0,0
    local function stroke(x,y,u,v)
        assert(x>=0 and y>=0 and u>=0 and v>=0 and x<=720 and y<=565 and u<=720 and v<=565,label)
        lines+=1
        shape+=(x*v-y*u)*lines
    end
    local function marker() error("No known wound on "..label) end
    local mode,source,located,estimated=F.draw(stroke,marker,function() end,0,0,720,565,{},label,false,F.openAngle({},label),1)
    assert(mode=="Reference pose" and not source and not located and not estimated,label)
    assert(lines>64 and lines<1400,label)
    return math.floor(shape)
end
local poses={}
for id,e in pairs(encounters) do
    local r=journal:lookup(id)
    assert(r.owner=="Animal" and r.name==e[1] and r.status=="Seen" and not r.report)
    assert(F.supports(r.name) and F.species(r.name)==e[2],r.name)
    poses[id]=reference(r.name)
end
assert(poses[658]~=poses[479] and poses[658]~=reference("Domestic Hen"))
assert(poses[657]==reference("American Alligator"))
assert(not journal.dirty and not journal.reportsDirty)
print("PASS all ten encountered names, including sight-only alligator and hen, after journal reload")

-- Legacy spelling from a field sighting, a partial recorded pose, and an
-- unrecognized localized display name retained through a fresh save.
local tom="Leonida Wild White Tom"
assert(F.species(tom)=="Turkey" and F.species("Leonida Wild White Hen")=="TurkeyHen")
assert(reference(tom)==reference("Turkey"))
assert(journal:record({uid=880,name="Rare plumage",role="Wildlife",owner="Animal",rig=models["0XA13F54B1AF590A18"],site=0,t=41000,status="Dead"}))
assert(journal:save())
local saved=Journal.new(disk):lookup(880)
assert(saved.name=="Rare plumage" and saved.role=="Wildlife" and F.subject(saved)=="Turkey")
assert(not F.subject({name="John Dog",owner="Civilian",rig="Dog"}))
local hit=F.details({track="Left arm/"..0x3363E579.."/5/1,0,0,0 3,230,90,0 5,380,270,0 6,130,20,60 22,1000,0,0"},tom)
assert(hit.part=="Left wing")
local strokes=0
local function count() strokes+=1 end
local mode,direction,located=F.draw(count,function() end,function() end,0,0,720,565,hit,tom,true,F.openAngle(hit,tom),1)
assert(strokes>450 and direction and located and mode=="Partial pose",tostring(mode).." "..strokes)
print("PASS rare turkey, injury, partial capture and localized wildlife persistence")

-- All 303 local animal models. The mermaid specimen is not a wildlife rig.
local labels=[[
Frog:American Bullfrog|Bullfrog (Mission)|Southern Leopard Frog|Pig Frog|American Green Tree Frog
Toad:Cane Toad|Southern Toad
Anhinga:Anhinga
Bird:Bird (Prototype) (Female)
Caracara:Northern Crested Caracara
Cardinal:Northern Cardinal
Chickadee:Carolina Chickadee
Chicken:Cubalaya Chicken (Female)|Cubalaya Chicken (Male)|Leghorn Chicken (Female)|Leghorn Chicken (Male)
Cockatoo:Yellow-Crested Cockatoo
Cormorant:Double-Crested Cormorant
Crane:Whooping Crane
Crow:American Crow
Dodo:Dodo (Female) 1|Dodo (Female) 2|Dodo (Female) 3
Duck:Mottled Duck|Mutated Duck|American Pekin Duck|Rare Colored Duck
Eagle:Bald Eagle 1|Bald Eagle 2|Bald Eagle 3|Bald Eagle 4|Golden Eagle
Egret:Great Egret
Falcon:American Peregrine Falcon
Finch:American Goldfinch|House Finch
Flamingo:American Flamingo
Frigatebird:Magnificent Frigatebird
Gallinule:American Purple Gallinule
Gannet:Northern Gannet
Goose:Canada Goose
Gull:American Herring Gull|Laughing Gull|Mutated Gull
Hawk:Red-Shouldered Hawk|Eastern Red-Tailed Hawk
Heron:Great Blue Heron|Heron|Tricolored Heron
Ibis:Glossy Ibis|American White Ibis
Jay:Florida Blue Jay|Florida Scrub Jay
Killdeer:Killdeer
Loon:Common Loon
Mockingbird:Northern Mockingbird
Oriole:Baltimore Oriole|Spot-Breasted Oriole|Orchard Oriole
Osprey:Western Osprey
Owl:American Barn Owl|Eastern Great Horned Owl
Parakeet:Monk Parakeet
Parrot:Red-Crowned Amazon|Blue-and-Yellow Macaw|Scarlet Macaw
Dove:Party Dove
Peafowl:Indian Peafowl
Pelican:Eastern Brown Pelican|Mutated Pelican|American White Pelican
Pigeon:Rock Pigeon
Robin:American Robin
Sanderling:Sanderling
Sandpiper:Spotted Sandpiper
Sparrow:House Sparrow
Spoonbill:Roseate Spoonbill
Stork:Wood Stork
Swan:Trumpeter Swan
Tern:Caspian Tern
TurkeyHen:Florida Wild Turkey (Female)
Turkey:Florida Wild Turkey (Male)
Vulture:Black Vulture|Turkey Vulture
Woodpecker:Red-Cockaded Woodpecker|Red-Bellied Woodpecker
Crab:Blue Land Crab|Cuban Land Crab|Crab (Secrearo)|Florida Stone Crab
Crawfish:Louisiana Crawfish
Lobster:Caribbean Spiny Lobster
Barracuda:Great Barracuda
Bass:Largemouth Bass|Rock Sea Bass|Striped Bass
Bluegill:Bluegill
Carp:Koi
Catfish:Channel Catfish
Shark:Tiger Shark (Chart)|Blacktip Shark|Bull Shark|Great Hammerhead Shark|Nurse Shark|Tiger Shark
Chubsucker:Lake Chubsucker
Cobia:Cobia
Damselfish:Yellowtail Damselfish
Dolphinfish:Mahi-Mahi
Drum:Black Drum
Eel:American Eel|Green Moray|Spotted Moray
Fish:Salt Fish|Sugar Fish
Frankenfish:Frankenfish
Gar:Florida Gar
Grouper:Black Grouper|Atlantic Goliath Grouper|Tiger Grouper
Grunt:Bluestriped Grunt
Herring:Atlantic Thread Herring
Hogfish:Hogfish
Jack:Greater Amberjack
Jellyfish:Portuguese Man o' War|Moon Jellyfish
Lionfish:Red Lionfish
Mackerel:Atlantic Spanish Mackerel
Parrotfish:Stoplight Parrotfish
Permit:Permit
Pickeral:Redfin Pickerel
Porgy:Littlehead Porgy (Female)|Littlehead Porgy (Male)
Ray:Southern Eagle Ray|Spotted Eagle Ray|Giant Oceanic Manta Ray
Sailfish:Atlantic Sailfish
Snapper:Northern Red Snapper|Yellowtail Snapper
Snook:Common Snook
Spadefish:Atlantic Spadefish
Stingray:Atlantic Stingray
Sunfish:Redbreast Sunfish
Swordfish:North Atlantic Swordfish
Tarpon:Atlantic Tarpon
Tuna:Atlantic Bluefin Tuna|Yellowfin Tuna
Tarantula:Red-Knee Tarantula (Chase)
Fly:Blow Fly
Armadillo:Nine-Banded Armadillo
Bat:Big Brown Bat
Bear:American Black Bear|Legendary Bear|Polar Bear (Female)|Polar Bear (Male)
Boar:Legendary Boar|Rare Spotted Boar|Wild Boar 1|Wild Boar 2
Bobcat:Florida Bobcat|Rare Black Bobcat
Cat:Domestic Cat|Feral Cat|American Shorthair Cat
Cattle:Holstein Cattle (Female)|Holstein Cattle (Male)|Runaway Cow (Female)|Cow (UFO Abduction) (Female)
Chimpanzee:Chimpanzee|Western Chimpanzee 1|Western Chimpanzee 2|Western Chimpanzee 3
Coyote:Legendary Coyote|Coyote
Deer:Deer (AGH) (Female)|Deer (AGH) (Male)|Legendary Deer (AGH)|Legendary Deer|Rare Pileated Deer|White-Tailed Deer (Female)|White-Tailed Deer (Male)
Dog:Boxer (Female)|Boxer (Male)|Boxer, Stray|French Bulldog (Female)|French Bulldog (Male)|French Bulldog, Stray|Carolina Dog|Carolina Dog, Stray (Female)|Carolina Dog, Stray (Male)|Catahoula Cur (Female)|Catahoula Cur (Male)|Catahoula Cur, Stray|Chihuahua (Female)|Chihuahua (Male)|Chihuahua, Stray|Border Collie (Female)|Border Collie (Male)|Border Collie, Stray|Dachshund|American Foxhound (Female)|American Foxhound (Male)|American Foxhound, Stray|Belgian Malinois (Female)|Belgian Malinois (Male)|Maltese (Female)|Maltese (Male)|Doberman Pinscher (Female)|Doberman Pinscher (Male)|Standard Poodle (Female)|Standard Poodle (Male)|Labrador Retriever|Labrador Retriever, Stray (Female)|Labrador Retriever, Stray (Male)|Rottweiler (Female)|Rottweiler (Male)|Rottweiler, Stray|Australian Shepherd|German Shepherd (Female)|German Shepherd (Male)|German Shepherd, Stray|American Pit Bull Terrier (Female)|American Pit Bull Terrier (Male)|American Pit Bull Terrier, Stray|Yorkshire Terrier (Female)|Yorkshire Terrier (Male)|Yorkshire Terrier, Stray
Dolphin:Common Bottlenose Dolphin|Short-Beaked Common Dolphin
Fox:Gray Fox|Legendary Fox|Rare Black Fox|Rare Golden Fox|American Red Fox
Goat:Alpine Goat (Female)|Alpine Goat (Male)|Goat (Mission)
Horse:Horse (Generic)|Horse|Quarter Horse
Macaque:Rhesus Macaque
Manatee:Florida Manatee|Manatee (Formaldehyde)
Monkey:White-Headed Capuchin
Mouse:House Mouse
Muskrat:Round-Tailed Muskrat
Nutria:Nutria
Opossum:Virginia Opossum (Female)|Virginia Opossum (Male)
Otter:North American River Otter
Panther:Black Panther|Florida Panther (Female)|Florida Panther (Male)|Legendary Panther|Rare Southern Black Panther
Pig:American Yorkshire Pig
Rabbit:Eastern Cottontail|Marsh Rabbit
Raccoon:Northern Raccoon (Female)|Northern Raccoon (Male)
Rat:Brown Rat
Sheep:Gulf Coast Sheep (Female)|Gulf Coast Sheep (Male)
Skunk:Eastern Spotted Skunk
Squirrel:Eastern Gray Squirrel
Tiger:Bengal Tiger
Whale:Humpback Whale 1|Humpback Whale 2|Humpback Whale 3|Orca 1|Orca 2|Sperm Whale
Alligator:American Alligator 1|American Alligator 2|American Alligator 3|Legendary Alligator|Two-Headed Alligator
Caiman:Spectacled Caiman
Crocodile:American Crocodile 1|American Crocodile 2|American Crocodile 3|Legendary Crocodile|Mutated Crocodile
Iguana:Green Iguana 1|Green Iguana 2|Green Iguana 3|Rare Blue Iguana|Rare Red Iguana
Monitor:Nile Monitor
Snake:Eastern Coral Snake|Corn Snake|Florida Cottonmouth|Florida Kingsnake|Burmese Python 1|Burmese Python 2|Burmese Python (Influencer)|Eastern Diamondback Rattlesnake
Tortoise:Bedazzled Tortoise|Gopher Tortoise
Turtle:Florida Box Turtle|Green Sea Turtle|Florida Snapping Turtle|Florida Softshell Turtle
]]
local counts,n={},0
for kind,words in labels:gmatch("(%a+):([^\n\r]+)") do
    for label in words:gmatch("[^|]+") do
        assert(F.species(label)==kind and F.supports(label),label)
        assert(F.species(label.." #197")==kind,label.." + ID")
        assert(F.species((label:gsub("Florida ","Leonida ")))==kind,label.." + local name")
        counts[kind]=(counts[kind] or 0)+1
        n+=1
    end
end
assert(n==303,n)
for model,kind in pairs(models) do
    assert(model:match("^0X[%dA-F]+$") and #model==18,model)
    assert(F.species(kind.." #103")==kind,kind)
    counts[kind]=(counts[kind] or 0)-1
end
for kind,count in pairs(counts) do assert(count==0,kind) end
for model,kind in pairs({
    ["0XD4B6BD5542F359A2"]="Chicken", -- crb_chicken_leghorn_f_00
    ["0X3851359D5123190C"]="Chicken", -- crb_chicken_leghorn_m_00
    ["0X984A14C449F3CDB2"]="Sparrow", -- crb_sparrow_house_m_00
    ["0XB8D81A56022438CD"]="TurkeyHen", -- crb_turkey_wildflorida_f_00
    ["0XA13F54B1AF590A18"]="Turkey", -- crb_turkey_wildflorida_m_00
    ["0XFA07F410237F860F"]="Crawfish", -- crc_crawfish_louisiana_m_00
    ["0X8DF822EE92F4A98E"]="Lobster", -- crc_lobster_spinycaribbean_m_00
    ["0X7A97E18CDE705A15"]="Tarantula", -- cri_chase_tarantula_redknee_m_00
    ["0XB2B38E40FE17F532"]="Fly", -- cri_fly_blow_m_00
    ["0X4E96EEC008E84A97"]="Cat", -- crm_cat_domestic_m_00
    ["0XD824844D21A18524"]="Alligator", -- crr_alligator_american_m_00
    ["0X2BAC3FDB15AB81A9"]="Alligator", -- crr_alligator_american_m_01
    ["0XCC163C23E5B4C53A"]="Alligator", -- crr_alligator_american_m_02
}) do assert(models[model]==kind,model) end
for label,kind in pairs({
    ["   JUVENILE    American   Crocodile   #1 "]="Crocodile",["Adult Female Leonida Wild Turkey"]="TurkeyHen",
    ["Young Male Florida Panther"]="Panther",["Juvenile Green Iguana"]="Iguana",
    ["Wild Hen"]="Chicken",["Leonida Wild Hen #007"]="TurkeyHen",["Female White-Tailed Deer"]="Deer",
    ["American Alligator (Juvenile) #618"]="Alligator",["Hatchling Gopher Tortoise"]="Tortoise",
}) do assert(F.species(label)==kind,label) end
for _,label in ipairs({"Buddy","John Dog","northern dogfish","Mermaid (Formaldehyde)","Animal #3","Young John Dog","Wild Hen House",""}) do
    assert(not F.supports(label) and not F.species(label),label)
end
local seen={}
for _,label in ipairs({"Louisiana Crawfish","Caribbean Spiny Lobster","Florida Stone Crab","Red-Knee Tarantula","Blow Fly"}) do
    local pose=reference(label)
    assert(not seen[pose],label)
    seen[pose]=true
end
print("PASS",n,"catalog variants, model and name fallbacks, age, sex, Leonida aliases and unique arthropod silhouettes")
