-- Chantier 0 module contracts. Run with the Luau CLI after packaging:
--   luau source/tests/contracts.luau
-- Loads the packaged libraries directly, without VISE or a game save.
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end
local function requireAll(tbl,names,label)
    for _,name in ipairs(names) do
        assert(type(tbl[name])=="function",label.." is missing function "..name.." (got "..type(tbl[name])..")")
    end
end
local function requireFields(tbl,names,label)
    for _,name in ipairs(names) do
        assert(tbl[name]~=nil,label.." is missing field "..name)
    end
end

local fronts=require("../release/Perpetuity/scripts/lib/inperpetuity_fronts")
local F=fronts.fronts

-- Keep this list in sync with the simulation section of source/CONTRACTS.md.
local simulationFunctions={
    "money","kind","available","homeRent","homesSummary","homeGarages",
    "garagesSummary","garageHasCars","homePinLabel","garagePinLabel","trade","cleanYield",
    "baseCap","stock","ensure","levels","baseDefense","gangDefense",
    "attackCost","securityCost","theftShareAt","upkeepOf","upkeep","defense","playerForce",
    "protect","gangAssets","gangFronts","ownerOf","pick","relation",
    "adjustRelation","valid","pack","unpack","steal","daily","payNoon","earn",
    "lose","summary","accrue","noonWait","card","memoryBias","attackWeight",
    "frontPrice","homePrice","garagePrice","frontSaleValue","homeSaleValue",
    "garageSaleValue","setTestMode","testModeActive",
}
local simulationFields={
    "catalog","kinds","homes","garages","rentRate","homeHasGarage",
    "homeDistrictValues","homeFilterDefs","defaultHomeFilters","cashCap",
    "sellShare","noonSecond","trickle","startFunds","theftShare","guardCost","cleanDivisor",
    "guardWage","securityCosts","securityUpkeep","securityTheft","securityNames",
    "bankBucket","maxLevel","memoryBiasPerFact","memoryBiasCap",
    "testScale","testMode",
}
-- Everything below belongs to the interface and must not leak into the
-- headless library. Runtime callbacks are never part of the simulation.
local interfaceFunctions={
    "syncPins","bank","balance","debit","credit","rows","buy","sell",
    "buyHome","sellHome","toggleRent","homeActions","performHome","buyGarage",
    "sellGarage","garageActions","performGarage","hireGuard","buySecurity",
    "defend","attackGang","actions","perform","attackWait","back","input",
    "view","draw","options","wipe","doorIds","syncDoors","advanceNotices",
    "closingKeys",
}

test("Fronts simulation is a self-contained headless library",function()
    assert(type(fronts)=="table" and type(F)=="table","fronts must export {fronts=F}")
    requireAll(F,simulationFunctions,"fronts simulation")
    requireFields(F,simulationFields,"fronts simulation")
    for _,name in ipairs({"cashCap","sellShare","noonSecond","trickle","startFunds","theftShare","guardCost","guardWage","bankBucket","maxLevel","rentRate"}) do
        assert(type(F[name])=="number","fronts contract field "..name.." must be a number")
    end
    assert(F.testScale==1000 and F.testMode==false and F.testModeActive()==false,"test pricing must default to normal")
    assert(F.frontPrice(1)==F.catalog[1][7] and F.homePrice(1)==F.homes[1][7] and F.garagePrice(1)==F.garages[1][6])
    for _,name in ipairs({"catalog","kinds","homes","garages","homeHasGarage","homeDistrictValues","homeFilterDefs"}) do
        assert(type(F[name])=="table","fronts contract data "..name.." must be a table")
    end
    assert(type(F.defaultHomeFilters())=="table","defaultHomeFilters must return a fresh filter table")
    for _,name in ipairs(interfaceFunctions) do
        assert(F[name]==nil,"interface method "..name.." leaked into the simulation library")
    end
    -- Packing is pure and must round-trip without a VISE callback.
    local f=F.ensure({t=0,rng=7})
    f.owned[1]=true f.up[1]={g=2,s=1} f.stock[3]=4321 f.clean=99 f.arrears=5
    local restored=F.unpack(F.pack(f))
    assert(restored.owned[1] and restored.up[1].g==2 and restored.up[1].s==1 and restored.stock[3]==4321 and restored.clean==99 and restored.arrears==5)
end)

