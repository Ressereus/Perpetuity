-- Business fronts: buy real Leonida shops with story-bank money, collect clean
-- profit and skims, and launder dirty cash through the businesses you own.
-- Catalogue adapted from extralifemike/gta6-rent-mod v1.0 (real shop names,
-- areas, coordinates and prices). The banking, laundering and UI are native
-- to Perpetuity; the story bank is debited and credited with VISE::_ADD_CASH.
local F={}
local BANK=0x545AA73A
local PAYBACK=120        -- playable cycles to earn back the purchase price
local SELL_SHARE=.5      -- resale pays half the purchase price
local RACKET_SKIM=.5     -- dirty cash per cycle from each owned Perpetuity site, as a share of its rate
local CASH_CAP=1000000
local BANK_CAP=2000000
F.payback=PAYBACK
F.cashCap=CASH_CAP
F.sellShare=SELL_SHARE
F.racketSkim=RACKET_SKIM
-- Each kind has its own books: skim is dirty cash generated per cycle as a
-- share of clean profit; wash is laundering capacity as a multiple of clean
-- profit; fee is the percentage the front keeps for washing dirty money.
local KINDS={
    Bank={label="Private bank",skim=0,wash=15,fee=6},
    Clothes={label="Clothing store",skim=.20,wash=2,fee=18},
    Formal={label="Formal wear",skim=.18,wash=2.2,fee=17},
    Thrift={label="Thrift store",skim=.25,wash=1.8,fee=20},
    Shoes={label="Shoe store",skim=.20,wash=2,fee=19},
    Salon={label="Hair salon",skim=.35,wash=1.5,fee=22},
    Tattoo={label="Tattoo parlor",skim=.40,wash=1.6,fee=20},
    Pawn={label="Pawn shop",skim=.30,wash=2.4,fee=18},
    Jewelry={label="Jewelry store",skim=.25,wash=2.5,fee=16},
    CarWash={label="Car wash",skim=.30,wash=4,fee=15},
    Club={label="Strip club",skim=.80,wash=5,fee=16},
}
-- {name, kind, area, x, y, z, price}. IDs are the row numbers and must stay
-- stable once saved. Gibson Brothers Bank is not part of the rent-mod
-- catalogue: it is the late-game private bank, priced above the clubs.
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
F.catalog=PROPS
F.kinds=KINDS
function F.money(n)
    local digits=tostring(math.abs(math.floor(n))):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..digits
end
local function profit(id)
    return math.floor(PROPS[id][7]/PAYBACK)
end
F.profit=profit
function F.kind(id)
    return KINDS[PROPS[id][2]]
end
function F.skim(id)
    local p=PROPS[id]
    return math.floor(profit(id)*KINDS[p[2]].skim)
end
function F.capacity(id)
    local p=PROPS[id]
    return math.floor(profit(id)*KINDS[p[2]].wash)
end
-- Cheapest laundromats first: a private bank takes the bulk of the dirty cash.
local washOrder={}
for id=1,#PROPS do washOrder[id]=id end
table.sort(washOrder,function(a,b)
    local fa,fb=KINDS[PROPS[a][2]].fee,KINDS[PROPS[b][2]].fee
    return if fa==fb then a<b else fa<fb
end)
function F.ensure(w)
    local f=w.fronts
    if type(f)~="table" then
        f={cash=0,clean=0,owned={},at=w.t or 0,banked=0,fees=0,laundered=0,earned=0}
        w.fronts=f
    end
    for k,v in pairs({cash=0,clean=0,at=w.t or 0,banked=0,fees=0,laundered=0,earned=0}) do
        if f[k]==nil then f[k]=v end
    end
    if type(f.owned)~="table" then f.owned={} end
    return f
end
local function allocate(f,available,cycles)
    local net,fees,washed=0,0,0
    for _,id in ipairs(washOrder) do
        if available<=0 then break end
        if f.owned[id] then
            local take=math.min(available,F.capacity(id)*cycles)
            if take>0 then
                local fee=math.floor(take*F.kind(id).fee/100)
                net+=take-fee
                fees+=fee
                washed+=take
                available-=take
            end
        end
    end
    return net,fees,washed
