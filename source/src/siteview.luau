-- Site presentation. Reads the active roster, never discovers or spawns peds.
local M={}
-- The locator is a schematic. Scan-convert the shoreline once, including the lake.
local shore,landColor={.52,.64,.61},{.19,.27,.255}
local coastline={
        {145,9,154,10,162,18,176,21,191,20,202,27,217,48,222,60,221,73,228,81,239,86,
            245,96,249,115,259,131,253,140,243,139,240,153,233,166,237,174,247,177,241,184,
            244,199,237,211,240,221,235,228,219,234,216,248,206,256,197,258,192,266,197,282,
            190,288,178,289,174,301,164,310,151,311,144,305,131,307,126,301,129,289,115,282,
            106,275,105,267,113,259,102,245,107,226,98,217,85,216,64,206,65,196,78,182,67,172,
            48,169,41,157,49,147,68,139,76,132,74,117,63,106,62,96,78,85,95,81,99,65,108,49,
            128,41,136,30,137,16,145,9},
        {261,145,270,146,279,161,283,186,280,207,272,219,263,207,253,194,252,170,261,145},
        {185,313,193,322,188,334,168,350,154,359,138,362,130,356,151,351,166,341,172,325,185,313},
        {97,336,97,348,79,366,66,361,80,349,87,336,97,336},
        {159,54,170,44,187,46,190,52,181,61,164,60,159,54}
}
local landBands={}
do
    local cuts={}
    for y=1.5,369,3 do
        table.clear(cuts)
        for _,p in ipairs(coastline) do
            for k=3,#p,2 do
                local lo,hi=p[k-1],p[k+1]
                if (lo<=y)~=(hi<=y) then
                    table.insert(cuts,p[k-2]+(p[k]-p[k-2])*(y-lo)/(hi-lo))
                end
            end
        end
        table.sort(cuts)
        for j=2,#cuts,2 do
            table.insert(landBands,{cuts[j-1],y-1.5,cuts[j]-cuts[j-1]})
        end
    end
end
M.coastline,M.bands,M.shore,M.land=coastline,landBands,shore,landColor

-- One north-up projection for site details and Crew. Keep the water,
-- coastline and pins at the same aspect ratio at both sizes.
function M.locator(rect,line,label,face,muted,x,y,w,h,z)
    local ox,oy=x+w*.5-152*z,y+h*.5-190*z
    rect(x,y,w,h,{.078,.12,.134},15)
    for _,b in ipairs(landBands) do rect(ox+z*b[1],oy+z*b[2],z*b[3],3*z+.46,landColor) end
    for u=x+20,x+w-10,44 do rect(u,y+12,1,h-24,shore,0,.09) end
    for t=y+24,y+h-10,44 do rect(x+12,t,w-24,1,shore,0,.09) end
    for _,p in ipairs(coastline) do
        for j=3,#p,2 do line(ox+z*p[j-2],oy+z*p[j-1],ox+z*p[j],oy+z*p[j+1],shore,1.5*z) end
    end
    local u,t=x+w-32,y+46
    label("N",u-21,t-26,42,muted,face(18,true),.5)
    line(u,t,u,t+20,muted,2)
    line(u-6,t+9,u,t,muted,2)
    line(u+6,t+9,u,t,muted,2)
    u,t=x+w-22,y+h-25
    label("2 km",u-22*z-31,t-27,62,muted,face(18),.5)
    line(u-44*z,t,u,t,muted,2)
    line(u-44*z,t-5,u-44*z,t+1,muted,2)
    line(u,t-5,u,t+1,muted,2)
    return function(s) return ox+z*(231+s.x*.022),oy+z*(204-s.y*.022) end
end

