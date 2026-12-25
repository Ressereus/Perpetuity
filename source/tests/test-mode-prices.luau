-- Headless tests for the manual test pricing mode. Run with the Luau CLI:
--   luau source/tests/test-mode-prices.luau
-- No VISE, no game save, no native call and no RNG.
local campaign=require("../src/sim")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars,cfg.encounters,cfg.hunts=false,false,false
cfg.firstText,cfg.betweenJobs,cfg.firstWar,cfg.warGap,cfg.warAt,cfg.firstEvent=1e12,1e12,1e12,1e12,1e12,1e12
local S=campaign(C,cfg)
local F=require("../src/frontsui").fronts
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    F.setTestMode(false)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end
local function idOf(name)
    for id,p in ipairs(F.catalog) do if p[1]==name then return id end end
    error("missing front "..name)
end
local function bank(initial)
    local b={balance=initial,calls=0}
    function b.call(name,sig,bucket,delta)
        assert(name=="VISE::_ADD_CASH" and sig=="u32,i64->i64" and bucket==F.bankBucket)
        assert(type(delta)=="number" and delta%1==0)
        b.calls+=1
        if delta==0 then return b.balance end
        if b.balance+delta<0 then return b.balance end
        b.balance+=delta
        return b.balance
    end
    return b
end
local function dummyS()
    local s={said={}}
    function s.say(w,who,text) table.insert(s.said,{who=who,text=text}) end
    return s
end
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
local function viewText(w,ui,rt)
    local S2=dummyS()
    local v={tabs=false}
    F.view(v,ui,w,S2,C,rt or {x=0,y=0,frontBank=1000000},cfg)
    return render(v,ui)
end
local front=idOf("Delights Cabaret")
local home=1
local garage=1
assert(F.garages[garage][8]==0)

test("The library defaults to normal prices while config enables the runtime switch",function()
    assert(F.testMode==false and F.testModeActive()==false)
    assert(F.testScale==1000)
    assert(require("../src/config").testMode==true,"the deployed config must enable the test switch")
    assert(F.frontPrice(front)==F.catalog[front][7])
    assert(F.homePrice(home)==F.homes[home][7])
    assert(F.garagePrice(garage)==F.garages[garage][6])
    for id,p in ipairs(F.catalog) do
        assert(F.frontPrice(id)==p[7])
        assert(F.frontSaleValue(id)==math.floor(p[7]*F.sellShare))
    end
    for id,h in ipairs(F.homes) do
        assert(F.homePrice(id)==h[7])
        assert(F.homeSaleValue(id)==math.floor(h[7]*F.sellShare))
    end
    for id,g in ipairs(F.garages) do
        assert(F.garagePrice(id)==g[6])
        assert(F.garageSaleValue(id)==math.floor(g[6]*F.sellShare))
    end
    assert(F.frontPrice(99999)==nil and F.homePrice(99999)==nil and F.garagePrice(99999)==nil)
end)

test("setTestMode divides every purchase price and derives sale values from it",function()
    assert(F.setTestMode(true)==true and F.testMode==true and F.testModeActive()==true)
    for id,p in ipairs(F.catalog) do
        local expected=math.max(1,math.floor(p[7]/F.testScale))
        assert(F.frontPrice(id)==expected,id.." front price")
        assert(F.frontSaleValue(id)==math.floor(expected*F.sellShare))
    end
    for id,h in ipairs(F.homes) do
        local expected=math.max(1,math.floor(h[7]/F.testScale))
        assert(F.homePrice(id)==expected,id.." home price")
        assert(F.homeSaleValue(id)==math.floor(expected*F.sellShare))
    end
    for id,g in ipairs(F.garages) do
        local expected=math.max(1,math.floor(g[6]/F.testScale))
        assert(F.garagePrice(id)==expected,id.." garage price")
        assert(F.garageSaleValue(id)==math.floor(expected*F.sellShare))
    end
    assert(F.frontPrice(front)==540 and F.homePrice(home)==325 and F.garagePrice(garage)==31)
    -- The minimum of one is honoured for very small quotients.
    local scale=F.testScale
    F.testScale=10000000
    assert(F.frontPrice(front)==1 and F.homePrice(home)==1 and F.garagePrice(garage)==1)
    assert(F.frontSaleValue(front)==0 and F.homeSaleValue(home)==0 and F.garageSaleValue(garage)==0)
    F.testScale=scale
    assert(F.setTestMode(false)==false and F.testMode==false and F.testModeActive()==false)
    assert(F.frontPrice(front)==F.catalog[front][7] and F.homePrice(home)==F.homes[home][7] and F.garagePrice(garage)==F.garages[garage][6])
    assert(F.setTestMode(nil)==false and F.setTestMode(0)==false)
end)