end
function F.summary(w,C)
    local f=F.ensure(w)
    local s={cash=f.cash,clean=f.clean,banked=f.banked,fees=f.fees,laundered=f.laundered,owned=0,profit=0,frontSkim=0,racket=0,capacity=0}
    for id,p in ipairs(PROPS) do
        if f.owned[id] then
            local q=profit(id)
            local k=KINDS[p[2]]
            s.owned+=1
            s.profit+=q
            s.frontSkim+=math.floor(q*k.skim)
            s.capacity+=math.floor(q*k.wash)
            s.minFee=math.min(s.minFee or k.fee,k.fee)
            s.maxFee=math.max(s.maxFee or k.fee,k.fee)
        end
    end
    for i,b in ipairs(w.bases or {}) do
        local site=C.sites[i]
        if b.owner==C.player and not site.retired and not b.vacantUntil and not b.tasks then
            s.racket+=math.floor(site.rate*RACKET_SKIM)
        end
    end
    s.netNow,s.feeNow,s.washNow=allocate(f,f.cash,1)
    s.dirtyRate=s.frontSkim+s.racket
    s.cleanRate=s.profit+s.netNow
    return s
end
-- One settlement per playable cycle. Clean profit and laundered money wait in
-- f.clean until the runtime can credit the story bank.
function F.accrue(w,C,cfg)
    local f=F.ensure(w)
    local elapsed=math.floor((w.t-f.at)/(cfg.payEvery or 600))
    if elapsed<1 then return end
    f.at+=elapsed*(cfg.payEvery or 600)
    local profitCycle,skim,racket=0,0,0
    for id,p in ipairs(PROPS) do
        if f.owned[id] then
            local q=profit(id)
            profitCycle+=q
            skim+=math.floor(q*KINDS[p[2]].skim)
        end
    end
    for i,b in ipairs(w.bases or {}) do
        local site=C.sites[i]
        if b.owner==C.player and not site.retired and not b.vacantUntil and not b.tasks then
            racket+=math.floor(site.rate*RACKET_SKIM)
        end
    end
    f.cash=math.min(CASH_CAP,f.cash+(skim+racket)*elapsed)
    local net,fees,washed=allocate(f,f.cash,elapsed)
    f.cash-=washed
    f.clean+=profitCycle*elapsed+net
    f.earned+=profitCycle*elapsed
    f.fees+=fees
    f.laundered+=washed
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
function F.flush(w,call,log,refresh)
    local f=F.ensure(w)
    if f.clean<1 and not refresh then return 0,nil end
    local before=F.balance(call)
    if not before then return 0,nil end
    local credited=0
    if f.clean>=1 then
        local amount=math.floor(math.min(f.clean,math.max(0,BANK_CAP-before)))
        if amount>=1 then
            local after=F.bank(call,amount)
            if after and after>before then
                local got=math.min(amount,after-before)
                f.clean-=got
                f.banked+=got
                credited=got
                if log then log("Fronts / bank credit +$"..got.." / clean due $"..f.clean) end
            end
        end
    end
    return credited,before+credited
end
function F.rows(w,mode)
    local f=F.ensure(w)
    local ids={}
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
    if not p then return false,"This business is not for sale." end
    local f=F.ensure(w)
    if f.owned[id] then return false,"You already own "..p[1].."." end
    local ok,why=F.debit(call,p[7])
    if not ok then return false,why end
    f.owned[id]=true
    return true,"Bought "..p[1].." for "..F.money(p[7])..". It starts trading next cycle."
end
function F.sell(w,id)
    local p=PROPS[id]
    local f=F.ensure(w)
    if not p or not f.owned[id] then return false,nil,"You do not own this business." end
    f.owned[id]=nil
    local value=math.floor(p[7]*SELL_SHARE)
    f.clean+=value
    return true,value,"Sold "..p[1].." for "..F.money(value)..". Proceeds go to your bank."
end
function F.back(ui)
    local a=ui.fronts
    if not a then return false end
    if a.confirm then a.confirm=nil return true end
    if a.msg then a.msg=nil return true end
    if not ui.tabs then ui.tabs=true return true end
    return false
