-- A player order uses the normal simulated and in-person raid paths. Only
-- the location, timing and the choice to commit reserves are player-directed.
local M={}
local window=360
local function dollars(n)
    local m=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..m
end
function M.quote(w,S,C,i)
    local b=w.bases[i]
    if not b or not C.sites[i] or C.sites[i].retired or b.owner==C.player or b.owner=="Vacant" then return end
    return {i=i,owner=b.owner,uid=b.head.uid,price=S.bank.raidCost(w.families[C.player])}
end
-- A cleared site belongs to nobody until the player pays a real recruit to
-- take it over. The quote only reads the roster and the reserves.
function M.staffQuote(w,S,C,i)
    local b=w.bases[i]
    if not b or not C.sites[i] or C.sites[i].retired or b.owner~="Vacant" or not b.vacantUntil then return end
    local rows=S.crew.reserves(w)
    return {kind="staff",i=i,cost=S.crew.deployCost(w,i),need=S.crew.staffNeed(i),each=S.crew.deployEach(i),uid=rows[1] and rows[1].uid or nil}
end
local function blocked(q,w,S,C,rt)
    local site=C.sites[q.i]
    local b=w.bases[q.i]
    local f=w.families[C.player]
    if not site or site.retired or not b or b.owner~=q.owner or b.head.uid~=q.uid or b.owner=="Vacant" or b.owner==C.player then
        return "The site changed hands or leadership. Select a site again."
    end
    if not S.enabled(w,"wars") then return "Enable Gang wars in Options > Gameplay to order a raid." end
    if rt.noSave or rt.blocked then return "Crew funds are locked until your campaign can save." end
    if w.war or w.plan then return "A turf war is underway or planned. Wait for it to end." end
    if w.claim then return "Finish your current takeover first." end
    if b.head.due or b.tasks or b.vacantUntil then return "Wait for this operation to reopen." end
    if w.job and w.job.site==q.i then return "This operation is tied to a contract. Finish or pass it first." end
    if w.event and w.event.site==q.i then return "Finish the encounter at this site first." end
    local source=false
    for k,own in ipairs(w.bases) do
        if own.owner==C.player and not C.sites[k].retired and not own.head.due and not own.tasks and not own.vacantUntil then
            source=true break
        end
    end
    if not source then return "Take an operation before sending a raid." end
    if f.funds<q.price then return "Short by "..dollars(q.price-f.funds)..". Add money in Crew > Funds." end
    if q.price~=S.bank.raidCost(f) then return "The deployment cost changed. Reopen the order to review it." end
end
local function staffBlocked(q,w,S,C,rt)
    if rt.noSave or rt.blocked then return "Crew funds are locked until your campaign can save." end
    return S.crew.deployBlock(w,q.uid,q.i)
end
function M.cycle(q,w,S,C,dx)
    if not q or q.kind~="staff" or not dx or dx==0 then return end
    local rows=S.crew.reserves(w)
    if #rows==0 then q.uid=nil return end
    local at=1
    for n,r in ipairs(rows) do if r.uid==q.uid then at=n break end end
    at=(at-1+dx)%#rows+1
    q.uid=rows[at].uid
    q.error=nil