test("buy and sell use the reduced prices and never create money",function()
    F.setTestMode(true)
    -- Front.
    local w=S.new(700)
    local b=bank(1000000)
    local price=F.frontPrice(front)
    local original=F.catalog[front][7]
    assert(price==540 and original==540000)
    local ok,msg=F.buy(w,front,b.call)
    assert(ok and w.fronts.owned[front]==true and b.balance==1000000-price)
    assert(msg:find("Bought Delights Cabaret for "..F.money(price),1,true),msg)
    assert(not msg:find(F.money(original),1,true),"the old price must not appear in the receipt")
    local sold,value,sellMsg=F.sell(w,front,b.call)
    assert(sold and value==F.frontSaleValue(front) and value==math.floor(price*F.sellShare) and value<=math.floor(price/2))
    assert(w.fronts.owned[front]==nil and b.balance==1000000-price+value and b.balance<1000000)
    assert(sellMsg:find("Sold Delights Cabaret for "..F.money(value),1,true),sellMsg)
    -- Home.
    local wh=S.new(701)
    local bh=bank(1000000)
    local hprice=F.homePrice(home)
    local horig=F.homes[home][7]
    assert(hprice==325 and horig==325000)
    local hok,hmsg=F.buyHome(wh,home,bh.call)
    assert(hok and wh.fronts.homes[home]==true and bh.balance==1000000-hprice)
    assert(hmsg:find("Bought "..F.homes[home][1].." for "..F.money(hprice),1,true),hmsg)
    assert(not hmsg:find(F.money(horig),1,true))
    local hsold,hvalue,hsell=F.sellHome(wh,home,bh.call)
    assert(hsold and hvalue==F.homeSaleValue(home) and hvalue==math.floor(hprice*F.sellShare) and hvalue<=math.floor(hprice/2))
    assert(wh.fronts.homes[home]==nil and bh.balance==1000000-hprice+hvalue and bh.balance<1000000)
    assert(hsell:find("Sold "..F.homes[home][1].." for "..F.money(hvalue),1,true),hsell)
    -- Garage.
    local wg=S.new(702)
    local bg=bank(1000000)
    local gprice=F.garagePrice(garage)
    local gorig=F.garages[garage][6]
    assert(gprice==31 and gorig==31000)
    local gok,gmsg=F.buyGarage(wg,garage,bg.call)
    assert(gok and wg.fronts.garages[garage]==true and bg.balance==1000000-gprice)
    assert(gmsg:find("Bought "..F.garages[garage][1].." for "..F.money(gprice),1,true),gmsg)
    assert(not gmsg:find(F.money(gorig),1,true))
    local gsold,gvalue,gsell=F.sellGarage(wg,garage,bg.call)
    assert(gsold and gvalue==F.garageSaleValue(garage) and gvalue==math.floor(gprice*F.sellShare))
    assert(gvalue<=math.floor(gprice/2) and bg.balance==1000000-gprice+gvalue and bg.balance<1000000)
    assert(gsell:find("Sold "..F.garages[garage][1].." for "..F.money(gvalue),1,true),gsell)
    -- Disabling restores the normal purchase price.
    F.setTestMode(false)
    local wn=S.new(703)
    local bn=bank(2000000)
    local nok,nmsg=F.buy(wn,front,bn.call)
    assert(nok and bn.balance==2000000-original and nmsg:find(F.money(original),1,true),nmsg)
end)

