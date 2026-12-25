-- Families. One spread keeps the finances and the selected officer in view.
return function(v,rect,line,dot,label,paragraph,headingFit,face,width,badge,colors,ink,panel,rule,white,body,muted,focusBlue,mint,red,gold,pink,lilac,officerPerk,management,locator)
    local t=v.tree
    local posts=t.posts
    local n=#posts
    local accent=colors[t.id] or mint
    local small,normal,bold=face(20),face(23),face(22,true)
    local function dollars(value)
        local digits=tostring(math.abs(value))
        local first=digits:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
        return (if value<0 then "-$" else "$")..first
    end

    rect(1,108,451,681,panel,0,.66)
    line(452,108,452,789,rule)
    headingFit(v.title,36,129,380,accent,37)
    paragraph((t.profile or ""):gsub("%s+/%s+"," / "),37,182,380,body,small,24,2)
    line(36,249,416,249,rule)
    local function stat(x,title,value)
        label(title,x,270,132,muted,small)
        label(tostring(value),x,297,127,white,face(32,true))
    end
    stat(36,"Sites",t.siteCount or n)
    stat(168,"Members",t.members)
    stat(306,"Supplies",t.supply)
    local function pair(y,title,value,c)
        label(title,36,y,158,muted,small)
        label(value,196,y,220,c,bold,1)
    end
    if t.crew then
        label(t.crewNote,36,357,380,body,small)
    else
        pair(357,"Standing",t.stance or "Independent",body)
    end
    pair(394,"Turf wars",t.results,body)
    local heat=math.clamp(t.pressure or 0,0,10)
    label("Pressure",36,433,131,muted,small)
    for i=1,10 do
        rect(150+21*(i-1),443,17,7,if i>heat then rule elseif heat>=8 then red else gold,3)
    end
    label(heat.."/10",360,430,56,white,small,1)
    line(36,484,416,484,rule)
    label("Reserves",36,506,156,muted,normal)
    headingFit(t.fundsText or dollars(t.reserve),176,494,240,white,37,1)
    local rate=t.rate or 0
    pair(552,"Net per cycle",(if rate>0 then "+" else "")..dollars(rate),if rate<0 then red elseif rate>0 then mint else body)
    pair(589,"Upkeep",dollars(t.upkeep or 0),body)
    line(36,646,416,646,rule)
    label("Last transaction",36,668,380,muted,small)
    if t.cashLabel and t.cashChange then
        local span=math.min(155,width(t.cashChange,bold)+3)
        paragraph(t.cashLabel,36,704,364-span,body,small,25,2)
        label(t.cashChange,416-span,702,span,if t.cashGain then mint else red,bold,1)
    else
        label("No transactions yet",36,704,380,body,small)
    end

    local op=t.operation
    local mapFocus=t.focus==false
    local x,w=478,452
    local left,right=978,1409
    local span=right-left
    line(954,130,954,764,rule)
    local function title(x,text,active)
        label(text,x,129,322,if active then white else body,face(26,true))
        if active then rect(x,165,48,4,accent,2) end
    end
    title(x,"Territory",mapFocus and t.pins and #t.pins>0)
    title(left,if t.crew then "Crew assignments" else "Chain of command",not mapFocus and n>0)
    if locator then
        local project=locator(x,182,w,407,1)
        if op then
            label(op.index.." / "..n,x+w-100,133,100,muted,small,1)
            local dense=n>8
            local u,z
            for _,pin in ipairs(t.pins) do
                local px,py=project(pin)
                px+=pin.dx py+=pin.dy
                if pin.id==op.id then u,z=px,py
                else
                    dot(px,py,if dense then 5.8 else 8,ink)
                    dot(px,py,if dense then 4.3 else 6,accent)
                end
            end
            if u then
                local radius=if dense then 11 else 15
                dot(u,z,radius,ink)
                dot(u,z,radius-1.5,if mapFocus then white else muted)
                dot(u,z,radius-4,ink)
                dot(u,z,radius-6,accent)
                if mapFocus and not dense then
                    for _,s in ipairs({-1,1}) do
                        line(u+s*16,z,u+s*20,z,white,2)
                        line(u,z+s*16,u,z+s*20,white,2)
                    end
                end
            end
            local danger=op.kind=="War" or op.kind=="Planned"
            local status=if op.status~="" then op.status else "Operating"
            if op.timing then status..="   /   "..op.timing end
            local state=if danger then red elseif op.kind=="Takeover" or op.kind=="Objectives" then gold else accent
            dot(x+7,620,5,state)
            label(status,x+22,607,302,state,face(20,true))
            label(op.distance,x+w-125,607,125,body,small,1)
            headingFit(op.site,x,if op.store or op.origin or op.warning then 636 else 646,w,white,30)
            if op.warning then
                paragraph(op.warning,x,686,w,red,small,24,3)
            else
                local note=op.store or op.origin
                if note then label(note,x,676,w,muted,small) end
                line(x,710,x+w,710,rule)
                label(op.leader,x,720,w,body,small)
                label("Income per cycle",x,752,250,muted,face(18))
                label(dollars(op.rate),x+w-185,748,185,mint,bold,1)
            end
        elseif t.pins and #t.pins==0 then
            headingFit("No sites located",x,300,w,muted,28)
            paragraph("Explore Leonida and approach local crews to reveal where this family operates.",x,344,w,muted,small,26,4)
        end
    end
    if n==0 then
        headingFit(if t.crew then "No assignments" else "No sites held",left,228,span,white,28)
        paragraph(if t.crew then "Take a site to put a crew member in charge." else "Officers appear here when this family holds a site.",
            left,274,span,muted,small,25,3)
        return
    end
    local selected=math.clamp(t.selected or 1,1,n)
    local chosen=posts[selected]
    label(selected.." / "..n,right-100,133,100,muted,small,1)
    local function status(p)
        if p.unknown then return nil end
        if p.down then return "Down","Down" end
        if p.war then return "War","Turf war" end
        if p.planned then return "Planned","Raid tip" end
        if p.job then return "Contract","Contract" end
        return nil
    end
    -- A short rank tree with a single scroll position. Fixed officers and the
    -- crew leader stay visible as their subordinates pass underneath.
    local rows=6
    local fixed=if t.crew then 0 else math.min(2,n)
    local room=rows-(if t.crew then 1 else fixed)
    local offset=math.clamp(selected-fixed-math.ceil(room/2),0,math.max(0,n-fixed-room))
    local bottom=right-(if n>fixed+room then 12 else 0)
    local function node(i,y,level)
        local p=posts[i]
        local active=i==selected
        local focus=active and not mapFocus
        local role=if p then p.role else "Crew leader"
        local name=if not p then "You" elseif p.due then "Vacant" else p.name
        local mark=if p then status(p) else nil
        local a=left+level*14
        if level>0 then
            line(a-7,y-24,a-7,y+21,rule,2)
            line(a-7,y+21,a+4,y+21,rule,2)
        end
        if active then
            rect(a,y,bottom-a,43,if focus then focusBlue else panel,10)
            if not focus then rect(a,y+10,3,23,accent,2) end
        end
        label(role,a+12,y+11,115,if focus then white elseif level<2 then accent else muted,face(18))
        local edge=bottom-(if mark then 32 else 10)
        headingFit(name,a+126,y+9,edge-a-126,if p and p.due and not focus then muted else white,21,1)
        if mark then badge(mark,bottom-16,y+21,10) end
    end
    local y=183
    if t.crew then node(0,y,0) y+=47 end
    for i=1,fixed do node(i,y,i-1) y+=47 end
    if n>fixed+room then
        local h=room*47-5
        rect(right-4,y,4,h,rule,2)
        rect(right-4,y+h*offset/(n-fixed),4,h*room/(n-fixed),muted,2)
    end
    for i=fixed+1+offset,math.min(n,fixed+room+offset) do
        node(i,y,if t.crew then 1 elseif posts[i].role=="Enforcer" then 3 else 2)
        y+=47
    end
    line(left,475,right,475,rule)
    local m=v.memory
    local kind,activity=status(chosen)
    label(chosen.role,left,490,232,accent,face(20,true))
    if activity then
        label(activity,right-180,490,180,if kind=="War" or kind=="Planned" then red else gold,small,1)
    elseif t.pinned and not chosen.unknown then
        label("Pinned",right-180,490,180,pink,small,1)
    elseif not t.crew and chosen.role=="Enforcer" and (t.lieutenants or 0)>1 and selected>2+t.lieutenants then
        local lead=posts[3+(selected-3)%t.lieutenants]
        if lead and not lead.due and lead.role=="Lieutenant" then
            label("Under "..lead.name,left+114,492,span-114,muted,face(18),1)
        end
    end
    headingFit(if chosen.due then "Vacant" else chosen.name,left,517,span,white,28)
    if chosen.unknown then
        label(if chosen.sought then "Ask a family member for a lead." else "Location unknown. Seek a lead.",
            left,554,span,if chosen.sought then pink else muted,small)
    else
        label(chosen.site,left,554,span,body,small)
    end
    label(t.grudge,left,586,span,body,small)
    local level=tonumber((t.grudge or ""):match("(%d+) / 5$"))
    if level then
        for k=1,5 do rect(right-150+(k-1)*31,595,26,7,if k>level then rule elseif t.crew then mint else gold,3) end
    end
    label(t.trait,left,618,span-76,white,face(20,true))
    if m and m.rival then label("Rival",right-75,618,75,gold,face(20,true),1) end
    local perk=t.temper and (if t.crew then management else officerPerk)[t.temper]
    local detail=face(18)
    y=if perk then paragraph(perk,left,646,span,body,detail,21,2)+3 else 646
    y=paragraph(t.history or "",left,y,span,muted,detail,21,2)+3
    if type(v.causalMemory)=="table" and #v.causalMemory>0 and y+20<=778 then
        label("Memory",left,y,span,muted,face(18,true))
        y+=20
        for i=1,math.min(#v.causalMemory,3) do
            local text=v.causalMemory[i]
            if type(text)=="string" and text~="" and y+18<=778 then
                local roomLines=math.max(1,math.min(2,math.floor((778-y)/21)))
                y=paragraph(text,left,y,span,body,detail,21,roomLines)+2
            end
        end
    end
    if m and not chosen.unknown and not chosen.due then
        local story=(m.arc~=m.trait and m.arc) or m.latest or m.change or m.turn or m.first
        local room=math.floor((778-y)/21)
        if story and room>1 then
            y=paragraph(story,left,y,span,body,detail,21,math.min(2,room-1))+2
        end
        if m.bond and y<=757 then
            paragraph(m.detail or m.bond,left,y,span,lilac,detail,21,math.floor((778-y)/21))
        end
    end
end