local frontsui=require("../release/Perpetuity/scripts/lib/inperpetuity_fronts_ui")
test("Fronts interface extends the simulation through its public table",function()
    assert(type(frontsui)=="table" and type(frontsui.fronts)=="table","fronts interface must export {fronts=F}")
    assert(frontsui.fronts==F,"interface must extend the same simulation table, not a second copy")
    requireAll(F,interfaceFunctions,"fronts interface")
    requireAll(F,simulationFunctions,"extended fronts table")
    -- Public bank bridge is an interface concern; it is present only now.
    local wallet={balance=500}
    local function call(name,sig,bucket,delta)
        assert(name=="VISE::_ADD_CASH" and sig=="u32,i64->i64" and bucket==F.bankBucket)
        if delta==0 then return wallet.balance end
        if wallet.balance+delta<0 then return wallet.balance end
        wallet.balance+=delta
        return wallet.balance
    end
    assert(F.balance(call)==500 and F.debit(call,200) and wallet.balance==300)
    assert(F.credit(call,50) and wallet.balance==350)
    assert(not F.debit(call,351) and wallet.balance==350)
end)

local markers=require("../release/Perpetuity/scripts/lib/inperpetuity_markers")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
test("Map markers live in their own library and content no longer exports them",function()
    assert(type(markers)=="table" and type(markers.mapMarkers)=="function","markers must export {mapMarkers=function}")
    assert(content.mapMarkers==nil,"content must not carry mapMarkers anymore")
    assert(type(content.emblems)=="table" and type(content.chronicle)=="function" and type(content.mail)=="table","content surface changed")
    assert(type(markers.mapMarkers)==type(content.chronicle),"marker factory and content exports must remain separate")
end)

local options=require("../release/Perpetuity/scripts/lib/inperpetuity_options")
test("Options library keeps its explicit {features,options} contract",function()
    assert(type(options)=="table" and type(options.features)=="table" and type(options.options)=="table")
    requireAll(options.features,{"on","change","view","move"},"features")
    requireAll(options.options,{"updates","load","view","apply","input"},"options")
    assert(options.features.on({},"sites")==true,"missing switches must keep original behavior enabled")
end)

local Display=require("../release/Perpetuity/scripts/lib/inperpetuity_ui")
test("Display library exports the renderer directly",function()
    assert(type(Display)=="table","Display must be a table")
    requireAll(Display,{"useGroups","draw"},"Display")
    assert(type(Display.order)=="table" and type(Display.tabCount)=="number" and type(Display.noticeCount)=="number")
    assert(type(Display.bases)=="table" and type(Display.bases.project)=="function","Display.bases must expose the pure project presenter")
    assert(Display.tabCount==10 and table.concat(Display.order,",")=="1,4,6,5,3,9,11,8,7,10",
        "menu order must be Contracts, Map, News, People, Crew, Living, Bases, Fronts, Options, Tests")
end)

