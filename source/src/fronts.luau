-- Business fronts: real Leonida shops bought with story-bank money. Owned
-- Perpetuity bases now earn dirty money into their own capped reservoirs.
-- Owned fronts wash a percentage of every dirty reservoir each cycle and keep
-- a fee. The clean net waits for the daily noon BuckMe credit. Strip clubs
-- also generate dirty receipts; all other fronts only launder.
-- Catalogue adapted from extralifemike/gta6-rent-mod v1.0.
local cliModule=require
local MemoryBook=if type(vise)=="table" then require("inperpetuity_memory") else cliModule("./memory")
local Memory=MemoryBook.memory or MemoryBook
local F={}
local BANK=0x545AA73A
local SELL_SHARE=.5
local CASH_CAP=10000000
local BANK_CAP=2000000
local NOON=12*3600
local START_FUNDS=15000
local TRICKLE=10000
local THEFT=.25
local GUARD_COST=5000
local GUARD_WAGE=150
local MAX_LEVEL=3
-- Small legitimate operating profit, paid in clean money every cycle.
-- One five-thousandth of the purchase price per cycle (0.02%): a $90,000
-- store earns $18/cycle and the $1,200,000 bank earns $240/cycle.
local CLEAN_DIVISOR=5000
-- Security is a fixed, three-step investment independent of the purchase
-- price: each level adds one defense point and cuts the share stolen when
-- this front is raided. Guards remain the cheap upfront defense option.
local SECURITY_COST={8000,18000,35000}
local SECURITY_UPKEEP={35,70,130}
local SECURITY_THEFT={.20,.15,.10}
local SECURITY_NAMES={"Alarm system","Camera monitoring","Reinforced vault"}
local DEFENSE={Bank=4,Club=3,CarWash=2,Jewelry=2,Pawn=2}
F.cashCap=CASH_CAP
F.sellShare=SELL_SHARE
F.noonSecond=NOON
F.trickle=TRICKLE
F.startFunds=START_FUNDS
F.theftShare=THEFT
F.guardCost=GUARD_COST
F.guardWage=GUARD_WAGE
F.cleanDivisor=CLEAN_DIVISOR
F.securityCosts=SECURITY_COST
F.securityUpkeep=SECURITY_UPKEEP
F.securityTheft=SECURITY_THEFT
F.securityNames=SECURITY_NAMES
F.bankBucket=BANK
F.maxLevel=MAX_LEVEL
F.testScale=1000
F.testMode=false
F.memoryBiasPerFact=2
F.memoryBiasCap=6
-- Whole-dollar balances created on first use. F.at is derived from the clock
-- separately because it follows the fractional world time.
local FRONTS_DEFAULTS={cash=0,clean=0,banked=0,fees=0,laundered=0,earned=0,arrears=0,rentEarned=0}
-- rate: percentage of every dirty reservoir washed per cycle.
-- fee: percentage kept by the front. trade: price divisor for dirty receipts
-- generated each cycle (strip clubs only).
local KINDS={
    Bank={label="Private bank",rate=35,fee=6},
    Clothes={label="Clothing store",rate=5,fee=18},
    Formal={label="Formal wear",rate=5,fee=17},
    Thrift={label="Thrift store",rate=3,fee=20},
    Shoes={label="Shoe store",rate=4,fee=19},
    Salon={label="Hair salon",rate=4,fee=22},
    Tattoo={label="Tattoo parlor",rate=4,fee=20},
    Pawn={label="Pawn shop",rate=7,fee=18},
    Jewelry={label="Jewelry store",rate=8,fee=16},
    CarWash={label="Car wash",rate=10,fee=15},
    Club={label="Strip club",rate=20,fee=16,trade=1500},
    ["Bar"]={label="Bar",rate=6,fee=18},
    ["Barbershop"]={label="Barbershop",rate=4,fee=22},
    ["Car Rental"]={label="Car rental",rate=7,fee=17},
    ["Car Wash"]={label="Car wash",rate=10,fee=15},
    ["Chopper Mod Shop"]={label="Chopper mod shop",rate=10,fee=15},
    ["Clothes Store"]={label="Clothing store",rate=5,fee=18},
    ["Convenience Store"]={label="Convenience store",rate=4,fee=20},
    ["Dessert Shop"]={label="Dessert shop",rate=3,fee=22},
    ["Dirt Bike Mod Shop"]={label="Dirt bike mod shop",rate=10,fee=15},
    ["Donk Mod Shop"]={label="Donk mod shop",rate=10,fee=15},
    ["Electronics Store"]={label="Electronics store",rate=6,fee=18},
    ["Formal Clothes Store"]={label="Formal wear",rate=5,fee=17},
    ["Gas Station"]={label="Gas station",rate=8,fee=16},
    ["Gun Range"]={label="Gun range",rate=8,fee=16},
    ["Gun Store"]={label="Gun store",rate=8,fee=16},
    ["Gym"]={label="Gym",rate=5,fee=19},
    ["Hot Rod Mod Shop"]={label="Hot rod mod shop",rate=10,fee=15},
    ["Jewelry Store"]={label="Jewelry store",rate=8,fee=16},
    ["Liquor Store"]={label="Liquor store",rate=5,fee=19},
    ["Lowrider Mod Shop"]={label="Lowrider mod shop",rate=10,fee=15},
    ["Luxury Mod Shop"]={label="Luxury mod shop",rate=10,fee=15},
    ["Mini Golf"]={label="Mini golf",rate=6,fee=18},
    ["Muscle Mod Shop"]={label="Muscle car mod shop",rate=10,fee=15},
    ["Off-Road Mod Shop"]={label="Off-road mod shop",rate=10,fee=15},
    ["Pawn Shop"]={label="Pawn shop",rate=7,fee=18},
    ["Pay 'n' Spray"]={label="Pay 'n' Spray",rate=9,fee=15},
    ["Payday Loans Store"]={label="Payday loans store",rate=8,fee=17},
    ["Racing Mod Shop"]={label="Racing mod shop",rate=10,fee=15},
    ["Restaurant"]={label="Restaurant",rate=4,fee=20},
    ["Shoe Store"]={label="Shoe store",rate=4,fee=19},
    ["Souvenir Clothes Store"]={label="Souvenir clothing store",rate=4,fee=20},
    ["Sports Bike Mod Shop"]={label="Sports bike mod shop",rate=10,fee=15},
    ["Sports Clothes Store"]={label="Sportswear store",rate=5,fee=18},
    ["Takeout"]={label="Takeout",rate=3,fee=22},
    ["Tattoo Parlor"]={label="Tattoo parlor",rate=4,fee=20},
    ["Thrift Clothes Store"]={label="Thrift store",rate=3,fee=20},
    ["Tuner Mod Shop"]={label="Tuner mod shop",rate=10,fee=15},
    ["Vintage Mod Shop"]={label="Vintage mod shop",rate=10,fee=15},
    ["Vinyl Mod Shop"]={label="Vinyl mod shop",rate=10,fee=15},
}
-- {name, kind, area, x, y, z, price}. IDs are the row numbers and must stay
-- stable once saved. Gibson Brothers Bank is the late-game private bank.
local PROPS={
    {"Gibson Brothers Bank","Bank","Capri",-6928.0,271.0,15.0,1200000},
    {"Suburban","Clothes","Downtown",-548.9,-43.3,3.3,400000},
    {"Drip Drops","Clothes","La Perle",-1013.3,1492.0,4.7,280000},
    {"Slinger - Ocean Beach","Clothes","Ocean Beach",1672.7,1344.1,3.4,400000},
    {"Aline's Thrift Store","Thrift","La Perle",-1017.6,1428.8,5.0,210000},
    {"Nifty Threads Island Wear","Thrift","Key Lento",-2675.1,-6113.7,4.9,135000},
    {"Ferruccio Tucci - Decor District","Formal","Decor District",-251.3,2211.2,3.3,600000},
    {"Nola - Ocean Beach","Formal","Ocean Beach",1668.3,1318.9,3.3,600000},
    {"Callus - Decor District","Shoes","Decor District",-211.3,2240.4,3.2,300000},
    {"WHS - Downtown","Shoes","Downtown",-563.8,-68.9,3.3,300000},
    {"Podium Sports - Ocean Beach","Shoes","Ocean Beach",1619.4,212.6,9.7,300000},
    {"Flip Flop House","Shoes","Key Lento",-2425.3,-5887.2,3.4,135000},
    {"Bellissima Hair Salon","Salon","Balsero",-2810.4,753.7,3.7,210000},
    {"Onyx Salon","Salon","Decor District",-165.7,2188.0,3.5,300000},
    {"Fabiola's Unisex Salon","Salon","La Perle",-1214.1,1129.7,5.4,210000},
    {"Clip & Fade","Salon","Stockyard",-297.9,1805.6,3.8,210000},
    {"Gabriel Wexler","Salon","Ocean Beach",1843.6,600.2,4.2,300000},
    {"Pearl House Hair Salon","Salon","Port Gellhorn",-6324.2,3284.6,5.7,135000},
    {"Black Spot Tattoo","Tattoo","Ocean Beach",1797.5,969.2,4.2,300000},
    {"Freedom Tattoo","Tattoo","Port Gellhorn",-6396.4,3627.5,8.9,135000},
    {"Pawn Shop - La Perle","Pawn","La Perle",-1170.4,1109.5,7.7,280000},
    {"Pawn Shop - Port Gellhorn","Pawn","Port Gellhorn",-6436.5,3059.5,11.5,180000},
    {"Jewelry Store - Downtown","Jewelry","Downtown",-694.7,-99.5,6.7,600000},
    {"Jewelry Store - Capri","Jewelry","Capri",-6848.7,227.7,15.4,360000},
    {"RON Car Wash - Bayside","CarWash","Bayside",-54.6,1935.2,4.2,280000},
    {"Xero Car Wash - La Perle","CarWash","La Perle",-597.4,1887.2,4.2,280000},
    {"Delights Cabaret","Club","Port Gellhorn",-6361.5,3588.9,8.0,540000},
    {"The Vault - Crosstown","Club","Crosstown",-785.2,487.6,3.4,840000},
    {"NINE1NINE - Crosstown","Club","Crosstown",-671.1,472.6,4.5,840000},
}
-- The rest of Leonida's real shops are appended after the 29 curated fronts
-- so existing campaign IDs never move.
local Extra=FrontsData or require("./frontscatalog")
for _,row in ipairs(Extra) do table.insert(PROPS,row) end
local Homes=HomeData or require("./homecatalog")
local Garages=GarageData or require("./garagecatalog")
local RENT_RATE=.008
F.catalog=PROPS
F.homes=Homes
F.garages=Garages
F.rentRate=RENT_RATE
F.kinds=KINDS
-- Garages attached to each home, indexed once at load. F.ensure runs on every
-- simulation tick and every stock/upkeep read, so it must not rescan the
-- 140-garage catalogue for each owned home.
local HOME_GARAGES={}
for gid,g in ipairs(Garages) do
    local hid=g[8]
    if hid>0 then
        local list=HOME_GARAGES[hid]
        if not list then list={} HOME_GARAGES[hid]=list end
        list[#list+1]=gid
    end
end
local HOME_HAS_GARAGE={}
for hid in pairs(HOME_GARAGES) do HOME_HAS_GARAGE[hid]=true end
F.homeHasGarage=HOME_HAS_GARAGE
local districtSet,districts={},{}
for _,h in ipairs(Homes) do
    if not districtSet[h[3]] then districtSet[h[3]]=true table.insert(districts,h[3]) end
end
table.sort(districts)
local districtValues={"All"}
for _,d in ipairs(districts) do table.insert(districtValues,d) end
F.homeDistrictValues=districtValues
local FILTER_DEFS={
    {key="status",label="Status",values={"All","For sale","Owned vacant","Rented out"}},
    {key="type",label="Type",values={"All","House","Mansion","Trailer","Houseboat"}},
    {key="garage",label="Garage",values={"All","With garage","Without garage"}},
    {key="price",label="Price",values={"All","Under $100k","$100k - $500k","$500k - $1.5M","Over $1.5M"}},
    {key="district",label="District",values=districtValues},
}
local function defaultFilters()
    local t={}
    for _,d in ipairs(FILTER_DEFS) do t[d.key]=1 end
    return t
end
F.homeFilterDefs=FILTER_DEFS
F.defaultHomeFilters=defaultFilters
local function nextNoon(now)
    return (math.floor((now-NOON)/86400)+1)*86400+NOON
end
function F.money(n)
    local digits=tostring(math.abs(math.floor(n))):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..digits
end
function F.setTestMode(enabled)
    F.testMode=enabled==true
    return F.testMode
end
function F.testModeActive()
    return F.testMode==true
end
local function effectivePurchase(original)
    if F.testMode then return math.max(1,math.floor(original/F.testScale)) end
    return original
end
function F.frontPrice(id)
    local p=PROPS[id]
    if not p then return nil end
    return effectivePurchase(p[7])
end
function F.homePrice(id)
    local h=Homes[id]
    if not h then return nil end
    return effectivePurchase(h[7])
end
function F.garagePrice(id)
    local g=Garages[id]
    if not g then return nil end
    return effectivePurchase(g[6])
end
function F.frontSaleValue(id)
    local price=F.frontPrice(id)
    if price==nil then return nil end
    return math.floor(price*F.sellShare)
end
function F.homeSaleValue(id)
    local price=F.homePrice(id)
    if price==nil then return nil end
    return math.floor(price*F.sellShare)
end
function F.garageSaleValue(id)
    local price=F.garagePrice(id)
    if price==nil then return nil end
    return math.floor(price*F.sellShare)
end
function F.kind(id)
    return KINDS[PROPS[id][2]]
end
function F.available(id)
    return PROPS[id]~=nil and PROPS[id][8]~=true
end
-- Automotive service fronts are never open to attack or takeover, by the
-- player or by AI: Pay 'n' Spray, car rental and every mod shop (cars and
-- bikes). Car washes remain ordinary attackable fronts. Protected fronts stay
-- buyable, ownable and sellable. The optional 9th catalogue field (true) can
-- also protect an individual front explicitly.
local PROTECTED_KINDS={["Pay 'n' Spray"]=true,["Car Rental"]=true}
local function protectedKind(kind)
    return PROTECTED_KINDS[kind]==true or (type(kind)=="string" and kind:sub(-8)=="Mod Shop")
end
function F.attackable(id)
    local p=PROPS[id]
    return p~=nil and p[9]~=true and not protectedKind(p[2])
end
function F.homeRent(id)
    return math.floor(Homes[id][7]*RENT_RATE)
end
function F.homesSummary(w)
    local f=F.ensure(w)
    local owned,rented,rent=0,0,0
    for id in pairs(f.homes) do
        if Homes[id] then
            owned+=1
            if f.rented[id] then rented+=1 rent+=F.homeRent(id) end
        end
    end
    return owned,rented,rent
end
function F.homeGarages(homeId)
    local list={}
    local attached=HOME_GARAGES[homeId]
    if attached then for i,gid in ipairs(attached) do list[i]=gid end end
    return list
end
function F.garagesSummary(w)
    local f=F.ensure(w)
    local owned,spaces,used=0,0,0
    for id in pairs(f.garages) do
        local g=Garages[id]
        if g then
            owned+=1
            spaces+=g[7]
            used+=#(f.garageCars[id] or {})
        end
    end
    return owned,spaces,used
end
function F.garageHasCars(f,id)
    return f.garageCars[id]~=nil and #f.garageCars[id]>0
end
-- Plain single-line captions shown by the pause map when hovering a property.
-- VISE text labels accept at most 255 bytes and no control characters.
function F.homePinLabel(f,id)
    local h=Homes[id]
    local kind=h[2]..(if HOME_HAS_GARAGE[id] then " + garage" else "")
    local facts=h[8].." rooms, "..h[9].." m2."
    local price,rent=F.money(F.homePrice(id)),F.money(F.homeRent(id))
    if f.rented[id] then
        return "RENTED - "..h[1].." ("..kind.."). "..rent.."/day at noon. Value "..price..". "..facts
    elseif f.homes[id] then
        return "OWNED VACANT - "..h[1].." ("..kind.."). Rent "..rent.."/day. Value "..price..". "..facts
    end
    return "FOR SALE - "..h[1].." ("..kind.."). "..price..", rent "..rent.."/day. "..facts
end
function F.garagePinLabel(f,id)
    local g=Garages[id]
    local resale=F.money(F.garageSaleValue(id))
    if f.garages[id] then
        local used=#(f.garageCars[id] or {})
        local unit=if g[7]==1 then "space" else "spaces"
        return "OWNED GARAGE - "..g[1]..". "..used.." of "..g[7].." "..unit.." used. Value "..F.money(F.garagePrice(id))..", resale "..resale.."."
    end
    local unit=if g[7]==1 then "space" else "spaces"
    return "GARAGE FOR SALE - "..g[1]..". "..F.money(F.garagePrice(id))..", resale "..resale..". "..g[7].." "..unit.."."
end
-- Dirty receipts generated by a front itself. Only strip clubs do this.
function F.trade(id)
    local p=PROPS[id]
    local k=KINDS[p[2]]
    return if k.trade then math.floor(p[7]/k.trade) else 0
end
-- Clean operating profit of one owned, operating front per cycle.
function F.cleanYield(id)
    local p=PROPS[id]
    return if p then math.floor(p[7]/CLEAN_DIVISOR) else 0
end
-- Per-base dirty ceiling. Bigger bases hold disproportionately more.
function F.baseCap(site)
    local rate=if type(site)=="table" then site.rate else site
    if rate<=85 then return math.floor(rate*30) end
    if rate<=105 then return math.floor(rate*50) end
    return math.floor(rate*80)
end
function F.stock(w,i)
    return F.ensure(w).stock[i] or 0
end
function F.ensure(w,C)
    local f=w.fronts
    if type(f)~="table" then
        f={}
        w.fronts=f
    end
    if type(f.stock)~="table" then f.stock={} end
    if type(f.owned)~="table" then f.owned={} end
    if type(f.up)~="table" then f.up={} end
    if type(f.attacks)~="table" then f.attacks={} end
    if type(f.estate)~="table" then f.estate={} end
    if type(f.gangFunds)~="table" then f.gangFunds={} end
    if type(f.homes)~="table" then f.homes={} end
    if type(f.rented)~="table" then f.rented={} end
    if type(f.garages)~="table" then f.garages={} end
    if type(f.garageCars)~="table" then f.garageCars={} end
    for hid in pairs(f.homes) do
        local attached=HOME_GARAGES[hid]
        if attached then
            for _,gid in ipairs(attached) do f.garages[gid]=true end
        end
    end
    -- Cycle timestamps follow the fractional world clock, unlike whole-dollar balances.
    for k,v in pairs(FRONTS_DEFAULTS) do if f[k]==nil then f[k]=v end end
    if f.at==nil then f.at=math.floor(w.t or 0) end
    if f.rng==nil then f.rng=math.max(1,math.floor(w.rng or 12345)) end
    if f.noon==nil then f.noon=nextNoon(w.lastCalendar or w.world or 0) end
    if C then
        for _,family in ipairs(C.rivals) do
            if f.gangFunds[family]==nil then f.gangFunds[family]=START_FUNDS end
        end
    end
    return f
end
local function validId(id) return type(id)=="number" and id%1==0 and id>=1 and id<=#PROPS end
local function rivalOf(C,id) return type(id)=="string" and C.groups[id]~=nil and id~=C.player end
-- Callers that already ensured the fronts table pass it as `f` so reading
-- guard levels never walks every owned home again.
function F.levels(w,id,f)
    local u=(f or F.ensure(w)).up[id]
    return u and u.g or 0,u and u.s or 0
end
function F.baseDefense(id)
    return DEFENSE[PROPS[id][2]] or 1
end
function F.gangDefense(id)
    return F.baseDefense(id)+math.floor(PROPS[id][7]/400000)
end
function F.attackCost(id)
    return 5000+math.floor(PROPS[id][7]*.02)
end
-- Cost of the next security level, given the current level (0..2).
-- Fixed prices: an alarm costs the same for a thrift store and for the bank.
function F.securityCost(id,level)
    return SECURITY_COST[(level or 0)+1]
end
function F.upkeepOf(id,g,s)
    return math.floor(PROPS[id][7]/2000)+g*GUARD_WAGE+(SECURITY_UPKEEP[s] or 0)
end
-- Share of the dirty stock stolen when this front is the raid target.
-- Each security level removes five percentage points: 25, 20, 15, 10%.
function F.theftShareAt(w,id,f)
    local _,s=F.levels(w,id,f)
    return SECURITY_THEFT[s] or THEFT
end
function F.upkeep(w,C)
    local f=F.ensure(w,C)
    local total=0
    for id in pairs(f.owned) do
        local g,s=F.levels(w,id,f)
        total+=F.upkeepOf(id,g,s)
    end
    return total
end
function F.defense(w,id,f)
    f=f or F.ensure(w)
    local g,s=F.levels(w,id,f)
    local value=F.baseDefense(id)+g*2+s
    if f.arrears>0 then value-=1 end
    return math.max(0,value)
end
function F.playerForce(w,C)
    local bases=0
    for i,b in ipairs(w.bases or {}) do
        if b.owner==C.player and not C.sites[i].retired then bases+=1 end
    end
    return 2+math.floor(bases/3)+math.floor((w.rep or 0)/8)
end
-- An AI takeover may not remove a clan's last base. The player can still do it.
function F.protect(w,C,S,old,winner,cfg)
    return cfg.fronts==false or old==C.player or winner==C.player or #S.land(w,old)>1
end
function F.gangAssets(w,C,f,family)
    local n=0
    for _,g in pairs(f.estate) do if g==family then n+=1 end end
    for _,b in ipairs(w.bases or {}) do if b.owner==family then n+=1 end end
    return n
end
local function gangFronts(f,family)
    local n=0
    for _,g in pairs(f.estate) do if g==family then n+=1 end end
    return n
end
F.gangFronts=gangFronts
function F.ownerOf(w,id)
    local f=F.ensure(w)
    if f.owned[id] then return "player" end
    return f.estate[id]
end
function F.pick(f,n)
    f.rng=(f.rng*48271)%2147483647
    return f.rng%n+1
end
function F.relation(w,a,b)
    local key=if a<b then a.."/"..b else b.."/"..a
    return (w.relations and w.relations[key]) or -25
end
function F.adjustRelation(w,a,b,delta)
    if not w.relations then return end
    local key=if a<b then a.."/"..b else b.."/"..a
    w.relations[key]=math.clamp((w.relations[key] or -25)+delta,-100,100)
end
function F.valid(w,C)
    local f=w.fronts
    if type(f)~="table" or type(f.owned)~="table" or (f.stock~=nil and type(f.stock)~="table") then return false end
    for _,key in ipairs({"up","attacks","estate","gangFunds","homes","rented","garages","garageCars"}) do
        if f[key]~=nil and type(f[key])~="table" then return false end
    end
    for _,k in ipairs({"cash","clean","banked","fees","laundered","earned","noon","arrears","rng","rentEarned"}) do
        local v=f[k]
        if v~=nil and (type(v)~="number" or v~=v or v<0 or v%1~=0 or v>1e12) then return false end
    end
    -- Builds before this fix saved f.at from the fractional world clock.
    local at=f.at
    if at~=nil and (type(at)~="number" or at~=at or at<0 or at>1e12) then return false end
    for id,v in pairs(f.owned) do
        if type(id)~="number" or id%1~=0 or id<1 or id>#PROPS or v~=true then return false end
    end
    for id,v in pairs(f.homes or {}) do
        if type(id)~="number" or id%1~=0 or id<1 or id>#Homes or v~=true then return false end
    end
    for id,v in pairs(f.rented or {}) do
        if type(id)~="number" or id%1~=0 or id<1 or id>#Homes or v~=true or not (f.homes and f.homes[id]) then return false end
    end
    for id,v in pairs(f.garages or {}) do
        if type(id)~="number" or id%1~=0 or id<1 or id>#Garages or v~=true then return false end
    end
    for id,cars in pairs(f.garageCars or {}) do
        if type(id)~="number" or id%1~=0 or id<1 or id>#Garages or not (f.garages and f.garages[id]) or type(cars)~="table" then return false end
        local n=0
        for _,model in ipairs(cars) do
            if type(model)~="string" or #model<3 or #model>24 then return false end
            n+=1
        end
        if n>Garages[id][7] or n~=#cars then return false end
    end
    for id,family in pairs(f.estate or {}) do
        if not validId(id) or f.owned[id] or not rivalOf(C,family) then return false end
    end
    for family,funds in pairs(f.gangFunds or {}) do
        if not rivalOf(C,family) or type(funds)~="number" or funds~=funds or funds<0 or funds%1~=0 or funds>1e12 then return false end
    end
    for id,u in pairs(f.up or {}) do
        if not validId(id) or not f.owned[id] or type(u)~="table" then return false end
        for _,key in ipairs({"g","s"}) do
            local v=u[key]
            if type(v)~="number" or v%1~=0 or v<0 or v>MAX_LEVEL then return false end
        end
    end
    for id,atk in pairs(f.attacks or {}) do
        if not validId(id) or not f.owned[id] or type(atk)~="table" or not rivalOf(C,atk.gang) then return false end
        for _,key in ipairs({"deadline","stolen"}) do
            local v=atk[key]
            if type(v)~="number" or v~=v or v<0 or v%1~=0 or v>1e12 then return false end
        end
        if atk.tried~=nil and type(atk.tried)~="boolean" then return false end
    end
    if type(f.stock)=="table" then
        for i,v in pairs(f.stock) do
            if type(i)~="number" or i%1~=0 or i<1 or i>#C.sites or type(v)~="number" or v~=v or v<0 or v%1~=0 or v>CASH_CAP then return false end
        end
    end
    return true
end
-- Compact save form for VISE's 1024-node limit: each group is one short string.
local function joinIds(map)
    local ids={}
    for id,v in pairs(map or {}) do if v then table.insert(ids,id) end end
    table.sort(ids)
    return table.concat(ids,",")
end
local function readIds(s,t)
    for id in (s or ""):gmatch("%d+") do t[tonumber(id)]=true end
end
function F.pack(f)
    local p={owned=joinIds(f.owned),homes=joinIds(f.homes),rented=joinIds(f.rented),garages=joinIds(f.garages)}
    local rows={}
    for id,u in pairs(f.up or {}) do table.insert(rows,id..":"..u.g..":"..u.s) end
    table.sort(rows) p.up=table.concat(rows,";")
    rows={}
    for id,v in pairs(f.stock or {}) do table.insert(rows,id..":"..v) end
    table.sort(rows) p.stock=table.concat(rows,";")
    rows={}
    for id,a in pairs(f.attacks or {}) do table.insert(rows,id..":"..a.gang..":"..a.deadline..":"..a.stolen..":"..(if a.tried then "1" else "0")) end
    table.sort(rows) p.attacks=table.concat(rows,";")
    rows={}
    for id,family in pairs(f.estate or {}) do table.insert(rows,id..":"..family) end
    table.sort(rows) p.estate=table.concat(rows,";")
    rows={}
    for family,funds in pairs(f.gangFunds or {}) do table.insert(rows,family..":"..funds) end
    table.sort(rows) p.gangFunds=table.concat(rows,";")
    rows={}
    for id,cars in pairs(f.garageCars or {}) do if #cars>0 then table.insert(rows,id.."="..table.concat(cars,",")) end end
    table.sort(rows) p.garageCars=table.concat(rows,";")
    local meta={}
    for _,v in ipairs({f.cash or 0,f.clean or 0,f.at or 0,f.banked or 0,f.fees or 0,f.laundered or 0,f.earned or 0,f.arrears or 0,f.rentEarned or 0,f.rng or 1,f.noon or 0}) do table.insert(meta,tostring(v)) end
    p.meta=table.concat(meta,":")
    return p
end
function F.unpack(p)
    if type(p)~="table" then return nil end
    local f={stock={},owned={},up={},attacks={},estate={},gangFunds={},homes={},rented={},garages={},garageCars={}}
    readIds(p.owned,f.owned) readIds(p.homes,f.homes) readIds(p.rented,f.rented) readIds(p.garages,f.garages)
    for id,g,s in (p.up or ""):gmatch("(%d+):(%d+):(%d+)") do f.up[tonumber(id)]={g=tonumber(g),s=tonumber(s)} end
    for id,v in (p.stock or ""):gmatch("(%d+):(%d+)") do f.stock[tonumber(id)]=tonumber(v) end
    for id,gang,deadline,stolen,tried in (p.attacks or ""):gmatch("(%d+):([^:;]+):(%d+):(%d+):([01])") do
        f.attacks[tonumber(id)]={gang=gang,deadline=tonumber(deadline),stolen=tonumber(stolen),tried=tried=="1" or nil}
    end
    for id,family in (p.estate or ""):gmatch("(%d+):([^:;]+)") do f.estate[tonumber(id)]=family end
    for family,funds in (p.gangFunds or ""):gmatch("([^:;]+):(%d+)") do f.gangFunds[family]=tonumber(funds) end
    for id,list in (p.garageCars or ""):gmatch("(%d+)=([^;]*)") do
        local cars={}
        for model in list:gmatch("[^,]+") do table.insert(cars,model) end
        if #cars>0 then f.garageCars[tonumber(id)]=cars end
    end
    local keys={"cash","clean","at","banked","fees","laundered","earned","arrears","rentEarned","rng","noon"}
    local i=0
    for v in (p.meta or ""):gmatch("[^:]+") do i+=1 if keys[i] then f[keys[i]]=tonumber(v) end end
    return f
end
-- Take a share of every dirty reservoir. Used by raids on player fronts.
function F.steal(f,fraction)
    local removed=0
    for i,v in pairs(f.stock) do
        local cut=math.floor(v*fraction)
        if cut>0 then f.stock[i]=v-cut removed+=cut end
    end
    local cut=math.floor(f.cash*fraction)
    if cut>0 then f.cash-=cut removed+=cut end
    return removed
end
local function event(events,who,text,signal)
    if events then table.insert(events,{who=who,text=text,signal=signal}) end
end
local function eventWith(events,who,text,signal,extra)
    if events then
        local row={who=who,text=text,signal=signal}
        row.cause=extra.cause
        row.reason=extra.reason
        row.fact=extra.fact
        row.decision=extra.decision
        table.insert(events,row)
    end
end
-- Memory read for the daily attacker weights. Only a valid live memory is
-- consulted; a missing, packed or corrupt memory contributes zero. A family
-- counts a defended front only when the fact was delivered to its ring by a
-- witness belonging to that same family, and a grievance only when the family
-- is its direct target and the actor is the player family.
local function frontInfo(key)
    if type(key)~="string" then return nil end
    local raw=key:match("^l([1-9]%d*)$")
    local id=raw and tonumber(raw)
    if id and id>=1 and id<=#PROPS and PROPS[id] then return id,PROPS[id][1] end
    return nil
end
-- Validating a full memory walks every fact and witness. F.daily asks about
-- every rival in the same tick, so it validates once and shares the state.
local function validMemory(w)
    local mem=w.memory
    if type(mem)~="table" or type(mem.rings)~="table" or type(mem.facts)~="table" then return nil end
    if type(Memory)~="table" or type(Memory.valid)~="function" or type(Memory.recent)~="function" or type(Memory.family)~="function" then return nil end
    local validOk,valid=pcall(Memory.valid,mem)
    if not validOk or not valid then return nil end
    return mem
end
-- `mem` is the result of validMemory for the current tick; false means the
-- caller already checked and the memory is unavailable. nil asks this
-- function to check w.memory itself (public F.memoryBias/F.attackWeight).
local function memoryInfluence(w,C,family,mem)
    local info={bonus=0,count=0}
    if mem==nil then mem=validMemory(w) end
    if not mem then return info end
    local familyKey=Memory.family(family)
    local playerKey=Memory.family(C.player)
    if type(familyKey)~="string" or type(playerKey)~="string" then return info end
    local recentOk,recent=pcall(Memory.recent,mem,familyKey)
    if not recentOk or type(recent)~="table" then return info end
    for _,fact in ipairs(recent) do
        if type(fact)=="table" and fact.actor==playerKey then
            local qualifies,kind=false,nil
            local targetId,targetName=nil,nil
            if fact.type=="defended" and type(fact.target)=="string" then
                targetId,targetName=frontInfo(fact.target)
                if targetId then
                    local witnessed=false
                    if type(fact.witnesses)=="table" and type(fact.deliveries)=="table" then
                        local fromFamily={}
                        for _,witness in ipairs(fact.witnesses) do
                            if type(witness)=="table" and type(witness.person)=="string" and witness.family==familyKey then
                                fromFamily[witness.person]=true
                            end
                        end
                        for _,delivery in ipairs(fact.deliveries) do
                            if type(delivery)=="table" and delivery.to==familyKey and delivery.channel=="family" and type(delivery.via)=="string" and fromFamily[delivery.via] then
                                witnessed=true break
                            end
                        end
                    end
                    if witnessed then qualifies=true kind="defended" end
                end
            elseif fact.type=="grievance" and fact.target==familyKey then
                local delivered=false
                if type(fact.deliveries)=="table" then
                    for _,delivery in ipairs(fact.deliveries) do
                        if type(delivery)=="table" and delivery.to==familyKey and delivery.channel=="target" and delivery.via=="" then
                            delivered=true break
                        end
                    end
                end
                if delivered then
                    qualifies=true kind="grievance"
                    targetId,targetName=frontInfo(fact.place)
                end
            end
            if qualifies then
                info.count+=1
                if not info.fact then
                    info.fact=fact.id
                    info.kind=kind
                    info.frontId=targetId
                    info.frontName=targetName
                    if kind=="grievance" then
                        info.reason=if targetName then "They remember you taking "..targetName.."." else "They remember what you did."
                    else
                        info.reason="They remember you defending "..targetName.."."
                    end
                end
                if info.count*F.memoryBiasPerFact>=F.memoryBiasCap then break end
            end
        end
    end
    info.bonus=math.min(F.memoryBiasCap,info.count*F.memoryBiasPerFact)
    return info
end
function F.memoryBias(w,C,family)
    return memoryInfluence(w,C,family).bonus
end
function F.attackWeight(w,C,family)
    return 1+math.max(0,-F.relation(w,family,C.player))+memoryInfluence(w,C,family).bonus
end
-- One slow rival move per game day: income, at most one purchase, then at
-- most one attack (on the player or between gangs). AI never erases the last
-- asset of another gang; only the player can do that.
function F.daily(w,C,f,now,events)
    for _,family in ipairs(C.rivals) do
        local inc=TRICKLE
        for id,g in pairs(f.estate) do if g==family then inc+=math.floor(PROPS[id][7]/300) end end
        f.gangFunds[family]=(f.gangFunds[family] or 0)+inc
    end
    local cheapId,cheapPrice
    for id,p in ipairs(PROPS) do
        if F.available(id) and not f.owned[id] and not f.estate[id] and (not cheapPrice or p[7]<cheapPrice) then cheapId,cheapPrice=id,p[7] end
    end
    if cheapId then
        local buyer
        for _,family in ipairs(C.rivals) do
            local funds=f.gangFunds[family] or 0
            if funds>=cheapPrice then
                local count=gangFronts(f,family)
                if not buyer or count<buyer.count or (count==buyer.count and funds<buyer.funds) then
                    buyer={id=family,count=count,funds=funds}
                end
            end
        end
        if buyer then
            f.gangFunds[buyer.id]-=cheapPrice
            f.estate[cheapId]=buyer.id
            event(events,"Fronts",C.groups[buyer.id].label.." bought "..PROPS[cheapId][1].." for "..F.money(cheapPrice)..".")
        end
    end
    local roll=F.pick(f,100)
    if roll<=20 then
        local targets,total={},0
        for id in pairs(f.owned) do
            if not f.attacks[id] and F.attackable(id) then table.insert(targets,id) total+=PROPS[id][7] end
        end
        if #targets>0 then
            local r=F.pick(f,total)
            local target=targets[#targets]
            for _,id in ipairs(targets) do
                r-=PROPS[id][7]
                if r<=0 then target=id break end
            end
            local weights,sum,influence={},0,{}
            local sharedMem=validMemory(w) or false
            for _,family in ipairs(C.rivals) do
                local info=memoryInfluence(w,C,family,sharedMem)
                local wgt=1+math.max(0,-F.relation(w,family,C.player))+info.bonus
                weights[family]=wgt
                influence[family]=info
                sum+=wgt
            end
            local pick=F.pick(f,sum)
            local attacker=C.rivals[1]
            for _,family in ipairs(C.rivals) do
                pick-=weights[family]
                if pick<=0 then attacker=family break end
            end
            local share=F.theftShareAt(w,target,f)
            local stolen=F.steal(f,share)
            f.attacks[target]={gang=attacker,deadline=now+86400,stolen=stolen}
            local text=C.groups[attacker].label.." are attacking "..PROPS[target][1].."! Defend it before noon tomorrow. "..F.money(stolen).." of dirty cash was stolen."
            if share<THEFT then text..=" Security limited the loss to "..math.floor(share*100+.5).."% of dirty cash." end
            local info=influence[attacker]
            if info and info.bonus>0 and info.fact and info.reason then
                local reason=info.reason
                text..=" "..reason
                local decisionId=nil
                if type(w.memory)=="table" and type(Memory)=="table" and type(Memory.recordDecision)=="function" then
                    local ok,id=pcall(function()
                        return Memory.recordDecision(w.memory,{
                            at=math.floor(w.t),
                            decider=Memory.family(attacker),
                            action="attacked your front "..PROPS[target][1],
                            target=Memory.place(target),
                            effect="Attacking "..PROPS[target][1]..".",
                            causes={info.fact},
                            tone="negative",
                        })
                    end)
                    if ok and type(id)=="string" then decisionId=id end
                end
                eventWith(events,"Fronts",text,"War",{cause="memory",reason=reason,fact=info.fact,decision=decisionId})
            else
                event(events,"Fronts",text,"War")
            end
        end
    elseif roll<=35 then
        local candidates={}
        for id,target in pairs(f.estate) do
            if F.attackable(id) and F.gangAssets(w,C,f,target)>1 then
                for _,attacker in ipairs(C.rivals) do
                    if attacker~=target then table.insert(candidates,{id=id,attacker=attacker,target=target}) end
                end
            end
        end
        if #candidates>0 then
            local c=candidates[F.pick(f,#candidates)]
            local strength=3+math.floor(gangFronts(f,c.attacker)/2)
            local defense=F.gangDefense(c.id)
            if strength>=defense then
                f.estate[c.id]=c.attacker
                event(events,"Fronts",C.groups[c.attacker].label.." took "..PROPS[c.id][1].." from "..C.groups[c.target].label..".")
            else
                event(events,"Fronts",C.groups[c.target].label.." repelled "..C.groups[c.attacker].label.." at "..PROPS[c.id][1]..".")
            end
        end
    end
end
-- Noon: pay upkeep from clean due then pending, release the rest into
-- BuckMe, then run one daily rival move. Returns the amount added to pending.
function F.payNoon(w,C,f,now,events)
    if f.noon>now+86400 then f.noon=nextNoon(now) end
    if now<f.noon then return 0 end
    local upkeep=F.upkeep(w,C)
    local owed=f.arrears+upkeep
    local fromClean=math.min(f.clean,owed)
    f.clean-=fromClean
    owed-=fromClean
    if owed>0 then
        local fromPending=math.min(w.pending,owed)
        w.pending-=fromPending
        owed-=fromPending
    end
    if owed>0 and owed>f.arrears then
        event(events,"Fronts","Upkeep unpaid: "..F.money(owed)..". Fronts are running at half speed until the arrears are cleared.")
    end
    f.arrears=owed
    local paid=f.clean
    if paid>0 then
        w.pending+=paid
        f.banked+=paid
        f.clean=0
    end
    local _,rentedCount,rent=F.homesSummary(w)
    if rent>0 then
        w.pending+=rent
        f.banked+=rent
        f.rentEarned+=rent
        paid+=rent
        event(events,"Fronts","Rent collected: "..F.money(rent).." from "..rentedCount..(if rentedCount==1 then " home" else " homes").." added to BuckMe.")
    end
    f.noon=nextNoon(now)
    for id,atk in pairs(f.attacks) do
        if atk.deadline<=now then
            f.owned[id]=nil
            f.estate[id]=atk.gang
            f.attacks[id]=nil
            f.up[id]=nil
            event(events,"Fronts",C.groups[atk.gang].label.." seized "..PROPS[id][1].." after the defense deadline.")
        end
    end
    F.daily(w,C,f,now,events)
    return paid
end
-- Add a base's share of dirty income (after crew costs) to its own reservoir.
-- Anything above the base ceiling is lost.
function F.earn(w,C,net,weights,total)
    local f=F.ensure(w)
    if not net or net<=0 or not total or total<=0 then return 0 end
    local last
    for i,b in ipairs(w.bases or {}) do
        if b.owner==C.player and (weights[i] or 0)>0 then last=i end
    end
    local assigned,added=0,0
    for i,b in ipairs(w.bases or {}) do
        local weight=weights[i] or 0
        if b.owner==C.player and weight>0 then
            local share=if i==last then net-assigned else math.floor(net*weight/total)
            assigned+=share
            local cap=F.baseCap(C.sites[i])
            local cur=f.stock[i] or 0
            local add=math.min(share,cap-cur)
            if add>0 then
                f.stock[i]=cur+add
                added+=add
            end
        end
    end
    return added
end
function F.lose(w,i)
    local f=w.fronts
    if type(f)=="table" and type(f.stock)=="table" then f.stock[i]=nil end
end
function F.summary(w,C)
    local f=F.ensure(w)
    local s={dirtyBase=0,dirtyTrade=f.cash,stockCap=0,owned=0,totalRate=0,weighted=0,
        due=f.clean,banked=f.banked,fees=f.fees,laundered=f.laundered,nextNoon=f.noon}
    for id,p in ipairs(PROPS) do
        if f.owned[id] and not f.attacks[id] then
            local k=KINDS[p[2]]
            s.owned+=1
            s.totalRate+=k.rate
            s.weighted+=k.rate*k.fee
            s.minFee=math.min(s.minFee or k.fee,k.fee)
            s.maxFee=math.max(s.maxFee or k.fee,k.fee)
        end
    end
    s.avgFee=if s.totalRate>0 then s.weighted/s.totalRate else 0
    local rateNum=s.totalRate*(if f.arrears>0 then 1 else 2)
    if rateNum>200 then rateNum=200 end
    s.rate=rateNum/2
    for i,b in ipairs(w.bases or {}) do
        if b.owner==C.player and not C.sites[i].retired then
            local cap=F.baseCap(C.sites[i])
            s.stockCap+=cap
            s.dirtyBase+=f.stock[i] or 0
        end
    end
    s.dirty=s.dirtyBase+s.dirtyTrade
    local processed=0
    for i,b in ipairs(w.bases or {}) do
        local cur=f.stock[i] or 0
        if b.owner==C.player and cur>0 then
            processed+=if rateNum>=200 then cur else math.floor(cur*rateNum/200)
        end
    end
    if f.cash>0 then processed+=if rateNum>=200 then f.cash else math.floor(f.cash*rateNum/200) end
    s.previewProcessed=processed
    s.previewFee=if s.totalRate>0 then math.floor(processed*s.weighted/(s.totalRate*100)) else 0
    s.previewNet=processed-s.previewFee
    return s
end
-- Settle front throughput and strip receipts once per playable cycle, then
-- release clean money due into BuckMe every game day at noon. Returns the
-- amount added to w.pending.
function F.accrue(w,C,cfg,enabled)
    local f=F.ensure(w,C)
    -- Contracts only and disabled Operations pause every business cycle and
    -- property payout. Keep deadlines and the noon clock in step with the pause
    -- so re-enabling never replays missed cycles or seizes a front on return.
    if enabled and not enabled(w,"sites") then
        local nowT=math.floor(w.t or 0)
        local shift=math.max(0,nowT-(f.at or nowT))
        f.at=nowT
        for _,atk in pairs(f.attacks or {}) do atk.deadline+=shift end
        f.noon=nextNoon(w.lastCalendar or w.world or 0)
        return 0,{}
    end
    local events={}
    local every=cfg.payEvery or 600
    local elapsed=math.floor((w.t-f.at)/every)
    if elapsed>=1 then
        f.at+=elapsed*every
        local ownedBases={}
        for i,b in ipairs(w.bases or {}) do
            if b.owner==C.player and not C.sites[i].retired then ownedBases[i]=true
            else f.stock[i]=nil end
        end
        local totalRate,weighted,clubs,cleanIncome=0,0,{},0
        local degraded=f.arrears>0
        for id,p in ipairs(PROPS) do
            if f.owned[id] and not f.attacks[id] then
                local k=KINDS[p[2]]
                totalRate+=k.rate
                weighted+=k.rate*k.fee
                if k.trade then table.insert(clubs,id) end
                cleanIncome+=F.cleanYield(id)
            end
        end
        local rawRate=totalRate
        local rateNum=totalRate*(if degraded then 1 else 2)
        if rateNum>200 then rateNum=200 end
        for _=1,elapsed do
            if #clubs>0 then
                local made=0
                for _,id in ipairs(clubs) do made+=F.trade(id) end
                if degraded then made=math.floor(made*.5) end
                f.cash=math.min(CASH_CAP,f.cash+made)
            end
            if rateNum>0 then
                local processed=0
                for i in pairs(ownedBases) do
                    local cur=f.stock[i] or 0
                    if cur>0 then
                        local cut=if rateNum>=200 then cur else math.floor(cur*rateNum/200)
                        if cut>0 then
                            f.stock[i]=cur-cut
                            processed+=cut
                        end
                    end
                end
                if f.cash>0 then
                    local cut=if rateNum>=200 then f.cash else math.floor(f.cash*rateNum/200)
                    if cut>0 then
                        f.cash-=cut
                        processed+=cut
                    end
                end
                if processed>0 then
                    local fee=if rawRate>0 then math.floor(processed*weighted/(rawRate*100)) else 0
                    local net=processed-fee
                    f.clean+=net
                    f.laundered+=processed
                    f.fees+=fee
                    f.earned+=net
                end
            end
            -- Legitimate operating profit: clean money independent of the dirty stock.
            if cleanIncome>0 then
                f.clean+=cleanIncome
                f.earned+=cleanIncome
            end
        end
        local total=f.cash
        for _,v in pairs(f.stock) do total+=v end
        if total>CASH_CAP then f.cash=math.max(0,f.cash-(total-CASH_CAP)) end
    end
    local now=w.lastCalendar or w.world or 0
    local paid=F.payNoon(w,C,f,now,events)
    return paid,events
end
function F.noonWait(w)
    local f=F.ensure(w)
    local now=w.lastCalendar or w.world or 0
    local m=math.max(0,math.ceil((f.noon-now)/60))
    if m<=0 then return "Due now" end
    local h=math.floor(m/60)
    m%=60
    if h>0 then return string.format("%dh %02dm",h,m) end
    return m.."m"
end
-- HUD card shown near a front, rendered by the existing site-card widget.
-- While the native Focus prompts occupy the lower-right corner the card is
-- hidden, keeping its lift so notices still stack above those prompts.
local FOCUS_LIFT=80
function F.card(w,C,rt)
    local f=F.ensure(w,C)
    if type(rt.x)~="number" or type(rt.y)~="number" then return nil end
    local best,bi
    for id,p in ipairs(PROPS) do
        local dx,dy=rt.x-p[4],rt.y-p[5]
        local d=dx*dx+dy*dy
        if d<=28^2 and (type(rt.z)~="number" or math.abs(rt.z-p[6])<=8) and (not best or d<best) then best,bi=d,id end
    end
    if not bi then
        local bestH,hi
        for id,h in ipairs(Homes) do
            local dx,dy=rt.x-h[4],rt.y-h[5]
            local d=dx*dx+dy*dy
            if d<=28^2 and (type(rt.z)~="number" or math.abs(rt.z-h[6])<=10) and (not bestH or d<bestH) then bestH,hi=d,id end
        end
        if not hi then
            local bestG,gi
            for id,g in ipairs(Garages) do
                local dx,dy=rt.x-g[3],rt.y-g[4]
                local d=dx*dx+dy*dy
                if d<=28^2 and (type(rt.z)~="number" or math.abs(rt.z-g[5])<=10) and (not bestG or d<bestG) then bestG,gi=d,id end
            end
            if not gi then return nil end
            local g=Garages[gi]
            local owned=f.garages[gi]
            local attached=g[8]>0
            local used=#(f.garageCars[gi] or {})
            local info={title=g[1],id=if owned then C.player else "Independent",owner=if owned then C.groups[C.player].label elseif attached then "With home" else "For sale"}
            if owned then
                info.action="Your garage"
                info.status=used.." / "..g[7].." spaces used"
                info.frontStats={
                    {"Owned",if attached then "With home" else "Standalone"},
                    {"Vehicles "..used.." / "..g[7],g[7].." spaces"},
                    {"No rent",g[2]},
                }
            elseif attached then
                info.action="With home"
                info.status="Comes with a home"
                info.frontStats={
                    {"With home",g[7]..(if g[7]==1 then " space" else " spaces")},
                    {"Not sold alone","No rent"},
                    {"Garage",g[2]},
                }
            else
                info.action="For sale"
                info.status=g[2].." - garage"
                info.frontStats={
                    {"Price "..F.money(F.garagePrice(gi)),g[7]..(if g[7]==1 then " space" else " spaces")},
                    {"For sale","No rent"},
                    {"Garage",g[2]},
                }
            end
            if rt.focusHud then info.hidden=true info.lift=math.max(info.lift or 0,FOCUS_LIFT) end
            return info
        end
        local h=Homes[hi]
        local owned=f.homes[hi]
        local rented=f.rented[hi]
        local rent=F.homeRent(hi)
        local info={title=h[1],id=if owned then C.player else "Independent",owner=if owned then C.groups[C.player].label else "For sale"}
        if owned then
            info.action=if rented then "Rented out" else "Your home"
            info.status=if rented then "Rent "..F.money(rent).." / day at noon" else "Vacant - not earning"
            info.frontStats={
                {"Owned",if rented then "Rented out" else "Vacant"},
                {"Rent "..F.money(rent).." / day",h[2]},
                {h[8].." rooms",h[9].." m2"},
            }
        else
            info.action="For sale"
            info.status=h[2].." - "..h[3]
            info.frontStats={
                {"Price "..F.money(F.homePrice(hi)),"Rent "..F.money(rent).." / day"},
                {"For sale",h[2]},
                {h[8].." rooms",h[9].." m2"},
            }
        end
        if rt.focusHud then info.hidden=true info.lift=math.max(info.lift or 0,FOCUS_LIFT) end
        return info
    end
    local p=PROPS[bi]
    local k=KINDS[p[2]]
    local g,sec=F.levels(w,bi,f)
    local atk=f.attacks[bi]
    local info={title=p[1],id=C.player,owner=C.groups[C.player].label}
    if atk and f.owned[bi] then
        info.owner=C.groups[atk.gang] and C.groups[atk.gang].label or atk.gang
        info.action="ATTACKED"
        info.urgent=true
        info.status="Under attack - "..F.attackWait(w,atk)
        info.frontStats={
            {"Guards "..g.."/3","Security "..sec.."/3"},
        {"Defense "..F.defense(w,bi,f),"Upkeep "..F.money(F.upkeepOf(bi,g,sec)).."/day"},
            {"Speed "..k.rate.."% / cycle","Fee "..k.fee.."%"},
        }
    elseif f.owned[bi] then
        info.action="Your front"
        info.status=(if f.arrears>0 then "Arrears - half speed" else "Operating")
        info.frontStats={
            {"Guards "..g.."/3","Security "..sec.."/3"},
        {"Defense "..F.defense(w,bi,f),"Upkeep "..F.money(F.upkeepOf(bi,g,sec)).."/day"},
            {"Speed "..k.rate.."% / cycle","Fee "..k.fee.."%"},
        }
    elseif f.estate[bi] then
        local gang=f.estate[bi]
        local def=F.gangDefense(bi)
        info.id=gang
        info.owner=C.groups[gang] and C.groups[gang].label or gang
        info.action="Rival front"
        info.status="Rival-owned - not for sale"
        info.frontStats={
            {"Defense "..def,"Your force "..F.playerForce(w,C).."/"..def},
            {"Speed "..k.rate.."% / cycle","Fee "..k.fee.."%"},
            {"Raid cost",F.money(F.attackCost(bi))},
        }
    elseif not F.available(bi) then
        info.id="Independent"
        info.owner="Not for sale"
        info.action="Unavailable"
        info.status="Closed to buyers"
        info.frontStats={
            {"Not for sale","Defense "..F.baseDefense(bi)},
            {"Unavailable","No laundering"},
            {"Status","Closed"},
        }
    else
        info.id="Independent"
        info.owner="For sale"
        info.action="For sale"
        info.status=k.label.." - "..p[3]
        info.frontStats={
            {"Price "..F.money(F.frontPrice(bi)),"Defense "..F.baseDefense(bi)},
            {"Speed "..k.rate.."% / cycle","Fee "..k.fee.."%"},
            {"Dirty receipts",if F.trade(bi)>0 then "+"..F.money(F.trade(bi)) else "None"},
        }
    end
    if rt.focusHud then info.hidden=true info.lift=math.max(info.lift or 0,FOCUS_LIFT) end
    return info
end
-- End of the headless simulation contract. Everything above only depends on
-- the catalogue tables and its arguments. frontsui.luau reads these exports;
-- pins, native doors, menus and their VISE callbacks live in that module.
return F
