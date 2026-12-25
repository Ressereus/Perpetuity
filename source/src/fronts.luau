-- Business fronts: real Leonida shops bought with story-bank money. Owned
-- Perpetuity bases now earn dirty money into their own capped reservoirs.
-- Owned fronts wash a percentage of every dirty reservoir each cycle and keep
-- a fee. The clean net waits for the daily noon BuckMe credit. Strip clubs
-- also generate dirty receipts; all other fronts only launder.
-- Catalogue adapted from extralifemike/gta6-rent-mod v1.0.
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
local DEFENSE={Bank=4,Club=3,CarWash=2,Jewelry=2,Pawn=2}
F.cashCap=CASH_CAP
F.sellShare=SELL_SHARE
F.noonSecond=NOON
F.trickle=TRICKLE
F.startFunds=START_FUNDS
F.theftShare=THEFT
F.guardCost=GUARD_COST
F.guardWage=GUARD_WAGE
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
    Club={label="Strip club",rate=20,fee=16,trade=150},
    ["Bar"]={label="Bar",rate=6,fee=18},
    ["Barbershop"]={label="Barbershop",rate=4,fee=22},
    ["Car Rental"]={label="Car rental",rate=7,fee=17},
    ["Car Wash"]={label="Car wash",rate=10,fee=15},
    ["Clothes Store"]={label="Clothing store",rate=5,fee=18},
    ["Convenience Store"]={label="Convenience store",rate=4,fee=20},
    ["Dessert Shop"]={label="Dessert shop",rate=3,fee=22},
    ["Dirt Bike Mod Shop"]={label="Dirt bike mod shop",rate=10,fee=15},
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
local HOME_HAS_GARAGE={}
for _,g in ipairs(Garages) do if g[8]>0 then HOME_HAS_GARAGE[g[8]]=true end end
local districtSet,districts={},{}
for _,h in ipairs(Homes) do
    if not districtSet[h[3]] then districtSet[h[3]]=true table.insert(districts,h[3]) end
end
table.sort(districts)
local districtValues={"All"}
for _,d in ipairs(districts) do table.insert(districtValues,d) end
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
local function nextNoon(now)
    return (math.floor((now-NOON)/86400)+1)*86400+NOON
end
function F.money(n)
    local digits=tostring(math.abs(math.floor(n))):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..digits
end
function F.kind(id)
    return KINDS[PROPS[id][2]]
end
function F.available(id)
    return PROPS[id]~=nil and PROPS[id][8]~=true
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
    for id,g in ipairs(Garages) do if g[8]==homeId then table.insert(list,id) end end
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
    local price,rent=F.money(h[7]),F.money(F.homeRent(id))
    if f.rented[id] then
        return "RENTED - "..h[1].." ("..kind.."). "..rent.."/day at noon. Value "..price..". "..facts
    elseif f.homes[id] then
        return "OWNED VACANT - "..h[1].." ("..kind.."). Rent "..rent.."/day. Value "..price..". "..facts
    end
    return "FOR SALE - "..h[1].." ("..kind.."). "..price..", rent "..rent.."/day. "..facts
end
function F.garagePinLabel(f,id)
    local g=Garages[id]
    local resale=F.money(math.floor(g[6]*SELL_SHARE))
    if f.garages[id] then
        local used=#(f.garageCars[id] or {})
        local unit=if g[7]==1 then "space" else "spaces"
        return "OWNED GARAGE - "..g[1]..". "..used.." of "..g[7].." "..unit.." used. Value "..F.money(g[6])..", resale "..resale.."."
    end
    local unit=if g[7]==1 then "space" else "spaces"
    return "GARAGE FOR SALE - "..g[1]..". "..F.money(g[6])..", resale "..resale..". "..g[7].." "..unit.."."
end
-- Dirty receipts generated by a front itself. Only strip clubs do this.
function F.trade(id)
    local p=PROPS[id]
    local k=KINDS[p[2]]
    return if k.trade then math.floor(p[7]/k.trade) else 0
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
        for gid,g in ipairs(Garages) do if g[8]==hid then f.garages[gid]=true end end
    end
    -- Cycle timestamps follow the fractional world clock, unlike whole-dollar balances.
    for k,v in pairs({cash=0,clean=0,at=math.floor(w.t or 0),banked=0,fees=0,laundered=0,earned=0,arrears=0,rentEarned=0}) do
        if f[k]==nil then f[k]=v end
    end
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
function F.levels(w,id)
    local u=F.ensure(w).up[id]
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
function F.securityCost(id,level)
    local factor=.18
    if level==0 then factor=.05 elseif level==1 then factor=.10 end
    return math.floor(PROPS[id][7]*factor)
end
function F.upkeepOf(id,g,s)
    return math.floor(PROPS[id][7]/2000)+g*GUARD_WAGE+s*math.floor(PROPS[id][7]/5000)
end
function F.upkeep(w,C)
    local f=F.ensure(w,C)
    local total=0
    for id in pairs(f.owned) do
        local g,s=F.levels(w,id)
        total+=F.upkeepOf(id,g,s)
    end
    return total
end
function F.defense(w,id)
    local f=F.ensure(w)
    local g,s=F.levels(w,id)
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
            if not f.attacks[id] then table.insert(targets,id) total+=PROPS[id][7] end
        end
        if #targets>0 then
            local r=F.pick(f,total)
            local target=targets[#targets]
            for _,id in ipairs(targets) do
                r-=PROPS[id][7]
                if r<=0 then target=id break end
            end
            local weights,sum={},0
            for _,family in ipairs(C.rivals) do
                local wgt=1+math.max(0,-F.relation(w,family,C.player))
                weights[family]=wgt
                sum+=wgt
            end
            local pick=F.pick(f,sum)
            local attacker=C.rivals[1]
            for _,family in ipairs(C.rivals) do
                pick-=weights[family]
                if pick<=0 then attacker=family break end
            end
            local stolen=F.steal(f,THEFT)
            f.attacks[target]={gang=attacker,deadline=now+86400,stolen=stolen}
            event(events,"Fronts",C.groups[attacker].label.." are attacking "..PROPS[target][1].."! Defend it before noon tomorrow. "..F.money(stolen).." of dirty cash was stolen.", "War")
        end
    elseif roll<=35 then
        local candidates={}
        for id,target in pairs(f.estate) do
            if F.gangAssets(w,C,f,target)>1 then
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
        local totalRate,weighted,clubs=0,0,{}
        local degraded=f.arrears>0
        for id,p in ipairs(PROPS) do
            if f.owned[id] and not f.attacks[id] then
                local k=KINDS[p[2]]
                totalRate+=k.rate
                weighted+=k.rate*k.fee
                if k.trade then table.insert(clubs,id) end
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
                    {"Price "..F.money(g[6]),g[7]..(if g[7]==1 then " space" else " spaces")},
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
                {"Price "..F.money(h[7]),"Rent "..F.money(rent).." / day"},
                {"For sale",h[2]},
                {h[8].." rooms",h[9].." m2"},
            }
        end
        if rt.focusHud then info.hidden=true info.lift=math.max(info.lift or 0,FOCUS_LIFT) end
        return info
    end
    local p=PROPS[bi]
    local k=KINDS[p[2]]
    local g,sec=F.levels(w,bi)
    local atk=f.attacks[bi]
    local info={title=p[1],id=C.player,owner=C.groups[C.player].label}
    if atk and f.owned[bi] then
        info.owner=C.groups[atk.gang] and C.groups[atk.gang].label or atk.gang
        info.action="ATTACKED"
        info.urgent=true
        info.status="Under attack - "..F.attackWait(w,atk)
        info.frontStats={
            {"Guards "..g.."/3","Security "..sec.."/3"},
            {"Defense "..F.defense(w,bi),"Upkeep "..F.money(F.upkeepOf(bi,g,sec)).."/day"},
            {"Speed "..k.rate.."% / cycle","Fee "..k.fee.."%"},
        }
    elseif f.owned[bi] then
        info.action="Your front"
        info.status=(if f.arrears>0 then "Arrears - half speed" else "Operating")
        info.frontStats={
            {"Guards "..g.."/3","Security "..sec.."/3"},
            {"Defense "..F.defense(w,bi),"Upkeep "..F.money(F.upkeepOf(bi,g,sec)).."/day"},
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
            {"Price "..F.money(p[7]),"Defense "..F.baseDefense(bi)},
            {"Speed "..k.rate.."% / cycle","Fee "..k.fee.."%"},
            {"Dirty receipts",if F.trade(bi)>0 then "+"..F.money(F.trade(bi)) else "None"},
        }
    end
    if rt.focusHud then info.hidden=true info.lift=math.max(info.lift or 0,FOCUS_LIFT) end
    return info
