-- The inbox and the open letter deliberately have separate focus.
-- Skim project names on the left without moving the reading position.
return function(v,portrait,rect,dot,line,label,paragraph,face,width,rail,listRow,
    white,body,muted,ink,panel,tile,rule,blue,accent,mint,gold,red,scale,drawContact)
    local sub,em=face(20),face(22,true)
    local pane=v.pane
    local function button(x,w,name,on,destructive)
        if not name then return end
        local cancel=destructive and name~="NO"
        rect(x,707,w,59,if on then (if cancel then {.74,.16,.16} else blue) else tile,20)
        label(name,x+7,724,w-14,if on then white elseif cancel then red elseif destructive then body else accent,face(24,true),.5)
    end
    label("Inbox",49,137,253,white,face(32,true))
    if v.row then label((v.first+v.selected-1).." of "..v.total,290,145,163,muted,sub,1) end
    local reader=face(21)
    local q=v.scroll
    if v.answer then
        label(v.answer.title,51,602,402,gold,em)
        paragraph(v.answer.body,51,637,412,body,sub,24,4)
    else
        label(v.nextJob or v.record,51,605,412,body,em)
        paragraph(v.jobHint or "Newest contracts first",51,645,410,muted,sub,24,3)
    end
    line(51,584,453,584,rule)
    drawContact()
    label(v.broker,606,129,302,white,face(28,true))
    label(v.subject or "No active contract",607,166,578,muted,sub)
    if v.opening then
        line(525,206,1390,206,rule)
        if pane=="text" then rect(505,222,4,289,accent,2) end
        local pen,signature=body,accent
        sub=reader
        local capacity,leading=10,25
        q.capacity=capacity
        if q.scale~=scale or q.font~=sub or q.text~=v.opening[1] or q.closed~=v.closing or q.aside~=v.aside or q.enclosure~=v.enclosure then
            q.enclosure=v.enclosure
            q.aside=v.aside
            q.scale=scale q.font=sub q.text=v.opening[1] q.closed=v.closing
            local rows={}
            local function push(s,c,align,space)
                table.insert(rows,{s,c,align,space=space})
            end
            local function passage(text,c,align,brief)
                local part=""
                for gap,word in text:gmatch("(%s*)(%S+)") do
                    local t=if part=="" then word else part..gap..word
                    -- Briefs separate the directions from the backstory with two spaces.
                    -- Preserve John's deliberate spacing and the stacked outgoing sign-off.
                    local split=gap:find("\n",1,true) or (brief and gap:find("  ",1,true))
                    if part~="" and (split or width(t,sub)>827) then
                        push(part,c,align,split and not align)
                        part=word
                    else part=t end
                end
                if part~="" then push(part,c,align,true) end
            end
            local function letter(p)
                for i=1,3 do passage(p[i],pen) end
                if p==v.opening and v.aside then passage(v.aside,pen) end
                passage(p[4],signature,if p.outgoing then 1 else nil)
                if p==v.opening and v.enclosure then passage(v.enclosure,pen,nil,true) end
            end
            letter(v.opening)
            if v.closing then
                push("",rule)
                push("Completion",signature,nil,true)
                letter(v.closing)
            end
            -- Fit even the densest ten-line window. Keep the same rhythm as it scrolls.
            local breaks,peak=0,1
            for i=1,#rows-1 do
                if rows[i].space then breaks+=1 end
                if i>=capacity and rows[i-capacity+1].space then breaks-=1 end
                peak=math.max(peak,breaks)
            end
            q.gap=math.min(11,math.floor((290-leading*capacity)/peak))
            q.rows=rows q.last=math.max(0,#rows-capacity)
            q.at=math.clamp(q.at,0,q.last)
        end
        local y=221
        for i=q.at+1,math.min(#q.rows,q.at+capacity) do
            local row=q.rows[i]
            if row[2]==rule then line(526,y+12,1362,y+12,rule)
            else label(row[1],526,y,830,row[2],sub,if row[3] then 1 else nil) end
            y+=leading+(if row.space then q.gap else 0)
        end
        rail(1389,224,283,capacity,q.at+1,#q.rows)
        if q.last>0 then
            label((q.at+1).." - "..math.min(#q.rows,q.at+capacity).." of "..#q.rows,1204,166,183,if pane=="text" then accent else muted,face(18),1)
        end
        local j=v.contract
        if j then
            rect(515,525,882,167,panel,18)
            label(j.name,535,538,539,white,face(26,true))
            label("Base fee   "..j.base,1084,542,291,body,face(20),1)
            label(j.site,535,574,510,body,em)
            label(j.group.."     "..j.distance,1047,575,326,muted,face(20),1)
            line(535,609,1376,609,rule)
            for i,s in ipairs(j.extras) do
                local f=if width(s,face(20))>414 then face(18) else face(20)
                label(s,if i==1 then 535 else 959,620,418,if s:sub(1,4)=="Lost" then red elseif s:sub(1,7)=="Pending" then gold else mint,f)
            end
            if j.memory then paragraph(j.memory,50,716,404,body,face(18),21,3) end
            if j.tier then
                label("Target intel",535,655,137,gold,face(20,true))
                label(({"Light","Medium","Heavy"})[j.tier].." vest, improved aim and stamina",677,655,699,body,face(20))
            end
            label(if v.primary then "Available" else "Earned",526,725,124,muted,em)
            label(j.total,655,718,221,mint,face(32,true))
        elseif v.place then
            line(526,526,1390,526,rule)
            label(v.row.name,526,551,856,white,face(28,true))
            label(v.place,526,594,856,body,face(23))
            if v.amount then
                label((if v.row.hunt then "Paid" elseif v.street then "Street" else "Base").."   /   $"..v.amount.." earned   /   "..v.count.." of 2 bonuses",526,638,855,mint,face(23))
            end
        end
        if v.primary then
            if v.retrySpawn then
                button(802,165,v.primary,pane=="actions" and v.choice==0)
                button(979,169,"Retry spawn",pane=="actions" and v.choice==1)
                button(1160,237,v.secondary,pane=="actions" and v.choice==2,true)
            else
                button(922,214,v.primary,pane=="actions" and v.choice==0)
                button(1150,247,v.secondary,pane=="actions" and v.choice==1,true)
            end
        elseif v.assessment or (v.pending and not j) then
            local x=if j then 855 else 526
            paragraph(v.assessment or v.pending,x,709,1392-x,if v.pending then gold else muted,face(20),23,3)
        end
    else
        paragraph(v.empty,528,237,823,body,face(23),32,4)
    end
    for i,r in ipairs(v.inbox) do
        local y=188+(i-1)*78
        listRow(i,v.selected,y,425,74,pane~="list")
        local live=r.status=="Offer" or r.status=="Active"
        if live then dot(57,y+22,5,if i==v.selected and pane=="list" then white elseif r.status=="Offer" then accent else mint) end
        label(r.name,73,y+9,if live then 272 else 364,white,em)
        if live then label(r.status,351,y+10,94,if r.status=="Offer" then accent else mint,face(20,true),1) end
        label(r.num,73,y+41,39,muted,face(18,true))
        label(r.place or r.status,115,y+39,334,if live then body else muted,face(20))
    end
    rail(476,192,378,#v.inbox,v.first,v.total)
end
