-- Fronts interface: bank bridge, pins, menus, notices and native door leases.
-- Contract: this module only reads the public table returned by fronts.luau
-- (catalogue data, rules and pure presenters). It receives VISE, the player
-- world and callbacks as arguments; simulation never calls into this file.
local cliModule=require
local Fronts=if type(vise)=="table" then require("inperpetuity_fronts") else cliModule("./fronts")
local F=Fronts.fronts or Fronts
local MemoryBook=if type(vise)=="table" then require("inperpetuity_memory") else cliModule("./memory")
local Memory=MemoryBook.memory or MemoryBook
-- Explicit read-only view of the simulation contract used by the interface.
local PROPS=F.catalog
local KINDS=F.kinds
local Homes=F.homes
local Garages=F.garages
local HOME_HAS_GARAGE=F.homeHasGarage
local districtValues=F.homeDistrictValues
local FILTER_DEFS=F.homeFilterDefs
local defaultFilters=F.defaultHomeFilters
local gangFronts=F.gangFronts
local BANK=F.bankBucket
local CASH_CAP=F.cashCap
local GUARD_COST=F.guardCost
local GUARD_WAGE=F.guardWage
local MAX_LEVEL=F.maxLevel
local SECURITY_NAMES=F.securityNames
local SECURITY_UPKEEP=F.securityUpkeep
local THEFT=F.theftShare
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
        -- The fronts table is already ensured above. Read its stock directly
        -- so the sort neither re-enters F.ensure nor calls F.stock.
        local stock={}
        for _,id in ipairs(ids) do stock[id]=f.stock[id] or 0 end
        table.sort(ids,function(a,b)
            local sa,sb=stock[a],stock[b]
            if sa==sb then return a<b end
            return sa>sb
        end)
        return ids
    end
    if mode==6 then
        local price={}
        for id=1,#Garages do ids[id]=id price[id]=F.garagePrice(id) end
        table.sort(ids,function(a,b)
            local pa,pb=price[a],price[b]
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
                    local p=F.homePrice(id)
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
        -- Price helpers are evaluated once per row, never inside the sort
        -- comparator: VISE stops a tick after 120000 steps.
        local price={}
        for _,id in ipairs(ids) do price[id]=F.homePrice(id) end
        table.sort(ids,function(a,b)
            local pa,pb=price[a],price[b]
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
    -- Price helpers are evaluated once per row, never inside the comparator:
    -- VISE stops a tick after 120000 steps, and a comparator calls them
    -- thousands of times on the 512-front list.
    local price={}
    for _,id in ipairs(ids) do price[id]=F.frontPrice(id) end
    table.sort(ids,function(a,b)
        local pa,pb=price[a],price[b]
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
    local price=F.frontPrice(id)
    local ok,why=F.debit(call,price)
    if not ok then return false,why end
    f.owned[id]=true
    return true,"Bought "..p[1].." for "..F.money(price)..". It starts working next cycle."
end
function F.sell(w,id,call)
    local p=PROPS[id]
    local f=F.ensure(w)
    if not p or not f.owned[id] then return false,nil,"You do not own this business." end
    local value=F.frontSaleValue(id)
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
    local price=F.homePrice(id)
    local ok,why=F.debit(call,price)
    if not ok then return false,why end
    f.homes[id]=true
    local attached=F.homeGarages(id)
    for _,gid in ipairs(attached) do f.garages[gid]=true end
    return true,"Bought "..h[1].." for "..F.money(price)..(if #attached>0 then " with "..#attached..(if #attached==1 then " garage" else " garages") else "")..". It is vacant; open Rentals to rent it out."
end
function F.sellHome(w,id,call)
    local h=Homes[id]
    local f=F.ensure(w)
    if not h or not f.homes[id] then return false,nil,"You do not own this home." end
    local attached=F.homeGarages(id)
    for _,gid in ipairs(attached) do
        if F.garageHasCars(f,gid) then return false,nil,"Empty the attached garage before selling this home." end
    end
    local value=F.homeSaleValue(id)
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
    local price=F.garagePrice(id)
    local ok,why=F.debit(call,price)
    if not ok then return false,why end
    f.garages[id]=true
    return true,"Bought "..g[1].." for "..F.money(price)..". It has "..g[7]..(if g[7]==1 then " vehicle space." else " vehicle spaces.")
end
function F.sellGarage(w,id,call)
    local g=Garages[id]
    local f=F.ensure(w)
    if not g or not f.garages[id] then return false,nil,"You do not own this garage." end
    if F.garageHasCars(f,id) then return false,nil,"Remove the stored vehicles before selling this garage." end
    if g[8]>0 then return false,nil,"This garage comes with "..Homes[g[8]][1]..". Sell the home instead." end
    local value=F.garageSaleValue(id)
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
    local g,s=F.levels(w,id,f)
    if g>=MAX_LEVEL then return false,"You already have the maximum number of guards." end
    local ok,why=F.debit(call,GUARD_COST)
    if not ok then return false,why end
    f.up[id]={g=g+1,s=s}
    return true,"Hired a guard at "..PROPS[id][1].." for "..F.money(GUARD_COST)..". Daily wage: "..F.money(GUARD_WAGE).."."
end
function F.buySecurity(w,C,id,call)
    local f=F.ensure(w,C)
    if not f.owned[id] then return false,"You do not own this business." end
    local g,s=F.levels(w,id,f)
    if s>=MAX_LEVEL then return false,"Security is already at its maximum level." end
    local cost=F.securityCost(id,s)
    local ok,why=F.debit(call,cost)
    if not ok then return false,why end
    f.up[id]={g=g,s=s+1}
    local theft=math.floor((F.securityTheft[s+1] or THEFT)*100+.5)
    return true,"Installed "..SECURITY_NAMES[s+1].." at "..PROPS[id][1].." for "..F.money(cost)..". +1 defense, theft limited to "..theft.."% of dirty cash. Security upkeep: "..F.money(SECURITY_UPKEEP[s+1]).."/day."
end
function F.defend(w,C,id)
    local f=F.ensure(w,C)
    local atk=f.attacks[id]
    if not atk then return false,"This front is not under attack." end
    if atk.tried then return false,"You already intervened in this attack. The gang holds the front until the deadline.",{gang=atk.gang,tried=true} end
    local strength=3+math.floor(gangFronts(f,atk.gang)/2)
    local defense=F.defense(w,id,f)
    if defense>=strength then
        f.attacks[id]=nil
        local recovered=math.floor(atk.stolen*.5)
        f.cash=math.min(CASH_CAP,f.cash+recovered)
        return true,"Defended "..PROPS[id][1].." ("..defense.." vs "..strength.."). Recovered "..F.money(recovered).." of the stolen dirty cash.",
            {gang=atk.gang,defense=defense,strength=strength,recovered=recovered,stolen=atk.stolen}
    end
    atk.tried=true
    return false,"Defense failed ("..defense.." vs "..strength.."). The front stays under attack until the deadline.",{gang=atk.gang,defense=defense,strength=strength,tried=true}
end
function F.attackGang(w,C,id,call)
    local p=PROPS[id]
    local f=F.ensure(w,C)
    if not F.attackable(id) then return false,(if p then p[1].." is not open to attack. It cannot be taken over." else "This business is not open to attack.") end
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
    local factId
    if type(w.memory)=="table" and type(Memory)=="table" and type(Memory.emit)=="function" then
        local okEmit,id=pcall(function()
            return Memory.emit(w.memory,{
                type="grievance",
                at=math.floor(w.t),
                actor=Memory.family(C.player),
                target=Memory.family(owner),
                place=Memory.place(id),
                note="Lost the front",
                value=-1,
            })
        end)
        if okEmit and type(id)=="number" then factId=id end
    end
    return true,"Took "..p[1].." from "..C.groups[owner].label.." for "..F.money(fee).." in operation costs. It is now yours.",factId
end
function F.actions(w,C,id)
    local f=F.ensure(w,C)
    local list={}
    if not f.owned[id] then return list end
    if f.attacks[id] then table.insert(list,"Defend") end
    table.insert(list,"Sell")
    local g,s=F.levels(w,id,f)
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
            local ok,msg,detail
            if rt and rt.noSave and (code=="Sell" or code=="Guard" or code=="Security") then
                ok=false msg="Storage unavailable. This action is paused until the campaign can save."
            else
                ok,msg,detail=F.perform(w,C,id,code,call)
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
            -- Structured outcome for the runtime's memory/feedback bridge.
            -- Existing callers ignore the return value and keep the same UI.
            if code=="Defend" then return {action=code,id=id,ok=ok,detail=detail} end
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
        if f.estate[id] and not F.attackable(id) then
            a.confirm=nil a.msg=p[1].." is not open to attack. It cannot be taken over." a.good=false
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
        local ok,msg,factId,wasAttack
        if rt and rt.noSave then
            ok=false msg="Storage unavailable. Actions are paused until the campaign can save."
        elseif f.estate[id] then
            wasAttack=true
            ok,msg,factId=F.attackGang(w,C,id,call)
        else
            ok,msg=F.buy(w,id,call)
        end
        a.msg=msg a.good=ok
        if ok then
            if S and S.say then S.say(w,"Fronts",msg) end
            if save then save() end
        end
        if wasAttack then return {action="Attack",id=id,ok=ok,fact=factId} end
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
            stocks[i]=f.stock[i] or 0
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
    if selOwned then g,sec=F.levels(w,sel,f) end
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
        selStock=if selBase then f.stock[selBase] or 0 else 0,
        selCap=if selBase then F.baseCap(C.sites[selBase]) else 0,
        selRate=if selBase then C.sites[selBase].rate else 0,
        dist=dist,bank=rt and rt.frontBank,wait=F.noonWait(w),nextNoon=f.noon,
        names=names,stocks=stocks,caps=caps,ownerNames=ownerNames,
        selEstate=selEstate,selOwnerName=selEstate and C.groups[selEstate].label or nil,
        selAvailable=if sel then F.available(sel) else true,
        selGuards=g,selSecurity=sec,selTheft=if selOwned then F.theftShareAt(w,sel,f) else THEFT,
        selDefense=if selOwned then F.defense(w,sel,f) elseif selEstate then F.gangDefense(sel) else (if sel then F.baseDefense(sel) else 0),
        selUpkeep=if selOwned then F.upkeepOf(sel,g,sec) else 0,selAttack=selAttack,
        selAttackLeft=selAttack and F.attackWait(w,selAttack) or nil,
        selAttackGang=selAttack and C.groups[selAttack.gang].label or nil,
        selAttackStolen=selAttack and selAttack.stolen or 0,
        selAttackerStrength=selAttack and (3+math.floor(gangFronts(f,selAttack.gang)/2)) or 0,
        selActions=if selOwned then F.actions(w,C,sel) else nil,
        selAttackCost=if sel then F.attackCost(sel) else 0,
        selAttackable=if sel then F.attackable(sel) else false,
        playerForce=force,canAttack=selEstate~=nil and F.attackable(sel) and force>=F.gangDefense(sel or 1),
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
            else right,color=F.money(F.garagePrice(id)),mint end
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
                if owned then right,color="Owned",mint else right,color=F.money(F.homePrice(id)),mint end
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
            local right=if portfolio then k.rate.."% / c" elseif F.available(id) then F.money(F.frontPrice(id)) else "Unavailable"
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
        row(523,"Purchase price",if attached then "Included with home" else F.money(F.garagePrice(gid)),white,true)
        row(547,"Vehicle spaces",tostring(g[7])..(if g[7]==1 then " space" else " spaces"),mint,true)
        row(571,"Vehicles stored",tostring(a.selGarageUsed or 0).." / "..tostring(g[7]),white)
        row(595,"Status",if owned then (if attached then "Yes - "..Homes[homeId][1] else "Owned - standalone") elseif attached then "Included - "..Homes[homeId][1] else "Available to buy",statusColor)
        row(619,"Home included",if attached then Homes[homeId][1] else "None - sold separately",lilac)
        row(643,"Resale value",if attached then "Not sold separately" else F.money(F.garageSaleValue(gid)),if attached then muted else white)
        if a.garageManage then
            rect(720,674,676,100,fill,15)
            for n,code in ipairs(a.garageActions or {}) do
                local text=if code=="Sell" then "Sell  for "..F.money(F.garageSaleValue(gid)).." paid to bank now" else code
                local chosen=n==(a.garageChoice or 1)
                label((if chosen then "> " else "  ")..text,734,686+(n-1)*22,648,if chosen then mint else lilac,if chosen then face(20,true) else sm)
            end
        elseif a.msg then
            rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
            paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
        elseif a.confirm==gid then
            paragraph("Buy "..g[1].." for "..F.money(F.garagePrice(gid)).." from your bank? Press Enter again to confirm.",724,684,665,white,bold,29,2)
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
        row(523,"Purchase price",F.money(F.homePrice(hid)),white,true)
        row(547,"Rent per day (clean)","+"..F.money(F.homeRent(hid)).." / day",mint,true)
        row(571,"Rooms",tostring(h[8]))
        row(595,"Floor area",tostring(h[9]).." m2")
        row(619,"Resale value",F.money(F.homeSaleValue(hid)))
        row(643,"Status",if owned then (if rented then "Renting out" else "Vacant - not earning") else "Available to buy",if owned and not rented then amber else (if owned then mint else lilac))
        if a.homeManage then
            rect(720,674,676,100,fill,15)
            for n,code in ipairs(a.homeActions or {}) do
                local text
                if code=="RentOut" then text="Rent out  for "..F.money(F.homeRent(hid)).." clean / day at noon"
                elseif code=="StopRent" then text="Stop renting  (vacant again)"
                else text="Sell  for "..F.money(F.homeSaleValue(hid)).." paid to bank now" end
                local chosen=n==(a.homeChoice or 1)
                label((if chosen then "> " else "  ")..text,734,686+(n-1)*22,648,if chosen then mint else lilac,if chosen then face(20,true) else sm)
            end
        elseif a.msg then
            rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
            paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
        elseif a.confirm==hid then
            paragraph("Buy "..h[1].." for "..F.money(F.homePrice(hid)).." from your bank? Press Enter again to confirm.",724,684,665,white,bold,29,2)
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
    local profit=F.cleanYield(id)
    if owned then
        local theftPct=math.floor((a.selTheft or THEFT)*100+.5)
        row(523,"Clean profit / cycle","+"..F.money(profit)..(if atk then "  paused while attacked" else ""),if atk then amber else mint,true)
        row(547,"Laundering speed",k.rate.."% of dirty stock / cycle",mint,true)
        row(571,"Laundering fee",k.fee.."%")
        row(595,"Guards / security / theft",(a.selGuards or 0).."/3   "..(a.selSecurity or 0).."/3   "..theftPct.."%",white,true)
        row(619,"Defense rating",tostring(a.selDefense or 0)..(atk and ("   vs gang "..(a.selAttackerStrength or 0)) or ""),if atk and (a.selDefense or 0)<(a.selAttackerStrength or 0) then amber else white,true)
        row(643,"Daily upkeep",F.money(a.selUpkeep or 0).." / day",if a.arrears>0 then amber else lilac)
    elseif rival then
        local attackable=a.selAttackable~=false
        row(523,"Owner",a.selOwnerName or rival,pink,true)
        row(547,"Attack cost",if attackable then F.money(a.selAttackCost or 0) else "Not open to attack",if attackable then amber else muted,attackable)
        row(571,"Their defense",tostring(a.selDefense or 0))
        row(595,"Your crew force",tostring(a.playerForce or 0),if a.canAttack then mint else amber)
        row(619,"Laundering speed",k.rate.."% of dirty stock / cycle",mint)
        row(643,"Status",if not attackable then "Not open to attack" elseif a.canAttack then "Ready to attack" else "Need more crew or reputation",if not attackable then muted elseif a.canAttack then mint else amber)
    elseif not a.selAvailable then
        row(523,"Status","Unavailable - not for sale",amber,true)
        row(547,"Kind",k.label)
        row(571,"Area",p[3])
        row(595,"Purchase price",F.money(F.frontPrice(id)).." (closed)",muted)
        row(619,"Base defense rating",tostring(a.selDefense or 0))
        row(643,"Role","Listed for information only",muted)
    else
        row(523,"Purchase price",F.money(F.frontPrice(id)),white,true)
        row(547,"Laundering speed",k.rate.."% of dirty stock / cycle",mint,true)
        row(571,"Laundering fee",k.fee.."%")
        row(595,"Dirty receipts / cycle",if receipts>0 then "+"..F.money(receipts) else "None",if receipts>0 then amber else muted,receipts>0)
        row(619,"Clean profit / cycle","+"..F.money(profit),mint,true)
        row(643,"Base defense rating",tostring(a.selDefense or 0))
    end
    if a.manage then
        rect(720,674,676,100,fill,15)
        for n,code in ipairs(a.selActions or {}) do
            local text
            if code=="Defend" then text="Defend  ("..(a.selDefense or 0).." vs gang "..(a.selAttackerStrength or 0)..")"
            elseif code=="Sell" then text="Sell  for "..F.money(F.frontSaleValue(id)).." paid to bank now"
            elseif code=="Guard" then text="Hire guard  "..F.money(GUARD_COST).." + "..F.money(GUARD_WAGE).."/day"
            else
                local level=a.selSecurity or 0
                text="Install "..(SECURITY_NAMES[level+1] or "security").."  "..F.money(F.securityCost(id,level)).." + "..F.money(SECURITY_UPKEEP[level+1] or 0).."/day"
            end
            local chosen=n==(a.choice or 1)
            label((if chosen then "> " else "  ")..text,734,686+(n-1)*22,648,if chosen then mint else lilac,if chosen then face(20,true) else sm)
        end
    elseif a.msg then
        rect(720,682,676,76,if a.good then fill else {.1,.18,.29},15)
        paragraph(a.msg,739,695,640,if a.good then mint else amber,sm,26,2)
    elseif a.confirm==id then
        local prompt
        if rival then prompt="Attack "..p[1].." ("..(a.selOwnerName or rival)..") for "..F.money(a.selAttackCost or 0).."? Press Enter again to confirm."
        else prompt="Buy "..p[1].." for "..F.money(F.frontPrice(id)).." from your bank? Press Enter again to confirm." end
        paragraph(prompt,724,684,665,white,bold,29,2)
    else
        local hint
        if owned then
            if atk then hint="This front is under attack and cannot launder until defended. Open the action menu to defend before the deadline, or sell it now to protect your money."
            else hint="Choose Manage to sell, hire guards (+2 defense) or security (+1 defense, less theft). Upkeep is paid every noon from clean proceeds, then pending BuckMe money." end
        elseif rival then
            if a.selAttackable==false then
                hint="This front belongs to a rival gang but is not open to attack: it cannot be taken over."
            elseif a.canAttack then
                hint="This front belongs to a rival gang. Attack it to take it over. The operation cost is paid from your bank."
            else
                hint="This front belongs to a rival gang. Your crew force is too low to take it yet; grow your crew and reputation."
            end
        elseif not a.selAvailable then
            hint="This business is unavailable and cannot be bought. It is listed for information only."
        else hint="Purchases are paid from your bank. Every owned front earns a small clean operating profit each cycle; strip clubs also generate a little dirty cash. Clean proceeds reach BuckMe every noon." end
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
return {fronts=F}