end
-- Pause-map and radar pins for every front, colour-coded by ownership.
local BLIP_STYLE=0xFA79D23F
local BLIP_COLORS={owned=0x5EF5C4,attacked=0xD52D41,rival=0xFF75BA,available=0x45C4FF}
local HOME_GREEN,HOME_BLUE,HOME_AMBER=0x4ADE80,0x45C4FF,0xFFB347
local HOME_STYLES={
    home_house_for_sale={art="house",color=HOME_GREEN},
    home_house_owned={art="house",color=HOME_BLUE},
    home_house_garage_for_sale={art="house_garage",color=HOME_GREEN},
    home_house_garage_owned={art="house_garage",color=HOME_BLUE},
    home_rented={art="rented",color=HOME_AMBER},
    garage_for_sale={art="garage",color=HOME_GREEN},
    garage_owned={art="garage",color=HOME_BLUE},
}
for key,spec in pairs(HOME_STYLES) do BLIP_COLORS[key]=spec.color end
local PIN_TEX=64
local PIN_BATCH=2
-- VISE caches map sprites and styles by name across hot reloads. Keep a new
-- versioned namespace whenever the artwork changes so old textures are not reused.
local PIN_STYLE_PREFIX="living_v3_"
local PIN_SPRITE_PREFIX="living_v2_pin_"
local pins={ids={},styles={},sprites={},queue={},job=nil,sig=nil,at=0,world=nil}
-- Smooth vector-style badges drawn at 64x64 with signed-distance shapes and
-- supersampling, instead of upscaled 8x8 pixel art. One texture per style.
local function newPinPainter(art,color)
    local function sdCircle(x,y,cx,cy,r)
        local dx,dy=x-cx,y-cy
        return math.sqrt(dx*dx+dy*dy)-r
    end
    local function sdBox(x,y,cx,cy,hx,hy,r)
        local qx,qy=math.abs(x-cx)-hx+r,math.abs(y-cy)-hy+r
        return math.sqrt(math.max(qx,0)^2+math.max(qy,0)^2)+math.min(math.max(qx,qy),0)-r
    end
    local function sdSegment(x,y,ax,ay,bx,by,r)
        local pax,pay=x-ax,y-ay
        local bax,bay=bx-ax,by-ay
        local h=math.clamp((pax*bax+pay*bay)/(bax*bax+bay*bay),0,1)
        local dx,dy=pax-bax*h,pay-bay*h
        return math.sqrt(dx*dx+dy*dy)-r
    end
    local glyph
    if art=="house" then
        glyph=function(x,y)
            local body=sdBox(x,y,0,.16,.50,.46,.10)
            local roof=math.min(sdSegment(x,y,-.68,-.10,0,-.68,.11),sdSegment(x,y,0,-.68,.68,-.10,.11))
            local door=sdBox(x,y,0,.36,.14,.26,.06)
            return math.max(math.min(body,roof),-door)
        end
    elseif art=="house_garage" then
        glyph=function(x,y)
            local body=sdBox(x,y,-.34,.14,.34,.44,.08)
            local roof=math.min(sdSegment(x,y,-.82,-.12,-.34,-.66,.095),sdSegment(x,y,-.34,-.66,.14,-.12,.095))
            local door=sdBox(x,y,-.34,.34,.105,.24,.05)
            local house=math.max(math.min(body,roof),-door)
            local gx=.50
            local frame=math.max(sdBox(x,y,gx,.24,.37,.36,.08),-sdBox(x,y,gx,.28,.26,.25,.035))
            local slat1=sdSegment(x,y,gx-.25,.17,gx+.25,.17,.032)
            local slat2=sdSegment(x,y,gx-.25,.31,gx+.25,.31,.032)
            return math.min(house,frame,slat1,slat2)
        end
    elseif art=="garage" then
        glyph=function(x,y)
            local frame=math.max(sdBox(x,y,0,.08,.64,.58,.12),-sdBox(x,y,0,.12,.47,.42,.05))
            local roof=sdSegment(x,y,-.62,-.56,.62,-.56,.055)
            local s1=sdSegment(x,y,-.45,-.06,.45,-.06,.048)
            local s2=sdSegment(x,y,-.45,.13,.45,.13,.048)
            local s3=sdSegment(x,y,-.45,.32,.45,.32,.048)
            return math.min(frame,roof,s1,s2,s3)
        end
    else
        glyph=function(x,y)
            local ring=math.max(sdCircle(x,y,-.40,-.02,.34),-sdCircle(x,y,-.40,-.02,.16))
            local shaft=sdSegment(x,y,-.08,-.02,.72,-.02,.095)
            local tooth1=sdSegment(x,y,.40,-.02,.40,.26,.075)
            local tooth2=sdSegment(x,y,.62,-.02,.62,.34,.075)
            return math.min(ring,shaft,tooth1,tooth2)
        end
    end
    local r0,g0,b0=bit32.rshift(color,16),bit32.extract(color,8,8),bit32.band(color,255)
    local tr,tg,tb=r0+(255-r0)*.24,g0+(255-g0)*.24,b0+(255-b0)*.24
    local br,bg,bb=r0*.78,g0*.78,b0*.78
    local W=PIN_TEX
    return function(py)
        local line=table.create(W)
        for px=0,W-1 do
            local cov=0
            for sy=0,1 do
                for sx=0,1 do
                    local nx=((px+(sx+.5)*.5)/W)*2-1
                    local ny=((py+(sy+.5)*.5)/W)*2-1
                    if glyph(nx,ny)<=0 then cov+=.25 end
                end
            end
            local nx,ny=((px+.5)/W)*2-1,((py+.5)/W)*2-1
            local t=math.clamp((ny+1)*.5,0,1)
            local r,g,b=tr+(br-tr)*t,tg+(bg-tg)*t,tb+(bb-tb)*t
            local glow=math.max(0,1-((nx+.32)^2+(ny+.42)^2)/1.4)*.10
            r=r+(255-r)*glow g=g+(255-g)*glow b=b+(255-b)*glow
            if glyph(nx,ny-.045)<=0 then r=r*.82 g=g*.82 b=b*.82 end
            if cov>0 then
                r=r+(255-r)*cov g=g+(249-g)*cov b=b+(240-b)*cov
            end
            line[px+1]=string.char(math.floor(r+.5),math.floor(g+.5),math.floor(b+.5),255)
        end
        return table.concat(line)
    end
end
local function queuePin(key)
    if pins.job and pins.job.key==key then return end
    for _,k in ipairs(pins.queue) do if k==key then return end end
    table.insert(pins.queue,key)
end
-- Rendering one 64x64 texture takes more VM steps than one VISE tick allows.
-- Paint four rows per tick, then rebuild the pins as each icon becomes ready.
local function pumpSprites(gm)
    if not pins.job and #pins.queue>0 then
        local key=table.remove(pins.queue,1)
        local spec=HOME_STYLES[key]
        pins.job={key=key,painter=newPinPainter(spec.art,spec.color),rows=table.create(PIN_TEX),py=0}
    end
    local job=pins.job
    if not job then return end
    for _=1,4 do
        if job.py>=PIN_TEX then break end
        job.rows[job.py+1]=job.painter(job.py)
        job.py+=1
    end
    if job.py>=PIN_TEX then
        local spec=HOME_STYLES[job.key]
        local oks,id=pcall(gm.sprite_add,PIN_SPRITE_PREFIX..job.key,{shape="rounded",fit="inside",width=PIN_TEX,height=PIN_TEX,
            rgba=table.concat(job.rows),rim=5,rim_color=spec.color,ground=spec.color})
        if oks and type(id)=="number" and id>0 then
            pins.sprites[job.key]=id
        else
            pins.sprites[job.key]=false
            warn("Perpetuity fronts","Custom icon sprite unavailable for "..job.key.."; using stock coloured symbols.")
        end
        pins.job=nil
        if #pins.queue==0 then pins.sig=nil pins.at=0 end
    end
end
local function removeBlip(vise,id)
    local b=buffer.create(4)
    buffer.writei32(b,0,id)
    pcall(vise.native.call,"MAP::REMOVE_BLIP","buf->",b)
end
-- Native blips survive a hot reload even though the old module state does not.
-- Remember their ids so the next version removes the previous generation.
local BLIP_STORE="perpetuity.fronts.blipIds"
local function saveBlipIds()
    local v=vise
    local storage=type(v)=="table" and v.storage
    if type(storage)=="table" and type(storage.set)=="function" then
        pcall(storage.set,BLIP_STORE,table.clone(pins.ids))
    end
end
local orphanBlips={}
local function readOrphanBlips()
    local v=vise
    local storage=type(v)=="table" and v.storage
    if type(storage)~="table" or type(storage.get)~="function" then return end
    local ok,ids=pcall(storage.get,BLIP_STORE)
    if ok and type(ids)=="table" then
        for _,id in ipairs(ids) do if type(id)=="number" then table.insert(orphanBlips,id) end end
    end
