-- Standalone Luau. Exercise business fronts, story-bank debits/credits,
-- laundering, the campaign save format and the menu without VISE or a game.
local F=require("../src/fronts")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars,cfg.encounters,cfg.firstText,cfg.betweenJobs= false,false,1e9,1e12
cfg.firstWar,cfg.warGap,cfg.warAt,cfg.firstEvent=1e12,1e12,1e12,1e12
cfg.payEvery=600
local S=require("../src/sim")(C,cfg)
local Mail=require("../src/mail")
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

test("Catalogue carries real Leonida clothing, shoe, salon, club and bank fronts",function()
    assert(#F.catalog==29)
    local kinds,names={},{}
    for id,p in ipairs(F.catalog) do
        local name,kind,area,x,y,z,price=p[1],p[2],p[3],p[4],p[5],p[6],p[7]
        assert(type(name)=="string" and not names[name],"duplicate name "..name)
        names[name]=true
        assert(F.kinds[kind],"unknown kind "..tostring(kind))
        assert(type(area)=="string" and type(x)=="number" and type(y)=="number" and type(z)=="number")
        assert(type(price)=="number" and price>0 and price%1==0)
        kinds[kind]=(kinds[kind] or 0)+1
        local profit=F.profit(id)
        assert(profit==math.floor(price/120))
        assert(F.skim(id)==math.floor(profit*F.kinds[kind].skim))
        assert(F.capacity(id)==math.floor(profit*F.kinds[kind].wash))
    end
    assert(kinds.Clothes==3 and kinds.Formal==2 and kinds.Thrift==2)
    assert(kinds.Shoes==4 and kinds.Salon==6 and kinds.Tattoo==2)
    assert(kinds.Pawn==2 and kinds.Jewelry==2 and kinds.CarWash==2 and kinds.Club==3 and kinds.Bank==1)
    assert(F.catalog[idOf("Suburban")][2]=="Clothes")
    assert(F.catalog[idOf("Callus - Decor District")][2]=="Shoes")
    assert(F.catalog[idOf("Bellissima Hair Salon")][2]=="Salon")
    assert(F.catalog[idOf("Delights Cabaret")][2]=="Club")
    assert(F.catalog[idOf("Gibson Brothers Bank")][2]=="Bank")
    assert(F.money(0)=="$0" and F.money(135000)=="$135,000" and F.money(1200000)=="$1,200,000")
end)

test("Old campaigns without fronts load and new campaigns start clean",function()
    local w=S.new(645)
    assert(type(w.fronts)=="table")
    local f=w.fronts
    assert(f.cash==0 and f.clean==0 and f.at==0 and next(f.owned)==nil)
    assert(S.valid(w))
    w.fronts=nil
    assert(S.valid(w))
    local old={t=42}
    local f2=F.ensure(old)
    assert(f2==old.fronts and f2.at==42 and f2.cash==0 and next(f2.owned)==nil)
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
    ok=assert(F.buy(w,idOf("Gibson Brothers Bank"),b.call))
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
    ok=assert(F.buy(w,shop,b.call))
    assert(w.fronts.owned[shop] and b.balance==365000)
end)

test("Selling returns half the price to the clean payout queue",function()
    local w=S.new(648)
    local b=bank(500000)
    local shop=idOf("Drip Drops")
    local ok,value,msg=F.sell(w,shop)
    assert(not ok and value==nil and msg:find("do not own",1,true))
    assert(F.buy(w,shop,b.call))
    ok,value,msg=F.sell(w,shop)
    assert(ok and value==140000 and msg:find("Sold Drip Drops",1,true),msg)
    assert(not w.fronts.owned[shop] and w.fronts.cash==0 and w.fronts.clean==140000)
    assert(not F.sell(w,shop))
    local credited,balance=F.flush(w,b.call)
    assert(credited==140000 and balance==b.balance and w.fronts.clean==0)
    assert(b.balance==500000-280000+140000)
end)

test("An owned strip club earns clean profit, skims dirty cash and launders it",function()
    local w=S.new(649)
    local f=w.fronts
    local club=idOf("Delights Cabaret")
    f.owned[club]=true
    w.t=cfg.payEvery-1
    F.accrue(w,C,cfg)
    assert(f.clean==0 and f.cash==0,"settled before a full cycle")
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    -- $540,000 club: $4,500 clean profit, $3,600 dirty skim, $22,500 wash capacity at 16%.
    assert(f.earned==4500 and f.cash==0 and f.laundered==3600 and f.fees==576)
    assert(f.clean==4500+3600-576)
    assert(f.at==cfg.payEvery)
    F.accrue(w,C,cfg)
    assert(f.clean==7524,"same cycle paid twice")
end)

test("Several elapsed cycles settle once with the same totals",function()
    local w=S.new(650)
    local f=w.fronts
    f.owned[idOf("Delights Cabaret")]=true
    w.t=3*cfg.payEvery
    F.accrue(w,C,cfg)
    assert(f.earned==13500 and f.laundered==10800 and f.fees==1728 and f.clean==22572)
    assert(f.cash==0 and f.at==3*cfg.payEvery)
end)

test("Owned rackets add dirty skim without touching clean contract or crew ledgers",function()
    local w=S.new(651)
    local f=w.fronts
    w.bases[1].owner=C.player
    w.bases[1].vacantUntil=nil w.bases[1].tasks=nil
    local rate=C.sites[1].rate
    local beforePending,beforeReserve=w.pending,w.families[C.player].funds
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    assert(f.cash==math.floor(rate*0.5) and f.clean==0 and f.laundered==0)
    assert(w.pending==beforePending and w.families[C.player].funds==beforeReserve)
    w.t=2*cfg.payEvery
    F.accrue(w,C,cfg)
    assert(f.cash==2*math.floor(rate*0.5))
end)

test("Laundering uses the cheapest owned capacity first and leaves excess dirty cash",function()
    local w=S.new(652)
    local f=w.fronts
    local wash,club=idOf("RON Car Wash - Bayside"),idOf("Delights Cabaret")
    f.owned[wash]=true f.owned[club]=true
    f.cash=20000
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    -- Car wash takes its full cheaper capacity first, then the club washes the rest.
    local carCap=F.capacity(wash)
    local total=20000+F.skim(wash)+F.skim(club)
    local carFee=math.floor(carCap*15/100)
    local clubTake=total-carCap
    local clubFee=math.floor(clubTake*16/100)
    assert(carCap==9332 and total==24299)
    assert(f.laundered==total and f.fees==carFee+clubFee and f.cash==0)
    assert(f.clean==F.profit(wash)+F.profit(club)+total-carFee-clubFee)
    -- Without a front, dirty cash piles up and is capped.
    local empty=S.new(653)
    empty.bases[1].owner=C.player empty.bases[1].vacantUntil=nil empty.bases[1].tasks=nil
    empty.fronts.cash=F.cashCap-10
    empty.t=cfg.payEvery
    F.accrue(empty,C,cfg)
    assert(empty.fronts.cash==F.cashCap and empty.fronts.clean==0)
end)

test("The private bank washes at 6% and adds its own clean profit",function()
    local w=S.new(654)
    local f=w.fronts
    f.owned[idOf("Delights Cabaret")]=true
    f.owned[idOf("Gibson Brothers Bank")]=true
    w.t=cfg.payEvery
    F.accrue(w,C,cfg)
    -- Club skims $3,600. Bank capacity $150,000 at 6% takes it all: fee $216, net $3,384.
    assert(f.fees==216 and f.laundered==3600 and f.cash==0)
    assert(f.clean==4500+10000+3384)
    local s=F.summary(w,C)
    assert(s.owned==2 and s.profit==14500 and s.capacity==172500 and s.frontSkim==3600)
    assert(s.minFee==6 and s.maxFee==16 and s.netNow==0 and s.washNow==0)
end)

test("Clean proceeds are credited to the story bank with the bank cap respected",function()
    local w=S.new(655)
    local f=w.fronts
    local b=bank(1000)
    f.clean=7524
    local logs={}
    local credited,balance=F.flush(w,b.call,function(s) table.insert(logs,s) end)
    assert(credited==7524 and balance==8524 and b.balance==8524 and f.clean==0 and f.banked==7524)
    assert(#logs==1 and logs[1]:find("+$7524",1,true))
    b.balance=1999000
    f.clean=5000
    credited,balance=F.flush(w,b.call)
    assert(credited==1000 and balance==2000000 and b.balance==2000000 and f.clean==4000 and f.banked==8524)
    credited,balance=F.flush(w,b.call)
    assert(credited==0 and f.clean==4000 and b.balance==2000000)
    b.fail=true
    f.clean=50
    credited,balance=F.flush(w,b.call)
    assert(credited==0 and balance==nil and f.clean==50 and f.banked==8524)
    -- Refresh reads the balance even when nothing is owed; closed menu does not call the bank.
    b.fail=false
    f.clean=0
    local calls=b.calls
    local got,bal=F.flush(w,b.call,nil,false)
    assert(got==0 and bal==nil and b.calls==calls)
    got,bal=F.flush(w,b.call,nil,true)
    assert(got==0 and bal==2000000 and b.calls==calls+1)
end)

test("Campaign validation accepts real fronts state and rejects corruption",function()
    local w=S.new(656)
    local b=bank(5000000)
    assert(F.buy(w,idOf("Onyx Salon"),b.call))
    assert(F.buy(w,idOf("Gibson Brothers Bank"),b.call))
    assert(S.valid(w))
    local snap=Mail.storage(w)
    assert(type(snap.fronts)=="table" and snap.fronts.owned[idOf("Onyx Salon")] and snap.fronts.owned[idOf("Gibson Brothers Bank")])
    local bad=table.clone(w.fronts)
    bad.cash=-1 w.fronts=bad assert(not S.valid(w))
    bad=table.clone(w.fronts) bad.clean=0/0 w.fronts=bad assert(not S.valid(w))
    bad=table.clone(w.fronts) bad.owned={[999]=true} w.fronts=bad assert(not S.valid(w))
    bad=table.clone(w.fronts) bad.owned={[1]="yes"} w.fronts=bad assert(not S.valid(w))
    bad=table.clone(w.fronts) bad.owned=nil w.fronts=bad assert(not S.valid(w))
    bad=table.clone(w.fronts) bad.at=-5 w.fronts=bad assert(not S.valid(w))
    w.fronts=snap.fronts
    assert(S.valid(w))
end)

test("The campaign tick settles fronts after the normal crew payouts",function()
    local w=S.new(657)
    w.offerAt,w.warAt,w.encounterAt=1e12,1e12,1e12
    w.fronts.owned[idOf("Delights Cabaret")]=true
    local pendingBefore=w.pending
    S.update(w,cfg.payEvery,0,0)
    assert(w.t==cfg.payEvery)
    assert(w.fronts.clean==7524 and w.fronts.cash==0 and w.fronts.at==cfg.payEvery)
    assert(w.pending==pendingBefore)
    assert(S.valid(w))
end)

local function dummyS()
    local s={said={}}
    function s.say(w,who,text) table.insert(s.said,{who=who,text=text}) end
    return s
end

test("Market purchase and portfolio sale need two presses and save once each",function()
    local w=S.new(658)
    local S2=dummyS()
    local b=bank(2000000)
    local ui={tabs=false}
    local saves=0
    local function save() saves+=1 return true end
    local function input(dx,dy,enter) F.input(ui,w,S2,C,{},dx,dy,enter or false,save,b.call) end
    assert(ui.fronts==nil)
    input(0,0,false)
    assert(ui.fronts.mode==2 and ui.fronts.at==1)
    local first=F.rows(w,2)[1]
    assert(first==idOf("Nifty Threads Island Wear"))
    input(0,0,true)
    assert(ui.fronts.confirm==first and not w.fronts.owned[first] and b.balance==2000000 and saves==0)
    input(0,0,true)
    assert(w.fronts.owned[first] and ui.fronts.confirm==nil and ui.fronts.msg:find("Bought",1,true) and saves==1)
    assert(b.balance==2000000-135000 and #S2.said==1 and S2.said[1].who=="Fronts")
    input(0,0,true)
    assert(not ui.fronts.confirm and ui.fronts.msg:find("already own",1,true) and saves==1)
    input(1,0,false)
    assert(ui.fronts.mode==1 and ui.fronts.at==1)
    input(0,0,true)
    assert(ui.fronts.confirm==first)
    input(0,0,true)
    assert(not w.fronts.owned[first] and w.fronts.clean==67500 and saves==2 and #S2.said==2)
    assert(#F.rows(w,1)==0 and ui.fronts.at==1)
    -- Backspace cancels a pending confirmation or receipt before closing the menu.
    local shop=idOf("Suburban")
    input(1,0,false)
    assert(ui.fronts.mode==2)
    ui.fronts.at=1
    for _=1,#F.rows(w,2) do
        if F.rows(w,2)[ui.fronts.at]==shop then break end
        input(0,1,false)
    end
    assert(F.rows(w,2)[ui.fronts.at]==shop)
    input(0,0,true)
    assert(ui.fronts.confirm==shop)
    assert(F.back(ui)==true and ui.fronts.confirm==nil)
    assert(F.back(ui)==true and ui.tabs==true)
    assert(F.back(ui)==false)
    assert(S.valid(w))
end)

test("Insufficient funds keeps the purchase open with a clear message",function()
    local w=S.new(659)
    local S2=dummyS()
    local b=bank(1000)
    local ui={}
    local function input(enter) F.input(ui,w,S2,C,{},0,0,enter,function() return true end,b.call) end
    input(false) input(true) input(true)
    assert(ui.fronts.msg:find("Not enough money",1,true) and not next(w.fronts.owned))
    assert(b.balance==1000 and #S2.said==0)
end)

test("Purchases pause when the campaign cannot be saved",function()
    local w=S.new(662)
    local S2=dummyS()
    local b=bank(2000000)
    local ui={tabs=false}
    local rt={noSave=true}
    local function input(enter) F.input(ui,w,S2,C,rt,0,0,enter,function() return true end,b.call) end
    input(false) input(true) input(true)
    assert(ui.fronts.msg:find("Storage unavailable",1,true) and not next(w.fronts.owned))
    assert(b.balance==2000000 and #S2.said==0)
end)

local function render(v,ui,w,S2,C,rt)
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

test("Menu view and draw render market, portfolio, confirmation and receipt states",function()
    local w=S.new(660)
    local S2=dummyS()
    local b=bank(2000000)
    local ui={tabs=false}
    local rt={x=0,y=0,frontBank=2000000}
    local v={tabs=false}
    F.input(ui,w,S2,C,rt,0,0,false,function() return true end,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business and v.business.mode==2 and v.business.sel==idOf("Nifty Threads Island Wear"))
    assert(v.primary=="Buy" and v.nav=="Business" and v.back=="Tabs")
    local text=render(v,ui,w,S2,C,rt)
    for _,needle in ipairs({"FRONTS","Dirty cash","Wash capacity / cycle","Clean due / cycle","Nifty Threads Island Wear","Thrift store","Key Lento","$135,000","Bank  $2,000,000"}) do
        assert(text:find(needle,1,true),needle.." missing from market view")
    end
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.primary=="Confirm" and v.back=="Cancel")
    text=render(v,ui,w,S2,C,rt)
    assert(text:find("Press Enter again to confirm",1,true))
    F.input(ui,w,S2,C,rt,0,0,true,function() return true end,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business.owned==1 and v.business.profit==1125 and v.business.capacity==2025 and v.business.selOwned)
    text=render(v,ui,w,S2,C,rt)
    assert(text:find("Bought Nifty Threads Island Wear",1,true))
    -- Portfolio with the shop, then empty portfolio and selected strip club details.
    F.input(ui,w,S2,C,rt,1,0,false,function() return true end,b.call)
    F.view(v,ui,w,S2,C,rt,cfg)
    assert(v.business.mode==1 and v.primary=="Sell")
    text=render(v,ui,w,S2,C,rt)
    for _,needle in ipairs({"Your portfolio","Owned","Selling pays half the purchase price","+$1,125","+$281"}) do
        assert(text:find(needle,1,true),needle.." missing from portfolio view")
    end
    local empty=S.new(661)
    local ui2={tabs=true,fronts={mode=1,at=1}}
    local v2={tabs=true}
    F.view(v2,ui2,empty,S2,C,rt,cfg)
    local t2=render(v2,ui2,empty,S2,C,rt)
    assert(t2:find("No businesses owned yet",1,true) and t2:find("Open Fronts",1,false)==nil)
    local ui3={tabs=false,fronts={mode=2,at=1}}
    local v3={tabs=false}
    ui3.fronts.at=#F.rows(empty,2)-1
    F.view(v3,ui3,empty,S2,C,rt,cfg)
    local t3=render(v3,ui3,empty,S2,C,rt)
    assert(t3:find("Delights Cabaret",1,true) and t3:find("Strip club",1,true) and t3:find("Laundering fee",1,true) and t3:find("16%",1,true))
    ui3.fronts.at=#F.rows(empty,2)
    F.view(v3,ui3,empty,S2,C,rt,cfg)
    local t4=render(v3,ui3,empty,S2,C,rt)
    assert(t4:find("Gibson Brothers Bank",1,true) and t4:find("Private bank",1,true) and t4:find("6%",1,true) and t4:find("$1,200,000",1,true))
end)

print(string.format("All %d business-front tests passed",passed))
