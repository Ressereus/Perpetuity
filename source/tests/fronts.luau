-- Standalone Luau. Exercise business fronts, dirty per-base reservoirs, the
-- daily noon BuckMe credit, story-bank purchases, saves and the menu without VISE.
local F=require("../src/frontsui").fronts
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
assert(cfg.fronts==true,"fronts must be enabled by default")
cfg.wars,cfg.encounters,cfg.firstText,cfg.betweenJobs=false,false,1e9,1e12
cfg.firstWar,cfg.warGap,cfg.warAt,cfg.firstEvent=1e12,1e12,1e12,1e12
cfg.payEvery=600
local S=require("../src/sim")(C,cfg)
local Mail=require("../src/mail")
local SiteView=require("../src/siteview")
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end
local function idOf(name)
    for id,p in ipairs(F.catalog) do if p[1]==name then return id end end
    error("missing property "..name)
end
local function bank(initial)
    local b={balance=initial,calls=0,fail=false,refuse=false}
    function b.call(name,sig,bucket,delta)
        assert(name=="VISE::_ADD_CASH" and sig=="u32,i64->i64" and bucket==0x545AA73A)
        assert(type(delta)=="number" and delta%1==0)
        b.calls+=1
        if b.fail then return nil end
        if delta==0 then return b.balance end
        if b.refuse or b.balance+delta<0 then return b.balance end
        b.balance+=delta
        return b.balance
    end
    return b
end
local function quietWorld(seed)
    local w=S.new(seed)
    w.offerAt,w.warAt,w.encounterAt=1e12,1e12,1e12
    w.news={}
    return w
end