end
readOrphanBlips()
function F.syncPins(w,C,vise)
    if type(vise)~="table" then return end
    -- Native removals only work inside a tick, not during module init.
    if #orphanBlips>0 then
        for _,id in ipairs(orphanBlips) do removeBlip(vise,id) end
        table.clear(orphanBlips)
        local storage=vise.storage
        if type(storage)=="table" and type(storage.remove)=="function" then pcall(storage.remove,BLIP_STORE) end
    end
    local gm=vise.gameui and vise.gameui.map
    if gm and type(gm.sprite_add)=="function" then pumpSprites(gm) end
    if pins.world~=w then
        for _,id in ipairs(pins.ids) do removeBlip(vise,id) end
        table.clear(pins.ids)
        saveBlipIds()
        pins.sig,pins.at,pins.world=nil,0,w
        pins.build=nil
    end
    if type(w.fronts)~="table" then return end
    if w.features and (w.features.only==true or w.features.sites==false) then
        if #pins.ids>0 or pins.build then
            for _,id in ipairs(pins.ids) do removeBlip(vise,id) end
            table.clear(pins.ids)
            saveBlipIds()
            pins.sig,pins.at=nil,0
            pins.build=nil
        end
        return
    end
    local f=F.ensure(w,C)
    local textKey=if vise.gameui and type(vise.gameui.text_key)=="function" then vise.gameui.text_key
        elseif gm and type(gm.text_key)=="function" then gm.text_key else nil
    local function note(msg)
        if type(vise.log)=="function" then pcall(vise.log,"Fronts pins: "..msg)
        elseif type(warn)=="function" then warn("pins",msg) end
    end
    local function labelBlip(blip,label)
        if not textKey then
            if not pins.warnedText then pins.warnedText=true note("No text_key on vise.gameui; map captions unavailable.") end
            return
        end
        local okh,hsh=pcall(textKey,label)
        if not okh or type(hsh)~="number" or hsh==0 then
            pins.warnCount+=1
            if pins.warnCount<=4 then note("text_key failed ("..tostring(hsh)..") for: "..label) end
            return
        end
        local okr,res=pcall(vise.native.call,"MAP::_BLIP_SET_TEXT_BY_HASH","i32,u32->",blip,hsh)
        if not okr then
            pins.warnCount+=1
            if pins.warnCount<=4 then note("Blip text call failed ("..tostring(res)..") for: "..label) end
            return
        end
        pins.labelOk+=1
        if not pins.loggedLabel then pins.loggedLabel=true note("First map caption applied: "..label) end
    end
    local function style(key)
        if pins.styles[key] then return pins.styles[key] end
        local h
        if gm and type(gm.style_add)=="function" then
            local opts={parent=BLIP_STYLE,sprite_color=BLIP_COLORS[key]}
            local spec=HOME_STYLES[key]
            if spec then
                opts.size=0.5
                local icon=pins.sprites[key]
                if icon==nil then
                    if type(gm.sprite_add)=="function" then
                        queuePin(key)
                        return nil
                    end
                    icon=false pins.sprites[key]=false
                end
                if icon then opts.sprite=icon opts.sprite_color=0xFFFFFF opts.frame_color=0x15242E end
            end
            local styleName=if spec then PIN_STYLE_PREFIX..key else "fronts_"..key
            local ok,r=pcall(gm.style_add,styleName,opts)
            if ok and type(r)=="number" and r>0 then h=r end
        end
        h=h or BLIP_STYLE
        pins.styles[key]=h
        return h
    end
    -- Queue every property texture up front. No blip work happens until all
    -- seven are painted, so there is no remove/add churn during startup.
    for key in pairs(HOME_STYLES) do
        if pins.sprites[key]==nil then style(key) end
    end
    if pins.job or #pins.queue>0 then return end
    if not pins.build then
        if w.t<pins.at then return end
        local parts={}
        for id=1,#PROPS do
            local tag="F"
            if f.attacks[id] and f.owned[id] then tag="A"
            elseif f.owned[id] then tag="O"
            elseif f.estate[id] then tag="R"..f.estate[id] end
            parts[id]=tag
        end
        for id=1,#Homes do
            parts[#parts+1]=if f.homes[id] then (if f.rented[id] then "T" else "O") else "H"
        end
        for id,g in ipairs(Garages) do
            parts[#parts+1]=if g[8]>0 then "X" elseif f.garages[id] then "O" else "F"
        end
        local sig=table.concat(parts,",")
        if sig==pins.sig then return end
        pins.at=w.t+1
        for _,id in ipairs(pins.ids) do removeBlip(vise,id) end
        table.clear(pins.ids)
        saveBlipIds()
        local tasks={}
        for id,p in ipairs(PROPS) do
            local key,label
            if f.attacks[id] and f.owned[id] then key,label="attacked",p[1].." - ATTACKED"
            elseif f.owned[id] then key,label="owned",p[1].." - Yours"
            elseif f.estate[id] then key,label="rival",p[1].." - "..(C.groups[f.estate[id]] and C.groups[f.estate[id]].label or f.estate[id]) end
            if key then table.insert(tasks,{kind="front",id=id,key=key,label=label}) end
        end
        for id,h in ipairs(Homes) do
            local key
            if f.homes[id] then
                if f.rented[id] then key="home_rented"
                elseif HOME_HAS_GARAGE[id] then key="home_house_garage_owned"
                else key="home_house_owned" end
            elseif HOME_HAS_GARAGE[id] then key="home_house_garage_for_sale"
            else key="home_house_for_sale" end
            table.insert(tasks,{kind="property",key=key,label=F.homePinLabel(f,id),x=h[4],y=h[5],z=h[6]})
        end
        for id,g in ipairs(Garages) do
            if g[8]==0 then
                local key=if f.garages[id] then "garage_owned" else "garage_for_sale"
                table.insert(tasks,{kind="property",key=key,label=F.garagePinLabel(f,id),x=g[3],y=g[4],z=g[5]})
            end
        end
        pins.build={sig=sig,tasks=tasks,pos=1,retries=0,dropped=0,wait=1}
        pins.labelOk,pins.warnCount,pins.addedProp,pins.attempts=0,0,0,0
    end
    local build=pins.build
    if build.wait>0 then build.wait-=1 return end
    local function addTask(task)
        local h=style(task.key)
        if not h then return false end
        local x,y,z=task.x,task.y,task.z
        if task.kind=="front" then
            local p=PROPS[task.id]
            x,y,z=p[4],p[5],p[6]
        end
        local ok,blip=pcall(vise.native.call,"MAP::BLIP_ADD_FOR_COORDS","u32,v3->i32",h,x,y,z)
        if ok and type(blip)=="number" and blip>0 then
            if task.kind=="property" then pins.addedProp+=1 end
            labelBlip(blip,task.label)
            table.insert(pins.ids,blip)
            return true
        end
        return false
    end
    local processed=0
    while processed<PIN_BATCH and build.pos<=#build.tasks do
        local task=build.tasks[build.pos]
        pins.attempts+=1
        if addTask(task) then
            build.pos+=1
        else
            build.retries+=1
            task.tries=(task.tries or 0)+1
            table.remove(build.tasks,build.pos)
            if task.tries>=5 then build.dropped+=1
            else table.insert(build.tasks,task) end
        end
        processed+=1
    end
    if build.pos>#build.tasks then
        pins.sig=build.sig pins.build=nil
        note("Pins built: total="..#pins.ids.." property="..tostring(pins.addedProp).." labelled="..tostring(pins.labelOk).." warnings="..tostring(pins.warnCount).." retries="..tostring(build.retries).." dropped="..tostring(build.dropped))
    elseif build.retries>0 and (build.retries<=2 or build.retries%100==0) then
        note("Blip retry: attempts="..tostring(build.retries).." remaining="..tostring(#build.tasks-build.pos+1).." added="..#pins.ids)
    end
    saveBlipIds()
end
function F.bank(call,delta)
    if type(call)~="function" then return nil end
    local ok,result=pcall(call,"VISE::_ADD_CASH","u32,i64->i64",BANK,delta)
    if not ok or type(result)~="number" or result~=result or result<0 or result%1~=0 then return nil end
    return result
end
function F.balance(call)
    return F.bank(call,0)
end
function F.debit(call,amount)
    local before=F.bank(call,0)
    if not before then return false,"The bank is unavailable. Try again in a moment." end
    if before<amount then return false,"Not enough money in your bank account." end
    local after=F.bank(call,-amount)
    if after==before-amount then return true end
    if not after then
        local now=F.balance(call)
        if now==before-amount then return true end
        if now==before then return false,"The bank declined the payment." end
        return false,"Payment unconfirmed. Check your bank before trying again."
    end
    if after==before then return false,"The bank declined the payment." end
    return false,"The bank balance changed during payment. Check your bank."
end
function F.credit(call,amount)
    local before=F.bank(call,0)
    if not before then return false end
    local after=F.bank(call,amount)
    if after==before+amount then return true end
    if after then return after>before end
    local now=F.balance(call)
    return now~=nil and now>before
end
function F.rows(w,C,mode,filters)
    local f=F.ensure(w)
    local ids={}
    if mode==3 then
        for i,b in ipairs(w.bases or {}) do
            if b.owner==C.player and not C.sites[i].retired then table.insert(ids,i) end
        end
        table.sort(ids,function(a,b)
            local sa,sb=F.stock(w,a),F.stock(w,b)
            if sa==sb then return a<b end
            return sa>sb
        end)
        return ids
    end
    if mode==6 then
        for id=1,#Garages do table.insert(ids,id) end
        table.sort(ids,function(a,b)
            local pa,pb=Garages[a][6],Garages[b][6]
            if pa==pb then return a<b end
            return pa<pb
        end)
        return ids
    end
    if mode==4 or mode==5 then
        if mode==4 then
            local fl=filters or {}
            for id=1,#Homes do
                local h=Homes[id]
                local keep=true
                local st=fl.status or 1
                if st==2 and f.homes[id] then keep=false
                elseif st==3 and (not f.homes[id] or f.rented[id]) then keep=false
                elseif st==4 and not f.rented[id] then keep=false end
                local ty=fl.type or 1
                if keep and ty>1 and h[2]~=FILTER_DEFS[2].values[ty] then keep=false end
                local ga=fl.garage or 1
                if keep and ga==2 and not HOME_HAS_GARAGE[id] then keep=false end
                if keep and ga==3 and HOME_HAS_GARAGE[id] then keep=false end
                local pr=fl.price or 1
                if keep and pr>1 then
                    local p=h[7]
                    if pr==2 then keep=p<100000
                    elseif pr==3 then keep=p>=100000 and p<=500000
                    elseif pr==4 then keep=p>500000 and p<=1500000
                    elseif pr==5 then keep=p>1500000 end
                end
                local di=fl.district or 1
                if keep and di>1 and h[3]~=districtValues[di] then keep=false end
                if keep then table.insert(ids,id) end
            end
        else
            for id in pairs(f.homes) do if Homes[id] then table.insert(ids,id) end end
        end
        table.sort(ids,function(a,b)
            local pa,pb=Homes[a][7],Homes[b][7]
            if pa==pb then return a<b end
            return if mode==5 then pa>pb else pa<pb
        end)
        return ids
    end
    if mode==1 then
        for id in pairs(f.owned) do if PROPS[id] then table.insert(ids,id) end end
    else
        for id=1,#PROPS do table.insert(ids,id) end
    end
    table.sort(ids,function(a,b)
        local pa,pb=PROPS[a][7],PROPS[b][7]
        if pa==pb then return a<b end
        return if mode==1 then pa>pb else pa<pb
    end)
    return ids
end
function F.buy(w,id,call)
    local p=PROPS[id]
    if not p or not F.available(id) then return false,(if p then p[1].." is unavailable." else "This business is not for sale.") end
    local f=F.ensure(w)
    if f.owned[id] then return false,"You already own "..p[1].."." end
    if f.estate[id] then return false,p[1].." belongs to "..f.estate[id].."." end
    local ok,why=F.debit(call,p[7])
    if not ok then return false,why end
    f.owned[id]=true
    return true,"Bought "..p[1].." for "..F.money(p[7])..". It starts working next cycle."
end
function F.sell(w,id,call)
    local p=PROPS[id]
    local f=F.ensure(w)
    if not p or not f.owned[id] then return false,nil,"You do not own this business." end
    local value=math.floor(p[7]*SELL_SHARE)
    if not call then return false,nil,"The bank is unavailable. Try again in a moment." end
    if not F.credit(call,value) then return false,nil,"The bank could not accept the sale proceeds. Try again in a moment." end
    f.owned[id]=nil
    f.up[id]=nil
    f.attacks[id]=nil
    return true,value,"Sold "..p[1].." for "..F.money(value)..". Credited directly to your bank."
end
function F.buyHome(w,id,call)
    local h=Homes[id]
    if not h then return false,"This home is not for sale." end
    local f=F.ensure(w)
    if f.homes[id] then return false,"You already own "..h[1].."." end
    local ok,why=F.debit(call,h[7])
    if not ok then return false,why end
    f.homes[id]=true
    local attached=F.homeGarages(id)
    for _,gid in ipairs(attached) do f.garages[gid]=true end
    return true,"Bought "..h[1].." for "..F.money(h[7])..(if #attached>0 then " with "..#attached..(if #attached==1 then " garage" else " garages") else "")..". It is vacant; open Rentals to rent it out."
end
function F.sellHome(w,id,call)
    local h=Homes[id]
    local f=F.ensure(w)
    if not h or not f.homes[id] then return false,nil,"You do not own this home." end
    local attached=F.homeGarages(id)
    for _,gid in ipairs(attached) do
        if F.garageHasCars(f,gid) then return false,nil,"Empty the attached garage before selling this home." end
    end
    local value=math.floor(h[7]*SELL_SHARE)
    if not call then return false,nil,"The bank is unavailable. Try again in a moment." end
    if not F.credit(call,value) then return false,nil,"The bank could not accept the sale proceeds. Try again in a moment." end
    f.homes[id]=nil
    f.rented[id]=nil
    for _,gid in ipairs(attached) do f.garages[gid]=nil f.garageCars[gid]=nil end
    return true,value,"Sold "..h[1].." for "..F.money(value)..". Credited directly to your bank."
end
function F.toggleRent(w,id)
    local h=Homes[id]
    local f=F.ensure(w)
    if not h or not f.homes[id] then return false,"You do not own this home." end
    if f.rented[id] then
        f.rented[id]=nil
        return true,"Stopped renting "..h[1]..". It is vacant again."
    end
    f.rented[id]=true
    return true,"Renting out "..h[1].." for "..F.money(F.homeRent(id)).." clean per day, paid into BuckMe at noon."
end
function F.homeActions(w,id)
    local f=F.ensure(w)
    if not f.homes[id] then return {} end
    return if f.rented[id] then {"StopRent","Sell"} else {"RentOut","Sell"}
end
function F.performHome(w,id,code,call)
    if code=="RentOut" or code=="StopRent" then return F.toggleRent(w,id) end
    if code=="Sell" then local ok,_,msg=F.sellHome(w,id,call) return ok,msg end
    return false,"Unknown action."
end
function F.buyGarage(w,id,call)
    local g=Garages[id]
    if not g then return false,"This garage is not for sale." end
    local f=F.ensure(w)
    if g[8]>0 then return false,g[1].." comes with "..Homes[g[8]][1].."." end
    if f.garages[id] then return false,"You already own "..g[1].."." end
    local ok,why=F.debit(call,g[6])
    if not ok then return false,why end
    f.garages[id]=true
    return true,"Bought "..g[1].." for "..F.money(g[6])..". It has "..g[7]..(if g[7]==1 then " vehicle space." else " vehicle spaces.")
end
function F.sellGarage(w,id,call)
    local g=Garages[id]
    local f=F.ensure(w)
    if not g or not f.garages[id] then return false,nil,"You do not own this garage." end
    if F.garageHasCars(f,id) then return false,nil,"Remove the stored vehicles before selling this garage." end
    if g[8]>0 then return false,nil,"This garage comes with "..Homes[g[8]][1]..". Sell the home instead." end
    local value=math.floor(g[6]*SELL_SHARE)
    if not call then return false,nil,"The bank is unavailable. Try again in a moment." end
    if not F.credit(call,value) then return false,nil,"The bank could not accept the sale proceeds. Try again in a moment." end
    f.garages[id]=nil
    f.garageCars[id]=nil
    return true,value,"Sold "..g[1].." for "..F.money(value)..". Credited directly to your bank."
end
function F.garageActions(w,id)
    local f=F.ensure(w)
    if not f.garages[id] then return {} end
    if Garages[id][8]>0 then return {} end
    return {"Sell"}
end
function F.performGarage(w,id,code,call)
    if code=="Sell" then local ok,_,msg=F.sellGarage(w,id,call) return ok,msg end
    return false,"Unknown action."
end
function F.hireGuard(w,C,id,call)
    local f=F.ensure(w,C)
    if not f.owned[id] then return false,"You do not own this business." end
    local g,s=F.levels(w,id)
    if g>=MAX_LEVEL then return false,"You already have the maximum number of guards." end
    local ok,why=F.debit(call,GUARD_COST)
    if not ok then return false,why end
    f.up[id]={g=g+1,s=s}
    return true,"Hired a guard at "..PROPS[id][1].." for "..F.money(GUARD_COST)..". Daily wage: "..F.money(GUARD_WAGE).."."
end
function F.buySecurity(w,C,id,call)
    local f=F.ensure(w,C)
    if not f.owned[id] then return false,"You do not own this business." end
    local g,s=F.levels(w,id)
    if s>=MAX_LEVEL then return false,"Security is already at its maximum level." end
    local cost=F.securityCost(id,s)
    local ok,why=F.debit(call,cost)
    if not ok then return false,why end
    f.up[id]={g=g,s=s+1}
    return true,"Security upgraded at "..PROPS[id][1].." for "..F.money(cost)..". Daily upkeep rises."
end
function F.defend(w,C,id)
    local f=F.ensure(w,C)
    local atk=f.attacks[id]
    if not atk then return false,"This front is not under attack." end
    if atk.tried then return false,"You already intervened in this attack. The gang holds the front until the deadline." end
    local strength=3+math.floor(gangFronts(f,atk.gang)/2)
    local defense=F.defense(w,id)
    if defense>=strength then
        f.attacks[id]=nil
        local recovered=math.floor(atk.stolen*.5)
        f.cash=math.min(CASH_CAP,f.cash+recovered)
        return true,"Defended "..PROPS[id][1].." ("..defense.." vs "..strength.."). Recovered "..F.money(recovered).." of the stolen dirty cash."
    end
    atk.tried=true
    return false,"Defense failed ("..defense.." vs "..strength.."). The front stays under attack until the deadline."
end
function F.attackGang(w,C,id,call)
    local p=PROPS[id]
    local f=F.ensure(w,C)
    local owner=f.estate[id]
    if not owner then return false,"This business is not owned by a rival gang." end
    local force=F.playerForce(w,C)
    local defense=F.gangDefense(id)
    if force<defense then return false,"Your crew is not strong enough yet ("..force.." vs "..defense..")." end
    local fee=F.attackCost(id)
    local ok,why=F.debit(call,fee)
    if not ok then return false,why end
    f.estate[id]=nil
    f.owned[id]=true
    f.up[id]=nil
    f.attacks[id]=nil
    F.adjustRelation(w,owner,C.player,-15)
    return true,"Took "..p[1].." from "..C.groups[owner].label.." for "..F.money(fee).." in operation costs. It is now yours."
end
function F.actions(w,C,id)
    local f=F.ensure(w,C)
    local list={}
    if not f.owned[id] then return list end
    if f.attacks[id] then table.insert(list,"Defend") end
    table.insert(list,"Sell")
    local g,s=F.levels(w,id)
    if g<MAX_LEVEL then table.insert(list,"Guard") end
    if s<MAX_LEVEL then table.insert(list,"Security") end
    return list
end
function F.perform(w,C,id,code,call)
    if code=="Sell" then local ok,_,msg=F.sell(w,id,call) return ok,msg end
    if code=="Guard" then return F.hireGuard(w,C,id,call) end
    if code=="Security" then return F.buySecurity(w,C,id,call) end
    if code=="Defend" then return F.defend(w,C,id) end
    return false,"Unknown action."
end
function F.attackWait(w,atk)
    local now=w.lastCalendar or w.world or 0
    local m=math.max(0,math.ceil((atk.deadline-now)/60))
    local h=math.floor(m/60)
    m%=60
    if h>0 then return string.format("%dh %02dm",h,m) end
    return m.."m"
end
function F.back(ui)
    local a=ui.fronts
    if not a then return false end
    if a.filterMode then a.filterMode=nil a.msg=nil return true end
    if a.manage then a.manage=nil a.msg=nil return true end
    if a.homeManage then a.homeManage=nil a.msg=nil return true end
    if a.garageManage then a.garageManage=nil a.msg=nil return true end
    if a.confirm then a.confirm=nil return true end
    if a.msg then a.msg=nil return true end
    if not ui.tabs then ui.tabs=true return true end
    return false
end
function F.input(ui,w,S,C,rt,dx,dy,enter,save,call,filterKey)
    local f=F.ensure(w,C)
    local a=ui.fronts
    if not a then
        if ui.tab==9 then a={mode=if next(f.homes) then 5 else 4,at=1}
        else a={mode=if next(f.owned) then 1 else 2,at=1} end
        ui.fronts=a
    end
    if ui.tab==9 and a.mode<4 then a.mode=4 a.at=1
    elseif ui.tab~=9 and a.mode>3 then a.mode=2 a.at=1 end
    if not a.filters then a.filters=defaultFilters() end
    if filterKey and a.mode==4 then
        a.filterMode=not a.filterMode
        if a.filterMode then a.filterField=math.clamp(a.filterField or 1,1,#FILTER_DEFS+1) end
        a.msg=nil a.good=nil a.confirm=nil
    end
    if a.filterMode then
        local field=a.filterField or 1
        if dx~=0 and field<=#FILTER_DEFS then
            local d=FILTER_DEFS[field]
            a.filters[d.key]=((a.filters[d.key] or 1)-1+(if dx>0 then 1 else -1))%#d.values+1
            a.at=1 a.confirm=nil a.msg=nil a.good=nil
        elseif dy~=0 then
            a.filterField=math.clamp(field+dy,1,#FILTER_DEFS+1)
            a.msg=nil a.good=nil
        elseif enter then
            if field>#FILTER_DEFS then a.filters=defaultFilters() a.at=1 end
            a.filterMode=nil a.msg=nil a.good=nil
        end
        return
    end
    if dx~=0 then
        if ui.tab==9 then a.mode=4+((a.mode-4+(if dx>0 then 1 else -1))%3)
        else a.mode=1+((a.mode-1+(if dx>0 then 1 else -1))%3) end
        a.at=1 a.confirm=nil a.msg=nil a.good=nil a.manage=nil a.choice=1 a.homeManage=nil a.homeChoice=1 a.garageManage=nil a.garageChoice=1 a.filterMode=nil
    elseif a.manage then
        local id=a.manage
        if not f.owned[id] then a.manage=nil return end
        local acts=F.actions(w,C,id)
        if dy~=0 then
            a.choice=math.clamp((a.choice or 1)+dy,1,math.max(1,#acts))
            a.msg=nil a.good=nil
        elseif enter then
            local code=acts[a.choice]
            if not code then return end
            local ok,msg
            if rt and rt.noSave and (code=="Sell" or code=="Guard" or code=="Security") then
                ok=false msg="Storage unavailable. This action is paused until the campaign can save."
            else
                ok,msg=F.perform(w,C,id,code,call)
            end
            a.msg=msg a.good=ok
            a.manage=nil
            if ok then
                if code=="Sell" then
                    a.at=math.clamp(a.at,1,math.max(1,#F.rows(w,C,1)))
                else
                    a.choice=math.clamp(a.choice or 1,1,math.max(1,#F.actions(w,C,id)))
                end
                if S and S.say then S.say(w,"Fronts",msg) end
                if save then save() end
            end
        end
    elseif a.homeManage then
        local id=a.homeManage
        if not f.homes[id] then a.homeManage=nil return end
        local acts=F.homeActions(w,id)
        if dy~=0 then
            a.homeChoice=math.clamp((a.homeChoice or 1)+dy,1,math.max(1,#acts))
            a.msg=nil a.good=nil
        elseif enter then
            local code=acts[a.homeChoice]
            if not code then return end
            local ok,msg
            if rt and rt.noSave and code=="Sell" then
                ok=false msg="Storage unavailable. This action is paused until the campaign can save."
            else
                ok,msg=F.performHome(w,id,code,call)
            end
            a.msg=msg a.good=ok
            a.homeManage=nil
            if ok then
                if code=="Sell" then a.at=math.clamp(a.at,1,math.max(1,#F.rows(w,C,5)))
                else a.homeChoice=math.clamp(a.homeChoice or 1,1,math.max(1,#F.homeActions(w,id))) end
                if S and S.say then S.say(w,"Fronts",msg) end
                if save then save() end
            end
        end
    elseif a.garageManage then
        local id=a.garageManage
        if not f.garages[id] then a.garageManage=nil return end
        local acts=F.garageActions(w,id)
        if dy~=0 then
            a.garageChoice=math.clamp((a.garageChoice or 1)+dy,1,math.max(1,#acts))
            a.msg=nil a.good=nil
        elseif enter then
            local code=acts[a.garageChoice]
            if not code then a.garageManage=nil return end
            local ok,msg
            if rt and rt.noSave and code=="Sell" then
                ok=false msg="Storage unavailable. This action is paused until the campaign can save."
            else
                ok,msg=F.performGarage(w,id,code,call)
            end
            a.msg=msg a.good=ok
            a.garageManage=nil
            if ok then
                a.garageChoice=1
                if S and S.say then S.say(w,"Fronts",msg) end
                if save then save() end
            end
        end
    elseif dy~=0 then
        local ids=F.rows(w,C,a.mode,a.filters)
        a.at=math.clamp(a.at+dy,1,math.max(1,#ids))
        a.confirm=nil a.msg=nil a.good=nil
    elseif enter then
        if a.mode==3 then return end
        local ids=F.rows(w,C,a.mode,a.filters)
        local id=ids[a.at]
        if not id then return end
        if a.mode==6 then
            local g=Garages[id]
            if not g then return end
            if f.garages[id] then
                if g[8]>0 then
                    a.msg=g[1].." comes with "..Homes[g[8]][1]..". Sell the home to give up the garage." a.good=true
                else
                    a.garageManage=id a.garageChoice=1 a.msg=nil a.good=nil a.confirm=nil
                end
                return
            end
            if g[8]>0 then
                a.confirm=nil a.msg=g[1].." comes with "..Homes[g[8]][1]..". Buy that home instead." a.good=false
                return
            end
            if a.confirm~=id then
                a.confirm=id a.msg=nil a.good=nil
                return
            end
            a.confirm=nil
            local ok,msg
            if rt and rt.noSave then
                ok=false msg="Storage unavailable. Actions are paused until the campaign can save."
            else
                ok,msg=F.buyGarage(w,id,call)
            end
            a.msg=msg a.good=ok
            if ok then
                if S and S.say then S.say(w,"Fronts",msg) end
                if save then save() end
            end
            return
        end
        if a.mode==4 or a.mode==5 then
            local h=Homes[id]
            if not h then return end
            if f.homes[id] then
                if a.mode==4 then
                    a.confirm=nil a.msg="You already own "..h[1]..". Switch to Rentals to manage it." a.good=true
                else
                    a.homeManage=id a.homeChoice=1 a.msg=nil a.good=nil a.confirm=nil
                end
                return
            end
            if a.mode==5 then return end
            if a.confirm~=id then
                a.confirm=id a.msg=nil a.good=nil
                return
            end
            a.confirm=nil
            local ok,msg
            if rt and rt.noSave then
                ok=false msg="Storage unavailable. Actions are paused until the campaign can save."
            else
                ok,msg=F.buyHome(w,id,call)
            end
            a.msg=msg a.good=ok
            if ok then
                if S and S.say then S.say(w,"Fronts",msg) end
                if save then save() end
            end
            return
        end
        local p=PROPS[id]
        if a.mode==1 then
            if f.owned[id] then a.manage=id a.choice=1 a.msg=nil a.good=nil a.confirm=nil end
            return
        end
        if f.owned[id] then
            a.confirm=nil a.msg="You already own "..p[1]..". Switch to Portfolio to manage it." a.good=true
            return
        end
        if not f.estate[id] and not F.available(id) then
            a.confirm=nil a.msg=p[1].." is unavailable. It is not for sale." a.good=false
            return
        end
        if a.confirm~=id then
            a.confirm=id a.msg=nil a.good=nil
            return
        end
        a.confirm=nil
        local ok,msg
        if rt and rt.noSave then
            ok=false msg="Storage unavailable. Actions are paused until the campaign can save."
        elseif f.estate[id] then
            ok,msg=F.attackGang(w,C,id,call)
        else
            ok,msg=F.buy(w,id,call)
        end
        a.msg=msg a.good=ok
        if ok then
            if S and S.say then S.say(w,"Fronts",msg) end
            if save then save() end
        end
    end
end
function F.view(v,ui,w,S,C,rt,cfg)
    local f=F.ensure(w,C)
    local a=ui.fronts
    if not a then
        if ui.tab==9 then a={mode=if next(f.homes) then 5 else 4,at=1}
        else a={mode=if next(f.owned) then 1 else 2,at=1} end
        ui.fronts=a
    end
    if ui.tab==9 and a.mode<4 then a.mode=4 a.at=1
    elseif ui.tab~=9 and a.mode>3 then a.mode=2 a.at=1 end
    if not a.filters then a.filters=defaultFilters() end
    local ids=F.rows(w,C,a.mode,a.filters)
    a.at=math.clamp(a.at,1,math.max(1,#ids))
    local s=F.summary(w,C)
    local id=ids[a.at]
    local isBase=a.mode==3
    local isHome=a.mode==4 or a.mode==5
    local isGarage=a.mode==6
    local sel=if isBase or isHome or isGarage then nil else id
    local selBase=if isBase then id else nil
    local selHome=if isHome then id else nil
    local selGarage=if isGarage then id else nil
    local dist
    if id and rt and type(rt.x)=="number" and type(rt.y)=="number" then
        local x,y
        if isBase then x,y=C.sites[id].x,C.sites[id].y
        elseif isHome then x,y=Homes[id][4],Homes[id][5]
        elseif isGarage then x,y=Garages[id][3],Garages[id][4]
        else x,y=PROPS[id][4],PROPS[id][5] end
        dist=math.sqrt((rt.x-x)^2+(rt.y-y)^2)
    end
    local names,stocks,caps={},{},{}
    if isBase then
        for _,i in ipairs(ids) do
            names[i]=C.sites[i].label
            stocks[i]=F.stock(w,i)
            caps[i]=F.baseCap(C.sites[i])
        end
    end
    if a.manage and not f.owned[a.manage] then a.manage=nil end
    if a.homeManage and not f.homes[a.homeManage] then a.homeManage=nil end
    if a.garageManage and not f.garages[a.garageManage] then a.garageManage=nil end
    local ownerNames={}
    for id,family in pairs(f.estate) do
        if C.groups[family] then ownerNames[id]=C.groups[family].label end
    end
    local selOwned=sel~=nil and f.owned[sel]==true
    local selEstate=if sel then f.estate[sel] else nil
    local selAttack=if sel then f.attacks[sel] else nil
    local g,sec=0,0
    if selOwned then g,sec=F.levels(w,sel) end
    local force=F.playerForce(w,C)
    local homesOwned,homesRented,homesRent=F.homesSummary(w)
    local garagesOwned,garageSpaces,garageUsed=F.garagesSummary(w)
    v.business={
        mode=a.mode,rows=ids,at=a.at,confirm=a.confirm,msg=a.msg,good=a.good,tabs=v.tabs,
        owned=s.owned,rate=s.rate,avgFee=s.avgFee,minFee=s.minFee,maxFee=s.maxFee,totalRate=s.totalRate,
        dirty=s.dirty,dirtyBase=s.dirtyBase,dirtyTrade=s.dirtyTrade,stockCap=s.stockCap,
        due=s.due,clean=s.due,banked=s.banked,fees=s.fees,laundered=s.laundered,
        previewProcessed=s.previewProcessed,previewFee=s.previewFee,previewNet=s.previewNet,
        sel=sel,selOwned=selOwned,selBase=selBase,
        selStock=if selBase then F.stock(w,selBase) else 0,
        selCap=if selBase then F.baseCap(C.sites[selBase]) else 0,
        selRate=if selBase then C.sites[selBase].rate else 0,
        dist=dist,bank=rt and rt.frontBank,wait=F.noonWait(w),nextNoon=f.noon,
        names=names,stocks=stocks,caps=caps,ownerNames=ownerNames,
        selEstate=selEstate,selOwnerName=selEstate and C.groups[selEstate].label or nil,
        selAvailable=if sel then F.available(sel) else true,
        selGuards=g,selSecurity=sec,selDefense=if selOwned then F.defense(w,sel) elseif selEstate then F.gangDefense(sel) else (if sel then F.baseDefense(sel) else 0),
        selUpkeep=if selOwned then F.upkeepOf(sel,g,sec) else 0,selAttack=selAttack,
        selAttackLeft=selAttack and F.attackWait(w,selAttack) or nil,
        selAttackGang=selAttack and C.groups[selAttack.gang].label or nil,
        selAttackStolen=selAttack and selAttack.stolen or 0,
        selAttackerStrength=selAttack and (3+math.floor(gangFronts(f,selAttack.gang)/2)) or 0,
        selActions=if selOwned then F.actions(w,C,sel) else nil,
        selAttackCost=if sel then F.attackCost(sel) else 0,
        playerForce=force,canAttack=selEstate~=nil and force>=F.gangDefense(sel or 1),
        manage=a.manage,choice=a.choice or 1,arrears=f.arrears,upkeepTotal=F.upkeep(w,C),
        selHome=selHome,selHomeOwned=selHome~=nil and f.homes[selHome]==true,
        selHomeRented=selHome~=nil and f.rented[selHome]==true,
        selHomeRent=if selHome then F.homeRent(selHome) else 0,
        homeActions=if selHome and f.homes[selHome] then F.homeActions(w,selHome) else nil,
        homeManage=a.homeManage,homeChoice=a.homeChoice or 1,
        homesOwned=homesOwned,homesRented=homesRented,homesRent=homesRent,
        ownedHomes=f.homes,rentedHomes=f.rented,
        filters=a.filters,filterMode=a.filterMode,filterField=a.filterField or 1,
        filterKey=if ui.gamepad then (ui.padFilter or "X / [ ]") else "F",
        padMode=ui.gamepad==true,
        padAccept=if ui.gamepad then (ui.padAccept or "A") else "A",
        padBack=if ui.gamepad then (ui.padBack or "B") else "B",
        padAcceptGlyph=if ui.gamepad then (ui.padAcceptGlyph or "cross") else nil,
        padBackGlyph=if ui.gamepad then (ui.padBackGlyph or "circle") else nil,
        padFilterGlyph=if ui.gamepad then (ui.padFilterGlyph or "square") else nil,
        selGarage=selGarage,selGarageOwned=selGarage~=nil and f.garages[selGarage]==true,
        selGarageHome=if selGarage then Garages[selGarage][8] else 0,
        selGarageSpaces=if selGarage then Garages[selGarage][7] else 0,
        selGarageUsed=if selGarage then #(f.garageCars[selGarage] or {}) else 0,
        garageActions=if selGarage and f.garages[selGarage] then F.garageActions(w,selGarage) else nil,
        garageManage=a.garageManage,garageChoice=a.garageChoice or 1,
        garagesOwned=garagesOwned,garageSpaces=garageSpaces,garageUsed=garageUsed,ownedGarages=f.garages,garageCars=f.garageCars,
    }
    v.back=(if a.filterMode or a.manage or a.homeManage or a.garageManage or a.confirm or a.msg then "Cancel" elseif not v.tabs then "Tabs" else "Close")
    if not v.tabs then
        v.nav=if a.filterMode then "Filters" elseif isBase then "Base" elseif a.manage or a.homeManage or a.garageManage then "Action" elseif isHome then "Home" elseif isGarage then "Garage" else "Business"
        if a.filterMode then v.primary="Done"
        elseif a.manage or a.homeManage or a.garageManage then v.primary="Choose"
        elseif a.confirm then v.primary="Confirm"
        elseif isBase or not id then v.primary=nil
        elseif a.mode==2 then
            if f.owned[id] or (not f.estate[id] and not F.available(id)) then v.primary=nil
            elseif f.estate[id] then v.primary=(if force>=F.gangDefense(id) then "Attack" else nil)
            else v.primary="Buy" end
        elseif a.mode==4 then v.primary=(if f.homes[id] then nil else "Buy")
        elseif a.mode==5 then v.primary=(if f.homes[id] then "Manage" else nil)
        elseif a.mode==6 then
            if f.garages[id] then v.primary=(if Garages[id][8]>0 then nil else "Manage")
            elseif Garages[id][8]>0 then v.primary=nil
            else v.primary="Buy" end
        else v.primary=(if selOwned then "Manage" else nil) end
    end
end
function F.draw(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs)
    local sm,base,bold=face(20),face(23),face(22,true)
    local amber,fill={1,.77,.32},{.105,.111,.14}
    local function title(s,x,y,span)
        local f=face(39,true)
        if width(s,f)>span then f=face(32,true) end
        if width(s,f)>span then f=face(28,true) end
        label(s,x,y,span,white,f)
    end
    -- Controller buttons drawn with UI primitives, so they never depend on
    -- the game font having PlayStation glyphs.
    local function padGlyph(kind,x,y,s,color)
        color=color or white
        local h=s*.5
        local w=math.max(2,s*.16)
        if kind=="square" then
            line(x-h,y-h,x+h,y-h,color,w) line(x+h,y-h,x+h,y+h,color,w)
            line(x+h,y+h,x-h,y+h,color,w) line(x-h,y+h,x-h,y-h,color,w)
        elseif kind=="cross" then
            local d=h*.78
            line(x-d,y-d,x+d,y+d,color,w) line(x+d,y-d,x-d,y+d,color,w)
        elseif kind=="circle" then
            local r=h*.94
            for i=0,11 do
                local a1,a2=i/12*math.pi*2,(i+1)/12*math.pi*2
                line(x+math.cos(a1)*r,y+math.sin(a1)*r,x+math.cos(a2)*r,y+math.sin(a2)*r,color,w)
            end
        elseif kind=="triangle" then
            local pts={{x,y-h*.95},{x+h*.9,y+h*.72},{x-h*.9,y+h*.72}}
            for i=1,3 do
                local a,b=pts[i],pts[i%3+1]
                line(a[1],a[2],b[1],b[2],color,w)
            end
        else
            dot(x,y,h*1.08,color)
            label(kind:upper(),x-h,y-h*.78,2*h,night,face(math.max(11,math.floor(s*.95)),true),.5)
        end
    end
    local portfolio=a.mode==1
    local books=a.mode==3
    local homesMode=a.mode==4 or a.mode==5
    local garagesMode=a.mode==6
    -- Fronts and Living are separate top-level tabs, each with three pages.
    rect(40,132,610,59,{.15,.16,.193},17)
    local living=a.mode>=4
    local pick,pickX,pickW,activeIndex
    if living then
        pick={"Homes","Rentals","Garages"} pickX={41,244,447} pickW={202,202,203} activeIndex=a.mode-3
    else
        pick={"Portfolio","Market","Dirty cash"} pickX={41,244,447} pickW={202,202,203} activeIndex=a.mode
    end
    for k,s in ipairs(pick) do
        local active=k==activeIndex
        if active then rect(pickX[k]+3,136,pickW[k]-6,51,if atTabs then {.265,.277,.321} else {.086,.427,.859},14)
        elseif k>1 and k-1~=activeIndex then line(pickX[k],150,pickX[k],174,rule) end
        label(s,pickX[k],150,pickW[k],if active then white else lilac,face(20,true),.5)
    end
    if a.mode==4 then
        rect(40,199,610,37,{.09,.105,.14},12)
        if a.filterMode then
            local field=a.filterField or 1
            if field<=#FILTER_DEFS then
                local d=FILTER_DEFS[field]
                label("FILTER "..field.." / "..#FILTER_DEFS,53,209,148,amber,bold)
                label(d.label..":  < "..d.values[a.filters[d.key] or 1].." >",198,209,440,mint,face(20,true))
            else
                label("Reset all filters",53,209,360,amber,bold)
                if a.padMode then
                    padGlyph(a.padAcceptGlyph or "cross",520,218,13,mint)
                    label("to clear",538,209,100,mint,sm)
                else
                    label("Enter to clear",470,209,168,mint,sm,1)
                end
            end
        else
            local active=0
            for _,d in ipairs(FILTER_DEFS) do if (a.filters[d.key] or 1)>1 then active+=1 end end
            label(if active==0 then "No filters  -  all 128 homes" else active..(if active==1 then " filter active" else " filters active"),53,209,438,lilac,sm)
            if a.padMode then
                padGlyph(a.padFilterGlyph or "square",526,218,14,mint)
                label("Filter",548,209,88,mint,sm)
            else
                label((a.filterKey or "F").."  Filter",500,209,136,mint,sm,1)
            end
        end
    end
    if #a.rows==0 then
        if homesMode then
            if a.mode==4 then
                label("No homes match these filters",62,240,560,muted,base)
                if a.padMode then
                    padGlyph(a.padFilterGlyph or "square",73,296,15,mint)
                    paragraph("to change or clear the filters. All 128 homes are still available in the full catalogue.",92,282,520,lilac,base,29,4)
                else
                    paragraph("Press "..(a.filterKey or "F").." to change or clear the filters. All 128 homes are still available in the full catalogue.",62,282,550,lilac,base,29,4)
                end
            else
                label("No homes owned yet",62,240,560,muted,base)
                paragraph("Switch to Homes and buy a house, mansion, trailer or houseboat. Open Rentals to rent it out for clean daily income.",62,282,550,lilac,base,29,4)
            end
        elseif books then
            label("No bases owned yet",62,240,560,muted,base)
            paragraph("Take over an illicit operation in Perpetuity. Its income becomes dirty money held at that base until your fronts wash it.",62,282,550,lilac,base,29,4)
        elseif portfolio then
            label("No businesses owned yet",62,240,560,muted,base)
            paragraph("Switch to Market and buy your first front. Clothing stores, shoe stores, salons, car washes, strip clubs and a private bank are available.",62,282,550,lilac,base,29,4)
        else
            label("No businesses for sale",62,240,560,muted,base)
        end
    else
        if garagesMode then
            label("Garage",62,209,390,muted,sm)
            label("Price",470,209,160,muted,sm,1)
        elseif homesMode then
            if a.mode==5 then
                label("Your home",62,209,390,muted,sm)
                label("Rent / day",470,209,160,muted,sm,1)
            end
        elseif books then
            label("Base",62,209,390,muted,sm)
            label("Dirty stock",470,209,160,muted,sm,1)
        else
            label(if portfolio then "Business" else "Business for sale",62,209,400,muted,sm)
            label(if portfolio then "Speed" else "Price",470,209,160,muted,sm,1)
        end
    end
    local first=math.clamp(a.at-3,1,math.max(1,#a.rows-6))
    rail(665,245,513,#a.rows,first,#a.rows)
    for n=1,math.min(7,#a.rows-first+1) do
        local id=a.rows[first+n-1]
        local y=241+(n-1)*75
        local selected=listRow(n,a.at-first+1,y,611,72,atTabs)
        local primary=if selected then white else lilac
        if garagesMode then
            local g=Garages[id]
            local owned=a.ownedGarages and a.ownedGarages[id]
            local nf=face(22,true)
            if width(g[1],nf)>398 then nf=face(20,true) end
            if width(g[1],nf)>398 then nf=face(18,true) end
            label(g[1],62,y+9,398,white,nf)
            local right,color
            if owned then right,color="Owned",mint
            elseif g[8]>0 then right,color="With home",muted
            else right,color=F.money(g[6]),mint end
            label(right,470,y+10,160,color,bold,1)
            local detail=g[2].." / "..g[7].."p"..(if g[8]>0 then " / With "..Homes[g[8]][1] else "")..(owned and " / "..#(a.garageCars and a.garageCars[id] or {}).." stored" or "")
            label(detail,62,y+40,440,if selected then primary else muted,sm)
        elseif homesMode then
            local h=Homes[id]
            local owned=a.ownedHomes and a.ownedHomes[id]
            local rented=a.rentedHomes and a.rentedHomes[id]
            local nf=face(22,true)
            if width(h[1],nf)>398 then nf=face(20,true) end
            if width(h[1],nf)>398 then nf=face(18,true) end
            label(h[1],62,y+9,398,white,nf)
            local right,color
            if a.mode==4 then
                if owned then right,color="Owned",mint else right,color=F.money(h[7]),mint end
            else
                if rented then right,color="+"..F.money(F.homeRent(id)).." / d",mint else right,color="Vacant",muted end
            end
            label(right,470,y+10,160,color,bold,1)
            local detail=h[2].." / "..h[3].." / "..h[8].."p / "..h[9].."m2"
            label(detail,62,y+40,440,if selected then primary else muted,sm)
        elseif books then
            local siteName=a.names and a.names[id] or nil
            local labelText=siteName or ("Operation "..id)
            local stock=a.stocks and a.stocks[id] or 0
            local cap=a.caps and a.caps[id] or 0
            local nf=face(22,true)
            if width(labelText,nf)>398 then nf=face(20,true) end
            if width(labelText,nf)>398 then nf=face(18,true) end
            label(labelText,62,y+9,398,white,nf)
            label(F.money(stock),470,y+10,160,if stock>0 then amber else muted,bold,1)
            label("Ceiling "..F.money(cap)..(cap>0 and "   /   "..math.floor(stock/cap*100).."%" or ""),62,y+40,440,if selected then primary else muted,sm)
        else
            local p=PROPS[id]
            local k=KINDS[p[2]]
            local nf=face(22,true)
            if width(p[1],nf)>398 then nf=face(20,true) end
            if width(p[1],nf)>398 then nf=face(18,true) end
            label(p[1],62,y+9,398,white,nf)
            local right=if portfolio then k.rate.."% / c" elseif F.available(id) then F.money(p[7]) else "Unavailable"
            label(right,470,y+10,160,if not portfolio and not F.available(id) then muted else mint,bold,1)
            local rivalName=not portfolio and a.ownerNames and a.ownerNames[id] or nil
            local detail=if rivalName then "Rival-owned / "..rivalName else k.label.." / "..p[3]
            label(detail,62,y+40,440,if rivalName then pink elseif selected then primary else muted,sm)
        end
    end
    -- Right panel: global books first.
    label("FRONTS",722,132,400,mint,bold)
    if a.bank then label("Bank  "..F.money(a.bank),1090,134,290,white,sm,1) end
    if garagesMode then
        title("Garages",721,165,670)
        label("Garages owned",723,228,200,muted,sm)
        label(tostring(a.garagesOwned or 0).." / "..#Garages,722,255,210,white,face(32,true))
        label("Vehicle spaces",944,228,210,muted,sm)
        label(tostring(a.garageUsed or 0).." / "..tostring(a.garageSpaces or 0),943,255,215,white,face(32,true))
        label("Clean rent / day",1166,228,210,muted,sm)
        label("$0",1165,255,215,muted,face(32,true))
        label("Garages are for your own vehicles: no dirty money, no rent, no attacks.",723,306,660,lilac,sm)
        label("125 standalone garages; 15 come automatically with their home.",723,332,660,muted,sm)
        label("Vehicle storage: "..(a.garageUsed or 0).." stored across "..(a.garageSpaces or 0).." spaces",723,358,660,if (a.garageUsed or 0)>0 then mint else muted,sm)
    elseif homesMode then
        title(if a.mode==4 then "Homes for sale" else "Your rentals",721,165,670)
        label("Homes owned",723,228,200,muted,sm)
        label(tostring(a.homesOwned or 0).." / "..#Homes,722,255,210,white,face(32,true))
        label("Rented out",944,228,210,muted,sm)
        label(tostring(a.homesRented or 0).." / "..tostring(a.homesOwned or 0),943,255,215,white,face(32,true))
        label("Clean rent / day",1166,228,210,muted,sm)
        label(F.money(a.homesRent or 0),1165,255,215,mint,face(32,true))
        label("Buy a home, then rent it out in Rentals. Clean rent is paid at noon.",723,306,660,lilac,sm)
        label("Map: green = for sale, blue = owned vacant, amber = rented out.",723,332,660,muted,sm)
        label("Next noon BuckMe credit  "..a.wait..((a.homesRent or 0)>0 and "   /   "..F.money(a.homesRent).." rent due" or ""),723,358,660,if (a.homesRent or 0)>0 then amber else muted,sm)
    else
        title(if portfolio then "Your portfolio" elseif books then "Dirty money" else "Businesses for sale",721,165,670)
        label("Dirty money",723,228,200,muted,sm)
        label(F.money(a.dirty),722,255,210,amber,face(32,true))
        label("Laundering speed",944,228,210,muted,sm)
        label(a.rate.."% / cycle",943,255,215,white,face(32,true))
        label("Clean due at noon",1166,228,210,muted,sm)
        label(F.money(a.due),1165,255,215,mint,face(32,true))
        label("Base stock  "..F.money(a.dirtyBase).." / "..F.money(a.stockCap).." cap   +   Club receipts  "..F.money(a.dirtyTrade),723,306,660,lilac,sm)
        if a.rate>0 then
            local fee=a.minFee.."%"
            if a.minFee~=a.maxFee then fee=a.minFee.."%-"..a.maxFee.."%" end
            label("Next cycle: "..F.money(a.previewProcessed).." dirty -> "..F.money(a.previewNet).." clean / fee "..fee,723,332,660,if a.dirty>0 then white else muted,sm)
        else
            label("No front owned yet. Buy a business to start laundering.",723,332,660,muted,sm)
        end
        if a.arrears>0 then
            label("ARREARS "..F.money(a.arrears).." / half speed / next noon "..a.wait,723,358,660,amber,sm)
        else
            label("Next noon BuckMe credit  "..a.wait..(a.due>0 and "   /   "..F.money(a.due).." waiting" or ""),723,358,660,if a.due>0 then amber else muted,sm)
        end
    end
    line(723,382,1390,382,rule)
    if garagesMode then
        local gid=a.selGarage
        if not gid then
            if a.msg then
                rect(720,386,676,76,if a.good then fill else {.1,.18,.29},15)
                paragraph(a.msg,739,399,640,if a.good then mint else amber,sm,26,2)
            else
                paragraph("Choose a garage. Standalone garages are bought outright from your bank; garages attached to a home are included automatically with that home.",724,410,660,lilac,base,30,4)
            end
            return
        end
        local g=Garages[gid]
        local owned=a.selGarageOwned
        local homeId=g[8]
        local attached=homeId>0
        label("Garage   /   "..g[2],723,398,660,pink,bold)
        local nf=face(32,true)
        if width(g[1],nf)>660 then nf=face(28,true) end
        if width(g[1],nf)>660 then nf=face(24,true) end
        label(g[1],722,428,665,white,nf)
        local status,statusColor
        if owned then status,statusColor=(if attached then "Owned with home" else "Owned"),mint
        elseif attached then status,statusColor="With home",amber
        else status,statusColor="For sale",pink end
        label(status,723,472,360,statusColor,bold)
        if a.dist then
            local d=a.dist
            label("Distance  "..(if d>=1000 then string.format("%.1f km",d/1000) else tostring(math.floor(d)).." m"),1000,472,388,lilac,sm,1)
        end
        rect(720,508,676,160,fill,18)
        local function row(y,key,val,color,weight)
            label(key,741,y,270,muted,sm)
            label(val,1015,y-1,361,color or white,if weight then bold else base,1)
        end
        row(523,"Purchase price",if attached then "Included with home" else F.money(g[6]),white,true)
        row(547,"Vehicle spaces",tostring(g[7])..(if g[7]==1 then " space" else " spaces"),mint,true)
        row(571,"Vehicles stored",tostring(a.selGarageUsed or 0).." / "..tostring(g[7]),white)
        row(595,"Status",if owned then (if attached then "Yes - "..Homes[homeId][1] else "Owned - standalone") elseif attached then "Included - "..Homes[homeId][1] else "Available to buy",statusColor)
        row(619,"Home included",if attached then Homes[homeId][1] else "None - sold separately",lilac)
        row(643,"Resale value",if attached then "Not sold separately" else F.money(math.floor(g[6]*SELL_SHARE)),if attached then muted else white)
        if a.garageManage then
            rect(720,674,676,100,fill,15)
            for n,code in ipairs(a.garageActions or {}) do
                local text=if code=="Sell" then "Sell  for "..F.money(math.floor(g[6]*SELL_SHARE)).." paid to bank now" else code
                local chosen=n==(a.garageChoice or 1)
                label((if chosen then "> " else "  ")..text,734,686+(n-1)*22,648,if chosen then mint else lilac,if chosen then face(20,true) else sm)
            end
        elseif a.msg then
            rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
            paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
        elseif a.confirm==gid then
            paragraph("Buy "..g[1].." for "..F.money(g[6]).." from your bank? Press Enter again to confirm.",724,684,665,white,bold,29,2)
        else
            local hint
            if owned then
                if attached then hint="This garage is included with "..Homes[homeId][1]..". It has "..g[7]..(if g[7]==1 then " vehicle space" else " vehicle spaces").." for your own cars. Native vehicle storage is not wired yet."
                else hint="This garage has "..g[7]..(if g[7]==1 then " vehicle space" else " vehicle spaces").." for your own cars. Native vehicle storage is not wired yet. Open Manage to sell it." end
            elseif attached then hint="This garage comes with "..Homes[homeId][1]..". Buy that home to get it automatically."
            else hint="Buy this garage outright from your bank. It reserves "..g[7]..(if g[7]==1 then " vehicle space" else " vehicle spaces").." for your own cars." end
            paragraph(hint,724,688,665,lilac,sm,26,3)
        end
        return
    end
    if homesMode then
        if a.mode==4 and a.filterMode then
            local field=a.filterField or 1
            label("FILTER HOMES",723,398,660,pink,bold)
            if field<=#FILTER_DEFS then
                local d=FILTER_DEFS[field]
                label("Criterion "..field.." of "..#FILTER_DEFS,722,428,665,muted,sm)
                label(d.label,722,458,665,white,face(32,true))
                rect(720,508,676,112,fill,18)
                label("Current value",741,523,300,muted,sm)
                label(d.values[a.filters[d.key] or 1],741,548,634,mint,face(32,true))
                if a.padMode then
                    label("D-pad up/down: choose criterion     D-pad left/right: change value",723,638,660,lilac,sm)
                    padGlyph(a.padAcceptGlyph or "cross",735,674,12,white)
                    label(": apply and close",750,664,210,lilac,sm)
                    padGlyph(a.padBackGlyph or "circle",925,674,12,white)
                    label(": cancel",940,664,140,lilac,sm)
                else
                    label("Up / Down: choose criterion     Left / Right: change value",723,638,660,lilac,sm)
                    label("Enter: apply and close     Backspace: cancel",723,664,660,lilac,sm)
                end
            else
                label("Reset all filters",722,458,665,white,face(32,true))
                if a.padMode then
                    padGlyph(a.padAcceptGlyph or "cross",735,533,14,white)
                    paragraph("to clear all five criteria and show all 128 homes again. Cancel goes back without clearing.",754,520,620,lilac,base,30,4)
                else
                    paragraph("Press Enter to clear all five criteria and show all 128 homes again. Backspace cancels.",724,520,660,lilac,base,30,4)
                end
            end
            label(#a.rows..(if #a.rows==1 then " home matches" else " homes match").." the current filters.",723,706,660,mint,bold)
            return
        end
        local hid=a.selHome
        if not hid then
            if a.msg then
                rect(720,386,676,76,if a.good then fill else {.1,.18,.29},15)
                paragraph(a.msg,739,399,640,if a.good then mint else amber,sm,26,2)
            else
                paragraph("No homes owned yet. Switch to Homes to buy a house, mansion, trailer or houseboat outright, then rent it out for clean daily income.",724,410,660,lilac,base,30,4)
            end
            return
        end
        local h=Homes[hid]
        local owned=a.selHomeOwned
        local rented=a.selHomeRented
        label(h[2].."   /   "..h[3],723,398,660,pink,bold)
        local nf=face(32,true)
        if width(h[1],nf)>660 then nf=face(28,true) end
        if width(h[1],nf)>660 then nf=face(24,true) end
        label(h[1],722,428,665,white,nf)
        local status,statusColor
        if owned then
            if rented then status,statusColor="Owned   /   Rented out",mint
            else status,statusColor="Owned   /   Vacant",amber end
        else status,statusColor="For sale",pink end
        label(status,723,472,300,statusColor,bold)
        if a.dist then
            local d=a.dist
            label("Distance  "..(if d>=1000 then string.format("%.1f km",d/1000) else tostring(math.floor(d)).." m"),1000,472,388,lilac,sm,1)
        end
        rect(720,508,676,160,fill,18)
        local function row(y,key,val,color,weight)
            label(key,741,y,270,muted,sm)
            label(val,1015,y-1,361,color or white,if weight then bold else base,1)
        end
        row(523,"Purchase price",F.money(h[7]),white,true)
        row(547,"Rent per day (clean)","+"..F.money(F.homeRent(hid)).." / day",mint,true)
        row(571,"Rooms",tostring(h[8]))
        row(595,"Floor area",tostring(h[9]).." m2")
        row(619,"Resale value",F.money(math.floor(h[7]*SELL_SHARE)))
        row(643,"Status",if owned then (if rented then "Renting out" else "Vacant - not earning") else "Available to buy",if owned and not rented then amber else (if owned then mint else lilac))
        if a.homeManage then
            rect(720,674,676,100,fill,15)
            for n,code in ipairs(a.homeActions or {}) do
                local text
                if code=="RentOut" then text="Rent out  for "..F.money(F.homeRent(hid)).." clean / day at noon"
                elseif code=="StopRent" then text="Stop renting  (vacant again)"
                else text="Sell  for "..F.money(math.floor(h[7]*SELL_SHARE)).." paid to bank now" end
                local chosen=n==(a.homeChoice or 1)
                label((if chosen then "> " else "  ")..text,734,686+(n-1)*22,648,if chosen then mint else lilac,if chosen then face(20,true) else sm)
            end
        elseif a.msg then
            rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
            paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
        elseif a.confirm==hid then
            paragraph("Buy "..h[1].." for "..F.money(h[7]).." from your bank? Press Enter again to confirm.",724,684,665,white,bold,29,2)
        else
            local hint
            if owned then
                if rented then hint="This home is rented out. Rent is paid into BuckMe every noon. Open Manage to stop renting or sell it."
                else hint="This home is vacant. Open Manage to rent it out for clean daily income, or sell it." end
            else hint="Buy this home outright from your bank. Once owned, rent it out from Rentals for clean daily income paid every noon." end
            paragraph(hint,724,688,665,lilac,sm,26,3)
        end
        return
    end
    if books then
        local i=a.selBase
        if not i then
            if a.msg then
                rect(720,386,676,76,if a.good then fill else {.1,.18,.29},15)
                paragraph(a.msg,739,399,640,if a.good then mint else amber,sm,26,2)
            else
                paragraph("Owned bases hold dirty money up to their own ceiling. Larger bases hold more. The surplus above a ceiling is lost. Owned fronts wash a percentage of every reservoir each cycle.",724,410,660,lilac,base,30,4)
            end
            return
        end
        local site=a.names and a.names[i] or ("Operation "..i)
        label("Illicit operation   /   base "..i,723,398,660,pink,bold)
        local nf=face(32,true)
        if width(site,nf)>660 then nf=face(28,true) end
        if width(site,nf)>660 then nf=face(24,true) end
        label(site,722,428,665,white,nf)
        label("Dirty reservoir",723,472,300,amber,bold)
        if a.dist then
            local d=a.dist
            label("Distance  "..(if d>=1000 then string.format("%.1f km",d/1000) else tostring(math.floor(d)).." m"),1000,472,388,lilac,sm,1)
        end
        rect(720,508,676,154,fill,18)
        local function row(y,key,val,color,weight)
            label(key,741,y,270,muted,sm)
            label(val,1015,y-1,361,color or white,if weight then bold else base,1)
        end
        row(523,"Dirty stock at this base",F.money(a.selStock),amber,true)
        row(549,"Dirty ceiling for this base",F.money(a.selCap),white,true)
        row(575,"Room left before overflow",F.money(math.max(0,a.selCap-a.selStock)),white)
        row(601,"Base rate (size reference)","$"..a.selRate.." / cycle")
        row(627,"Fill level",(a.selCap>0 and math.floor(a.selStock/a.selCap*100) or 0).."%")
        paragraph("Dirty income from this base is added each pay cycle after crew costs. Once the ceiling is reached, extra income is lost until your fronts wash some of it.",724,688,665,lilac,sm,26,3)
        return
    end
    local id=a.sel
    if not id then
        if a.msg then
            rect(720,386,676,76,if a.good then fill else {.1,.18,.29},15)
            paragraph(a.msg,739,399,640,if a.good then mint else amber,sm,26,2)
        else
            paragraph("Buy a clothing store, shoe store, salon, car wash, pawn shop, tattoo parlor, strip club or the private bank. Stores only launder dirty stock; strip clubs also generate dirty receipts.",724,410,660,lilac,base,30,4)
        end
        return
    end
    local p=PROPS[id]
    local k=KINDS[p[2]]
    local owned=a.selOwned
    local rival=a.selEstate
    local atk=a.selAttack
    label(k.label.."   /   "..p[3],723,398,660,pink,bold)
    local nf=face(32,true)
    if width(p[1],nf)>660 then nf=face(28,true) end
    if width(p[1],nf)>660 then nf=face(24,true) end
    label(p[1],722,428,665,white,nf)
    local status,statusColor
    if atk then status="ATTACKED" statusColor=amber
    elseif owned then status="Owned" statusColor=mint
    elseif rival then status="Rival: "..(a.selOwnerName or rival) statusColor=pink
    elseif not a.selAvailable then status="Unavailable" statusColor=amber
    else status="For sale" statusColor=pink end
    label(status,723,472,300,statusColor,bold)
    if atk then
        label("Deadline in "..(a.selAttackLeft or "?"),1000,472,388,amber,sm,1)
    elseif a.dist then
        local d=a.dist
        label("Distance  "..(if d>=1000 then string.format("%.1f km",d/1000) else tostring(math.floor(d)).." m"),1000,472,388,lilac,sm,1)
    end
    rect(720,508,676,160,fill,18)
    local function row(y,key,val,color,weight)
        label(key,741,y,270,muted,sm)
        label(val,1015,y-1,361,color or white,if weight then bold else base,1)
    end
    local receipts=F.trade(id)
    if owned then
        row(523,"Purchase price",F.money(p[7]),white,true)
        row(547,"Laundering speed",k.rate.."% of dirty stock / cycle",mint,true)
        row(571,"Laundering fee",k.fee.."%")
        row(595,"Guards / security",(a.selGuards or 0).." / 3   /   "..(a.selSecurity or 0).." / 3",white,true)
        row(619,"Defense rating",tostring(a.selDefense or 0)..(atk and ("   vs gang "..(a.selAttackerStrength or 0)) or ""),if atk and (a.selDefense or 0)<(a.selAttackerStrength or 0) then amber else white,true)
        row(643,"Daily upkeep",F.money(a.selUpkeep or 0).." / day",if a.arrears>0 then amber else lilac)
    elseif rival then
        row(523,"Owner",a.selOwnerName or rival,pink,true)
        row(547,"Attack cost",F.money(a.selAttackCost or 0),amber,true)
        row(571,"Their defense",tostring(a.selDefense or 0))
        row(595,"Your crew force",tostring(a.playerForce or 0),if a.canAttack then mint else amber)
        row(619,"Laundering speed",k.rate.."% of dirty stock / cycle",mint)
        row(643,"Status",if a.canAttack then "Ready to attack" else "Need more crew or reputation",if a.canAttack then mint else amber)
    elseif not a.selAvailable then
        row(523,"Status","Unavailable - not for sale",amber,true)
        row(547,"Kind",k.label)
        row(571,"Area",p[3])
        row(595,"Purchase price",F.money(p[7]).." (closed)",muted)
        row(619,"Base defense rating",tostring(a.selDefense or 0))
        row(643,"Role","Listed for information only",muted)
    else
        row(523,"Purchase price",F.money(p[7]),white,true)
        row(547,"Laundering speed",k.rate.."% of dirty stock / cycle",mint,true)
        row(571,"Laundering fee",k.fee.."%")
        row(595,"Dirty receipts / cycle",if receipts>0 then "+"..F.money(receipts) else "None",if receipts>0 then amber else muted,receipts>0)
        row(619,"Base defense rating",tostring(a.selDefense or 0))
        row(643,"Role",if receipts>0 then "Launders + dirty receipts" else "Laundering only",if receipts>0 then white else lilac)
    end
    if a.manage then
        rect(720,674,676,100,fill,15)
        for n,code in ipairs(a.selActions or {}) do
            local text
            if code=="Defend" then text="Defend  ("..(a.selDefense or 0).." vs gang "..(a.selAttackerStrength or 0)..")"
            elseif code=="Sell" then text="Sell  for "..F.money(math.floor(p[7]*SELL_SHARE)).." paid to bank now"
            elseif code=="Guard" then text="Hire guard  "..F.money(GUARD_COST).." + "..F.money(GUARD_WAGE).."/day"
            else text="Upgrade security  "..F.money(F.securityCost(id,a.selSecurity or 0)).." + upkeep" end
            local chosen=n==(a.choice or 1)
            label((if chosen then "> " else "  ")..text,734,686+(n-1)*22,648,if chosen then mint else lilac,if chosen then face(20,true) else sm)
        end
    elseif a.msg then
        rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
        paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
    elseif a.confirm==id then
        local prompt
        if rival then prompt="Attack "..p[1].." ("..(a.selOwnerName or rival)..") for "..F.money(a.selAttackCost or 0).."? Press Enter again to confirm."
        else prompt="Buy "..p[1].." for "..F.money(p[7]).." from your bank? Press Enter again to confirm." end
        paragraph(prompt,724,684,665,white,bold,29,2)
    else
        local hint
        if owned then
            if atk then hint="This front is under attack and cannot launder until defended. Open the action menu to defend before the deadline, or sell it now to protect your money."
            else hint="Choose Manage to sell the front, hire guards or upgrade security. Upkeep is paid every noon from clean proceeds, then pending BuckMe money." end
        elseif rival then
            if a.canAttack then
                hint="This front belongs to a rival gang. Attack it to take it over. The operation cost is paid from your bank."
            else
                hint="This front belongs to a rival gang. Your crew force is too low to take it yet; grow your crew and reputation."
            end
        elseif not a.selAvailable then
            hint="This business is unavailable and cannot be bought. It is listed for information only."
        else hint="Purchases are paid from your story bank account. Stores only launder dirty stock; strip clubs also generate dirty receipts. Clean proceeds are credited to BuckMe every noon." end
        paragraph(hint,724,688,665,lilac,sm,26,3)
    end
end
-- Options rows live here with the other menu code to keep the main runtime
-- under VISE's per-module size limit. The runtime keeps selection and actions.
function F.options(ui,o,cfg,seen,total,found)
    found=found or seen
    local iconText=if o.sites then found.." of "..total.." operations visible, "..(total-found).." hidden; "..seen.." discovered by you. Approach an operation to discover it. Changed owners and tracked sites or disputes always stay visible."
        else "Only tracked sites and disputes stay on the game map. "..seen.." of "..total.." operations discovered by you so far."
    return {
        {"Operation icons",if o.sites then "Discovered sites" else "Tracked only",iconText},
        {"Floating names",({"Off","During Focus","Constant"})[o.names],"Hold binoculars steady to record a person in People. Their name stays visible within your normal range. Off hides labels and stops new sightings."},
        {"Show names for",({"Everyone nearby","Gang members","Nearby leaders","Contract targets"})[o.who],"Choose whose names you see. Gang members includes your crew. Everyone nearby also includes civilians and animals you interact with."},
        {"Label opacity",o.opacity.."%","Adjust names, roles and disposition together. Lower values make the text more transparent."},
        {"Name distance",o.nameRange.." m","Applies after lowering binoculars. Binocular range starts at 150 m and increases with zoom up to 300 m. Both require a clear view."},
        {"Label size",o.nameSize.."%","Resize floating names and details, including through binoculars. The default is 90%. Choose 100% for the original size."},
        {"Label height",if o.nameHeight==0 then "0" else string.format("%+d",o.nameHeight),"Raise or lower the whole label above each head. Positive values move it up. Zero restores the usual position."},
        {"Brief alerts",if o.alerts then "On" else "Off","Show jobs, disputes and takeovers. At hostile sites, see the owner and remaining defenders."},
        {"Last credit",if o.receipts then "On" else "Off","Show the latest confirmed BuckMe deposit in the corner of Contracts."},
        if cfg.hunts then {"Search reminders",if o.searchTips==false then "Off" else "On","Show a reminder when you enter a contract area."} else {"Contract sites",if o.discovered then "Discovered only" else "All "..total,seen.." of "..total.." discovered. Visit a site in free roam and let its local gang appear. Existing offers and jobs stay open."},
        {"Easy contract mode",if o.easy then "On" else "Off","Show the crosshair as soon as you accept a contract. It points to the search area from a distance and follows the target once they appear."},
        {"Site diagnostics",if o.diagnostics then "On" else "Off","Show nearby ownership, GTA objectives, regrouping and guard counts in the lower right."},
        {"Menu and event sounds",if o.sounds~=false then "On" else "Off","Play a short sound when you open the menu, receive a contract or hear major news."},
        {"Map Key","Open","See which gang owns each crest and how to recognize raids, encounters and contract markers."},
        {"Menu hotkey",o.menuKey,"Choose the key that opens and closes Perpetuity in this save slot. The controller shortcut stays the same."},
        {"Restart mod",if ui.restartConfirm then "Confirm restart" else "Perpetuity",
            ui.restartError or (if ui.restartConfirm then "Restart now? Your campaign will be saved. Nearby characters may return in new positions. Go back to cancel."
                else "Save and restart Perpetuity without leaving GTA. Contracts, territory and earnings carry over. Nearby encounters can restart."),true},
        {"Reset campaign",if ui.resetConfirm then "Confirm reset" else "Erase campaign",
            ui.resetError or (if ui.resetConfirm then "Erase everything now? Territory, crew, fronts, cash, journal, reports and news for this save slot will be permanently deleted. This cannot be undone. Go back to cancel."
                else "Erase this save slot's Perpetuity campaign and start a brand-new one. GTA saves, money already paid into your bank and other Story Mode slots are untouched."),true},
    }
end
-- Permanently erase every Perpetuity key belonging to one Story Mode slot.
function F.wipe(vise,prefix)
    local storage=type(vise)=="table" and vise.storage
    if type(prefix)~="string" or #prefix==0 or type(storage)~="table" or type(storage.keys)~="function" or type(storage.remove)~="function" then
        return false,"Storage unavailable."
    end
    local ok,keys=pcall(storage.keys)
    if not ok or type(keys)~="table" then return false,"Could not list campaign data." end
    for _,key in ipairs(keys) do
        if type(key)=="string" and key:sub(1,#prefix)==prefix then
            local done,result=pcall(storage.remove,key)
            if not done or result==false then return false,"Could not erase campaign data." end
        end
    end
    local verified,left=pcall(storage.keys)
    if not verified or type(left)~="table" then return false,"Could not verify the reset." end
    for _,key in ipairs(left) do
        if type(key)=="string" and key:sub(1,#prefix)==prefix then return false,"Campaign data is still present." end
    end
    return true
end
-- Menu notice ageing, shared with the main runtime to keep its source under
-- VISE's per-module limit. Keeps the original staggering rules unchanged.
-- Owned, vacant homes whose real doors the native companion may unlock.
-- Rented-out homes stay locked for their tenants; sold homes drop out.
function F.doorIds(w)
    local f=type(w)=="table" and w.fronts or nil
    local ids={}
    if type(f)=="table" and type(f.homes)=="table" then
        for id in pairs(f.homes) do
            if type(id)=="number" and Homes[id] and not (type(f.rented)=="table" and f.rented[id]) then
                ids[#ids+1]=id
            end
        end
    end
    table.sort(ids)
    return table.concat(ids,",")
end
-- One-second heartbeat to InPerpetuity.asi. The native side leases this state
-- for 12 seconds and restores any door it changed if the heartbeat stops.
function F.syncDoors(rt,w,vise,dt)
    local events=type(vise)=="table" and vise.events or nil
    if type(events)~="table" or type(events.emit)~="function" then return end
    local now=(rt.doorsClock or 0)+(dt or 0)
    rt.doorsClock=now
    local payload=F.doorIds(w)
    if payload==rt.doorsSent and now<(rt.doorsAt or 0) then return end
    rt.doorsAt=now+1
    rt.doorsSent=payload
    pcall(events.emit,"inperpetuity.doors.state",{v=1,ids=payload})
end
function F.advanceNotices(rt,w,ui,Display,dt,vise,C)
    if vise and C and w then F.syncPins(w,C,vise) end
    if vise and w then F.syncDoors(rt,w,vise,dt) end
    local list=rt.notices
    if not list then return end
    for i=#list,1,-1 do
        local offer,event=list[i].offer,list[i].event
        if (offer and (offer~=w.job or offer.active)) or (event and event~=w.war and event~=w.plan) then table.remove(list,i) end
    end
    if not list[1] or ui.open or ui.talk then return end
    for i=1,math.min(#list,Display.noticeCount) do
        list[i].remaining-=dt
        list[i].arrival=math.min(1,(list[i].arrival or 0)+dt/.21)
    end
    local bottom=list[1]
    if bottom.remaining<=0 then
        bottom.slide=math.min(1,(bottom.slide or 0)+dt/.25)
        if bottom.slide>=1 then
            table.remove(list,1)
            if list[1] then list[1].remaining=math.max(list[1].remaining,1.25) end
        end
    end
end
-- Shared by the main menu: release guard for the closing frame.
local menuKeys={"F3","U","ENTER","BACKSPACE","DELETE","SPACE","UP","DOWN","LEFT","RIGHT","A","Q","E"}
local menuButtons={"A","B","X","Y","LB","RB","RS","DPAD_DOWN","DPAD_UP","DPAD_LEFT","DPAD_RIGHT"}
function F.closingKeys(vise,padInput,previous)
    local keys=if type(previous)=="table" then previous else {}
    if previous~=keys then
        menuKeys[1]=padInput.key
        for _,k in ipairs(menuKeys) do if vise.input.is_down(k) then keys[k]=1 end end
        for _,b in ipairs(menuButtons) do if padInput.down(b) then keys[b]=2 end end
    else
        for k,kind in pairs(keys) do
            if not (if kind==1 then vise.input.is_down(k) else padInput.down(k)) then keys[k]=nil end
        end
    end
    return if next(keys) then keys else false
end
return F