-- The public site list and the family map share a single disclosure rule.
function M.operation(w,C,S,map,rt,i,dist,timeLeft)
    local p,b=C.sites[i],w.bases[i]
    local kind=map.kind(w,i,rt.pin)
    local status=if kind=="War" then "Turf war" elseif kind=="Planned" then "Raid tip" elseif kind=="Intel" then "Officer located" elseif kind=="Operation" then "" else kind
    return {id=i,owned=b.owner==C.player,discovered=S.discovered(w,i),site=p.label,store=p.storefront,owner=b.owner,
        label=if b.vacantUntil then "Secured" else C.groups[b.owner].label,kind=kind,timing=map.timing(w,i,kind),
        leader=if kind=="Objectives" then "Finish GTA objectives ("..(b.tasks or w.claim.tasks)..") to secure the site."
            elseif b.vacantUntil then (if b.staffDue then "Staff en route" else "Needs staff") elseif b.head.due then "Vacant   /   "..timeLeft(b.head.due)
            elseif S.located(w,i) then S.rank(w,i).."   /   "..S.displayName(b.head) else "Officer unidentified",
        rate=S.crew.rate(w,i),distance=dist(i),status=if w.hq==i and status=="" then "Home" else status}
end

-- Sort the public pins geographically, independently of the intelligence list.
-- Separate crowded blocks once per ownership change. Only the drawn dots move.
local cached
function M.pins(C,land)
    if cached and cached.world==C and #land==#cached.land then
        local same=true
        for k,i in ipairs(land) do
            if i~=cached.land[k] then same=false break end
        end
        if same then return cached.pins end
    end
    local pins={}
    for _,i in ipairs(land) do
        local site=C.sites[i]
        table.insert(pins,{id=i,x=site.x,y=site.y,dx=0,dy=0})
    end
    local spacing=if #pins>8 then 14 else 21
    for pass=1,16 do
        local moved=false
        for k,p in ipairs(pins) do
            for j=1,k-1 do
                local q=pins[j]
                local x=(p.x-q.x)*.022+p.dx-q.dx
                local y=(q.y-p.y)*.022+p.dy-q.dy
                local d=x*x+y*y
                if d>=spacing*spacing then continue end
                if d==0 then x=1 d=1 end
                d=math.sqrt(d)
                local push=(spacing+.1-d)*.5/d
                p.dx+=x*push p.dy+=y*push
                q.dx-=x*push q.dy-=y*push
                moved=true
            end
        end
        if not moved then break end
    end
    table.sort(pins,function(p,q)
        local a,b=p.y*.022-p.dy,q.y*.022-q.dy
        return if a==b then p.x<q.x else a>b
    end)
    cached={world=C,land=land,pins=pins}
    return pins
end
local function findPin(pins,id)
    for k,p in ipairs(pins) do if p.id==id then return k end end
