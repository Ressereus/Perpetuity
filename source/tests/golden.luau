-- Chantier 0 golden and invariant checks. Run with the Luau CLI after packaging:
--   luau source/tests/golden.luau
-- The whole run is headless: no VISE, no game save, no native call and no wallet.
local Systems,World,Settings,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local expected=require("./golden.expected")
local catalog,config,Fronts=World,table.clone(Settings),Systems(World,table.clone(Settings)).fronts
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    assert(ok,name.." : "..tostring(err))
    passed+=1
    print("PASS",name)
end

-- Canonical, deterministic encoding of pure data. It refuses every value that
-- could be a native handle or otherwise could not cross a save boundary.
local function encode(v,path,seen)
    local kind=type(v)
    if kind=="nil" then return "nil"
    elseif kind=="boolean" then return if v then "true" else "false"
    elseif kind=="number" then
        assert(v==v and v~=math.huge and v~=-math.huge,"non-finite number at "..path)
        if v==math.floor(v) and math.abs(v)<9007199254740992 then
            if v==0 then return "n0" end
            return "n"..string.format("%d",v)
        end
        return "n"..string.format("%.17g",v)
    elseif kind=="string" then
        assert(not v:find("[%z\1-\8\11\12\14-\31]"),"binary string at "..path)
        return "s"..#v..":"..v
    elseif kind=="table" then
        seen=seen or {}
        assert(not seen[v],"cyclic table at "..path)
        seen[v]=true
        local keys={}
        for k in pairs(v) do
            local kt=type(k)
            assert(kt=="number" or kt=="string","unsupported key "..kt.." at "..path)
            keys[#keys+1]=k
        end
        table.sort(keys,function(a,b)
            local ta,tb=type(a),type(b)
            if ta~=tb then return ta=="number" end
            return a<b
        end)
        local parts={"{",#keys,":"}
        for _,k in ipairs(keys) do
            local child=path.."["..tostring(k).."]"
            parts[#parts+1]=encode(k,child,seen)
            parts[#parts+1]="="
            parts[#parts+1]=encode(v[k],child,seen)
            parts[#parts+1]=";"
        end
        seen[v]=nil
        parts[#parts+1]="}"
        return table.concat(parts)
    end
    error("handle or executable value "..kind.." at "..path)
end

local function digest(text)
    local a,b=5381,2166136261
    for i=1,#text do
        local byte=string.byte(text,i)
        a=(a*257+byte)%1000000007
        b=(b*263+byte)%1000000009
    end
    return {bytes=#text,digest=string.format("%08x%08x",a,b)}
end

local function fingerprint(root)
    local text=encode(root,"w")
    return digest(text)
end

local function clone(v,seen)
    if type(v)~="table" then return v end
    local out={}
    seen=seen or {}
    assert(not seen[v],"cyclic table")
    seen[v]=true
    for k,child in pairs(v) do out[clone(k,seen)]=clone(child,seen) end
    seen[v]=nil
    return out
end

local function checkFingerprint(name,actual,reference)
    assert(actual.bytes==reference.bytes and actual.digest==reference.digest,
        string.format("%s changed: got bytes=%d digest=%s, expected bytes=%d digest=%s",
            name,actual.bytes,actual.digest,reference.bytes,reference.digest))
end

-- A front has one owner at most: player ownership, rival estate and an attack
-- are mutually consistent. Every operation base also has exactly one owner.
local function checkOwners(w,C,F)
    local f=assert(w.fronts,"fronts state missing")
    for id=1,#F.catalog do
        local player=f.owned[id]==true
        local rival=f.estate[id]
        assert(not (player and rival~=nil),"front "..id.." has both a player and a rival owner")
        if rival~=nil then
            assert(type(rival)=="string" and C.groups[rival] and rival~=C.player,"front "..id.." has an invalid rival owner")
        end
        if f.attacks[id] then assert(player,"only a player-owned front can be attacked") end
    end
    for id in pairs(f.owned) do assert(F.catalog[id],"owned front id outside the catalogue") end
    for id in pairs(f.estate) do assert(F.catalog[id],"rival front id outside the catalogue") end
    for _,b in ipairs(w.bases) do assert(type(b.owner)=="string" and C.groups[b.owner],"base without a single valid owner") end
end

-- Player front wealth: dirty cash and base reservoirs, clean proceeds waiting
-- for noon, pending BuckMe payout, minus unpaid upkeep. Cumulative fee and
-- revenue counters are not balances. Strip receipts and rents are the only
-- external inflows in this scenario; upkeep is already carried by arrears.
local function wealth(w)
    local f=w.fronts
    local dirty=f.cash
    for _,stock in pairs(f.stock) do dirty+=stock end
    return dirty+f.clean+w.pending-f.arrears,f.fees
end

local function externalInflows(w,F,cfg,dt)
    local f=w.fronts
    local every=cfg.payEvery or 600
    local elapsed=math.floor(((w.t or 0)+dt-f.at)/every)
    local receipts=0
    if elapsed>=1 then
        local made=0
        for id,p in ipairs(F.catalog) do
            if f.owned[id] and not f.attacks[id] then
                local kind=F.kinds[p[2]]
                if kind.trade then made+=F.trade(id) end
            end
        end
        if f.arrears>0 then made=math.floor(made*.5) end
        receipts=made*elapsed
    end
    local now=(w.lastCalendar or w.world or 0)+dt
    local rents,upkeep=0,0
    if now>=f.noon then
        local _,_,rent=F.homesSummary(w)
        rents=rent
        upkeep=F.upkeep(w,catalog)
    end
    -- Legitimate clean operating profit of every owned, non-attacked front.
    local profit=0
    if elapsed>=1 then
        for id in ipairs(F.catalog) do
            if f.owned[id] and not f.attacks[id] then profit+=F.cleanYield(id) end
        end
        profit*=elapsed
    end
    return receipts,rents,upkeep,profit
end

local DAY,STEP=86400,expected.stepSeconds
local TICKS=expected.days*DAY//STEP
local checkpointAt=math.floor(TICKS/2)
local S=Systems(catalog,config)
local F=S.fronts
assert(config.fronts and F==Fronts)

local function setup()
    local w=S.new(expected.seed)
    Mail.init(w)
    local wallet={balance=50000000,spent=0}
    local function call(name,sig,bucket,delta)
        assert(name=="VISE::_ADD_CASH" and sig=="u32,i64->i64" and bucket==0x545AA73A)
        assert(type(delta)=="number" and delta%1==0)
        if delta==0 then return wallet.balance end
        assert(wallet.balance+delta>=0,"golden bank overdrawn")
        wallet.balance+=delta
        if delta<0 then wallet.spent-=delta end
        return wallet.balance
    end
    -- Fixed catalogue walk: every strip club, then one of each other profile.
    local limits={Club=math.huge,Bank=1,CarWash=1,Jewelry=1,Pawn=1,Clothes=1,Salon=1}
    local bought={}
    for id,p in ipairs(F.catalog) do
        local limit=limits[p[2]]
        if limit and F.available(id) and #bought<limit then
            local ok,why=F.buy(w,id,call)
            assert(ok,why)
            bought[#bought+1]=id
            limits[p[2]]=limit-1
        end
    end
    assert(#bought>=4,"golden scenario must buy several fronts")
    local club
    for _,id in ipairs(bought) do
        if F.kind(id).trade and not club then club=id end
    end
    assert(club,"golden scenario needs a strip club")
    local ok,why=F.hireGuard(w,catalog,club,call)
    assert(ok,why)
    ok,why=F.buySecurity(w,catalog,club,call)
    assert(ok,why)
    -- Homes have no availability flag: the first catalogue row is for sale.
    local home=1
    ok,why=F.buyHome(w,home,call)
    assert(ok,why)
    ok,why=F.toggleRent(w,home)
    assert(ok,why)
    return w,wallet,bought,club,home
end

local function advance(w,ticks,accounting)
    local posx,posy=catalog.sites[1].x,catalog.sites[1].y
    local receiptsTotal,rentsTotal,upkeepTotal,profitTotal=0,0,0,0
    local v0,fees0=wealth(w)
    for tick=1,ticks do
        local beforeV,beforeFees=wealth(w)
        local receipts,rents,upkeep,profit=externalInflows(w,F,config,STEP)
        S.update(w,STEP,posx,posy)
        local afterV,afterFees=wealth(w)
        if accounting then
            local unexplained=(afterV-beforeV)+(afterFees-beforeFees)+upkeep-receipts-rents-profit
            assert(unexplained==0,string.format("money created or lost at t=%s: delta=%d fees=%d upkeep=%d receipts=%d rents=%d profit=%d unexplained=%d",
                tostring(w.t),afterV-beforeV,afterFees-beforeFees,upkeep,receipts,rents,profit,unexplained))
            receiptsTotal+=receipts
            rentsTotal+=rents
            upkeepTotal+=upkeep
            profitTotal+=profit
        end
    end
    local v1,fees1=wealth(w)
    assert((v1-v0)+(fees1-fees0)+upkeepTotal==receiptsTotal+rentsTotal+profitTotal,"cumulative front wealth is not balanced")
    return receiptsTotal,rentsTotal,upkeepTotal,profitTotal
end

local final,wallet,bought,club,home=setup()
local checkpointStorage,resumed
local receiptsTotal,rentsTotal,upkeepTotal,profitTotal=0,0,0,0
test("Thirty-day fixed-seed campaign: ownership, money and handle invariants",function()
    for tick=1,TICKS do
        local r,rent,upkeep,profit=advance(final,1,true)
        receiptsTotal+=r
        rentsTotal+=rent
        upkeepTotal+=upkeep
        profitTotal+=profit
        if tick%60==0 or tick==TICKS then
            checkOwners(final,catalog,F)
            assert(F.valid(final,catalog) and S.valid(final),"invalid campaign state at tick "..tick)
            fingerprint(final) -- refuses handles, functions, userdata and cycles
        end
        if tick==checkpointAt then
            checkpointStorage=Mail.storage(final)
            local saved=clone(checkpointStorage)
            Mail.restore(saved)
            Mail.init(saved)
            resumed=saved
        end
    end
    assert(resumed and checkpointStorage,"checkpoint save missing")
    assert(final.t==expected.days*DAY,"campaign clock did not advance thirty days")
    assert(receiptsTotal>0 and rentsTotal>0 and upkeepTotal>0 and profitTotal>0,"golden scenario must exercise strip receipts, rents, upkeep and clean operating profit")
    assert(final.fronts.earned>0 and final.fronts.fees>0 and final.fronts.banked>0,"fronts did not settle")
end)

test("Save and restore round-trip the whole campaign state",function()
    local saved=Mail.storage(final)
    local copy=clone(saved)
    Mail.restore(copy)
    assert(copy.fronts and copy.frontsPack==nil,"fronts pack was not restored")
    assert(S.valid(copy) and F.valid(copy,catalog),"restored campaign is invalid")
    checkOwners(copy,catalog,F)
    local resaved=Mail.storage(copy)
    local original,again=fingerprint(saved),fingerprint(resaved)
    checkFingerprint("saved campaign",again,original)
    assert(again.digest==original.digest and again.bytes==original.bytes)
    local encodedSaved=encode(saved,"w")
    local encodedCopy=encode(resaved,"w")
    assert(encodedSaved==encodedCopy,"save/restore/save is not lossless")
    -- The restored fronts must be equal to the live ones, field by field.
    assert(encode(copy.fronts,"w")==encode(final.fronts,"w"),"fronts changed during round-trip")
end)

test("A campaign restored at mid-run reaches the same final state",function()
    assert(resumed,"mid-run restore missing")
    local remaining=TICKS-checkpointAt
    advance(resumed,remaining,true)
    checkOwners(resumed,catalog,F)
    assert(S.valid(resumed) and F.valid(resumed,catalog))
    local a,b=fingerprint(Mail.storage(resumed)),fingerprint(Mail.storage(final))
    checkFingerprint("resumed campaign",a,b)
    assert(encode(Mail.storage(resumed),"w")==encode(Mail.storage(final),"w"),"resumed campaign diverged from uninterrupted run")
end)

test("Golden reference: thirty-day state, checkpoint and saved state",function()
    local state=fingerprint(final)
    local saved=fingerprint(Mail.storage(final))
    local checkpoint=fingerprint(checkpointStorage)
    print(string.format("GOLDEN state bytes=%d digest=%s",state.bytes,state.digest))
    print(string.format("GOLDEN checkpoint bytes=%d digest=%s",checkpoint.bytes,checkpoint.digest))
    print(string.format("GOLDEN saved bytes=%d digest=%s",saved.bytes,saved.digest))
    checkFingerprint("thirty-day state",state,expected.state)
    checkFingerprint("mid-run checkpoint",checkpoint,expected.checkpoint)
    checkFingerprint("saved state",saved,expected.saved)
    local f=final.fronts
    local totals={
        owned=#bought,receipts=receiptsTotal,rents=rentsTotal,upkeep=upkeepTotal,profit=profitTotal,
        earned=f.earned,fees=f.fees,laundered=f.laundered,banked=f.banked,
        rentEarned=f.rentEarned,pending=final.pending,clean=f.clean,cash=f.cash,arrears=f.arrears,
        storyBankSpent=wallet.spent,
    }
    for _,k in ipairs({"owned","receipts","rents","upkeep","profit","earned","fees","laundered","banked","rentEarned","pending","clean","cash","arrears","storyBankSpent"}) do
        print("GOLDEN total "..k.."="..tostring(totals[k]))
    end
    for k,v in pairs(totals) do
        assert(type(v)=="number","missing golden total "..k)
        assert(expected.totals[k]==v,"golden total "..k.." changed: got "..v..", expected "..tostring(expected.totals[k]))
    end
end)

print(string.format("All %d Chantier 0 golden tests passed",passed))