end
function F.input(ui,w,S,C,rt,dx,dy,enter,save,call)
    local f=F.ensure(w)
    local a=ui.fronts
    if not a then
        a={mode=if next(f.owned) then 1 else 2,at=1}
        ui.fronts=a
    end
    if dx~=0 then
        a.mode=if a.mode==1 then 2 else 1
        a.at=1 a.confirm=nil a.msg=nil a.good=nil
    elseif dy~=0 then
        local ids=F.rows(w,a.mode)
        a.at=math.clamp(a.at+dy,1,math.max(1,#ids))
        a.confirm=nil a.msg=nil a.good=nil
    elseif enter then
        local ids=F.rows(w,a.mode)
        local id=ids[a.at]
        if not id then return end
        local p=PROPS[id]
        if a.mode==2 and f.owned[id] then
            a.confirm=nil a.msg="You already own "..p[1]..". Switch to Portfolio to sell it." a.good=true
            return
        end
        if a.confirm~=id then
            a.confirm=id a.msg=nil a.good=nil
            return
        end
        a.confirm=nil
        local ok,msg,value
        if a.mode==2 then
            if rt and rt.noSave then
                ok=false msg="Storage unavailable. Purchases are paused until the campaign can save."
            else
                ok,msg=F.buy(w,id,call)
            end
        else
            ok,value,msg=F.sell(w,id)
            if ok then a.at=math.clamp(a.at,1,math.max(1,#F.rows(w,a.mode))) end
        end
        a.msg=msg a.good=ok
        if ok then
            if S and S.say then S.say(w,"Fronts",msg) end
            if save then save() end
        end
    end
end
function F.view(v,ui,w,S,C,rt,cfg)
    local f=F.ensure(w)
    local a=ui.fronts
    if not a then
        a={mode=if next(f.owned) then 1 else 2,at=1}
        ui.fronts=a
    end
    local ids=F.rows(w,a.mode)
    a.at=math.clamp(a.at,1,math.max(1,#ids))
    local s=F.summary(w,C)
    local id=ids[a.at]
    local dist
    if id and rt and type(rt.x)=="number" and type(rt.y)=="number" then
        local p=PROPS[id]
        dist=math.sqrt((rt.x-p[4])^2+(rt.y-p[5])^2)
    end
    v.business={
        mode=a.mode,rows=ids,at=a.at,confirm=a.confirm,msg=a.msg,good=a.good,tabs=v.tabs,
        cash=s.cash,clean=s.clean,owned=s.owned,profit=s.profit,frontSkim=s.frontSkim,racket=s.racket,
        capacity=s.capacity,minFee=s.minFee,maxFee=s.maxFee,netNow=s.netNow,feeNow=s.feeNow,
        banked=s.banked,fees=s.fees,laundered=s.laundered,dirtyRate=s.dirtyRate,cleanRate=s.cleanRate,
        washNow=s.washNow,sel=id,selOwned=id and f.owned[id]==true or false,dist=dist,bank=rt and rt.frontBank,
    }
    v.back=(if a.confirm or a.msg then "Cancel" elseif not v.tabs then "Tabs" else "Close")
    if not v.tabs then
        v.nav="Business"
        if a.confirm then v.primary="Confirm"
        elseif not id then v.primary=nil
        elseif a.mode==2 then v.primary=(if id and f.owned[id] then nil else "Buy")
        else v.primary="Sell" end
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
    local portfolio=a.mode==1
    -- Segmented picker: Portfolio / Market.
    rect(40,132,610,59,{.15,.16,.193},17)
    local pick={"Portfolio","Market"}
    local pickX={41,346}
    local pickW={305,304}
    for k,s in ipairs(pick) do
        local active=k==a.mode
        if active then rect(pickX[k]+3,136,pickW[k]-6,51,if atTabs then {.265,.277,.321} else {.086,.427,.859},14)
        elseif k>1 and k-1~=a.mode then line(pickX[k],150,pickX[k],174,rule) end
        label(s,pickX[k],150,pickW[k],if active then white else lilac,face(20,true),.5)
    end
    if #a.rows==0 then
        label("No businesses owned yet",62,240,560,muted,base)
        paragraph("Switch to Market and buy your first front. Clothing stores, shoe stores, salons, car washes, strip clubs and a private bank are available.",62,282,550,lilac,base,29,4)
    else
        label(if portfolio then "Business" else "Business for sale",62,209,400,muted,sm)
        label(if portfolio then "Clean / cycle" else "Price",470,209,160,muted,sm,1)
    end
    local first=math.clamp(a.at-3,1,math.max(1,#a.rows-6))
    rail(665,245,513,#a.rows,first,#a.rows)
    for n=1,math.min(7,#a.rows-first+1) do
        local id=a.rows[first+n-1]
        local p=PROPS[id]
        local k=KINDS[p[2]]
        local y=241+(n-1)*75
        local selected=listRow(n,a.at-first+1,y,611,72,atTabs)
        local primary=if selected then white else lilac
        local nf=face(22,true)
        if width(p[1],nf)>398 then nf=face(20,true) end
        if width(p[1],nf)>398 then nf=face(18,true) end
        label(p[1],62,y+9,398,white,nf)
        label(if portfolio then "+"..F.money(F.profit(id)) else F.money(p[7]),470,y+10,160,mint,bold,1)
        label(k.label.."   /   "..p[3],62,y+40,440,if selected then primary else muted,sm)
        if a.selOwned and id==a.sel and portfolio then dot(633,y+48,4,mint) end
    end
    -- Right panel: global books first.
    label("FRONTS",722,132,400,mint,bold)
    if a.bank then label("Bank  "..F.money(a.bank),1090,134,290,white,sm,1) end
    title(if portfolio then "Your portfolio" else "Businesses for sale",721,165,670)
    label("Dirty cash",723,228,200,muted,sm)
    label(F.money(a.cash),722,255,210,amber,face(32,true))
    label("Wash capacity / cycle",944,228,210,muted,sm)
    label(F.money(a.capacity),943,255,215,white,face(32,true))
    label("Clean due / cycle",1166,228,210,muted,sm)
    label(F.money(a.cleanRate),1165,255,215,mint,face(32,true))
    label("Dirty inflow  "..F.money(a.dirtyRate).." / cycle   ("..F.money(a.racket).." rackets, "..F.money(a.frontSkim).." fronts)",723,306,660,lilac,sm)
    if a.capacity>0 then
        local fee=a.minFee.."%"
        if a.minFee~=a.maxFee then fee=a.minFee.."%-"..a.maxFee.."%" end
        label("Laundering now  "..F.money(a.washNow).." dirty  ->  "..F.money(a.netNow).." clean   /   fee "..fee,723,332,660,if a.cash>0 then white else muted,sm)
    else
        label("No front owned yet. Buy a business to start laundering.",723,332,660,muted,sm)
    end
    if a.clean>0 then label("Awaiting bank  "..F.money(a.clean),1160,360,225,amber,sm,1) end
    line(723,382,1390,382,rule)
    local id=a.sel
    if not id then
        if a.msg then
            rect(720,386,676,76,if a.good then fill else {.1,.18,.29},15)
            paragraph(a.msg,739,399,640,if a.good then mint else amber,sm,26,2)
        else
            paragraph("Buy a clothing store, shoe store, salon, car wash, pawn shop, tattoo parlor, strip club or the private bank. Every front reports clean profit and takes a cut for washing dirty cash.",724,410,660,lilac,base,30,4)
        end
        return
    end
    local p=PROPS[id]
    local k=KINDS[p[2]]
    local owned=a.selOwned
    label(k.label.."   /   "..p[3],723,398,660,pink,bold)
    local nf=face(32,true)
    if width(p[1],nf)>660 then nf=face(28,true) end
    if width(p[1],nf)>660 then nf=face(24,true) end
    label(p[1],722,428,665,white,nf)
    label(if owned then "Owned" else "For sale",723,472,120,if owned then mint else pink,bold)
    if a.dist then
        local d=a.dist
        label("Distance  "..(if d>=1000 then string.format("%.1f km",d/1000) else tostring(math.floor(d)).." m"),1000,472,388,lilac,sm,1)
    end
    rect(720,508,676,154,fill,18)
    local function row(y,key,val,color,weight)
        label(key,741,y,270,muted,sm)
        label(val,1015,y-1,361,color or white,if weight then bold else base,1)
    end
    row(523,"Purchase price",F.money(p[7]),white,true)
    row(549,"Clean profit / cycle","+"..F.money(F.profit(id)),mint,true)
    row(575,"Dirty skim / cycle","+"..F.money(F.skim(id)),amber)
    row(601,"Wash capacity / cycle",F.money(F.capacity(id)))
    row(627,"Laundering fee",k.fee.."%")
    if a.msg then
        rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
        paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
    elseif a.confirm==id then
        local prompt=if portfolio then "Sell "..p[1].." for "..F.money(math.floor(p[7]*SELL_SHARE)).."? Press Enter again to confirm."
            else "Buy "..p[1].." for "..F.money(p[7]).." from your bank? Press Enter again to confirm."
        paragraph(prompt,724,684,665,white,bold,29,2)
    else
        local hint=if portfolio then "Selling pays half the purchase price into your bank. Clean profit and laundered cash are paid out every cycle."
            elseif owned then "You already own this business. Switch to Portfolio to review or sell it."
            else "Purchases are paid from your story bank account. Every owned front adds clean profit, dirty skims and laundering capacity each cycle."
        paragraph(hint,724,688,665,lilac,sm,26,3)
    end
end
-- Menu notice ageing, shared with the main runtime to keep its source under
-- VISE's per-module limit. Keeps the original staggering rules unchanged.
function F.advanceNotices(rt,w,ui,Display,dt)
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