end
function M.familyInput(ui,w,S,C,rt,dx,dy,enter,action,leave)
    if dx==0 and dy==0 and not enter then return end
    ui.routeWarning=nil
    if dx<0 then
        if ui.treeFocus then ui.treeFocus=false else leave() end
        return
    end
    local id=S.teams[ui.fam]
    local land=S.command(w,id)
    if #land==0 then return end
    if dx>0 then
        ui.treeFocus=true
    elseif ui.treeFocus then
        if enter then action(true)
        else ui.branch=land[math.clamp((table.find(land,ui.branch) or 1)+dy,1,#land)] end
    else
        local pins=M.pins(C,S.command(w,id,true))
        local k=findPin(pins,ui.familySite)
        if not k then return end -- never route a confirmation to a different site
        if enter then rt.gpsSite={id=ui.familySite,owner=id}
        else ui.familySite=pins[(k-1+dy)%#pins+1].id end
    end
end
function M.familySites(v,ui,w,S,C,rt,map,land,dist,timeLeft)
    local pins=M.pins(C,land)
    local k=findPin(pins,ui.familySite)
    if not k then
        ui.routeWarning=nil
        ui.familySite=pins[1] and pins[1].id
        k=1
    end
    v.tree.pins=pins
    if not ui.familySite then return end
    local info=M.operation(w,C,S,map,rt,ui.familySite,dist,timeLeft)
    v.tree.operation=info
    -- Highlight an already identified manager on site changes only. Browsing
    -- unknown sites never moves the chain, and Left retains the officer cursor.
    if not ui.treeFocus and ui.lastFamilySite~=info.id and S.located(w,info.id) then
        ui.branch=info.id
        v.tree.selected=table.find(land,ui.branch)
        v.tree.pinned=rt.pin==ui.branch
    end
    ui.lastFamilySite=info.id
    info.index=k
    local original=C.sites[info.id].owner
    if original~=info.owner then info.origin="Originally held by "..C.groups[original].label end
    info.warning=ui.routeWarning
    if not ui.treeFocus then
        v.nav="Site "..k.." / "..#pins
        v.primary="Set GPS"
    end
end
function M.requestedSite(request,ui,w,S,operations)
    if not request or not ui.open or ui.tab~=4 or ui.tabs then return end
    if type(request)=="number" then
        if not ui.fam and operations[ui.ops]==request then return request end
    elseif ui.fam and not ui.treeFocus and S.teams[ui.fam]==request.owner and ui.familySite==request.id then
        if w.bases[request.id].owner==request.owner then return request.id end
    end
end

-- Count registered fighters currently standing at this site. A streamed-out
-- fighter is absent from this count but still occupies their arrival slot.
function M.raidCounts(war,s,actors)
    local attackers,defenders=0,0
    for _,p in ipairs(actors) do
        if p.down or p.prone or p.killed then continue end
        if p.role=="raider" then
            if p.owner==war.attacker then attackers+=1 end
        elseif p.owner==s.owner then defenders+=1 end
    end
    local due=math.max(0,war.wave-(s.priorLosses or war.defeated or 0)-(s.raiders or 0))
    return attackers,defenders,due
end

-- Once a claim exists only its frozen list can affect the takeover roll.
-- The native Focus prompts fill the lower-right corner. Step the card aside
-- there, but keep enough lift for notices to clear those prompts as well.
local FOCUS_LIFT=80
function M.card(w,rt,C,S,cfg,d)
    local s=rt.scene
    if not s then
        if Fronts and Fronts.card then return Fronts.card(w,C,rt) end
        return nil
    end
    local i=s.i
    local b=w.bases[i]
    local claim=w.claim and w.claim.site==i and w.claim
    local war=w.war and w.war.site==i and w.war
    if b.owner~=s.owner or b.vacantUntil or b.owner=="Vacant" or s.handoff then return end
    if s.owner==C.player and not war then return end
    local range=if claim then cfg.exitRange elseif war then cfg.spawnRange else cfg.radius
    if d>range+(if s.hudInside and not claim then 18 else 0) then s.hudInside=nil return end
    s.hudInside=true
    local info={title=s.center.label,id=s.owner,owner=C.groups[s.owner].label}
    if rt.noteLift then info.lift=104 end
    if rt.focusHud then info.hidden=true info.lift=math.max(info.lift or 0,FOCUS_LIFT) end
    if claim then
        local odds,n,total=S.odds(claim)
        info.remaining=total-n
        info.action=if claim.tasks then "Objectives "..claim.tasks else "Takeover "..odds.."%"
        info.status=if claim.tasks then "Finish the objectives" else "Leave to claim"
        return info
    elseif b.tasks then
        info.action="Objectives "..b.tasks
        info.status="Claim pending"
        info.pending=true
        return info
    end

    local standing,guards,leader=0,{},nil
    local wounded,unconscious,dead=0,0,0
    for _,p in ipairs(rt.actors) do
        if p.owner~=s.owner or p.role=="raider" then continue end
        local uid=if p.role=="head" then s.uid elseif p.identity then p.identity.uid else nil
        if not uid or guards[uid] then continue end
        guards[uid]=true
        local head=p.role=="head"
        local gone=p.killed or p.lastState=="Dead" or (p.observation and p.observation.outcome=="Dead")
        local out=not gone and p.unconscious
        local hurt=not gone and not out and p.wound and cfg.countIncapacitated
        if head then
            leader=if gone then "dead" elseif p.down then nil elseif out then "unconscious" elseif hurt then "wounded" else "active"
            if out then unconscious+=1 elseif hurt then wounded+=1 elseif not gone and not p.down then standing+=1 end
        elseif gone then
            dead+=1
        elseif p.down then
            -- Streamed out or temporarily unavailable: not proof of death.
        elseif out then
            unconscious+=1
        elseif hurt then
            wounded+=1
        else
            standing+=1
        end
    end
    if war and war.leaderDown then leader="dead" end
    info.wounded=wounded
    info.unconscious=unconscious
    info.dead=dead
    info.breakdown=not war
    if leader or standing>0 or wounded>0 or unconscious>0 or dead>0 or b.head.due then info.remaining=standing end
    info.status=if leader=="dead" then "Leader dead" elseif b.head.due then "Leader post vacant"
        elseif leader=="unconscious" then "Leader unconscious" elseif leader=="wounded" then "Leader wounded"
        elseif leader then "Leader active" else "Leader unconfirmed"
    if war then
        info.action="Turf war"
        if war.wave and s.battle==war.attacker then
            info.attackers,info.remaining,info.incoming=M.raidCounts(war,s,rt.actors)
        end
    elseif s.alert then info.action="Alerted" end
    return info
end

function M.draw(info,face,width,rect,dot,line,label,emblems,colors,night,white,body,mint,red,gold)
    if info.hidden then return end
    local tone=colors[info.id] or body
    local small=face(18)
    rect(0,0,378,if info.frontStats then 171 elseif info.attackers or info.breakdown then 145 else 119,night,16,.91)
    emblems.draw(info.id,28,24,11,tone,rect,dot,line)
    label(info.owner,47,12,175,tone,face(20,true))
    label(info.action,223,13,139,if info.action=="Alerted" or info.urgent then red else gold,face(18,true),1)
    local titleFont=face(24,true)
    if width(info.title,titleFont)>344 then titleFont=face(20,true) end
    if width(info.title,titleFont)>344 then titleFont=face(18,true) end
    label(info.title,17,41,344,white,titleFont)
    line(17,76,361,76,{.25,.27,.32})
    if info.frontStats then
        local stats=face(16)
        for r,row in ipairs(info.frontStats) do
            local y=85+(r-1)*27
            label(row[1],17,y,168,white,stats)
            label(row[2],196,y,165,body,stats)
        end
        return
    end
    if info.attackers then
        local left=info.attackers..(if info.attackers==1 then " raider standing" else " raiders standing")
        local right=info.remaining..(if info.remaining==1 then " defender standing" else " defenders standing")
        label(left,17,86,160,white,if width(left,small)>160 then face(16) else small)
        label(right,180,86,181,white,if width(right,small)>181 then face(16) else small,1)
        label(info.status,17,114,181,body,small)
        if info.incoming>0 then label(info.incoming.." incoming",201,114,160,gold,small,1) end
        return
    end
    label(info.status,17,88,184,body,small)
    local n=info.remaining
    local count=if n then n..(if n==1 then " defender left" else " defenders left") elseif info.pending then "Handoff on hold" else "Assessing"
    label(count,199,87,162,if n==0 then mint else white,face(18,true),1)
    if info.breakdown then
        local wounded=info.wounded or 0
        local unconscious=info.unconscious or 0
        local dead=info.dead or 0
        local stats=face(16)
        label(wounded.." wounded",17,114,92,if wounded>0 then gold else body,stats)
        label(unconscious.." unconscious",112,114,120,if unconscious>0 then white else body,stats)
        label(dead..(if dead==1 then " guard dead" else " guards dead"),235,114,126,if dead>0 then red else body,stats,1)
    end
end
return M