test("Menus, prompts, cards and pin labels show effective prices only",function()
    F.setTestMode(true)
    local w=S.new(704)
    -- Front market row and confirmation prompt.
    local at=assert(table.find(F.rows(w,C,2),front))
    local ui={tabs=false,fronts={mode=2,at=at,confirm=front}}
    local text=viewText(w,ui)
    assert(text:find(F.money(F.frontPrice(front)),1,true),text)
    assert(text:find("Buy Delights Cabaret for "..F.money(F.frontPrice(front)),1,true),text)
    assert(not text:find(F.money(F.catalog[front][7]),1,true),"old front price is displayed")
    -- Home row and confirmation prompt, with resale value from the paid price.
    local homesRows=F.rows(w,C,4,F.defaultHomeFilters())
    local hat=assert(table.find(homesRows,home))
    local hui={tabs=false,tab=9,fronts={mode=4,at=hat,confirm=home}}
    local htext=viewText(w,hui)
    assert(htext:find(F.money(F.homePrice(home)),1,true),htext)
    assert(htext:find("Buy "..F.homes[home][1].." for "..F.money(F.homePrice(home)),1,true),htext)
    assert(htext:find(F.money(F.homeSaleValue(home)),1,true),htext)
    assert(not htext:find(F.money(F.homes[home][7]),1,true),"old home price is displayed")
    -- Garage row and confirmation prompt.
    local garRows=F.rows(w,C,6)
    local gat=assert(table.find(garRows,garage))
    local gui={tabs=false,tab=9,fronts={mode=6,at=gat,confirm=garage}}
    local gtext=viewText(w,gui)
    assert(gtext:find(F.money(F.garagePrice(garage)),1,true),gtext)
    assert(gtext:find("Buy "..F.garages[garage][1].." for "..F.money(F.garagePrice(garage)),1,true),gtext)
    assert(gtext:find(F.money(F.garageSaleValue(garage)),1,true),gtext)
    assert(not gtext:find(F.money(F.garages[garage][6]),1,true),"old garage price is displayed")
    -- HUD cards and pause-map pin labels.
    local p=F.catalog[front]
    local card=F.card(w,C,{x=p[4],y=p[5],z=p[6]})
    local cardText=table.concat({card.frontStats[1][1],card.frontStats[1][2]}, " ")
    assert(cardText:find(F.money(F.frontPrice(front)),1,true),cardText)
    assert(not cardText:find(F.money(p[7]),1,true),cardText)
    local h=F.homes[home]
    local hcard=F.card(w,C,{x=h[4],y=h[5],z=h[6]})
    local hcardText=table.concat({hcard.frontStats[1][1],hcard.frontStats[1][2]}, " ")
    assert(hcardText:find(F.money(F.homePrice(home)),1,true),hcardText)
    assert(not hcardText:find(F.money(h[7]),1,true),hcardText)
    local g=F.garages[garage]
    local gcard=F.card(w,C,{x=g[3],y=g[4],z=g[5]})
    local gcardText=table.concat({gcard.frontStats[1][1],gcard.frontStats[1][2]}, " ")
    assert(gcardText:find(F.money(F.garagePrice(garage)),1,true),gcardText)
    assert(not gcardText:find(F.money(g[6]),1,true),gcardText)
    local hp=F.homePinLabel(w.fronts,home)
    assert(hp:find(F.money(F.homePrice(home)),1,true) and not hp:find(F.money(h[7]),1,true),hp)
    local gp=F.garagePinLabel(w.fronts,garage)
    assert(gp:find(F.money(F.garagePrice(garage)),1,true) and not gp:find(F.money(g[6]),1,true),gp)
    assert(gp:find(F.money(F.garageSaleValue(garage)),1,true),gp)
    -- Owned front manage menu shows the reduced resale value.
    local bankObj=bank(1000000)
    assert(F.buy(w,front,bankObj.call))
    local ownedAt=assert(table.find(F.rows(w,C,1),front))
    local oui={tabs=false,fronts={mode=1,at=ownedAt,manage=front,choice=2}}
    local otext=viewText(w,oui)
    assert(otext:find("Sell  for "..F.money(F.frontSaleValue(front)),1,true),otext)
    assert(not otext:find(F.money(math.floor(F.catalog[front][7]*F.sellShare)),1,true),"old front resale is displayed")
end)