local memory=require("../release/Perpetuity/scripts/lib/inperpetuity_memory")
local M=memory.memory
test("Memory library is a self-contained headless {memory=M} contract",function()
    assert(type(memory)=="table" and type(M)=="table","memory must export {memory=M}")
    requireAll(M,{"new","emit","settle","step","recent","get","stats","explain","valid","pack","unpack","propagate","defineType","type","entity","person","family","place","district","kindOf","recordDecision","recentDecisions","getDecision"},"memory")
    requireFields(M,{"types","carry","limits","traits"},"memory")
    for _,name in ipairs({"favor","grievance","defended","betrayal","humiliation","interrogation","recruitment","loss"}) do
        local d=M.types[name]
        assert(type(d)=="table" and type(d.code)=="string" and type(d.channels)=="table" and type(d.targets)=="table","missing memory type "..name)
    end
    local grievanceFamily,grievancePerson=false,false
    for _,target in ipairs(M.types.grievance.targets) do
        if target=="family" then grievanceFamily=true elseif target=="person" then grievancePerson=true end
    end
    assert(grievanceFamily and grievancePerson and #M.types.grievance.targets==2,"grievance must target person or family")
    assert(#M.types.betrayal.targets==1 and M.types.betrayal.targets[1]=="person","betrayal stays person-only")
    assert(#M.types.loss.targets==1 and M.types.loss.targets[1]=="person","loss stays person-only")
    assert(type(M.limits)=="table" and M.limits.ring>0 and M.limits.queue>0 and M.limits.bytes>0 and M.limits.bytes<=262144)
    assert(M.limits.decisions==16 and M.limits.decisionCauses==4 and M.limits.decisionText==64)
    for _,name in ipairs({"input","view","draw","syncPins","bank","balance","mail","chronicle","people","runtime"}) do
        assert(M[name]==nil,"runtime method leaked into memory: "..name)
    end
    local mem=assert(M.new({seed=1}))
    local id=assert(M.emit(mem,{type="defended",at=10,target=M.place(3),actor=M.family("Kolt"),witnesses={
        {person=M.person(4),trait="Loyal",loyalty=3,family=M.family("Kolt"),district=M.district("Vice City")},
    }}))
    local applied,report=M.settle(mem,10)
    assert(applied==1 and #report==3 and report[1].confirmed and report[2].rumor and report[2].channel=="family")
    local text=assert(M.pack(mem))
    assert(type(text)=="string" and #text<=M.limits.bytes)
    local restored=assert(M.unpack(text))
    assert(M.pack(restored)==text and M.valid(restored))
    assert(M.get(restored,id).cause==nil and #M.recent(restored,M.place(3))==1)
    local decisionId=assert(M.recordDecision(mem,{at=11,decider=M.family("Kolt"),action="attacked your front Test Front",target=M.place(3),effect="Attacking Test Front.",causes={id},tone="negative"}))
    assert(decisionId=="d1" and M.getDecision(mem,"d1").causes[1]==id)
    local withDecision=assert(M.pack(mem))
    assert(withDecision:sub(1,#text)==text and withDecision:find("|D",1,true))
    local restoredDecision=assert(M.unpack(withDecision))
    assert(M.pack(restoredDecision)==withDecision and M.getDecision(restoredDecision,"d1").action=="attacked your front Test Front")
    assert(M.recentDecisions(restoredDecision,M.family("Kolt"))[1].id=="d1")
end)

local people=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local causality=require("../release/Perpetuity/scripts/lib/inperpetuity_causality")
test("Causal feedback library is a pure bounded presenter",function()
    assert(type(causality)=="table","causality must export its presenter table")
    requireAll(causality,{"present","line","fact","report","decision","chain","aggregate","fromMemory"},"causality")
    requireFields(causality,{"version","factKinds","tones","limits","defaultChannel"},"causality")
    local lines=causality.present({id="m1",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}},
        {channel="toast",names={p1="You",p2="Élodie",f1="Kolt",l1="Vespucci Arcade"}})
    assert(#lines==1 and lines[1].title=="Front defended" and lines[1].tone=="positive")
    assert(lines[1].body:find("Élodie saw it",1,true) and lines[1].body:find("Vespucci Arcade",1,true))
    assert(type(causality.fromMemory({type="defended",id="m1",target="l1"}))=="table")
    for _,name in ipairs({"draw","notify","syncPins","bank","mail","chronicle","people","runtime"}) do
        assert(causality[name]==nil,"runtime method leaked into causality: "..name)
    end
end)

test("People facade re-exports options, display data and the extended fronts table",function()
    requireFields(people,{"features","options","neighborhoods","siteView","funds","brand","mapKey","atlas","fronts","orders","injuries","figure","people","ambient","localSpawns"},"people facade")
    assert(people.fronts==frontsui.fronts,"people.fronts must be the extended interface table")
    assert(people.options==options.options and people.features==options.features,"options must be shared, not duplicated")
    assert(type(people.siteView)=="table","siteView is "..type(people.siteView))
    assert(type(people.atlas)=="function","atlas is "..type(people.atlas))
    assert(type(people.people)=="function","people renderer must be callable")
end)

print(string.format("All %d module contract tests passed",passed))
