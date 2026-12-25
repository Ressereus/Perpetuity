-- Nudge neighboring pins apart on the same north-up schematic as Operations.
local shift={
    [1]={4,1},[2]={7,6},[3]={-6,-4},[4]={-10,-2},[5]={1,-6},[6]={5,-1},
    [8]={2,-4},[9]={-7,2},[10]={-1,4},[12]={6,-4},[13]={-1,6},
    [15]={-5,-3},[16]={0,-5},[17]={-8,2},[18]={-3,0},[19]={6,1},[29]={4,-2},[30]={-4,2}
}
local actions={"GPS site","Site history","Territory history","Assign Crew"}
local selection={.086,.427,.859}
local water={.078,.12,.134}
return function(v,rect,dot,line,label,face,heading,colors,landBands,coastline,shore,landColor,night,rule,white,muted,pink,badge,
    paragraph,width,rail,listRow,signalColor,mint,gold,text,locator,Emblems)
    if v.ops then
        local function icon(p,x,y,r)
            if p.kind=="Operation" or p.kind=="Intel" then
                local id=if p.status=="Home" then "Home" else p.owner
                Emblems.draw(id,x,y,r,colors[p.owner] or muted,rect,dot,line,p.kind=="Intel")
            else badge(p.kind,x,y,r,colors[p.owner]) end
        end
        local row=v.ops[v.selected]
        if not row then
            label("Operations",54,137,360,white,face(28,true))
            if v.all then label(v.found.." of "..v.all.." shown   /   "..(v.discovered or 0).." discovered   /   "..v.remaining.." hidden",54,168,560,muted,face(20)) end
            label("No operations shown yet",54,228,600,white,face(23))
            paragraph("Approach an operation to discover it. Discovered sites stay on the map and in this list. Contracts, raids and takeovers also reveal their site while active.",54,270,580,muted,face(20),28,4)
            return
        end
        local battle=v.conflict and v.conflict.site==row.id and v.conflict
        local kind=if battle then battle.kind else row.kind
        local tone=colors[row.owner] or text
        local signal=signalColor[kind] or tone
        local sub,small,caption=face(23),face(20),face(20,true)
        local title,strong=face(39,true),face(28,true)
        -- Keep the site and its current status in place when opening history.
        -- Give the time a full line, including tomorrow and the countdown.
        local price="$"..row.rate
        local right=1392
        local span=right-math.max(105,width(price,strong))-744
        label(row.site,718,137,span,white,if width(row.site,title)<=span then title else strong)
        label(price,1250,133,142,white,strong,1)
        label("per cycle",1250,165,142,muted,small,1)
        if battle then badge(kind,736,212,16,tone) else icon(row,736,212,16) end
        if battle then
            local when=if battle.overtime then "Turf war   /   Fighting continues"
                elseif battle.kind=="War" then "Turf war   /   "..battle.time.." remaining"
                elseif battle.wait and battle.wait~="" then "Raid at "..battle.time..", "..battle.wait else "Raid pending"
            label(when,768,197,624,signal,if width(when,face(24,true))<=624 then face(24,true) else small)
        else
            local status=if kind=="Takeover" then (if row.owner=="Vacant" then row.leader else "Claim on exit") else row.status
            local owner=face(24,true)
            local length=math.min(if status=="" then 624 else 392,math.ceil(width(row.label,owner))+1)
            label(row.label,768,197,length,tone,owner)
            if status~="" then
                dot(785+length,212,2.5,muted)
                label(status,802+length,198,590-length,if status=="Home" then text else signal,sub)
            end
        end
        line(718,248,right,248,rule)
        if v.timeline then
            label("Site history",718,267,430,white,strong)
            if v.lastHit then label(v.lastHit,718,304,674,muted,small) end
            local stride=if v.lastHit then 71 else 76
            for k,r in ipairs(v.timeline) do
                local y=(if v.lastHit then 342 else 315)+(k-1)*stride
                local c=colors[r.owner] or muted
                local current=k==1
                if k<#v.timeline then line(735,y+18,735,y+18+stride,rule,2) end
                if current then dot(735,y+18,11,c) dot(735,y+18,8,night) end
                dot(735,y+18,5,c)
                local name=r.name or (if r.owner=="Vacant" then "Crew handoff" else "Leadership vacant")
                label(name,763,y,468,if current then white else text,if current then strong else sub)
                label(r.label,763,y+32,468,c,small)
                label(if current then "Current" else r.age,1244,y+6,148,if current then mint else muted,if current then caption else small,1)
            end
            if #v.timeline==1 then label("No changes recorded here yet.",763,418,624,muted,sub) end
        else
            -- Both sides remain visible while choosing an action. Counts refer
            -- to living participants at this location, not the whole faction.
            if battle then
                local function side(top,role,group,count)
                    label(role,718,top,175,muted,caption)
                    if count then label(count.." standing",895,top,154,text,caption,1) end
                    label(group,718,top+25,331,white,if width(group,strong)<=331 then strong else face(24,true))
                end
                side(266,"ATTACKING",battle.attacker,battle.attackers)
                if battle.reserve then label(battle.reserve,718,324,331,gold,small) end
                side(if battle.reserve then 359 else 345,"DEFENDING",battle.defender,battle.defenders)
                paragraph(row.leader,718,if battle.reserve then 419 else 405,331,text,small,23,2)
            else
                local pending=row.owner=="Vacant"
                local objective=kind=="Objectives"
                label(if objective then "SITE OBJECTIVES" elseif pending then "SITE STAFF" else "SITE LEADER",
                    718,276,331,if objective or pending then signal else muted,caption)
                if objective then
                    paragraph(row.leader,718,312,331,white,sub,31,4)
                else
                    local role,name=row.leader:match("^(.-)%s+/%s+(.+)$")
                    local vacant=role=="Vacant"
                    local primary=if vacant then role else name or row.leader
                    local y=paragraph(primary,718,309,331,white,strong,33,3)
                    if role then label(if vacant then name else role,718,y+5,331,muted,sub)
                    elseif primary=="Officer unidentified" and kind~="Takeover" then
                        paragraph("Question a member of this group for a lead.",718,y+11,331,muted,small,25,3)
                    end
                end
            end
            for index,name in ipairs(actions) do
                if index==4 and not row.owned then
                    if row.owner=="Vacant" and row.kind~="Takeover" then break end
                    name=if row.owner=="Vacant" then "Send staff" else "Order raid"
                end
                local y=475+(index-1)*54
                local active=v.siteAction==index
                if active then rect(706,y,348,51,selection,11)
                elseif index>1 and v.siteAction~=index-1 then line(718,y-2,1043,y-2,rule) end
                local ink=if active then white elseif index==1 then pink else text
                label(name,718,y+12,210,ink,if active or index==1 then face(24,true) else sub)
                if index==1 then
                    label(row.distance,934,y+15,103,if active then white else muted,small,1)
                else
                    local arrow=if active then white else muted
                    line(1029,y+21,1035,y+27,arrow,2)
                    line(1035,y+27,1029,y+33,arrow,2)
                end
            end
            -- North up. Use the same coordinates and symbol as the overview.
            local project=locator(1072,270,320,411,1)
            local sx,sy,hx,hy
            for id,s in ipairs(v.sites) do
                if s.retired or (v.owners and not v.owners[id]) then continue end
                local x,y=project(s)
                if id==row.id then sx,sy=x,y
                elseif v.conflict and id==v.conflict.site then hx,hy=x,y
                else dot(x,y,4,night) dot(x,y,2.9,if v.owners then colors[v.owners[id]] or muted else muted) end
            end
            if hx and sx and (hx-sx)^2+(hy-sy)^2>35^2 then badge(v.conflict.kind,hx,hy,12) end
            if sx then
                if battle then dot(sx,sy,24,signal) end
                dot(sx,sy,21,night) dot(sx,sy,19,white)
                if battle then badge(kind,sx,sy,15,tone) else icon(row,sx,sy,15) end
            end
            line(718,701,right,701,rule)
            if v.warning then paragraph(v.warning,718,710,674,gold,sub,28,2)
            elseif v.siteAction then
                local hint=if v.hint and v.hint~="" then v.hint else "GPS destination   /   "..(row.store or row.site)
                paragraph(hint,718,715,674,text,sub,27,2)
            else
                badge("War",736,735,14)
                label("Turf war",760,722,164,text,small)
                badge("Planned",953,735,14)
                label("Raid tip",977,722,162,text,small)
                badge("Takeover",1170,735,14)
                label("Takeover",1194,722,195,text,small)
            end
        end
        -- Draw rows last. listRow sets the selected text treatment until the
        -- next row, which must not affect the map or timeline.
        label("Operations",54,137,360,white,strong)
        label(v.first.." - "..(v.first+#v.ops-1).." of "..v.total,418,144,226,muted,small,1)
        if v.all then label(v.found.." of "..v.all.." shown   /   "..(v.discovered or 0).." discovered   /   "..v.remaining.." hidden",54,168,560,muted,small) end
        local offset=if v.progress then 71 else 0
        if v.progress then
            label(v.progress,54,192,602,mint,face(22,true))
            label(v.exit,54,222,602,text,if width(v.exit,small)>602 then face(18) else small)
            line(47,256,657,256,rule)
        end
        rail(678,198+offset,557-offset,#v.ops,v.first,v.total)
        for i,p in ipairs(v.ops) do
            local y=196+offset+(i-1)*71
            local selected=listRow(i,v.selected,y,617,65,v.siteAction)
            local focused=selected and not v.siteAction
            local color=colors[p.owner] or text
            icon(p,76,y+32,16)
            label(p.site,108,y+4,416,if selected then white else text,face(24,true))
            label(p.distance,530,y+7,110,if focused then white else muted,small,1)
            local state=p.status
            local seen=state=="" and p.discovered
            if seen then state="Discovered" end
            if p.timing and p.timing~="" then
                local event=if p.kind=="Takeover" then (if p.owner=="Vacant" then "Staff" else "Claim")
                    elseif p.kind=="Planned" then "Raid" else "Turf war"
                state=event.." "..p.timing
            end
            label(p.label,108,y+34,264,if focused then white else color,small)
            if state~="" then
                label(state,380,y+34,260,if focused then white elseif seen then mint else signalColor[p.kind] or muted,caption,1)
            end
        end
        return
    end
    local a=v.atlas
    local small,body,caption=face(20),face(22,true),face(20,true)
    local function x(u) return 70+1.65*u end
    local function y(u) return 137+1.65*u end
    rect(32,135,621,632,water,14,.95)
    for _,b in ipairs(landBands) do rect(x(b[1]),y(b[2]),1.65*b[3],5.6,landColor) end
    for i=0,8 do
        rect(48+i*72.6,147,1,606,shore,0,.10)
        rect(36,160+i*72.6,605,1,shore,0,.10)
    end
    for _,p in ipairs(coastline) do
        for j=3,#p,2 do line(x(p[j-2]),y(p[j-1]),x(p[j]),y(p[j+1]),shore,1.6) end
    end
    label("Leonida",54,154,200,white,face(28,true))
    local found=if a.found then a.found else a.sites
    label(if found>=a.sites then a.sites.." operations" else found.." of "..a.sites.." shown   /   "..(a.sites-found).." hidden",54,192,340,muted,small)
    -- Place the key clear of the islands, including at smaller UI scales.
    dot(64,614,7,colors.Crew)
    label("Current owner",84,601,168,white,small)
    dot(64,650,10,white)
    dot(64,650,8,night)
    dot(64,650,6,colors.Crew)
    label("Changed hands",84,637,168,white,small)
    label("N",573,158,48,muted,body,.5)
    line(597,188,597,218,muted,2)
    line(589,201,597,188,muted,2)
    line(605,201,597,188,muted,2)
    label("2 km",528,700,82,muted,small,.5)
    line(533,733,606,733,muted,2)
    line(533,726,533,734,muted,2)
    line(606,726,606,734,muted,2)
    local raidX,raidY,siteX,siteY
    for i,s in ipairs(v.sites) do
        if s.retired or not a.owners[i] then continue end
        local d=shift[i]
        local u=x(231+s.x*.022)+(if d then d[1] else 0)
        local z=y(204-s.y*.022)+(if d then d[2] else 0)
        if v.conflict and v.conflict.site==i then raidX,raidY=u,z end
        if i==a.selectedSite then siteX,siteY=u,z end
        local focus=not a.selectedSite and a.selectedOwner==a.owners[i]
        if a.moves[i]>0 then dot(u,z,if focus then 11 else 10,white) end
        dot(u,z,if focus then 9 else 8,night)
        local tone=if a.selectedOwner and a.selectedOwner~=a.owners[i] then muted else colors[a.owners[i]]
        dot(u,z,if focus then 7.5 elseif a.selectedOwner then 5.5 else 6.5,tone)
    end
    if raidX and badge then badge(v.conflict.kind,raidX,raidY,14) end
    if siteX then
        for _,dir in ipairs({-1,1}) do
            line(siteX+dir*14,siteY,siteX+dir*23,siteY,white,3)
            line(siteX,siteY+dir*14,siteX,siteY+dir*23,white,3)
        end
    end
    label("Territory history",716,137,488,white,face(39,true))
    label("CAMPAIGN",1206,151,180,muted,caption,1)
    local n=a.transfers
    local transfers=(if a.partial then "At least " else "")..n..(if n==1 then " takeover" else " takeovers")
    local across=" across "..a.touched..(if a.touched==1 then " site" else " sites")
    label(if n>0 then transfers..across elseif a.partial then "No takeovers on record" else "No sites have changed hands",718,203,668,white,face(24,true))
    local largest=1
    for _,id in ipairs(a.order) do largest=math.max(largest,a.counts[id]) end
    local note
    if a.peak>=2 then
        note=(if a.ties>1 then a.ties.." sites tied" else v.sites[a.hot].label).."   /   "..a.peak.." takeovers"..(if a.ties>1 then " each" else "")
    elseif a.counts.Vacant>0 then
        note="Awaiting a new owner   /   "..a.counts.Vacant
    else
        note="Site ownership at the start of the campaign and today"
    end
    label(note,718,242,670,muted,small)
    line(718,288,1389,288,rule)
    label("OWNER",748,302,281,muted,caption)
    label("START",1036,302,84,muted,caption,1)
    label("NOW",1150,302,134,muted,caption,1)
    label("NET",1300,302,85,muted,caption,1)
    local loss=if signalColor then signalColor.War else pink
    for k,id in ipairs(a.order) do
        local first,now=a.starting[id],a.counts[id]
        local diff=now-first
        local z=341+(k-1)*34
        local c=colors[id]
        if a.selectedOwner==id then
            rect(706,z-3,693,34,c,7,.18)
            rect(699,z,4,28,c,2)
        elseif not a.selectedOwner and id=="Crew" then rect(706,z-3,693,34,c,7,.10) end
        if Emblems then Emblems.draw(id,728,z+13,12,c,rect,dot,line) else dot(729,z+14,6.5,c) end
        label(a.labels[id],748,z,281,c,if id=="Crew" then body else face(23))
        label(tostring(first),1036,z,84,muted,small,1)
        rect(1150,z+11,80,6,muted,3,.15)
        if now>0 then rect(1150,z+11,math.max(4,80*now/largest),6,c,3,.86) end
        label(tostring(now),1236,z,48,white,body,1)
        label(if diff==0 then "0" else string.format("%+d",diff),1300,z,85,
            if diff>0 then colors.Crew elseif diff<0 then loss else muted,if diff==0 then small else body,1)
    end
    line(718,722,1389,722,rule)
    if a.selectedSite then
        label(v.sites[a.selectedSite].label,718,736,440,white,body)
        label(a.labels[a.selectedOwner],1158,736,230,colors[a.selectedOwner],small,1)
    else
        label(if a.partial then "Earlier transfers are missing from this save." else "A takeover counts once the new owner moves in.",718,736,670,muted,small)
    end
end