end
function M.view(v,q,w,S,C,rt,dist)
    local f=w.families[C.player]
    if q.kind=="staff" then
        local rows=S.crew.reserves(w)
        local at
        for n,r in ipairs(rows) do if r.uid==q.uid then at=n break end end
        if not at then
            at=if #rows>0 then 1 else nil
            q.uid=rows[1] and rows[1].uid or nil
        end
        local need=S.crew.staffNeed(q.i)
        local team={}
        if at then
            for k=0,math.min(need,#rows)-1 do table.insert(team,rows[(at-1+k)%#rows+1]) end
        end
        local why=staffBlocked(q,w,S,C,rt)
        v.order={kind="staff",site=C.sites[q.i],distance=dist(q.i),funds=f.funds,price=S.crew.deployCost(w,q.i),
            team=team,need=need,each=S.crew.deployEach(q.i),count=#rows,index=at,message=why or q.error}
        v.back="Cancel"
        if not why then v.primary="Send staff" end
        return
    end
    local b=blocked(q,w,S,C,rt)
    local funds=f.funds
    v.order={site=C.sites[q.i],distance=dist(q.i),owner=q.owner,label=C.groups[q.owner].label,
        funds=funds,price=q.price,message=b or q.error}
    v.back="Cancel"
    if not b then v.primary="Send raid" end
end
function M.commit(ui,w,S,C,rt,save)
    local q=ui.raidOrder
    if not q then return false end
    if q.kind=="staff" then
        q.error=nil
        local ok,msg=S.crew.deploy(w,q.uid,q.i,save)
        if not ok then q.error=msg return false end
        ui.raidOrder=nil ui.siteAction=nil ui.routeWarning=nil
        return true
    end
    if blocked(q,w,S,C,rt) then return false end
    local f=w.families[C.player]
    local funds,change,reason=f.funds,f.change,f.reason
    w.war={site=q.i,uid=q.uid,attacker=C.player,ends=w.t+window,defeated=0,lost=0}
    S.bank.launch(w)
    -- Persist the launch and charge together before the next world tick.
    if funds-f.funds~=q.price or not save() then
        w.war=nil
        f.funds,f.change,f.reason=funds,change,reason
        q.error="Could not save this raid. Your balance is unchanged."
        return false
    end
    ui.raidOrder=nil ui.siteAction=nil ui.routeWarning=nil
    S.say(w,"Raid underway",C.groups[C.player].label.." moving on "..C.sites[q.i].label..".",q.i,nil,"War")
    return true
end
function M.draw(q,rect,line,dot,label,paragraph,face,fit,colors,locator,ink,white,muted,body,rule,mint,gold,red)
    local project=locator(43,146,593,607,1.46)
    local x,y=project(q.site)
    local function row(y,title,value,color)
        label(title,731,y,307,muted,face(22))
        label(value,1040,y-3,346,color,face(26,true),1)
    end
    if q.kind=="staff" then
        dot(x,y,20,ink) dot(x,y,18,white) dot(x,y,14,ink) dot(x,y,10,mint)
        label("Send staff",731,150,380,body,face(23,true))
        label(q.distance,1170,150,216,muted,face(22),1)
        fit(q.site.label,730,193,660,white,39)
        dot(740,270,7,mint)
        label("Secured   /   waiting for staff",759,255,620,mint,face(24,true))
        line(730,316,1386,316,rule)
        row(353,"Crew reserves",dollars(q.funds),white)
        row(412,"Deployment ("..tostring(q.need).." staff)",dollars(-q.price),gold)
        line(730,472,1386,472,rule)
        row(505,"After deployment",dollars(q.funds-q.price),if q.funds<q.price then red else mint)
        if #q.team>0 then
            label("TEAM",731,542,120,muted,face(19,true))
            for k,member in ipairs(q.team) do
                local y=536+(k-1)*25
                label(member.name,840,y,355,white,face(22,true))
                label((member.trait or "").." / Trust "..tostring(member.trust or 1),1185,y,210,muted,face(18),1)
            end
            if #q.team>=q.need then
                label(tostring(q.index).." of "..tostring(q.count).." reserve recruits starts this team",731,606,660,muted,face(18))
            end
        end
        if q.message then
            paragraph(q.message,731,640,651,gold,face(24),30,3)
        else
            paragraph("The team leaves your reserve and takes charge after 1 game hour. Left / Right changes the starting recruit.",731,636,651,body,face(21),28,3)
        end
        return
    end
    local accent=colors[q.owner] or gold
    dot(x,y,20,ink) dot(x,y,18,white) dot(x,y,14,ink) dot(x,y,10,accent)
    label("Order raid",731,150,380,body,face(23,true))
    label(q.distance,1170,150,216,muted,face(22),1)
    fit(q.site.label,730,193,660,white,39)
    dot(740,270,7,accent)
    label(q.label,759,255,620,accent,face(24,true))
    line(730,316,1386,316,rule)
    row(353,"Crew reserves",dollars(q.funds),white)
    row(412,"Deployment",dollars(-q.price),gold)
    line(730,472,1386,472,rule)
    row(505,"After deployment",dollars(q.funds-q.price),if q.funds<q.price then red else mint)
    if q.message then
        paragraph(q.message,731,597,651,gold,face(24),32,4)
    else
        paragraph("Your crew attacks immediately. Join them within six minutes or let them fight on their own.",731,592,650,body,face(23),32,3)
        paragraph("The deployment cost applies even if the raid fails.",731,708,650,muted,face(20),26,2)
    end
end
return M