test("Rows lookups are linear per row, never repeated inside sort comparators",function()
    F.setTestMode(true)
    local w=S.new(705)
    local f=F.ensure(w,C)
    local ownedBases=0
    for i,b in ipairs(w.bases) do
        if not C.sites[i].retired and i%3==0 then
            b.owner=C.player f.stock[i]=i*100 ownedBases+=1
        end
    end
    assert(ownedBases>1)
    local function counted(name,mode,filters)
        local original=F[name]
        local calls=0
        F[name]=function(...) calls+=1 return original(...) end
        local ok,rows=pcall(F.rows,w,C,mode,filters)
        F[name]=original
        assert(ok,rows)
        return calls,rows
    end
    -- The full 512-front market was the in-game crash: two helper calls per
    -- comparison exhausted VISE's 120000-step tick budget. Effective prices
    -- are precomputed once per row, so the sort only reads a local table and
    -- never calls a helper.
    local frontCalls,frontRows=counted("frontPrice",2)
    assert(frontCalls==#frontRows,"frontPrice calls "..frontCalls.." for "..#frontRows.." rows")
    assert(#frontRows==#F.catalog)
    local homeCalls,homeRows=counted("homePrice",4,F.defaultHomeFilters())
    assert(homeCalls==#F.homes,"homePrice calls "..homeCalls.." for "..#F.homes.." rows")
    assert(#homeRows==#F.homes)
    local garageCalls,garageRows=counted("garagePrice",6)
    assert(garageCalls==#F.garages,"garagePrice calls "..garageCalls.." for "..#F.garages.." rows")
    assert(#garageRows==#F.garages)
    -- The precomputed ordering is the same ascending effective price order.
    local expected={}
    for id=1,#F.catalog do expected[id]=id end
    table.sort(expected,function(a,b)
        local pa,pb=F.frontPrice(a),F.frontPrice(b)
        if pa==pb then return a<b end
        return pa<pb
    end)
    for i,id in ipairs(expected) do assert(frontRows[i]==id,"front order differs at "..i) end
    -- Mode 3 (owned bases) used to call F.stock from its comparator, which
    -- walks F.ensure for both operands on every comparison. The rows pass now
    -- reads the already ensured stock table directly: no F.stock call and a
    -- single F.ensure per listing, never one per owned base.
    local stockCalls,baseRows=counted("stock",3)
    assert(#baseRows>0 and stockCalls==0,"mode 3 rows must read f.stock directly, got "..stockCalls.." F.stock calls")
    assert(#baseRows==ownedBases)
    local ensureCalls,baseRowsAgain=counted("ensure",3)
    assert(ensureCalls==1 and #baseRowsAgain==#baseRows,"mode 3 rows must ensure once, got "..ensureCalls)
    for i=2,#baseRows do
        assert((f.stock[baseRows[i-1]] or 0)>=(f.stock[baseRows[i]] or 0),"bases must stay sorted by dirty stock")
    end
    F.setTestMode(false)
end)

print(string.format("All %d test-mode price tests passed",passed))