test("Catalogue carries clothing, shoe, salon, club and bank fronts with laundering profiles",function()
    assert(#F.catalog==516,"29 curated fronts, 483 Rent Mod shops and 4 real mod shops added on 2026-12-26")
    local kinds,names={},{}
    for id,p in ipairs(F.catalog) do
        local name,kind,area,x,y,z,price=p[1],p[2],p[3],p[4],p[5],p[6],p[7]
        assert(type(name)=="string" and name~="")
        names[name]=true
        local k=F.kinds[kind]
        assert(k,"unknown kind "..tostring(kind))
        assert(type(area)=="string" and type(x)=="number" and type(y)=="number" and type(z)=="number")
        assert(type(price)=="number" and price>0 and price%1==0)
        kinds[kind]=(kinds[kind] or 0)+1
        assert(k.rate>0 and k.rate<=35 and k.fee>=6 and k.fee<=22)
        assert(F.trade(id)==(if k.trade then math.floor(price/k.trade) else 0))
    end
    assert(kinds.Clothes==3 and kinds.Formal==2 and kinds.Thrift==2)
    assert(kinds.Shoes==4 and kinds.Salon==6 and kinds.Tattoo==2)
    assert(kinds.Pawn==2 and kinds.Jewelry==2 and kinds.CarWash==2 and kinds.Club==3 and kinds.Bank==1)
    assert(F.kinds.Clothes.rate==5 and F.kinds.Clothes.fee==18)
    assert(F.kinds.Shoes.rate==4 and F.kinds.Shoes.fee==19)
    assert(F.kinds.Salon.rate==4 and F.kinds.Salon.fee==22)
    assert(F.kinds.CarWash.rate==10 and F.kinds.CarWash.fee==15)
    assert(F.kinds.Club.rate==20 and F.kinds.Club.fee==16)
    assert(F.kinds.Bank.rate==35 and F.kinds.Bank.fee==6)
    assert(F.catalog[idOf("Delights Cabaret")][2]=="Club")
    assert(F.catalog[idOf("Gibson Brothers Bank")][2]=="Bank")
    assert(F.trade(idOf("Delights Cabaret"))==360)
    assert(F.trade(idOf("The Vault - Crosstown"))==560)
    assert(F.trade(idOf("NINE1NINE - Crosstown"))==560)
    assert(F.trade(idOf("Onyx Salon"))==0)
    assert(F.money(0)=="$0" and F.money(135000)=="$135,000" and F.money(10000000)=="$10,000,000")
    assert(F.cashCap==10000000 and F.sellShare==.5 and F.flush==nil)
    assert(F.kinds.Restaurant.rate==4 and F.kinds["Gas Station"].rate==8 and F.kinds.Gym.rate==5)
    assert(F.kinds["Tune Shop"]==nil)
    assert(F.catalog[idOf("Volcano Coffee Co. - Capri")][2]=="Restaurant")
    assert(kinds["Racing Mod Shop"]==1 and kinds["Chopper Mod Shop"]==1 and kinds["Donk Mod Shop"]==1 and kinds["Off-Road Mod Shop"]==2)
    for _,name in ipairs({"Whisler Motorsport","Ledford Motorcycle Workshop","One Eyed Willie","Rideout Customs"}) do
        local id=idOf(name)
        assert(F.available(id)==true and F.attackable(id)==false,name.." must be for sale but not attackable")
    end
    local protectedCount=0
    for id,p in ipairs(F.catalog) do
        local kind=p[2]
        local automotive=kind=="Pay 'n' Spray" or kind=="Car Rental" or kind:sub(-8)=="Mod Shop"
        assert(F.attackable(id)==not automotive,p[1].." ("..kind..") protection mismatch")
        if automotive then protectedCount+=1 end
    end
    assert(protectedCount==34,"17 Pay 'n' Spray + 3 car rentals + 14 mod shops")
    assert(F.attackable(idOf("RON Car Wash - Bayside")) and F.attackable(idOf("Pay 'n' Spray - Stockyard"))==false)
    assert(F.attackable(idOf("Oyster Point Gas Stop")) and F.attackable(idOf("Volcano Coffee Co. - Capri")) and F.attackable(idOf("LTD Food Mart - Capri")))
end)

test("Base dirty ceilings grow with the rate and the global ceiling is ten million",function()
    for _,pair in ipairs({{75,2250},{80,2400},{85,2550},{90,4500},{95,4750},{100,5000},{105,5250},{110,8800},{115,9200},{120,9600},{125,10000}}) do
        assert(F.baseCap(pair[1])==pair[2],pair[1].." -> "..F.baseCap(pair[1]))
    end
    for _,site in ipairs(C.sites) do
        if not site.retired then
            local cap=F.baseCap(site)
            assert(cap>0 and cap<=10000)
            assert(cap==F.baseCap(site.rate))
        end
    end
    assert(F.cashCap==10000000)
end)

test("New campaigns start with empty reservoirs and old saves without fronts still load",function()
    local w=S.new(645)
    local f=w.fronts
    assert(type(f)=="table" and type(f.stock)=="table" and type(f.owned)=="table")
    assert(f.cash==0 and f.clean==0 and f.at==0 and f.noon==12*3600 and next(f.owned)==nil and next(f.stock)==nil)
    assert(S.valid(w))
    w.fronts=nil
    assert(S.valid(w))
    local old={t=42,world=1000}
    local f2=F.ensure(old)
    assert(f2==old.fronts and f2.at==42 and f2.noon==12*3600 and type(f2.stock)=="table" and next(f2.stock)==nil)
    assert(F.ensure(old)==f2)
end)

test("Story bank debit is checked and exact before ownership is granted",function()
    local w=S.new(646)
    local b=bank(100000)
    local club=idOf("Delights Cabaret")
    local ok,msg=F.buy(w,club,b.call)
    assert(not ok and msg:find("Not enough",1,true),msg)
    assert(not w.fronts.owned[club] and b.balance==100000 and b.calls==1)
    b.balance=600000
    ok,msg=F.buy(w,club,b.call)
    assert(ok and msg:find("Bought Delights Cabaret",1,true),msg)
    assert(w.fronts.owned[club]==true and b.balance==60000 and b.calls==3)
    local calls=b.calls
    ok,msg=F.buy(w,club,b.call)
    assert(not ok and msg:find("already own",1,true) and b.calls==calls and b.balance==60000)
    b.balance=5000000
    assert(F.buy(w,idOf("Gibson Brothers Bank"),b.call))
    assert(w.fronts.owned[idOf("Gibson Brothers Bank")] and b.balance==3800000)
    assert(S.valid(w))
end)

test("Declined or unconfirmed debits never grant a business",function()
    local w=S.new(647)
    local shop=idOf("Nifty Threads Island Wear")
    local b=bank(500000)
    b.refuse=true
    local ok,msg=F.buy(w,shop,b.call)
    assert(not ok and not w.fronts.owned[shop] and b.balance==500000)
    b.refuse=false
    b.fail=true
    ok,msg=F.buy(w,shop,b.call)
    assert(not ok and not w.fronts.owned[shop] and b.balance==500000,msg)
    assert(msg:find("unavailable",1,true) or msg:find("unconfirmed",1,true))
    b.fail=false
    assert(F.buy(w,shop,b.call))
    assert(w.fronts.owned[shop] and b.balance==365000)
end)

test("Selling always credits half the price directly to the bank, even while attacked",function()
    local w=S.new(648)
    local b=bank(500000)
    local shop=idOf("Drip Drops")
    local ok,value,msg=F.sell(w,shop,b.call)
    assert(not ok and value==nil and msg:find("do not own",1,true))
    assert(F.buy(w,shop,b.call))
    local balanceAfterBuy=b.balance
    w.fronts.up[shop]={g=1,s=1}
    w.fronts.attacks[shop]={gang=C.rivals[1],deadline=99999,stolen=100}
    ok,value,msg=F.sell(w,shop,b.call)
    assert(ok and value==140000 and msg:find("Credited directly",1,true),msg)
    assert(not w.fronts.owned[shop] and w.fronts.up[shop]==nil and w.fronts.attacks[shop]==nil)
    assert(b.balance==balanceAfterBuy+140000 and w.pending==0 and w.fronts.clean==0)
    assert(not F.sell(w,shop,b.call))
    -- A refused bank credit leaves ownership untouched.
    assert(F.buy(w,shop,b.call))
    b.fail=true
    local before=b.balance
    ok,value,msg=F.sell(w,shop,b.call)
    assert(not ok and value==nil and w.fronts.owned[shop] and b.balance==before)
    b.fail=false
end)

test("An owned base's entire net payout becomes dirty stock instead of clean BuckMe money",function()
    local w=quietWorld(649)
    local f=w.fronts
    w.bases[1].owner=C.player
    w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    local rate=C.sites[1].rate
    assert(rate==95)
    local beforePending,beforeReserve=w.pending,w.families[C.player].funds
    S.update(w,cfg.payEvery,0,0)
    assert(w.t==cfg.payEvery)
    assert(f.stock[1]==95 and f.clean==0 and f.cash==0 and w.pending==beforePending)
    assert(w.families[C.player].funds==beforeReserve)
    assert(S.valid(w))
    -- A hired crew member's wage is still paid out of the dirty proceeds.
    local w2=quietWorld(650)
    w2.bases[1].owner=C.player w2.bases[1].vacantUntil=nil w2.bases[1].tasks=nil
    w2.crew={{uid=999}}
    S.update(w2,cfg.payEvery,0,0)
    assert(w2.fronts.stock[1]==95-8 and w2.pending==0)
end)

test("Dirty income is shared between owned bases after crew costs and overflow above a ceiling is lost",function()
    local w=S.new(651)
    local f=w.fronts
    for _,i in ipairs({1,2}) do w.bases[i].owner=C.player w.bases[i].vacantUntil=nil w.bases[i].tasks=nil end
    local r1,r2=C.sites[1].rate,C.sites[2].rate
    assert(r1==95 and r2==75)
    S.update(w,cfg.payEvery,0,0)
    assert(f.stock[1]==95 and f.stock[2]==75 and w.pending==0)
    -- A smaller net is split proportionally, with the rounding remainder on the last base.
    local w2=S.new(652)
    w2.bases[1].owner=C.player w2.bases[1].vacantUntil=nil w2.bases[1].tasks=nil
    w2.bases[2].owner=C.player w2.bases[2].vacantUntil=nil w2.bases[2].tasks=nil
    local added=F.earn(w2,C,150,{[1]=95,[2]=75},170)
    assert(added==150 and w2.fronts.stock[1]==83 and w2.fronts.stock[2]==67)
    -- Base 2 only has room for $5: the rest of its share is lost.
    local w3=S.new(653)
    w3.bases[1].owner=C.player w3.bases[1].vacantUntil=nil w3.bases[1].tasks=nil
    w3.bases[2].owner=C.player w3.bases[2].vacantUntil=nil w3.bases[2].tasks=nil
    local cap2=F.baseCap(C.sites[2])
    w3.fronts.stock[2]=cap2-5
    local got=F.earn(w3,C,150,{[1]=95,[2]=75},170)
    assert(got==83+5 and w3.fronts.stock[2]==cap2 and w3.fronts.stock[1]==83)
    -- Losing a base clears its reservoir; income from a full base is lost.
    F.lose(w3,1)
    assert(w3.fronts.stock[1]==nil and F.stock(w3,1)==0)
    local w4=S.new(654)
    w4.bases[1].owner=C.player w4.bases[1].vacantUntil=nil w4.bases[1].tasks=nil
    local cap1=F.baseCap(C.sites[1])
    w4.fronts.stock[1]=cap1-10
    S.update(w4,cfg.payEvery,0,0)
    assert(w4.fronts.stock[1]==cap1 and w4.pending==0)
end)

test("Laundering applies a percentage of the stock per cycle and keeps the front's fee",function()
    local w=S.new(655)
    local f=w.fronts
    w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    f.stock[1]=1000
    f.owned[idOf("Bellissima Hair Salon")]=true -- 4% per cycle, 22% fee
    w.t=cfg.payEvery-1
    F.accrue(w,C,cfg)
    assert(f.stock[1]==1000 and f.clean==0 and f.laundered==0)
    w.t=cfg.payEvery
    local paid=F.accrue(w,C,cfg)
    assert(paid==0 and w.pending==0)
    -- $32 of laundering net + $42 clean operating profit for the $210,000 salon.
    assert(F.cleanYield(idOf("Bellissima Hair Salon"))==42)
    assert(f.stock[1]==960 and f.laundered==40 and f.fees==8 and f.clean==32+42 and f.earned==32+42)
    F.accrue(w,C,cfg)
    assert(f.stock[1]==960 and f.clean==32+42,"same cycle settled twice")
    -- Several cycles compound: 1000 -> 960 -> 922 (floor 38.4 = 38 processed).
    w.t=2*cfg.payEvery
    F.accrue(w,C,cfg)
    assert(f.stock[1]==922 and f.laundered==40+38 and f.fees==8+8 and f.clean==32+30+42+42)
end)

test("Fronts work together: percentages add, fees are weighted and dirty is split proportionally",function()
    local w=S.new(656)
    local f=w.fronts
    w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    f.stock[1]=5000
    f.owned[idOf("RON Car Wash - Bayside")]=true -- 10% at 15%
    f.owned[idOf("Delights Cabaret")]=true -- 20% at 16%, plus $360 dirty receipts
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    -- Dirty before washing: $5,000 base + $360 club receipts. Total speed 30%.
    assert(f.stock[1]==3500 and f.cash==252)
    -- Laundering net $1,357 + operating profit $56 (car wash) + $108 (club) = $1,521.
    assert(f.laundered==1500+108 and f.fees==251 and f.clean==1357+56+108 and f.earned==1357+56+108)
    local s=F.summary(w,C)
    assert(s.rate==30 and s.totalRate==30 and s.dirty==3752 and s.dirtyBase==3500 and s.dirtyTrade==252)
    assert(s.stockCap==F.baseCap(C.sites[1]) and s.avgFee>15.66 and s.avgFee<15.67)
    assert(s.previewProcessed==math.floor(3500*.3)+math.floor(252*.3))
    assert(s.previewFee==math.floor(s.previewProcessed*s.avgFee/100))
    assert(s.previewNet==s.previewProcessed-s.previewFee)
end)

test("A strip club generates dirty receipts itself and launders a share of its own trade",function()
    local w=S.new(657)
    local f=w.fronts
    f.owned[idOf("Delights Cabaret")]=true -- 20% at 16%, $360 receipts per cycle
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    -- $360 receipts, 20% washed = $72, fee $11, net $61, $288 left dirty; plus $108 clean operating profit.
    assert(f.cash==288 and f.laundered==72 and f.fees==11 and f.clean==61+108 and f.earned==61+108)
    w.t=2*cfg.payEvery
    F.accrue(w,C,cfg)
    -- Add $360 -> $648; 20% = $129; fee $20; net $109; plus another $108 operating profit.
    assert(f.cash==519 and f.laundered==72+129 and f.fees==11+20 and f.clean==61+109+108+108)
    -- No base income was involved: clean money comes only from the club's own trade here.
    assert(w.pending==0 and next(f.stock)==nil)
end)

test("The private bank is the fastest and cheapest front and only launders",function()
    local w=S.new(658)
    local f=w.fronts
    w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    f.stock[1]=1000
    local bankId=idOf("Gibson Brothers Bank")
    f.owned[bankId]=true -- 35% at 6%, no dirty receipts
    assert(F.trade(bankId)==0)
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    -- $329 laundering net + $240 clean operating profit for the $1,200,000 bank.
    assert(F.cleanYield(bankId)==240)
    assert(f.cash==0 and f.stock[1]==650 and f.laundered==350 and f.fees==21 and f.clean==329+240)
end)

test("Total laundering speed is capped at 100% and strip receipts are fully washed",function()
    local w=S.new(659)
    local f=w.fronts
    for id=1,#F.catalog do f.owned[id]=true end
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    local s=F.summary(w,C)
    assert(s.owned==#F.catalog and s.totalRate>224 and s.rate==100)
    local receipts=F.trade(idOf("Delights Cabaret"))+F.trade(idOf("The Vault - Crosstown"))+F.trade(idOf("NINE1NINE - Crosstown"))
    assert(receipts==1480 and f.laundered==1480 and f.cash==0)
    local fee=math.floor(1480*s.avgFee/100)
    local profit=0
    for id=1,#F.catalog do profit+=F.cleanYield(id) end
    assert(profit>0)
    assert(f.fees==fee and f.clean==1480-fee+profit and f.earned==1480-fee+profit)
end)

test("Every operating front earns a small clean operating profit even without dirty stock",function()
    assert(F.cleanDivisor==5000)
    local expected={
        ["Nifty Threads Island Wear"]=27,
        ["Bellissima Hair Salon"]=42,
        ["RON Car Wash - Bayside"]=56,
        ["Delights Cabaret"]=108,
        ["Gibson Brothers Bank"]=240,
    }
    for name,yield in pairs(expected) do
        assert(F.cleanYield(idOf(name))==yield,name.." clean yield should be "..yield)
    end
    -- The bank earns $240 clean per cycle with no dirty money and no laundering at all.
    local w=quietWorld(726)
    local f=w.fronts
    local bankId=idOf("Gibson Brothers Bank")
    f.owned[bankId]=true
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    assert(f.clean==240 and f.earned==240 and f.laundered==0 and f.fees==0 and next(f.stock)==nil)
    -- The same cycle is not paid twice.
    F.accrue(w,C,cfg)
    assert(f.clean==240 and f.earned==240)
    -- An attacked front pauses its operating profit, like laundering and receipts.
    local w2=quietWorld(727)
    local f2=w2.fronts
    f2.owned[bankId]=true
    f2.attacks[bankId]={gang="M7",deadline=999999,stolen=0}
    w2.t=cfg.payEvery
    F.accrue(w2,C,cfg)
    assert(f2.clean==0 and f2.earned==0)
    -- Disabling Operations pauses the operating profit too.
    local w3=quietWorld(728)
    local f3=w3.fronts
    f3.owned[bankId]=true
    w3.t=cfg.payEvery
    F.accrue(w3,C,cfg,function() return false end)
    assert(f3.clean==0 and f3.earned==0)
end)

test("Clean proceeds and sale money wait for noon and then join pending BuckMe exactly once",function()
    local w=quietWorld(660)
    local f=w.fronts
    f.clean=7524
    w.world=12*3600-1
    assert(F.accrue(w,C,cfg)==0 and w.pending==0 and f.clean==7524 and f.banked==0)
    w.world=12*3600
    local paid=F.accrue(w,C,cfg)
    assert(paid==7524 and w.pending==7524 and f.clean==0 and f.banked==7524)
    assert(f.noon==12*3600+86400)
    assert(F.accrue(w,C,cfg)==0 and w.pending==7524,"same noon paid twice")
    assert(F.noonWait(w):find("24h",1,true))
    -- A later day's net is paid at the next noon only.
    f.clean=1000
    w.world=12*3600+86400-1
    assert(F.accrue(w,C,cfg)==0 and w.pending==7524)
    w.world=12*3600+86400
    assert(F.accrue(w,C,cfg)==1000 and w.pending==8524 and f.banked==8524 and f.clean==0)
    assert(F.noonWait(w):find("24h",1,true))
    -- A long absence pays everything once at the first tick back.
    f.clean=300
    w.world=12*3600+5*86400
    assert(F.accrue(w,C,cfg)==300 and w.pending==8824 and f.clean==0)
    assert(f.noon>w.world and f.noon<=w.world+86400)
end)

test("The campaign tick releases clean fronts money into pending BuckMe at noon",function()
    local w=quietWorld(661)
    w.world=12*3600-1
    w.fronts.clean=4200
    S.update(w,1,0,0)
    assert(w.pending==4200 and w.fronts.clean==0 and w.fronts.banked==4200)
    assert(w.feed[1] and w.feed[1].who=="Fronts" and w.feed[1].text:find("4200",1,true))
    assert(S.valid(w))
end)

test("Campaign validation accepts the new fronts state and rejects corruption",function()
    local w=S.new(662)
    local b=bank(5000000)
    assert(F.buy(w,idOf("Onyx Salon"),b.call))
    w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    w.fronts.stock[1]=1234 w.fronts.cash=500 w.fronts.clean=99 w.fronts.noon=129600
    assert(S.valid(w))
    local snap=Mail.storage(w)
    assert(type(snap.fronts)=="table" and snap.fronts.owned[idOf("Onyx Salon")] and snap.fronts.stock[1]==1234)
    local function bad(field,value)
        local old=w.fronts[field]
        w.fronts[field]=value
        local ok=S.valid(w)
        w.fronts[field]=old
        assert(not ok,field.." corruption accepted")
    end
    bad("cash",-1) bad("clean",0/0) bad("at",-5) bad("noon",-1) bad("stock",{[999]=10}) bad("stock",{[1]=-1})
    bad("stock",{[1]=10.5}) bad("stock",{[1]=F.cashCap+1}) bad("stock","x") bad("owned",{[999]=true}) bad("owned",{[1]="yes"}) bad("owned",nil)
    w.fronts=nil assert(S.valid(w))
end)

local function dummyS()
    local s={said={}}
    function s.say(w,who,text) table.insert(s.said,{who=who,text=text}) end
    return s
end

test("Market purchase and portfolio sale need two presses, save once each and cycle three pages",function()
    local w=S.new(663)
    local S2=dummyS()
    local b=bank(2000000)
    local ui={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    local function input(dx,dy,enter) F.input(ui,w,S2,C,{},dx,dy,enter or false,save,b.call) end
    assert(ui.fronts==nil)
    input(0,0,false)
    assert(ui.fronts.mode==2 and ui.fronts.at==1)
    local first=idOf("Nifty Threads Island Wear")
    ui.fronts.at=assert(table.find(F.rows(w,C,2),first))
    input(0,0,true)
    assert(ui.fronts.confirm==first and not w.fronts.owned[first] and b.balance==2000000 and saves==0)
    input(0,0,true)
    assert(w.fronts.owned[first] and ui.fronts.confirm==nil and ui.fronts.msg:find("Bought",1,true) and saves==1)
    assert(b.balance==2000000-135000 and #S2.said==1 and S2.said[1].who=="Fronts")
    input(0,0,true)
    assert(not ui.fronts.confirm and ui.fronts.msg:find("already own",1,true) and saves==1)
    -- Fronts tab: Right cycles Market -> Dirty cash -> Portfolio; Left goes back.
    input(1,0,false)
    assert(ui.fronts.mode==3 and ui.fronts.at==1)
    input(0,0,true)
    assert(not ui.fronts.confirm and not ui.fronts.msg,"Enter does nothing on Dirty cash")
    input(1,0,false)
    assert(ui.fronts.mode==1 and ui.fronts.at==1)
    input(-1,0,false)
    assert(ui.fronts.mode==3)
    input(-1,0,false)
    assert(ui.fronts.mode==2)
    input(-1,0,false)
    assert(ui.fronts.mode==1 and ui.fronts.at==1)
    input(0,0,true)
    assert(ui.fronts.manage==first and ui.fronts.choice==1 and ui.fronts.confirm==nil)
    input(0,0,true)
    assert(not w.fronts.owned[first] and ui.fronts.manage==nil and w.fronts.clean==0 and saves==2 and #S2.said==2)
    assert(b.balance==2000000-135000+67500,"sale proceeds were not credited directly")
    assert(#F.rows(w,C,1)==0 and ui.fronts.at==1)
    -- Backspace cancels a pending confirmation or receipt before leaving the tab.
    local shop=idOf("Suburban")
    input(1,0,false)
    assert(ui.fronts.mode==2)
    ui.fronts.at=1
    for _=1,#F.rows(w,C,2) do
        if F.rows(w,C,2)[ui.fronts.at]==shop then break end
        input(0,1,false)
    end
    assert(F.rows(w,C,2)[ui.fronts.at]==shop)
    input(0,0,true)
    assert(ui.fronts.confirm==shop)
    assert(F.back(ui)==true and ui.fronts.confirm==nil)
    assert(F.back(ui)==true and ui.tabs==true)
    assert(F.back(ui)==false)
    assert(S.valid(w))
end)

test("Insufficient funds and unavailable storage keep the purchase open with a clear message",function()
    local w=S.new(664)
    local S2=dummyS()
    local b=bank(1000)
    local ui={tabs=false}
    local function input(enter) F.input(ui,w,S2,C,{},0,0,enter,function() return true end,b.call) end
    input(false) input(true) input(true)
    assert(ui.fronts.msg:find("Not enough money",1,true) and not next(w.fronts.owned))
    assert(b.balance==1000 and #S2.said==0)
    local w2=S.new(665)
    local b2=bank(2000000)
    local ui2={tabs=false}
    local rt={noSave=true}
    local function input2(enter) F.input(ui2,w2,S2,C,rt,0,0,enter,function() return true end,b2.call) end
    input2(false) input2(true) input2(true)
    assert(ui2.fronts.msg:find("Storage unavailable",1,true) and not next(w2.fronts.owned))
    assert(b2.balance==2000000 and #S2.said==0)
end)

local function render(v,ui)
    local out={}
    local function rec(s) table.insert(out,s) end
    local function label(s,...) rec(s) end
    local function paragraph(s,...) rec(s) end
    local function face(n,b) return tostring(n)..(b and "b" or "") end
    local function width(s) return #s*10 end
    local noop=function() end
    local function listRow(i,sel) return i==sel end
    local colors={Crew={.3,.87,.7}}
    F.draw(v.business,noop,noop,noop,label,paragraph,face,face,colors,noop,noop,noop,noop,noop,noop,noop,noop,listRow,width,ui.tabs or false)
    return table.concat(out,"\n")
end

test("Menu view and draw render market, portfolio, confirmation, receipt and dirty cash pages",function()
    local w=S.new(666)
    w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    w.fronts.stock[1]=1234
    local S2=dummyS()
    local b=bank(2000000)
    local ui={tabs=false}
    local rt={x=0,y=0,frontBank=2000000}
    local v={tabs=false}
    F.input(ui,w,S2,C,rt,0,0,false,function() return true end,b.call)
    ui.fronts.at=assert(table.find(F.rows(w,C,2),idOf("Nifty Threads Island Wear")))
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business and v.business.mode==2 and v.business.sel==idOf("Nifty Threads Island Wear"))
    assert(v.primary=="Buy" and v.nav=="Business" and v.back=="Tabs")
    local text=render(v,ui)
    for _,needle in ipairs({"FRONTS","Dirty money","Laundering speed","Clean due at noon","Nifty Threads Island Wear","Thrift store","Key Lento","$135,000","3% of dirty stock / cycle","20%","Dirty receipts / cycle","None","Next noon BuckMe credit","Bank  $2,000,000","$1,234"}) do
        assert(text:find(needle,1,true),needle.." missing from market view")
    end
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Confirm" and v.back=="Cancel")
    text=render(v,ui)
    assert(text:find("Press Enter again to confirm",1,true))
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business.owned==1 and v.business.rate==3 and v.business.selOwned)
    text=render(v,ui)
    assert(text:find("Bought Nifty Threads Island Wear",1,true))
    -- Portfolio page for the owned thrift store.
    F.input(ui,w,S2,C,rt,-1,0,false,function() return true end,b.call)
    assert(ui.fronts.mode==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business.mode==1 and v.primary=="Manage")
    text=render(v,ui)
    for _,needle in ipairs({"Your portfolio","Owned","Choose Manage to sell, hire guards","3% of dirty stock / cycle","Laundering fee","Guards / security / theft","25%","Defense rating","Daily upkeep","$67 / day"}) do
        assert(text:find(needle,1,true),needle.." missing from portfolio view")
    end
    -- Enter opens the per-front action menu; Backspace cancels it.
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    assert(ui.fronts.manage==idOf("Nifty Threads Island Wear") and ui.fronts.choice==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Choose" and v.nav=="Action" and v.back=="Cancel")
    text=render(v,ui)
    for _,needle in ipairs({"> Sell  for $67,500 paid to bank now","Hire guard  $5,000 + $150/day","Install Alarm system  $8,000 + $35/day"}) do
        assert(text:find(needle,1,true),needle.." missing from action menu")
    end
    assert(F.back(ui)==true and ui.fronts.manage==nil)
    -- Dirty cash page: one owned base with $1,234 of $4,750 dirty stock.
    F.input(ui,w,S2,C,rt,1,0,false,function() return true end,b.call)
    F.input(ui,w,S2,C,rt,1,0,false,function() return true end,b.call)
    assert(ui.fronts.mode==3 and ui.fronts.at==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business.mode==3 and v.business.selBase==1 and v.business.selStock==1234 and v.business.selCap==4750)
    assert(v.primary==nil and v.nav=="Base")
    text=render(v,ui)
    for _,needle in ipairs({"Dirty money","Dirty reservoir","Dirty stock at this base","$1,234","Dirty ceiling for this base","$4,750","Room left before overflow","$3,516","Base rate (size reference)","$95 / cycle","Fill level","25%","Once the ceiling is reached, extra income is lost"}) do
        assert(text:find(needle,1,true),needle.." missing from dirty cash view")
    end
    assert(text:find("Casa Guardia",1,true))
    -- Empty portfolio still shows the sale receipt.
    local w2=S.new(667)
    local ui2={tabs=false,fronts={mode=1,at=1}}
    local v2={tabs=false}
    ui2.fronts.msg="Sold Nifty Threads Island Wear for $67,500. Proceeds join the next noon BuckMe credit." ui2.fronts.good=true
    F.view(v2,ui2,w2,S2,C,rt,cfg)
    local t2=render(v2,ui2)
    assert(t2:find("No businesses owned yet",1,true) and t2:find("Sold Nifty Threads Island Wear",1,true))
    -- Selected strip club shows dirty receipts; the bank only launders.
    local ui3={tabs=false,fronts={mode=2,at=table.find(F.rows(w2,C,2),idOf("Delights Cabaret"))}}
    local v3={tabs=false}
    F.view(v3,ui3,w2,S2,C,rt,cfg)
    local t3=render(v3,ui3)
    for _,needle in ipairs({"Delights Cabaret","Strip club","20% of dirty stock / cycle","16%","+$360","Clean profit / cycle","+$108"}) do
        assert(t3:find(needle,1,true),needle.." missing from strip club view")
    end
    ui3.fronts.at=table.find(F.rows(w2,C,2),idOf("Gibson Brothers Bank"))
    F.view(v3,ui3,w2,S2,C,rt,cfg)
    local t4=render(v3,ui3)
    for _,needle in ipairs({"Gibson Brothers Bank","Private bank","35% of dirty stock / cycle","6%","Clean profit / cycle","+$240","$1,200,000"}) do
        assert(t4:find(needle,1,true),needle.." missing from bank view")
    end
end)

test("Rival gangs receive a slow daily trickle and front income even with no bases",function()
    local w=quietWorld(700)
    local f=w.fronts
    for _,family in ipairs(C.rivals) do assert(f.gangFunds[family]==F.startFunds) end
    local poor=C.rivals[2]
    f.gangFunds[poor]=0
    for _,b in ipairs(w.bases) do if b.owner==poor then b.owner="Independent" end end
    local events={}
    F.daily(w,C,f,12*3600,events)
    assert(f.gangFunds[poor]==F.trickle,"an asset-less clan must still receive its trickle")
    assert(next(f.estate)==nil,"no gang can afford a front on day one")
    -- With a front, the same clan earns its daily dividend on top of the trickle.
    local shop=idOf("Nifty Threads Island Wear")
    f.estate[shop]=poor
    f.gangFunds[poor]=0
    events={}
    F.daily(w,C,f,129600,events)
    assert(f.gangFunds[poor]==F.trickle+math.floor(135000/300))
end)

test("An eradicated clan saves up, buys a small front and keeps growing",function()
    local w=quietWorld(701)
    local f=w.fronts
    local poor=C.rivals[2]
    for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
    for _,b in ipairs(w.bases) do if b.owner==poor then b.owner="Independent" end end
    local shop=F.rows(w,C,2)[1]
    local price=F.catalog[shop][7]
    local name=F.catalog[shop][1]
    f.gangFunds[poor]=price-F.trickle
    local events={}
    F.daily(w,C,f,43200,events)
    assert(f.estate[shop]==poor,"the asset-less clan with enough savings should buy the cheapest front")
    assert(f.gangFunds[poor]==0)
    assert(events[1] and events[1].text:find("bought "..name,1,true),events[1] and events[1].text)
    -- Next day it still has no bases, but the trickle and the front dividend arrive again.
    f.gangFunds[poor]=0
    events={}
    F.daily(w,C,f,129600,events)
    assert(f.gangFunds[poor]==F.trickle+math.floor(price/300))
    assert(f.estate[shop]==poor)
end)

test("AI gangs attack each other but never erase a clan's last asset",function()
    local w=quietWorld(702)
    local f=w.fronts
    local poor=C.rivals[2]
    for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
    for _,b in ipairs(w.bases) do if b.owner==poor then b.owner="Independent" end end
    local shop=idOf("Nifty Threads Island Wear")
    f.estate[shop]=poor
    -- rng 20 makes the first daily roll 21: the gang-versus-gang branch.
    f.rng=20
    local events={}
    F.daily(w,C,f,43200,events)
    assert(f.estate[shop]==poor,"the only front of a baseless clan must be protected from AI")
    for _,e in ipairs(events) do assert(not e.text:find("took Nifty Threads",1,true)) end
    -- Give the clan one base as well: the front is no longer its last asset and can fall.
    w.bases[1].owner=poor
    f.rng=20
    events={}
    F.daily(w,C,f,129600,events)
    assert(f.estate[shop] and f.estate[shop]~=poor,"another gang should take the front once the clan has two assets")
    local took=false
    for _,e in ipairs(events) do if e.text:find("took Nifty Threads Island Wear from",1,true) then took=true end end
    assert(took,"the takeover should be reported in the campaign feed")
end)

test("A rival attack steals a quarter of the dirty stock and locks the front for one game day",function()
    local w=quietWorld(703)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    f.owned[shop]=true
    w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    f.stock[1]=1000
    f.cash=400
    for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
    f.rng=10 -- first pick(100) is 11: attack on a player front
    local now=43200
    local events={}
    F.daily(w,C,f,now,events)
    local atk=assert(f.attacks[shop],"the player front should be attacked")
    assert(atk.deadline==now+86400 and atk.stolen==350,"partial theft or deadline wrong")
    assert(f.stock[1]==750 and f.cash==300)
    assert(events[1] and events[1].text:find("are attacking Nifty Threads Island Wear",1,true),events[1] and events[1].text)
    assert(events[1].text:find("$350",1,true) and events[1].signal=="War")
    local count=0
    for _ in pairs(f.attacks) do count+=1 end
    assert(count==1,"only one attack may happen per day")
    -- An attacked front stops laundering and its club receipts stop too.
    local w2=S.new(704)
    local f2=w2.fronts
    local club=idOf("Delights Cabaret")
    f2.owned[club]=true
    w2.bases[1].owner=C.player w2.bases[1].vacantUntil=nil w2.bases[1].tasks=nil
    f2.stock[1]=1000
    f2.attacks[club]={gang=C.rivals[2],deadline=999999,stolen=0}
    w2.t=cfg.payEvery
    F.accrue(w2,C,cfg)
    assert(f2.stock[1]==1000 and f2.cash==0 and f2.clean==0 and f2.laundered==0)
end)

test("Security cuts the stolen share in fixed steps and the attack reports it",function()
    local shop=idOf("Nifty Threads Island Wear")
    local expected={[1]={share=.20,stolen=280,stock=800,cash=320},
                    [2]={share=.15,stolen=210,stock=850,cash=340},
                    [3]={share=.10,stolen=140,stock=900,cash=360}}
    for level=1,3 do
        local w=quietWorld(720+level)
        local f=w.fronts
        f.owned[shop]=true
        f.up[shop]={g=0,s=level}
        w.bases[1].owner=C.player w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
        f.stock[1]=1000 f.cash=400
        for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
        f.rng=10 -- first pick(100) is 11: attack on the player's only front
        local events={}
        F.daily(w,C,f,43200,events)
        local atk=assert(f.attacks[shop])
        local e=expected[level]
        assert(F.theftShareAt(w,shop,f)==e.share)
        assert(atk.stolen==e.stolen,"security level "..level.." should steal "..e.stolen)
        assert(f.stock[1]==e.stock and f.cash==e.cash)
        assert(events[1].text:find("Security limited the loss to "..math.floor(e.share*100+.5).."% of dirty cash.",1,true),events[1].text)
    end
    -- Unupgraded fronts keep the historical 25% theft.
    local w=quietWorld(724)
    local f=w.fronts
    f.owned[shop]=true
    assert(F.theftShareAt(w,shop,f)==.25)
end)

test("Security prices and upkeep are fixed, cumulative and independent of the front price",function()
    local thrift=idOf("Nifty Threads Island Wear")
    local bankId=idOf("Gibson Brothers Bank")
    for _,id in ipairs({thrift,bankId}) do
        assert(F.securityCost(id,0)==8000 and F.securityCost(id,1)==18000 and F.securityCost(id,2)==35000)
        assert(F.securityCost(id,3)==nil)
        for level=1,3 do assert(F.securityNames[level] and type(F.securityNames[level])=="string") end
    end
    assert(F.securityCosts[1]==8000 and F.securityCosts[2]==18000 and F.securityCosts[3]==35000)
    assert(F.securityUpkeep[1]==35 and F.securityUpkeep[2]==70 and F.securityUpkeep[3]==130)
    assert(F.securityTheft[1]==.20 and F.securityTheft[2]==.15 and F.securityTheft[3]==.10)
    -- Thrift base upkeep is $67/day; the bank's is $600/day. Security adds the same fixed upkeep to both.
    assert(F.upkeepOf(thrift,0,0)==67 and F.upkeepOf(thrift,0,1)==102 and F.upkeepOf(thrift,0,2)==137 and F.upkeepOf(thrift,0,3)==197)
    assert(F.upkeepOf(bankId,0,0)==600 and F.upkeepOf(bankId,0,1)==635 and F.upkeepOf(bankId,0,2)==670 and F.upkeepOf(bankId,0,3)==730)
    -- Guards keep their own flat price and wage.
    assert(F.guardCost==5000 and F.guardWage==150)
    assert(F.upkeepOf(bankId,3,3)==600+450+130)
end)

test("Defending an attacked front succeeds with enough guards and fails only once otherwise",function()
    local w=quietWorld(705)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    local gang=C.rivals[2]
    f.owned[shop]=true
    f.up[shop]={g=1,s=0} -- base defense 1 + 2 per guard = 3
    f.attacks[shop]={gang=gang,deadline=100000,stolen=400}
    f.cash=100
    local ok,msg,detail=F.defend(w,C,shop)
    assert(ok and msg:find("Defended Nifty Threads Island Wear",1,true),msg)
    assert(f.attacks[shop]==nil and f.cash==100+200)
    assert(detail and detail.gang==gang and detail.defense==3 and detail.recovered==200 and detail.stolen==400)
    -- Without upgrades, the same gang's strength 3 beats the shop's base defense 1.
    local w2=quietWorld(706)
    local f2=w2.fronts
    local shoe=idOf("Callus - Decor District")
    f2.owned[shoe]=true
    f2.attacks[shoe]={gang=gang,deadline=100000,stolen=400}
    local detail2
    ok,msg,detail2=F.defend(w2,C,shoe)
    assert(not ok and msg:find("Defense failed",1,true),msg)
    assert(f2.attacks[shoe] and f2.attacks[shoe].tried==true)
    assert(detail2 and detail2.gang==gang and detail2.tried==true)
    local second,why,detail3=F.defend(w2,C,shoe)
    assert(not second and why:find("already intervened",1,true))
    assert(detail3 and detail3.tried==true)
end)

test("A defended front returns a structured outcome to the runtime",function()
    local w=quietWorld(7051)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    local gang=C.rivals[2]
    f.owned[shop]=true
    f.up[shop]={g=1,s=0}
    f.attacks[shop]={gang=gang,deadline=100000,stolen=400}
    local S2=dummyS()
    local saves=0
    local ui={tab=8,fronts={mode=1,at=1,manage=shop,choice=1}}
    local out=F.input(ui,w,S2,C,{},0,0,true,function() saves+=1 return true end,nil)
    assert(type(out)=="table" and out.action=="Defend" and out.id==shop and out.ok==true)
    assert(out.detail and out.detail.gang==gang and out.detail.defense==3 and out.detail.recovered==200)
    assert(f.attacks[shop]==nil and saves==1 and ui.fronts.msg:find("Defended",1,true))
    -- Non-defence actions keep their old return value.
    local ui2={tab=8,fronts={mode=1,at=1,manage=shop,choice=1}}
    assert(F.input(ui2,w,S2,C,{},0,0,true,function() return true end,nil)==nil)
end)

test("An unanswered attack hands the front to the attacker at the deadline",function()
    local w=quietWorld(707)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    local gang=C.rivals[2]
    f.owned[shop]=true
    f.up[shop]={g=1,s=0}
    local deadline=12*3600+86400
    f.attacks[shop]={gang=gang,deadline=deadline,stolen=50}
    f.noon=deadline
    f.rng=1 -- quiet daily roll after the seizure
    w.world=deadline
    local events={}
    F.payNoon(w,C,f,deadline,events)
    assert(f.owned[shop]==nil and f.estate[shop]==gang and f.attacks[shop]==nil and f.up[shop]==nil)
    local seized=false
    for _,e in ipairs(events) do if e.text:find("seized Nifty Threads Island Wear",1,true) then seized=true end end
    assert(seized)
end)

test("Guards, security, daily upkeep and unpaid arrears change speed and defense",function()
    local w=quietWorld(708)
    local f=w.fronts
    local b=bank(500000)
    local shop=idOf("Nifty Threads Island Wear")
    assert(F.buy(w,shop,b.call))
    assert(F.defense(w,shop)==1)
    for n=1,3 do
        assert(F.hireGuard(w,C,shop,b.call))
        assert(select(1,F.levels(w,shop))==n)
    end
    local before=b.balance
    local ok,msg=F.hireGuard(w,C,shop,b.call)
    assert(not ok and msg:find("maximum",1,true) and b.balance==before)
    assert(F.defense(w,shop)==1+3*2)
    local beforeSecurity=b.balance
    local installed,securityMsg=F.buySecurity(w,C,shop,b.call) -- $8,000, fixed price
    assert(installed and b.balance==beforeSecurity-8000)
    assert(securityMsg:find("Alarm system",1,true) and securityMsg:find("theft limited to 20%",1,true) and securityMsg:find("$35/day",1,true))
    assert(F.buySecurity(w,C,shop,b.call)) -- $18,000
    assert(F.buySecurity(w,C,shop,b.call)) -- $35,000
    assert(b.balance==beforeSecurity-8000-18000-35000)
    local s1,s2=F.levels(w,shop)
    assert(s1==3 and s2==3)
    assert(F.theftShareAt(w,shop,f)==.10)
    ok,msg=F.buySecurity(w,C,shop,b.call)
    assert(not ok and msg:find("maximum",1,true))
    assert(F.defense(w,shop)==1+6+3)
    local upkeep=F.upkeepOf(shop,3,3)
    assert(upkeep==67+3*150+130 and F.upkeep(w,C)==upkeep)
    -- Noon pays upkeep from clean due first, then pending, then credits the rest.
    f.clean=5000 w.pending=1000 f.noon=12*3600 w.world=12*3600
    local paid=F.payNoon(w,C,f,12*3600,{})
    assert(paid==5000-upkeep and w.pending==1000+5000-upkeep and f.clean==0 and f.arrears==0)
    -- When both clean due and pending are too small, the shortfall becomes arrears.
    local w2=quietWorld(709)
    local f2=w2.fronts
    f2.owned[shop]=true
    f2.clean=20 w2.pending=10 f2.noon=12*3600 w2.world=12*3600
    local events={}
    F.payNoon(w2,C,f2,12*3600,events)
    assert(f2.arrears==67-30 and w2.pending==0 and f2.clean==0)
    local warned=false
    for _,e in ipairs(events) do if e.text:find("Upkeep unpaid",1,true) then warned=true end end
    assert(warned)
    -- Arrears degrade the front: defense -1 and laundering at half speed.
    local salon=idOf("Bellissima Hair Salon")
    f2.owned[salon]=true
    w2.bases[1].owner=C.player w2.bases[1].vacantUntil=nil w2.bases[1].tasks=nil
    f2.stock[1]=1000
    w2.t=cfg.payEvery
    F.accrue(w2,C,cfg)
    -- Owned shop (3% at 20%) + salon (4% at 22%) = 7% halved to 3.5%; weighted fee 148/7.
    -- $28 laundering net + $27 clean profit (thrift) + $42 (salon) = $97.
    assert(f2.stock[1]==965 and f2.laundered==35 and f2.fees==7 and f2.clean==28+27+42)
end)

test("The player can attack rival fronts when strong enough and pays the operation cost",function()
    local w=quietWorld(710)
    local f=w.fronts
    local b=bank(500000)
    local shop=idOf("Callus - Decor District")
    f.estate[shop]="M7"
    assert(F.gangDefense(shop)==1 and F.playerForce(w,C)==2)
    assert(F.attackCost(shop)==11000)
    local ok,msg=F.attackGang(w,C,shop,b.call)
    assert(ok and msg:find("Took Callus - Decor District from M7",1,true),msg)
    assert(f.estate[shop]==nil and f.owned[shop]==true and b.balance==489000)
    assert(F.relation(w,"M7",C.player)==-40)
    -- A rival-owned front cannot be bought normally.
    local other=idOf("WHS - Downtown")
    f.estate[other]="S4S"
    local bought,why=F.buy(w,other,b.call)
    assert(not bought and why:find("belongs to S4S",1,true))
    -- The private bank is too well defended early on, and a failed check is free.
    local bankId=idOf("Gibson Brothers Bank")
    f.estate[bankId]="Guardia"
    local before=b.balance
    ok,msg=F.attackGang(w,C,bankId,b.call)
    assert(not ok and msg:find("not strong enough",1,true) and b.balance==before and f.estate[bankId]=="Guardia")
    -- Twelve owned bases and reputation 8 give force 7, enough for the bank's defense 7.
    for i=1,12 do w.bases[i].owner=C.player w.bases[i].vacantUntil=nil w.bases[i].tasks=nil end
    w.rep=8
    assert(F.playerForce(w,C)==7 and F.gangDefense(bankId)==7)
    local fee=F.attackCost(bankId)
    assert(fee==29000)
    ok,msg=F.attackGang(w,C,bankId,b.call)
    assert(ok and f.owned[bankId]==true and f.estate[bankId]==nil and b.balance==before-fee)
end)

test("Protected automotive fronts can be bought and owned but are never attacked or taken over",function()
    local S2=dummyS()
    -- Achetable et conservable normalement par le joueur.
    local w=quietWorld(715)
    local f=w.fronts
    local b=bank(1000000)
    local protected=idOf("Rideout Customs")
    assert(F.available(protected) and not F.attackable(protected))
    local bought,why=F.buy(w,protected,b.call)
    assert(bought and f.owned[protected]==true and b.balance==1000000-F.frontPrice(protected),why)
    -- Le joueur ne peut pas attaquer un front protege detenu par un gang, meme avec la force suffisante.
    local w2=quietWorld(716)
    local f2=w2.fronts
    local b2=bank(500000)
    local rival=idOf("Whisler Motorsport")
    f2.estate[rival]="M7"
    for i=1,12 do w2.bases[i].owner=C.player w2.bases[i].vacantUntil=nil w2.bases[i].tasks=nil end
    w2.rep=8
    assert(F.playerForce(w2,C)>=F.gangDefense(rival))
    local before=b2.balance
    local ok,msg=F.attackGang(w2,C,rival,b2.call)
    assert(not ok and msg:find("not open to attack",1,true) and f2.estate[rival]=="M7" and not f2.owned[rival] and b2.balance==before)
    -- Meme refus pour les services automobiles proteges : Pay 'n' Spray, location, mod shops auto et moto.
    for _,name in ipairs({"Pay 'n' Spray - Stockyard","Stockyard Speedshop Rentals","Capri Classic","Two Wheel Fury Motorsports","Euroform Automotive","Rideout Customs"}) do
        local id=idOf(name)
        f2.estate[id]="S4S"
        local before2=b2.balance
        local ok2,why2=F.attackGang(w2,C,id,b2.call)
        assert(not ok2 and why2:find("not open to attack",1,true) and f2.estate[id]=="S4S" and not f2.owned[id] and b2.balance==before2,name.." must refuse the attack")
        f2.estate[id]=nil
    end
    -- Les lavages automatiques restent attaquables normalement.
    local wash=idOf("RON Car Wash - Bayside")
    f2.estate[wash]="S4S"
    local okWash,msgWash=F.attackGang(w2,C,wash,b2.call)
    assert(okWash and f2.owned[wash]==true and f2.estate[wash]==nil and msgWash:find("Took RON Car Wash - Bayside",1,true),"a car wash must remain attackable")
    -- L'interface refuse la confirmation d'attaque et affiche le statut protege.
    local ui={tabs=false}
    local rt={x=0,y=0,frontBank=500000}
    local v={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    F.input(ui,w2,S2,C,rt,0,0,false,save,b2.call)
    ui.fronts.mode=2
    ui.fronts.at=table.find(F.rows(w2,C,2),rival)
    F.view(v,ui,w2,S2,C,rt,cfg)
    assert(v.business.selEstate=="M7" and v.business.selAttackable==false and v.business.canAttack==false)
    local text=render(v,ui)
    for _,needle in ipairs({"Rival: M7","Not open to attack","cannot be taken over"}) do
        assert(text:find(needle,1,true),needle.." missing from protected front view")
    end
    F.input(ui,w2,S2,C,rt,0,0,true,save,b2.call)
    F.view(v,ui,w2,S2,C,rt,cfg)
    assert(v.business.confirm==nil and v.business.msg and v.business.msg:find("not open to attack",1,true))
    assert(f2.estate[rival]=="M7" and not f2.owned[rival] and saves==0)
    -- Les gangs n'attaquent pas un front protege possede par le joueur.
    local w3=quietWorld(718)
    local f3=w3.fronts
    local own=idOf("One Eyed Willie")
    local pay=idOf("Pay 'n' Spray - Stockyard")
    f3.owned[own]=true f3.owned[pay]=true
    w3.bases[1].owner=C.player w3.bases[1].vacantUntil=nil w3.bases[1].tasks=nil
    f3.stock[1]=1000
    f3.cash=400
    for _,family in ipairs(C.rivals) do f3.gangFunds[family]=0 end
    f3.rng=10 -- premier tirage a 11 : branche attaque d'un front du joueur
    F.daily(w3,C,f3,43200,{})
    assert(next(f3.attacks)==nil and f3.stock[1]==1000 and f3.cash==400,"a protected player front must not be attacked")
    -- Les gangs ne se prennent pas non plus les fronts proteges entre eux.
    local w4=quietWorld(719)
    local f4=w4.fronts
    for _,family in ipairs(C.rivals) do f4.gangFunds[family]=0 end
    local poor=C.rivals[2]
    local a=idOf("Ledford Motorcycle Workshop")
    local c=idOf("One Eyed Willie")
    local pay=idOf("Pay 'n' Spray - Stockyard")
    local rent=idOf("Stockyard Speedshop Rentals")
    f4.estate[a]=poor f4.estate[c]=poor f4.estate[pay]=poor f4.estate[rent]=poor
    w4.bases[1].owner=poor
    f4.rng=20 -- premier tirage a 21 : branche gangs contre gangs
    local events={}
    F.daily(w4,C,f4,43200,events)
    assert(f4.estate[a]==poor and f4.estate[c]==poor and f4.estate[pay]==poor and f4.estate[rent]==poor,"protected automotive fronts must never change owner through an AI takeover")
    for _,e in ipairs(events) do assert(not e.text:find("took ",1,true)) end
end)

test("Campaign validation covers gang estates, attacks, upgrades and funds",function()
    local w=S.new(711)
    local f=w.fronts
    f.owned[6]=true
    f.up[6]={g=1,s=2}
    f.attacks[6]={gang="M7",deadline=123456,stolen=5}
    f.estate[9]="M7"
    f.gangFunds.M7=500
    assert(S.valid(w))
    local function bad(field,value)
        local old=f[field]
        f[field]=value
        local ok=S.valid(w)
        f[field]=old
        assert(not ok,field.." corruption accepted")
    end
    bad("estate",{[6]="M7"}) -- same front owned by player and gang
    bad("estate",{[9]="Nobody"})
    bad("up",{[6]={g=4,s=0}})
    bad("up",{[9]={g=1,s=0}}) -- upgrade on a front not owned by the player
    bad("attacks",{[6]={gang="M7",deadline=-1,stolen=0}})
    bad("attacks",{[9]={gang="M7",deadline=1,stolen=0}})
    bad("gangFunds",{M7=-1})
    bad("arrears",-1)
end)

test("An AI takeover cannot remove a clan's last base, but the player still can",function()
    local w=S.new(714)
    local old=C.rivals[1]
    local kept=false
    for _,b in ipairs(w.bases) do
        if b.owner==old then
            if not kept then kept=true else b.owner="Independent" end
        end
    end
    assert(#S.land(w,old)==1)
    assert(F.protect(w,C,S,old,C.rivals[2],cfg)==false,"AI must not erase a clan's last base")
    assert(F.protect(w,C,S,old,C.player,cfg)==true,"the player may take the last base")
    assert(F.protect(w,C,S,C.player,C.rivals[2],cfg)==true,"the player's own last base is not protected")
    local legacy=table.clone(cfg) legacy.fronts=false
    assert(F.protect(w,C,S,old,C.rivals[2],legacy)==true,"legacy test economy keeps its old behaviour")
end)

test("Menu renders rival fronts, attack confirmation and the attacked-front action menu",function()
    local w=quietWorld(712)
    local f=w.fronts
    local S2=dummyS()
    local b=bank(500000)
    local ui={tabs=false}
    local rt={x=0,y=0,frontBank=500000}
    local v={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    local shop=idOf("Callus - Decor District")
    f.estate[shop]="M7"
    F.input(ui,w,S2,C,rt,0,0,false,save,b.call)
    ui.fronts.at=table.find(F.rows(w,C,2),shop)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business.selEstate=="M7" and v.primary=="Attack" and v.business.canAttack)
    local text=render(v,ui)
    for _,needle in ipairs({"Rival: M7","Attack cost","$11,000","Their defense","Your crew force","Ready to attack","Rival-owned / M7"}) do
        assert(text:find(needle,1,true),needle.." missing from rival front view")
    end
    F.input(ui,w,S2,C,rt,0,0,true,save,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Confirm")
    text=render(v,ui)
    assert(text:find("Attack Callus - Decor District (M7) for $11,000? Press Enter again to confirm.",1,true))
    F.input(ui,w,S2,C,rt,0,0,true,save,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(f.owned[shop] and b.balance==489000 and saves==1)
    text=render(v,ui)
    assert(text:find("Took Callus - Decor District from M7",1,true))
    -- Attacked player front: amber status, Manage action and Defend first in the menu.
    local w2=quietWorld(713)
    local f2=w2.fronts
    local thrift=idOf("Nifty Threads Island Wear")
    f2.owned[thrift]=true
    w2.world=43200
    f2.attacks[thrift]={gang="M7",deadline=43200+86400,stolen=350}
    local ui2={tabs=false,fronts={mode=1,at=1}}
    local v2={tabs=false}
    local rt2={x=0,y=0,frontBank=500000}
    F.view(v2,ui2,w2,S2,C,rt2,cfg)
    assert(v2.primary=="Manage")
    text=render(v2,ui2)
    for _,needle in ipairs({"ATTACKED","Deadline in 24h 00m","under attack and cannot launder"}) do
        assert(text:find(needle,1,true),needle.." missing from attacked view")
    end
    F.input(ui2,w2,S2,C,rt2,0,0,true,save,b.call)
    F.view(v2,ui2,w2,S2,C,rt2,cfg)
    assert(ui2.fronts.manage==thrift and ui2.fronts.choice==1 and v2.primary=="Choose")
    text=render(v2,ui2)
    for _,needle in ipairs({"> Defend  (1 vs gang 3)","Sell  for $67,500 paid to bank now","Hire guard"}) do
        assert(text:find(needle,1,true),needle.." missing from attacked action menu")
    end
end)

test("Nearby front HUD cards show ownership, upgrades, defense, speed, fee and upkeep",function()
    local w=quietWorld(715)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    local p=F.catalog[shop]
    local rt={x=p[4]+3,y=p[5]-4,z=p[6]}
    -- Owned, operating.
    f.owned[shop]=true
    f.up[shop]={g=1,s=2}
    local info=F.card(w,C,rt)
    assert(info and info.title=="Nifty Threads Island Wear" and info.id==C.player and info.action=="Your front")
    assert(info.status=="Operating" and not info.urgent)
    assert(info.frontStats[1][1]=="Guards 1/3" and info.frontStats[1][2]=="Security 2/3")
    assert(info.frontStats[2][1]=="Defense "..F.defense(w,shop))
    assert(info.frontStats[2][2]=="Upkeep "..F.money(F.upkeepOf(shop,1,2)).."/day")
    assert(info.frontStats[3][1]=="Speed 3% / cycle" and info.frontStats[3][2]=="Fee 20%")
    -- Native Focus prompts take over the lower-right corner; keep the lift
    -- on the hidden card so notices still stack above the prompts.
    rt.focusHud=true
    local hidden=F.card(w,C,rt)
    assert(hidden.hidden and hidden.lift==80)
    rt.focusHud=false
    assert(not F.card(w,C,rt).hidden)
    -- Owned, under attack.
    w.world=43200
    f.attacks[shop]={gang="M7",deadline=43200+86400,stolen=100}
    info=F.card(w,C,rt)
    assert(info.action=="ATTACKED" and info.urgent and info.owner=="M7")
    assert(info.status=="Under attack - 24h 00m",info.status)
    assert(info.frontStats[2][1]=="Defense "..F.defense(w,shop))
    -- Owned with unpaid upkeep.
    f.attacks[shop]=nil
    f.arrears=50
    info=F.card(w,C,rt)
    assert(info.status=="Arrears - half speed" and info.frontStats[2][1]=="Defense "..F.defense(w,shop))
    f.arrears=0
    -- Rival-owned.
    local shoe=idOf("Callus - Decor District")
    local q=F.catalog[shoe]
    f.estate[shoe]="M7"
    info=F.card(w,C,{x=q[4],y=q[5],z=q[6]})
    assert(info.id=="M7" and info.owner=="M7" and info.action=="Rival front")
    assert(info.frontStats[1][1]=="Defense "..F.gangDefense(shoe))
    assert(info.frontStats[1][2]=="Your force "..F.playerForce(w,C).."/"..F.gangDefense(shoe))
    assert(info.frontStats[3][1]=="Raid cost" and info.frontStats[3][2]==F.money(F.attackCost(shoe)))
    -- Unowned.
    local suburban=idOf("Suburban")
    local s=F.catalog[suburban]
    info=F.card(w,C,{x=s[4],y=s[5],z=s[6]})
    assert(info.id=="Independent" and info.owner=="For sale" and info.action=="For sale")
    assert(info.frontStats[1][1]=="Price $400,000" and info.frontStats[1][2]=="Defense 1")
    assert(info.frontStats[2][1]=="Speed 5% / cycle" and info.frontStats[2][2]=="Fee 18%")
    assert(info.frontStats[3][1]=="Dirty receipts" and info.frontStats[3][2]=="None")
    -- Too far away.
    assert(F.card(w,C,{x=0,y=0,z=0})==nil)
end)

test("Map pins cover owned, attacked and rival fronts, recoloured by ownership and rebuilt on change",function()
    local w=quietWorld(716)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    local shoe=idOf("Callus - Decor District")
    f.owned[shop]=true
    f.owned[idOf("Drip Drops")]=true
    f.estate[shoe]="M7"
    f.attacks[shop]={gang="M7",deadline=99999,stolen=0}
    local plain,withGarage,forSalePlain,forSaleGarage
    for id=1,#F.homes do
        local has=#F.homeGarages(id)>0
        if has and not withGarage then withGarage=id elseif not has and not plain then plain=id end
    end
    for id=1,#F.homes do
        if id~=plain and id~=withGarage then
            local has=#F.homeGarages(id)>0
            if has and not forSaleGarage then forSaleGarage=id elseif not has and not forSalePlain then forSalePlain=id end
        end
    end
    local rentedHome=forSaleGarage or forSalePlain
    local garageId,forSaleGarageId
    for id,g in ipairs(F.garages) do
        if g[8]==0 then
            if not garageId then garageId=id elseif not forSaleGarageId then forSaleGarageId=id end
        end
    end
    f.homes[plain]=true
    f.homes[withGarage]=true
    f.homes[rentedHome]=true f.rented[rentedHome]=true
    f.garages[garageId]=true
    local added,removed,labels,styles,scaled,shortRange,lastScale={},0,{},{} ,0,0,0
    local sprites,spriteCount={},0
    local labelTexts,nextTextHash={},1000
    local nextId=1
    local vise={
        native={call=function(name,sig,...)
            if name=="MAP::BLIP_ADD_FOR_COORDS" then
                local style,x,y,z=...
                local id=nextId
                nextId+=1
                table.insert(added,{id=id,style=style,x=x,y=y,z=z})
                return id
            elseif name=="MAP::_BLIP_SET_TEXT_BY_HASH" then
                local id,hash=...
                labels[id]=hash
            elseif name=="MAP::REMOVE_BLIP" then
                removed+=1
            elseif name=="MAP::SET_BLIP_SCALE" then
                scaled+=1
                local _,scale=...
                lastScale=scale
            elseif name=="MAP::SET_BLIP_AS_SHORT_RANGE" then
                shortRange+=1
            end
        end},
        gameui={text_key=function(text)
                nextTextHash+=1
                labelTexts[nextTextHash]=text
                return nextTextHash
            end,map={
            style_add=function(name,opts)
                local handle=501+#styles
                table.insert(styles,{name=name,color=opts.sprite_color,parent=opts.parent,h=handle,sprite=opts.sprite,size=opts.size})
                return handle
            end,
            sprite_add=function(name,opts)
                spriteCount+=1
                local id=700+spriteCount
                sprites[name]={id=id,opts=opts}
                return id
            end,
        }},
    }
    -- Textures are painted four rows per tick; let all seven finish on this world first.
    for _=1,160 do F.syncPins(w,C,vise) end
    assert(spriteCount==7,"all seven textures should finish painting across ticks")
    -- A fresh world table forces one clean rebuild with all cached icons ready.
    w=quietWorld(716) w.fronts=f w.t=1
    table.clear(added) table.clear(labels) removed=0 scaled=0 shortRange=0 lastScale=0
    for _=1,200 do F.syncPins(w,C,vise) end
    removed=0
    local standaloneGarages=0
    for _,g in ipairs(F.garages) do if g[8]==0 then standaloneGarages+=1 end end
    local propertyPins=#F.homes+standaloneGarages
    local totalPins=3+propertyPins
    assert(#added==totalPins,"three tracked fronts plus one tiny pin for each home and standalone garage")
    assert(#styles==10,"front styles plus five home icons and two garage icons")
    assert(spriteCount==7,"seven distinct custom sprites are registered once")
    local byStyle={}
    for _,s in ipairs(styles) do byStyle[s.name]=s end
    assert(byStyle.fronts_owned.color==0x5EF5C4 and byStyle.fronts_attacked.color==0xD52D41)
    assert(byStyle.fronts_rival.color==0xFF75BA)
    assert(byStyle.fronts_owned.parent==0xFA79D23F)
    for _,key in ipairs({"home_house_for_sale","home_house_owned","home_house_garage_for_sale",
        "home_house_garage_owned","home_rented","garage_for_sale","garage_owned"}) do
        local st=byStyle["living_v3_"..key]
        local sp=sprites["living_v2_pin_"..key]
        assert(st and sp,key.." should use its own versioned custom sprite")
        assert(st.sprite==sp.id and st.color==0xFFFFFF and st.size==0.5,"property styles use the smallest VISE map size")
    end
    local function art(key) return sprites["living_v2_pin_"..key].opts end
    assert(art("home_house_for_sale").ground==0x4ADE80 and art("home_house_for_sale").rim_color==0x4ADE80)
    assert(art("home_house_owned").ground==0x45C4FF and art("home_house_garage_for_sale").ground==0x4ADE80)
    assert(art("home_house_garage_owned").ground==0x45C4FF and art("home_rented").ground==0xFFB347)
    assert(art("garage_for_sale").ground==0x4ADE80 and art("garage_owned").ground==0x45C4FF)
    assert(art("home_house_for_sale").width==64 and art("home_house_for_sale").height==64)
    assert(#art("home_house_for_sale").rgba==64*64*4,"icons are smooth 64x64 RGBA textures, not upscaled 8x8 art")
    assert(#art("home_house_garage_for_sale").rgba==64*64*4 and #art("home_rented").rgba==64*64*4)
    assert(art("home_house_for_sale").rgba~=art("home_house_garage_for_sale").rgba,"house and house-with-garage silhouettes differ")
    assert(art("garage_for_sale").rgba~=art("home_house_for_sale").rgba,"garage and house silhouettes differ")
    assert(art("home_rented").rgba~=art("home_house_garage_for_sale").rgba,"rented homes use a key silhouette")
    -- The attacked shop and rival shoe use their dedicated style; others use available.
    local function pin(id)
        for i=#added,1,-1 do
            local a=added[i]
            if a.x==F.catalog[id][4] and a.y==F.catalog[id][5] then return a end
        end
    end
    assert(pin(shop).style==502 and pin(shoe).style==503 and pin(idOf("Drip Drops")).style==501)
    local function homePin(id)
        local h=F.homes[id]
        for i=#added,1,-1 do
            local a=added[i]
            if a.x==h[4] and a.y==h[5] and a.z==h[6] then return a end
        end
    end
    assert(homePin(plain).style==byStyle.living_v3_home_house_owned.h,"owned vacant house without garage uses the blue house icon")
    assert(homePin(withGarage).style==byStyle.living_v3_home_house_garage_owned.h,"owned home with garage uses the blue house-plus-garage icon")
    assert(homePin(rentedHome).style==byStyle.living_v3_home_rented.h,"rented home uses the amber key icon")
    local unownedPlain,unownedGarage
    for id=1,#F.homes do
        if not f.homes[id] then
            local has=#F.homeGarages(id)>0
            if has and not unownedGarage then unownedGarage=id elseif not has and not unownedPlain then unownedPlain=id end
        end
    end
    assert(unownedPlain and homePin(unownedPlain).style==byStyle.living_v3_home_house_for_sale.h)
    assert(unownedGarage and homePin(unownedGarage).style==byStyle.living_v3_home_house_garage_for_sale.h)
    local function garagePin(id)
        local g=F.garages[id]
        for i=#added,1,-1 do
            local a=added[i]
            if a.x==g[3] and a.y==g[4] and a.z==g[5] then return a end
        end
    end
    assert(garagePin(garageId).style==byStyle.living_v3_garage_owned.h,"owned standalone garage uses the blue garage icon")
    assert(garagePin(forSaleGarageId).style==byStyle.living_v3_garage_for_sale.h,"unowned standalone garage uses the green garage icon")
    local labelCount=0
    for _ in pairs(labels) do labelCount+=1 end
    assert(labelCount==totalPins,"every pin should get a text label")
    -- Hover captions carry status, identity, price/rent, rooms and floor area.
    local function caption(pinInfo)
        local text=labelTexts[labels[pinInfo.id]]
        assert(type(text)=="string" and #text>0 and #text<=120 and not text:find("[%z\1-\31]"))
        return text
    end
    local hp=F.homes[unownedPlain]
    local text=caption(homePin(unownedPlain))
    assert(text=="FOR SALE - "..hp[1].." ("..hp[2].."). "..F.money(hp[7])..", rent "..F.money(F.homeRent(unownedPlain)).."/day. "..hp[8].." rooms, "..hp[9].." m2.",text)
    local hg=F.homes[withGarage]
    text=caption(homePin(withGarage))
    assert(text=="OWNED VACANT - "..hg[1].." ("..hg[2].." + garage). Rent "..F.money(F.homeRent(withGarage)).."/day. Value "..F.money(hg[7])..". "..hg[8].." rooms, "..hg[9].." m2.",text)
    local hr=F.homes[rentedHome]
    text=caption(homePin(rentedHome))
    assert(text=="RENTED - "..hr[1].." ("..hr[2].." + garage). "..F.money(F.homeRent(rentedHome)).."/day at noon. Value "..F.money(hr[7])..". "..hr[8].." rooms, "..hr[9].." m2.",text)
    local gg=F.garages[garageId]
    text=caption(garagePin(garageId))
    assert(text=="OWNED GARAGE - "..gg[1]..". 0 of "..gg[7].." "..(if gg[7]==1 then "space" else "spaces").." used. Value "..F.money(gg[6])..", resale "..F.money(math.floor(gg[6]*.5))..".",text)
    local gf=F.garages[forSaleGarageId]
    text=caption(garagePin(forSaleGarageId))
    assert(text=="GARAGE FOR SALE - "..gf[1]..". "..F.money(gf[6])..", resale "..F.money(math.floor(gf[6]*.5))..". "..gf[7].." "..(if gf[7]==1 then "space" else "spaces")..".",text)
    for _,text in pairs(labelTexts) do assert(#text<=120 and not text:find("[%z\1-\31]")) end
    assert(scaled==0 and shortRange==0,"property size is applied by VISE style_add, not ignored native blip calls")
    -- No rebuild when nothing changed (one-second throttle also passes).
    w.t=2
    local count=#added
    F.syncPins(w,C,vise)
    assert(#added==count and removed==0)
    -- Ownership change rebuilds all pins and removes the previous ones.
    f.attacks[shop]=nil
    w.t=4
    for _=1,200 do F.syncPins(w,C,vise) end
    assert(removed==totalPins and #added==totalPins*2)
    assert(pin(shop).style==501) -- now owned style
    -- Fallback when custom styles are unavailable: stock safehouse style still makes pins.
    local w2=quietWorld(717)
    w2.t=10
    w2.fronts.owned[idOf("Suburban")]=true
    local fallbackAdded=0
    local fallbackRemoved=0
    local vise2={native={call=function(name)
        if name=="MAP::BLIP_ADD_FOR_COORDS" then fallbackAdded+=1 return 900+fallbackAdded
        elseif name=="MAP::REMOVE_BLIP" then fallbackRemoved+=1 end
    end},
        gameui={map={style_add=function() error("no custom styles") end}}}
    for _=1,200 do F.syncPins(w2,C,vise2) end
    assert(fallbackAdded==1+#F.homes+standaloneGarages)
    assert(fallbackRemoved==totalPins,"switching campaign world must remove the previous campaign's pins")
end)

test("The existing HUD card widget renders the two rows of front statistics",function()
    local w=quietWorld(718)
    local f=w.fronts
    local shop=idOf("Nifty Threads Island Wear")
    local p=F.catalog[shop]
    f.owned[shop]=true
    f.up[shop]={g=1,s=2}
    local info=F.card(w,C,{x=p[4],y=p[5],z=p[6]})
    local out={}
    local function label(s,...) table.insert(out,s) end
    local function face(n) return tostring(n) end
    local function width(s) return #s*10 end
    local noop=function() end
    local colors={Crew={.3,.87,.7},M7={.99,.62,.26},Independent={.87,.86,.84}}
    SiteView.draw(info,face,width,noop,noop,noop,label,{draw=noop},colors,noop,noop,noop,noop,noop,noop,noop)
    local text=table.concat(out,"\n")
    for _,needle in ipairs({"Your crew","Your front","Nifty Threads Island Wear","Guards 1/3","Security 2/3","Defense "..F.defense(w,shop),"Upkeep "..F.money(F.upkeepOf(shop,1,2)).."/day","Speed 3% / cycle","Fee 20%"}) do
        assert(text:find(needle,1,true),needle.." missing from HUD card")
    end
end)

test("Fractional cycle timestamps from earlier saves still load",function()
    local w=quietWorld(719)
    w.t=2420.9841525005604
    w.fronts=nil
    local f=F.ensure(w,C)
    assert(f.at==2420,"new cycle timestamps must be whole game minutes")
    -- Earlier builds stored the raw fractional clock and then rejected the save.
    f.at=2420.9841525005604
    assert(F.valid(w,C))
    assert(S.valid(w))
    f.at=-1
    assert(not F.valid(w,C))
    f.at=0/0
    assert(not F.valid(w,C))
end)

test("Options offer a two-step campaign reset",function()
    local o={sites=true,names=2,who=1,opacity=100,nameRange=45,nameSize=90,nameHeight=0,alerts=true,
        receipts=true,searchTips=true,easy=false,diagnostics=false,sounds=true,menuKey="F3"}
    local ui={restartConfirm=false,resetConfirm=false}
    local options=table.clone(cfg)
    options.hunts=true
    local rows=F.options(ui,o,options,10,38)
    assert(#rows==17)
    assert(rows[15][1]=="Menu hotkey" and rows[16][1]=="Restart mod" and rows[16][2]=="Perpetuity")
    assert(rows[17][1]=="Reset campaign" and rows[17][2]=="Erase campaign")
    assert(rows[17][3]:find("untouched",1,true))
    ui.resetConfirm=true
    rows=F.options(ui,o,options,10,38)
    assert(rows[17][2]=="Confirm reset" and rows[17][3]:find("cannot be undone",1,true))
    ui.resetError="Storage unavailable."
    assert(F.options(ui,o,options,10,38)[17][3]=="Storage unavailable.")
    options.hunts=false
    rows=F.options(ui,o,options,10,38)
    assert(rows[10][1]=="Contract sites" and rows[10][3]:find("10 of 38",1,true))
end)

test("Campaign reset erases every key of the active slot only",function()
    local store={
        ["SARC0015.campaign"]={version=1},
        ["SARC0015.worldNews"]={},
        ["SARC0015.encounterReports"]={},
        ["SARC0015.inPerpetuityJournalV1"]={"~1|G|S|1|1|Guardia|A|Member"},
        ["SARC0014.campaign"]={version=1},
        ["SARC0014.worldNews"]={},
    }
    local vise={storage={
        keys=function()
            local keys={}
            for key in pairs(store) do table.insert(keys,key) end
            table.sort(keys)
            return keys
        end,
        remove=function(key)
            if store[key]==nil then return false end
            store[key]=nil
            return true
        end,
    }}
    local ok,why=F.wipe(vise,"SARC0015.")
    assert(ok and why==nil)
    for key in pairs(store) do assert(key:sub(1,9)=="SARC0014.") end
    assert(store["SARC0014.campaign"] and store["SARC0014.worldNews"])
    -- A refused removal is reported and verification catches a key left behind.
    assert(not F.wipe({storage={keys=function() return {"SARC0015.campaign"} end,remove=function() return false end}},"SARC0015."))
    local reads=0
    assert(not F.wipe({storage={keys=function() reads+=1 return {"SARC0015.campaign"} end,remove=function() return true end}},"SARC0015."))
    assert(reads==2)
    assert(not F.wipe({storage={}},"SARC0015."))
    assert(not F.wipe(vise,""))
end)

test("All 516 fronts are active and purchasable; a legacy unavailable flag still closes a row",function()
    local off=0
    for id=1,#F.catalog do if not F.available(id) then off+=1 end end
    assert(off==0,"every front must now be available")
    for id=1,#F.catalog do assert(F.available(id),"front "..id.." must be available") end
    -- All 29 curated fronts stay purchasable.
    for id=1,29 do assert(F.available(id),"curated front "..id.." must remain available") end
    local closed=idOf("Volcano Coffee Co. - Capri")
    local p=F.catalog[closed]
    local original=p[8]
    -- Le mecanisme de fermeture reste gere pour compatibilite : on ferme
    -- temporairement cette ligne le temps de verifier les refus.
    p[8]=true
    assert(not F.available(closed))
    local w=S.new(719)
    local b=bank(500000)
    local ok,msg=F.buy(w,closed,b.call)
    assert(not ok and msg:find("is unavailable",1,true) and b.balance==500000 and not w.fronts.owned[closed])
    -- Gangs never buy unavailable shops: with only 180 000 $ they buy the cheapest available one.
    local f=w.fronts
    for _,family in ipairs(C.rivals) do f.gangFunds[family]=0 end
    f.gangFunds[C.rivals[2]]=170000
    local events={}
    F.daily(w,C,f,43200,events)
    for id in pairs(f.estate) do assert(F.available(id),"a gang bought an unavailable shop") end
    -- Market input refuses the purchase and the view labels it Unavailable.
    local S2=dummyS()
    local ui={tabs=false}
    local rt={x=0,y=0,frontBank=500000}
    local v={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    F.input(ui,w,S2,C,rt,0,0,false,save,b.call)
    ui.fronts.at=assert(table.find(F.rows(w,C,2),closed))
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary==nil and v.business.selAvailable==false)
    local text=render(v,ui)
    for _,needle in ipairs({"Unavailable","not for sale","Listed for information only","Purchase price","(closed)"}) do
        assert(text:find(needle,1,true),needle.." missing from unavailable view")
    end
    F.input(ui,w,S2,C,rt,0,0,true,save,b.call)
    assert(not ui.fronts.confirm and ui.fronts.msg:find("is unavailable",1,true) and saves==0)
    -- The HUD card also says unavailable when standing at the closed shop.
    local card=F.card(w,C,{x=p[4],y=p[5],z=p[6]})
    assert(card.action=="Unavailable" and card.owner=="Not for sale" and card.status=="Closed to buyers")
    assert(card.frontStats[1][1]=="Not for sale" and card.frontStats[2][1]=="Unavailable" and card.frontStats[2][2]=="No laundering")
    p[8]=original
    assert(F.available(closed))
end)

test("Residential catalogue has 128 Vice Living homes with kinds, prices and daily rents",function()
    assert(#F.homes==128)
    local kinds={}
    local minPrice,maxPrice=math.huge,0
    for id,h in ipairs(F.homes) do
        assert(type(h[1])=="string" and type(h[2])=="string" and type(h[3])=="string")
        assert(type(h[4])=="number" and type(h[5])=="number" and type(h[6])=="number")
        assert(type(h[7])=="number" and h[7]>0 and type(h[8])=="number" and h[8]>0 and type(h[9])=="number" and h[9]>0)
        kinds[h[2]]=(kinds[h[2]] or 0)+1
        minPrice=math.min(minPrice,h[7]) maxPrice=math.max(maxPrice,h[7])
        assert(F.homeRent(id)==math.floor(h[7]*F.rentRate))
        assert(F.rentRate==.008)
    end
    assert(kinds.House==55 and kinds.Mansion==13 and kinds.Trailer==59 and kinds.Houseboat==1)
    assert(minPrice==8500 and maxPrice==4240000)
    assert(F.homes[1][1]=="House 1, Kelly County" and F.homes[1][7]==325000 and F.homeRent(1)==2600)
end)

test("Buying a home debits the bank, renting it out pays clean rent every noon, selling credits the bank",function()
    local w=quietWorld(720)
    local f=w.fronts
    local b=bank(500000)
    local ok,msg=F.buyHome(w,1,b.call)
    assert(ok and msg:find("Bought House 1, Kelly County",1,true),msg)
    assert(f.homes[1]==true and not f.rented[1] and b.balance==175000)
    local before=b.balance
    ok,msg=F.buyHome(w,1,b.call)
    assert(not ok and msg:find("already own",1,true) and b.balance==before)
    -- A vacant home earns nothing.
    f.noon=12*3600 w.world=12*3600 w.pending=0
    local events={}
    assert(F.payNoon(w,C,f,12*3600,events)==0 and w.pending==0 and f.rentEarned==0)
    -- Rent it out: $2,600 clean per day, paid at noon into BuckMe.
    f.noon=12*3600
    ok,msg=F.toggleRent(w,1)
    assert(ok and f.rented[1]==true and msg:find("$2,600 clean per day",1,true),msg)
    events={}
    local paid=F.payNoon(w,C,f,12*3600,events)
    assert(paid==2600 and w.pending==2600 and f.banked==2600 and f.rentEarned==2600 and f.clean==0)
    assert(events[1] and events[1].text:find("Rent collected: $2,600 from 1 home",1,true),events[1] and events[1].text)
    -- Same noon cannot pay twice.
    assert(F.payNoon(w,C,f,12*3600,{})==0 and w.pending==2600)
    -- Next day another rent arrives.
    w.world=f.noon
    paid=F.payNoon(w,C,f,w.world,{})
    assert(paid==2600 and w.pending==5200 and f.rentEarned==5200)
    -- Stopping the rental stops the income.
    ok,msg=F.toggleRent(w,1)
    assert(ok and f.rented[1]==nil and msg:find("Stopped renting",1,true))
    w.world=f.noon
    assert(F.payNoon(w,C,f,w.world,{})==0 and w.pending==5200)
    -- Selling a rented home clears the rental and credits half the price directly.
    assert(F.toggleRent(w,1))
    local bankBefore=b.balance
    local value
    ok,value,msg=F.sellHome(w,1,b.call)
    assert(ok and value==162500 and msg:find("Credited directly",1,true),msg)
    assert(f.homes[1]==nil and f.rented[1]==nil and b.balance==bankBefore+162500)
    assert(not F.sellHome(w,1,b.call))
end)

test("Home menu buys, rents out, stops renting and sells from the Homes and Rentals pages",function()
    local w=quietWorld(721)
    local f=w.fronts
    local b=bank(2000000)
    local S2=dummyS()
    local ui={tabs=false,tab=9}
    local rt={x=0,y=0,frontBank=2000000}
    local v={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    local function input(dx,dy,enter) F.input(ui,w,S2,C,rt,dx,dy,enter or false,save,b.call) end
    input(0,0,false)
    assert(ui.fronts.mode==4 and ui.fronts.at==1)
    local cheap=F.rows(w,C,4)[1]
    local h=F.homes[cheap]
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Buy" and v.business.selHome==cheap and not v.business.selHomeOwned)
    local text=render(v,ui)
    for _,needle in ipairs({"Homes for sale","Homes owned","Rented out","Clean rent / day",h[1],h[2],"Rent per day (clean)","Rooms","Floor area","Resale value","For sale","Buy this home outright"}) do
        assert(text:find(needle,1,true),needle.." missing from homes page")
    end
    input(0,0,true)
    assert(ui.fronts.confirm==cheap and not f.homes[cheap] and saves==0)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Confirm" and v.back=="Cancel")
    text=render(v,ui)
    assert(text:find("Press Enter again to confirm",1,true))
    input(0,0,true)
    assert(f.homes[cheap]==true and f.rented[cheap]==nil and b.balance==2000000-h[7] and saves==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    assert(text:find("Bought "..h[1],1,true))
    -- Rentals page: open the action menu and rent it out.
    input(1,0,false)
    assert(ui.fronts.mode==5 and ui.fronts.at==1 and F.rows(w,C,5)[1]==cheap)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Manage" and v.business.selHomeOwned and not v.business.selHomeRented)
    text=render(v,ui)
    for _,needle in ipairs({"Your rentals","Owned   /   Vacant","Vacant - not earning","Open Manage to rent it out"}) do
        assert(text:find(needle,1,true),needle.." missing from vacant rental view")
    end
    input(0,0,true)
    assert(ui.fronts.homeManage==cheap and ui.fronts.homeChoice==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Choose" and v.nav=="Action" and v.back=="Cancel")
    text=render(v,ui)
    for _,needle in ipairs({"> Rent out  for "..F.money(F.homeRent(cheap)).." clean / day at noon","Sell  for "..F.money(math.floor(h[7]*.5)).." paid to bank now"}) do
        assert(text:find(needle,1,true),needle.." missing from home action menu")
    end
    assert(F.back(ui)==true and ui.fronts.homeManage==nil)
    input(0,0,true) input(0,0,true)
    assert(f.rented[cheap]==true and ui.fronts.homeManage==nil and saves==2)
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    for _,needle in ipairs({"Owned   /   Rented out","Renting out","clean per day, paid into BuckMe"}) do
        assert(text:find(needle,1,true),needle.." missing from rented view")
    end
    -- Reopen actions, choose Sell (second action), and confirm the direct bank credit.
    input(0,0,true)
    assert(ui.fronts.homeManage==cheap)
    input(0,1,false)
    assert(ui.fronts.homeChoice==2)
    local before=b.balance
    input(0,0,true)
    assert(f.homes[cheap]==nil and f.rented[cheap]==nil and b.balance==before+math.floor(h[7]*.5) and saves==3)
    assert(#F.rows(w,C,5)==0)
    assert(S.valid(w))
end)

test("Residential HUD cards and validation cover owned, rented, vacant and for-sale homes",function()
    local w=quietWorld(722)
    local f=w.fronts
    local h=F.homes[1]
    local rt={x=h[4],y=h[5],z=h[6]}
    local info=F.card(w,C,rt)
    assert(info and info.action=="For sale" and info.owner=="For sale")
    assert(info.frontStats[1][1]=="Price $325,000" and info.frontStats[1][2]=="Rent $2,600 / day")
    assert(info.frontStats[2][1]=="For sale" and info.frontStats[2][2]=="House")
    assert(info.frontStats[3][1]=="8 rooms" and info.frontStats[3][2]=="231 m2")
    f.homes[1]=true
    info=F.card(w,C,rt)
    assert(info.action=="Your home" and info.status=="Vacant - not earning")
    assert(info.frontStats[1][1]=="Owned" and info.frontStats[1][2]=="Vacant")
    f.rented[1]=true
    info=F.card(w,C,rt)
    assert(info.action=="Rented out" and info.status:find("Rent $2,600 / day",1,true))
    assert(info.frontStats[1][2]=="Rented out" and info.frontStats[2][1]=="Rent $2,600 / day")
    assert(S.valid(w))
    local function bad(field,value)
        local old=f[field]
        f[field]=value
        local ok=S.valid(w)
        f[field]=old
        assert(not ok,field.." corruption accepted")
    end
    bad("homes",{[0]=true}) bad("homes",{[129]=true}) bad("homes",{[1]="yes"})
    bad("rented",{[2]=true}) -- renting a home that is not owned
    bad("rented",{[1]=1})
    bad("rentEarned",-1)
    f.rented[1]=nil f.homes[1]=nil
    f.rented={[1]=true}
    assert(not S.valid(w),"rented home without ownership must be rejected")
end)

test("Garage catalogue has 140 Vice Living garages, 125 standalone and 15 attached to homes",function()
    assert(#F.garages==140)
    local attached,standalone,spaces=0,0,{}
    local minPrice,maxPrice=math.huge,0
    for id,g in ipairs(F.garages) do
        assert(type(g[1])=="string" and type(g[2])=="string")
        assert(type(g[3])=="number" and type(g[4])=="number" and type(g[5])=="number")
        assert(type(g[6])=="number" and g[6]>0 and type(g[7])=="number" and g[7]>=1 and g[7]<=4)
        assert(type(g[8])=="number" and g[8]>=0 and g[8]<=#F.homes)
        assert(type(g[9])=="number" and type(g[10])=="number" and type(g[11])=="number" and type(g[12])=="number")
        if g[8]>0 then attached+=1 else standalone+=1 end
        spaces[g[7]]=(spaces[g[7]] or 0)+1
        minPrice=math.min(minPrice,g[6]) maxPrice=math.max(maxPrice,g[6])
    end
    assert(attached==15 and standalone==125)
    assert(spaces[1]==40 and spaces[2]==88 and spaces[3]==3 and spaces[4]==9)
    assert(minPrice==10500 and maxPrice==131000)
    assert(F.garages[1][1]=="Garage 1, Kelly County" and F.garages[1][6]==31000 and F.garages[1][7]==2 and F.garages[1][8]==0)
end)

test("Buying a home includes its attached garages; selling requires them to be empty",function()
    local w=quietWorld(723)
    local f=w.fronts
    local b=bank(3000000)
    local gid,homeId
    for id,g in ipairs(F.garages) do if g[8]>0 then gid,homeId=id,g[8] break end end
    assert(gid and homeId and not f.garages[gid])
    local ok,msg=F.buyGarage(w,gid,b.call)
    assert(not ok and msg:find("comes with "..F.homes[homeId][1],1,true) and b.balance==3000000)
    local price=F.homes[homeId][7]
    ok,msg=F.buyHome(w,homeId,b.call)
    assert(ok and f.homes[homeId] and f.garages[gid] and b.balance==3000000-price)
    assert(msg:find("with 1 garage",1,true) or msg:find("with 1 garages",1,true) or msg:find("garage",1,true),msg)
    local owned,spaces,used=F.garagesSummary(w)
    assert(owned==#F.homeGarages(homeId) and spaces>=F.garages[gid][7] and used==0)
    assert(#F.garageActions(w,gid)==0,"an attached garage cannot be sold separately")
    local sg,sv,swhy=F.sellGarage(w,gid,b.call)
    assert(not sg and sv==nil and swhy:find("Sell the home instead",1,true),swhy)
    -- A car inside the attached garage blocks the home sale until it is removed.
    f.garageCars[gid]={"0xDEADBEEF"}
    assert(S.valid(w))
    local bankBefore=b.balance
    local sold,value,why=F.sellHome(w,homeId,b.call)
    assert(not sold and value==nil and why:find("Empty the attached garage",1,true) and b.balance==bankBefore)
    f.garageCars[gid]=nil
    sold,value,why=F.sellHome(w,homeId,b.call)
    assert(sold and value==math.floor(price*.5) and f.homes[homeId]==nil and f.garages[gid]==nil)
end)

test("Standalone garages are bought and sold directly, with vehicle spaces and storage protection",function()
    local w=quietWorld(724)
    local f=w.fronts
    local b=bank(200000)
    local gid=1
    local g=F.garages[gid]
    assert(g[8]==0 and g[6]==31000 and g[7]==2)
    local ok,msg=F.buyGarage(w,gid,b.call)
    assert(ok and f.garages[gid] and b.balance==169000 and msg:find("2 vehicle spaces",1,true),msg)
    local owned,spaces,used=F.garagesSummary(w)
    assert(owned==1 and spaces==2 and used==0)
    local before=b.balance
    ok,msg=F.buyGarage(w,gid,b.call)
    assert(not ok and msg:find("already own",1,true) and b.balance==before)
    assert(#F.garageActions(w,gid)==1 and F.garageActions(w,gid)[1]=="Sell")
    -- Stored vehicles protect the garage from being sold empty-handed.
    f.garageCars[gid]={"0xDEADBEEF"}
    local sold,value,why=F.sellGarage(w,gid,b.call)
    assert(not sold and value==nil and why:find("Remove the stored vehicles",1,true) and b.balance==before)
    f.garageCars[gid]=nil
    sold,value,why=F.sellGarage(w,gid,b.call)
    assert(sold and value==15500 and why:find("Credited directly",1,true) and f.garages[gid]==nil and b.balance==before+15500)
    assert(not F.sellGarage(w,gid,b.call))
end)

test("The Garages page buys and sells standalone garages and explains home-attached ones",function()
    local w=quietWorld(725)
    local f=w.fronts
    local b=bank(500000)
    local S2=dummyS()
    local ui={tabs=false,tab=9}
    local rt={x=0,y=0,frontBank=500000}
    local v={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    local function input(dx,dy,enter) F.input(ui,w,S2,C,rt,dx,dy,enter or false,save,b.call) end
    input(0,0,false)
    -- Living tab: Homes -> Rentals -> Garages.
    input(1,0,false) input(1,0,false)
    assert(ui.fronts.mode==6 and ui.fronts.at==1)
    local gid=F.rows(w,C,6)[1]
    local g=F.garages[gid]
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Buy" and v.business.selGarage==gid and not v.business.selGarageOwned)
    local text=render(v,ui)
    for _,needle in ipairs({"Garages","Garages owned","Vehicle spaces","Clean rent / day",g[1],"For sale","Purchase price",F.money(g[6]),"None - sold separately","Buy this garage outright"}) do
        assert(text:find(needle,1,true),needle.." missing from garages page")
    end
    input(0,0,true)
    assert(ui.fronts.confirm==gid and not f.garages[gid])
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Confirm" and v.back=="Cancel")
    input(0,0,true)
    assert(f.garages[gid]==true and b.balance==500000-g[6] and saves==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Manage" and v.business.selGarageOwned and v.business.selGarageSpaces==g[7])
    text=render(v,ui)
    for _,needle in ipairs({"Owned","0 / "..g[7],"Bought "..g[1]}) do
        assert(text:find(needle,1,true),needle.." missing from owned garage view")
    end
    assert(F.back(ui)==true) -- clear the purchase receipt to reveal the garage hint
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    for _,needle in ipairs({"Open Manage to sell it","Native vehicle storage is not wired yet"}) do
        assert(text:find(needle,1,true),needle.." missing from owned garage hint")
    end
    input(0,0,true)
    assert(ui.fronts.garageManage==gid and ui.fronts.garageChoice==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Choose" and v.nav=="Action")
    text=render(v,ui)
    assert(text:find("> Sell  for "..F.money(math.floor(g[6]*.5)).." paid to bank now",1,true))
    local before=b.balance
    input(0,0,true)
    assert(f.garages[gid]==nil and b.balance==before+math.floor(g[6]*.5) and saves==2)
    -- An attached garage cannot be bought alone; its row explains which home includes it.
    local attachedId
    for id,row in ipairs(F.garages) do if row[8]>0 then attachedId=id break end end
    ui.fronts.at=assert(table.find(F.rows(w,C,6),attachedId))
    assert(F.back(ui)==true) -- clear the previous sale receipt
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary==nil and v.business.selGarageHome>0)
    text=render(v,ui)
    assert(text:find("Included - "..F.homes[v.business.selGarageHome][1],1,true))
    assert(text:find("Buy that home to get it automatically",1,true))
end)

test("Garage HUD cards and validation cover standalone, owned and home-attached garages",function()
    local w=quietWorld(726)
    local f=w.fronts
    local g=F.garages[1]
    local rt={x=g[3],y=g[4],z=g[5]}
    local info=F.card(w,C,rt)
    assert(info and info.action=="For sale" and info.owner=="For sale")
    assert(info.frontStats[1][1]=="Price $31,000" and info.frontStats[1][2]=="2 spaces")
    assert(info.frontStats[2][1]=="For sale" and info.frontStats[2][2]=="No rent")
    f.garages[1]=true
    info=F.card(w,C,rt)
    assert(info.action=="Your garage" and info.status=="0 / 2 spaces used")
    assert(info.frontStats[1][1]=="Owned" and info.frontStats[1][2]=="Standalone")
    assert(info.frontStats[2][1]=="Vehicles 0 / 2" and info.frontStats[2][2]=="2 spaces")
    f.garageCars[1]={"0xDEADBEEF"}
    info=F.card(w,C,rt)
    assert(info.status=="1 / 2 spaces used")
    assert(S.valid(w))
    local function bad(field,value)
        local old=f[field]
        f[field]=value
        local ok=S.valid(w)
        f[field]=old
        assert(not ok,field.." corruption accepted")
    end
    bad("garages",{[0]=true}) bad("garages",{[141]=true}) bad("garages",{[1]="yes"})
    bad("garageCars",{[2]={"0xDEADBEEF"}}) -- cars in a garage not owned
    bad("garageCars",{[1]={"a","b","c"}}) -- more cars than the two spaces
    bad("garageCars",{[1]={42}})
    f.garageCars[1]=nil
    f.garageCars={[2]={"0xDEADBEEF"}}
    assert(not S.valid(w),"cars stored without owning the garage must be rejected")
end)

test("QA: compact fronts save stays below 1024 nodes and round-trips every asset type",function()
    local w=quietWorld(730)
    local f=w.fronts
    local closed=idOf("Volcano Coffee Co. - Capri")
    for id=1,#F.catalog do
        if id~=closed and F.available(id) then f.owned[id]=true f.up[id]={g=3,s=3} end
    end
    for id=1,#F.homes do f.homes[id]=true f.rented[id]=true end
    for id=1,#F.garages do f.garages[id]=true end
    f.garageCars[1]={"0xDEADBEEF","0xCAFEBABE"}
    f.stock[1]=1234 f.estate[closed]="M7" f.gangFunds.M7=12345
    f.attacks[6]={gang="M7",deadline=99999,stolen=50,tried=true}
    f.clean=777 f.arrears=12 f.rentEarned=3456
    local packed=F.pack(f)
    assert(type(packed)=="table" and type(packed.owned)=="string" and type(packed.homes)=="string")
    local snap=table.clone(w)
    snap.fronts=nil snap.frontsPack=packed
    local function nodes(v)
        if type(v)~="table" then return 1 end
        local n=1
        for _,child in pairs(v) do n+=nodes(child) end
        return n
    end
    local count=nodes(snap)
    assert(count<1024,"packed campaign must fit VISE's node cap, got "..count)
    assert(nodes(packed)<40,"fronts should collapse to a handful of strings, got "..nodes(packed))
    local restored=table.clone(w)
    restored.fronts=F.unpack(packed)
    local r=restored.fronts
    assert(r and r.owned[6] and r.up[6].g==3 and r.up[6].s==3)
    assert(r.homes[128] and r.rented[128] and r.garages[1] and r.garageCars[1][1]=="0xDEADBEEF" and r.garageCars[1][2]=="0xCAFEBABE")
    assert(r.stock[1]==1234 and r.estate[closed]=="M7" and r.gangFunds.M7==12345 and r.attacks[6].tried==true)
    assert(r.clean==777 and r.arrears==12 and r.rentEarned==3456)
    assert(F.valid(restored,C))
end)

test("QA: homes saved before garages existed receive their attached garages on load",function()
    local w=quietWorld(731)
    local f=w.fronts
    local gid,homeId
    for id,g in ipairs(F.garages) do if g[8]>0 then gid,homeId=id,g[8] break end end
    f.homes[homeId]=true
    f.garages=nil f.garageCars=nil
    F.ensure(w,C)
    assert(f.garages[gid]==true and type(f.garageCars)=="table")
    assert(S.valid(w))
end)

test("QA: a calendar rollback moves the next noon forward instead of freezing payouts",function()
    local w=quietWorld(732)
    local f=w.fronts
    f.clean=1000 f.noon=129600
    w.world=100
    local events={}
    assert(F.payNoon(w,C,f,100,events)==0)
    assert(f.noon==43200 and f.clean==1000,"rollback should reschedule the next noon")
    w.world=43200
    local paid=F.payNoon(w,C,f,43200,events)
    assert(paid==1000 and w.pending==1000 and f.clean==0)
end)

test("QA: a rival-owned shop that became unavailable can still be attacked",function()
    local w=quietWorld(733)
    local f=w.fronts
    local closed=idOf("Volcano Coffee Co. - Capri")
    local p=F.catalog[closed]
    local original=p[8]
    p[8]=true
    assert(not F.available(closed))
    f.estate[closed]="M7"
    local b=bank(500000)
    local S2=dummyS()
    local ui={tabs=false}
    local rt={x=0,y=0,frontBank=500000}
    local v={tabs=false}
    F.input(ui,w,S2,C,rt,0,0,false,function() return true end,b.call)
    ui.fronts.at=assert(table.find(F.rows(w,C,2),closed))
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Attack" and v.business.selEstate=="M7")
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    assert(f.owned[closed]==true and f.estate[closed]==nil and b.balance==500000-F.attackCost(closed))
    p[8]=original
end)

test("QA: laundering preview ignores attacked fronts, halves on arrears and uses integer rounding",function()
    local w=quietWorld(734)
    local f=w.fronts
    local club=idOf("Delights Cabaret")
    f.owned[club]=true f.cash=1000
    f.attacks[club]={gang="M7",deadline=99999,stolen=0}
    local s=F.summary(w,C)
    assert(s.rate==0 and s.previewProcessed==0 and s.previewNet==0)
    f.attacks[club]=nil f.arrears=1
    s=F.summary(w,C)
    assert(s.rate==10 and s.previewProcessed==100 and s.previewFee==16 and s.previewNet==84)
    -- Exact integer arithmetic: 35% of 180 is 63 (not 62), fee is 3, net 60.
    local w2=quietWorld(735)
    local f2=w2.fronts
    local bankId=idOf("Gibson Brothers Bank")
    f2.owned[bankId]=true
    w2.bases[1].owner=C.player w2.bases[1].vacantUntil=nil w2.bases[1].tasks=nil
    f2.stock[1]=180 w2.t=cfg.payEvery
    F.accrue(w2,C,cfg)
    -- $60 laundering net + $240 clean operating profit for the bank.
    assert(f2.laundered==63 and f2.fees==3 and f2.clean==60+240 and f2.stock[1]==117)
    -- Suburban (5%,18) + Callus (4%,19): 9% of 15000 is exactly 1350, weighted fee 249.
    local w3=quietWorld(736)
    local f3=w3.fronts
    f3.owned[idOf("Suburban")]=true f3.owned[idOf("Callus - Decor District")]=true
    w3.bases[1].owner=C.player w3.bases[1].vacantUntil=nil w3.bases[1].tasks=nil
    f3.stock[1]=15000 w3.t=cfg.payEvery
    F.accrue(w3,C,cfg)
    -- $1,101 laundering net + $80 clean profit (Suburban $400k) + $60 (Callus $300k) = $1,241.
    assert(f3.laundered==1350 and f3.fees==249 and f3.clean==1101+80+60)
end)

test("Homes filters combine status, type, garage, price and district with F, arrows, reset and cancel",function()
    local w=quietWorld(740)
    local f=w.fronts
    local b=bank(3000000)
    local S2=dummyS()
    local ui={tabs=false,tab=9}
    local rt={x=0,y=0,frontBank=3000000}
    local v={tabs=false}
    local function input(dx,dy,enter,filter) F.input(ui,w,S2,C,rt,dx,dy,enter or false,function() return true end,b.call,filter) end
    input(0,0,false)
    local a=ui.fronts
    assert(a.mode==4 and #F.rows(w,C,4,a.filters)==128)
    -- A controller has no F key: its face button reaches the same filter mode.
    ui.gamepad=true ui.padFilter="X" ui.padFilterGlyph="x" ui.padAcceptGlyph="a" ui.padBackGlyph="b"
    F.view(v,ui,w,S2,C,rt,cfg)
    local hintText=render(v,ui)
    assert(hintText:find("X",1,true) and hintText:find("Filter",1,true) and not hintText:find("F  Filter",1,true))
    input(0,0,false,"X")
    assert(a.filterMode and a.filterField==1)
    assert(F.back(ui)==true and not a.filterMode)
    -- PlayStation buttons are drawn as vector icons, never as font glyphs or text.
    ui.padFilter="Square" ui.padFilterGlyph="square" ui.padAcceptGlyph="cross" ui.padBackGlyph="circle"
    F.view(v,ui,w,S2,C,rt,cfg)
    local psText=render(v,ui)
    assert(psText:find("Filter",1,true) and not psText:find("Square",1,true) and not psText:find("[ ]",1,true))
    input(0,0,false,"X")
    assert(a.filterMode)
    F.view(v,ui,w,S2,C,rt,cfg)
    psText=render(v,ui)
    assert(psText:find("D-pad up/down: choose criterion",1,true) and psText:find(": apply and close",1,true) and psText:find(": cancel",1,true))
    assert(not psText:find("Enter:",1,true) and not psText:find("Backspace:",1,true),"controller mode must not show keyboard keys")
    assert(not psText:find("Cross",1,true) and not psText:find("Circle",1,true),"written PlayStation names must not appear")
    assert(not psText:find("□",1,true) and not psText:find("×",1,true) and not psText:find("○",1,true),"unsupported Unicode glyphs must not appear")
    assert(F.back(ui)==true and not a.filterMode)
    ui.gamepad=false
    -- F enters filter mode on criterion 1 (Status).
    input(0,0,false,true)
    assert(a.filterMode and a.filterField==1)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Done" and v.nav=="Filters" and v.back=="Cancel")
    local text=render(v,ui)
    for _,needle in ipairs({"FILTER 1 / 5","Status:  < All >","FILTER HOMES","Up / Down: choose criterion","Left / Right: change value","Enter: apply and close","Backspace: cancel","128 homes match"}) do
        assert(text:find(needle,1,true),needle.." missing from filter mode")
    end
    assert(not text:find("D-pad up/down",1,true) and not text:find("Cross:",1,true),"keyboard mode must not show controller keys")
    -- Criterion 2 Type: cycle to Mansion.
    input(0,1,false)
    assert(a.filterField==2)
    input(1,0,false) input(1,0,false)
    assert(a.filters.type==3 and #F.rows(w,C,4,a.filters)==13)
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    assert(text:find("FILTER 2 / 5",1,true) and text:find("Type:  < Mansion >",1,true) and text:find("13 homes match",1,true))
    -- Criterion 1 Status: For sale. Criterion 3 Garage: With garage.
    input(0,-1,false)
    input(1,0,false)
    input(0,1,false) input(0,1,false)
    assert(a.filterField==3)
    input(1,0,false)
    assert(a.filters.status==2 and a.filters.garage==2)
    local ids=F.rows(w,C,4,a.filters)
    assert(#ids>0 and #ids<13)
    for _,id in ipairs(ids) do
        assert(F.homes[id][2]=="Mansion" and not f.homes[id] and #F.homeGarages(id)>0)
    end
    local combined=#ids
    -- Criterion 4 Price: Under $100k leaves no matching mansion.
    input(0,1,false)
    input(1,0,false)
    assert(a.filters.price==2 and #F.rows(w,C,4,a.filters)==0)
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    assert(text:find("No homes match these filters",1,true) and text:find("0 homes match",1,true))
    assert(v.primary=="Done")
    -- Backspace cancels filter mode without clearing the chosen criteria.
    assert(F.back(ui)==true and a.filterMode==nil and a.filters.price==2)
    -- F reopens on criterion 4; move to Reset all filters and confirm.
    input(0,0,false,true)
    input(0,1,false) input(0,1,false)
    assert(a.filterField==6)
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    assert(text:find("Reset all filters",1,true) and text:find("Enter to clear",1,true))
    input(0,0,true)
    assert(not a.filterMode and #F.rows(w,C,4,a.filters)==128)
    for _,d in ipairs(F.homeFilterDefs) do assert(a.filters[d.key]==1) end
    -- District criterion: Key Lento keeps only its 19 homes.
    local defs=F.homeFilterDefs
    local keyIndex
    for i,name in ipairs(defs[5].values) do if name=="Key Lento" then keyIndex=i end end
    assert(keyIndex and keyIndex>1)
    a.filters.district=keyIndex
    local districtRows=F.rows(w,C,4,a.filters)
    assert(#districtRows==19)
    for _,id in ipairs(districtRows) do assert(F.homes[id][3]=="Key Lento") end
    a.filters={status=1,type=1,garage=1,price=1,district=1}
    -- Ownership criteria: one owned vacant home and one rented home.
    assert(F.buyHome(w,1,b.call))
    assert(F.buyHome(w,2,b.call)) assert(F.toggleRent(w,2))
    a.filters.status=3
    local vacant=F.rows(w,C,4,a.filters)
    assert(#vacant==1 and vacant[1]==1 and not f.rented[1])
    a.filters.status=4
    local rented=F.rows(w,C,4,a.filters)
    assert(#rented==1 and rented[1]==2 and f.rented[2])
    a.filters.status=2
    local forSale=F.rows(w,C,4,a.filters)
    assert(#forSale==126 and not table.find(forSale,1) and not table.find(forSale,2))
    -- Type and price ranges use the exact catalogue boundaries.
    local trailerCount,houseboatCount=0,0
    for _,h in ipairs(F.homes) do
        if h[2]=="Trailer" then trailerCount+=1 elseif h[2]=="Houseboat" then houseboatCount+=1 end
    end
    a.filters={status=1,type=4,garage=1,price=1,district=1}
    assert(#F.rows(w,C,4,a.filters)==trailerCount)
    a.filters.type=5
    assert(#F.rows(w,C,4,a.filters)==houseboatCount)
    local withGarageHomes=0
    for id=1,#F.homes do if #F.homeGarages(id)>0 then withGarageHomes+=1 end end
    assert(withGarageHomes==15)
    a.filters={status=1,type=1,garage=3,price=1,district=1}
    assert(#F.rows(w,C,4,a.filters)==128-withGarageHomes)
    for _,id in ipairs(F.rows(w,C,4,a.filters)) do assert(#F.homeGarages(id)==0) end
    a.filters={status=1,type=1,garage=1,price=2,district=1}
    for _,id in ipairs(F.rows(w,C,4,a.filters)) do assert(F.homes[id][7]<100000) end
    a.filters={status=1,type=1,garage=1,price=5,district=1}
    local luxury=F.rows(w,C,4,a.filters)
    assert(#luxury>0)
    for _,id in ipairs(luxury) do assert(F.homes[id][7]>1500000) end
end)

test("Owned vacant homes are published to the native door helper",function()
    local w=quietWorld(4242)
    local f=F.ensure(w)
    f.homes[1]=true
    f.homes[29]=true
    f.rented[29]=true
    f.homes[999]=true
    assert(F.doorIds(w)=="1","vacant owned home only; rented and unknown ids excluded")
    local sent={}
    local vise={events={emit=function(name,payload) sent[#sent+1]={name=name,payload=payload} end}}
    local rt={}
    F.syncDoors(rt,w,vise)
    assert(#sent==1 and sent[1].name=="inperpetuity.doors.state")
    assert(sent[1].payload.v==1 and sent[1].payload.ids=="1")
    F.syncDoors(rt,w,vise)
    assert(#sent==1,"heartbeat is throttled while nothing changes")
    f.rented[1]=true
    F.syncDoors(rt,w,vise)
    assert(#sent==2 and sent[2].payload.ids=="","renting out is sent at once and clears the list")
    f.rented[1]=nil
    F.syncDoors(rt,w,vise)
    assert(#sent==3 and sent[3].payload.ids=="1","stopping the rental is sent at once")
    f.homes[1]=nil
    F.syncDoors(rt,w,vise)
    assert(#sent==4 and sent[4].payload.ids=="","selling is sent at once")
    assert(F.doorIds({})=="" and F.doorIds(quietWorld(1))=="","no campaign or no fronts means no homes")
    F.syncDoors({},w,{}) -- no VISE event bus: harmless
    local broken={events={emit=function() error("bus down") end}}
    F.syncDoors({},w,broken) -- emit errors are swallowed; next heartbeat retries
end)

test("Living summary shows homes owned out of the maximum and rented out of homes owned",function()
    local w=quietWorld(778)
    local b=bank(5000000)
    local S2=dummyS()
    local ui={tabs=false,tab=9}
    local rt={x=0,y=0,frontBank=5000000}
    local v={tabs=false}
    F.view(v,ui,w,S2,C,rt,cfg)
    local text=render(v,ui)
    assert(v.business.homesOwned==0 and v.business.homesRented==0)
    assert(text:find("Homes owned",1,true) and text:find("0 / 128",1,true),"homes owned out of 128")
    assert(text:find("Rented out",1,true) and text:find("0 / 0",1,true),"rented out of owned")
    assert(F.buyHome(w,1,b.call))
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    assert(v.business.homesOwned==1 and v.business.homesRented==0)
    assert(text:find("1 / 128",1,true) and text:find("0 / 1",1,true),"one owned, none rented yet")
    assert(F.toggleRent(w,1))
    F.view(v,ui,w,S2,C,rt,cfg)
    text=render(v,ui)
    assert(v.business.homesOwned==1 and v.business.homesRented==1)
    assert(text:find("1 / 128",1,true) and text:find("1 / 1",1,true),"one owned and rented out")
    -- Garages page uses the same owned / maximum presentation.
    local w2=quietWorld(779)
    local ui2={tabs=false,tab=9,fronts={mode=6,at=1}}
    local v2={tabs=false}
    F.view(v2,ui2,w2,S2,C,rt,cfg)
    text=render(v2,ui2)
    assert(v2.business.garagesOwned==0 and text:find("0 / 140",1,true),"garages owned out of 140")
end)

test("Attached garages stay indexed per home and ensure restores them",function()
    local w=quietWorld(780)
    local f=F.ensure(w,C)
    local expected={}
    for id,g in ipairs(F.garages) do
        if g[8]>0 then
            expected[g[8]]=expected[g[8]] or {}
            table.insert(expected[g[8]],id)
        end
    end
    local attached=0
    for home=1,#F.homes do
        local list=F.homeGarages(home)
        local want=expected[home] or {}
        assert(#list==#want,"home "..home.." garage count")
        for i=1,#want do assert(list[i]==want[i],"home "..home.." garage "..i) end
        attached+=#want
    end
    assert(attached>0 and attached<#F.garages)
    -- Owning every home and losing the derived flags must restore every attached garage.
    for id=1,#F.homes do f.homes[id]=true end
    f.garages={}
    local again=F.ensure(w,C)
    assert(again==f)
    for id,g in ipairs(F.garages) do
        if g[8]>0 then assert(f.garages[id]==true,"attached garage "..id.." must follow its home") end
    end
    -- F.homeGarages returns a fresh list: editing it cannot change the index.
    local home=next(expected)
    local list=F.homeGarages(home)
    list[1]=99999
    assert(F.homeGarages(home)[1]~=99999)
end)

test("Guard upkeep, cards and menu views do not re-ensure per owned property",function()
    local w=quietWorld(781)
    local f=F.ensure(w,C)
    for id=1,#F.homes do f.homes[id]=true end
    local p=F.catalog[1]
    local function counted(fn)
        local original=F.ensure
        local calls=0
        F.ensure=function(...) calls+=1 return original(...) end
        local ok,a,b=pcall(fn)
        F.ensure=original
        assert(ok,a)
        return calls,a,b
    end
    local function viewEnsure()
        local v={}
        F.view(v,{tab=8,tabs=true,fronts={mode=1,at=1}},w,nil,C,nil,cfg)
        return v.business.selDefense
    end
    local function cardEnsure()
        local c=F.card(w,C,{x=p[4],y=p[5],z=p[6]})
        return c and c.title
    end
    -- One owned front: baseline work for a single property.
    f.owned,f.up={},{}
    f.owned[1]=true f.up[1]={g=1,s=2}
    local oneUpkeep,upkeepValue=counted(function() return F.upkeep(w,C) end)
    local oneView=counted(viewEnsure)
    local oneCard=counted(cardEnsure)
    -- Every front owned: the work must not grow with the number of fronts.
    for id=1,#F.catalog do f.owned[id]=true f.up[id]={g=1,s=1} end
    local allUpkeep,allUpkeepValue=counted(function() return F.upkeep(w,C) end)
    local allView=counted(viewEnsure)
    local allCard=counted(cardEnsure)
    assert(oneUpkeep==1 and allUpkeep==1,"F.upkeep must ensure once, got "..oneUpkeep.." / "..allUpkeep)
    assert(oneCard==1 and allCard==1,"F.card must ensure once, got "..oneCard.." / "..allCard)
    assert(allView<=oneView and oneView<=12,"F.view ensure calls must not grow with owned fronts: "..oneView.." -> "..allView)
    assert(type(upkeepValue)=="number" and upkeepValue>0 and allUpkeepValue>upkeepValue)
    -- The shortcut reads the same levels and defense as the public readers.
    assert(f.up[1].g==1 and f.up[1].s==1 and F.levels(w,1)==1 and F.defense(w,1)==F.baseDefense(1)+2+1)
end)

print(string.format("All %d business-front tests passed",passed))
