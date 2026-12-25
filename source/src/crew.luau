-- One record per hire. Reserves live in w.crew, managers occupy the actual head post.
local Armor=Armor or require("./armor")
return function(C,S)
    local M={limit=12}
    -- Payroll is for named hires only. A posted recruit still earns a wage.
    -- Local scripted guards and the automatic relief manager are not hires.
    local wage,signing=8,50
    local deployRate=15
    local crew=C.player
    local function cash(n)
        local m=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
        return "$"..m
    end
    local function name(p)
        return if S.displayName then S.displayName(p) else p.name
    end
    -- Missing or malformed staff lists are read as empty, never iterated raw.
    local function staffList(b)
        return if type(b)=="table" and type(b.staff)=="table" then b.staff else {}
    end
    local function manager(b)
        if type(b)=="table" and b.owner==crew and type(b.head)=="table" and b.head.originCrew and not b.head.fallen then return b.head end
        return nil
    end
    function M.find(w,id)
        for n,p in ipairs(w.crew or {}) do if p.uid==id then return p,0,n end end
        for i,b in ipairs(w.bases) do if type(b)=="table" and type(b.head)=="table" and b.head.uid==id and manager(b) then return b.head,i end end
        return nil
    end
    function M.list(w)
        local rows={}
        for _,p in ipairs(w.crew or {}) do table.insert(rows,{person=p,site=0}) end
        for i,b in ipairs(w.bases) do
            if manager(b) then table.insert(rows,{person=b.head,site=i}) end
        end
        table.sort(rows,function(a,b) return a.person.uid<b.person.uid end)
        return rows
    end

    local function busy(w,i)
        return (w.war and w.war.site==i) or (w.plan and w.plan.site==i) or (w.claim and w.claim.site==i)
    end
    local function present(id) return S.stillHere and S.stillHere(id) end
    -- Crew places occupied right now. M.budget charges a travelling team only
    -- on arrival, but the twelve-person limit counts it from departure, and
    -- posted staff occupy places too. This is the single quota count used by
    -- candidate(), the Team roster header and the Recruit offer guard.
    local function occupied(w)
        if type(w)~="table" then return 0 end
        local count=#(if type(w.crew)=="table" then w.crew else {})
        if type(w.bases)~="table" then return count end
        for i,b in ipairs(w.bases) do
            if type(b)~="table" then continue end
            local site=C.sites[i]
            if site and not site.retired then
                if manager(b) then count+=1 end
                if b.owner==crew or (b.owner=="Vacant" and b.vacantUntil~=nil and b.staffDue~=nil) then
                    count+=#staffList(b)
                end
            end
        end
        return count
    end
    function M.used(w) return occupied(w) end
    local function candidate(w,r)
        if not r or not r.uid or r.uid<=0 or r.status=="Dead" or r.status=="Wounded" or r.waiting then
            return nil,"Unavailable."
        end
        local id,owner=r.uid,r.owner
        local civil=owner=="Civilian"
        local bond
        if civil then
            if r.role~="Local" or not r.name or r.name=="" or r.name=="Stranger" or r.name=="Club dancer" then
                return nil,"Only named locals can join."
            end
            if r.status~="Met" then return nil,"Meet this person first." end
            if S.hostile and S.hostile(id) then return nil,"They still hold a grudge." end
        else
            if owner==crew then
                return nil,if r.status=="Departed" then "Left your crew." else "Already in your crew."
            end
            if not w.families[owner] then return nil,"Unavailable." end
            bond=S.peaceful and S.peaceful(id)
            if not bond then return nil,"Make peace at a reunion first." end
        end
        if w.job and w.job.uid==id or w.event and (w.event.person==id or w.event.friend==id)
            or not civil and present(id) then return nil,"Wait until the encounter ends." end
        local count=occupied(w)
        for _,p in ipairs(w.crew or {}) do
            if p.uid==id then return nil,"Already in your crew." end
        end
        local pool,slot
        for i,b in ipairs(w.bases) do
            if type(b)~="table" then continue end
            if type(b.head)=="table" and b.head.uid==id then return nil,"Already holds a senior post." end
            local staff=staffList(b)
            -- Posted recruits and teams still on their way keep their identity:
            -- none of them can be hired a second time.
            for _,p in ipairs(staff) do
                if p.uid==id then return nil,"Already in your crew." end
            end
            for n,p in ipairs(b.vets or {}) do
                if p.uid~=id then continue end
                if b.owner~=owner or busy(w,i) or pool then return nil,"Still on duty." end
                pool,slot=b.vets,n
            end
        end
        if count>=M.limit then return nil,"Your crew is full." end
        for n,p in ipairs(w.displaced or {}) do
            if p.uid~=id then continue end
            if p.family~=owner or pool then return nil,"Still on duty." end
            pool,slot=w.displaced,n
        end
        if not civil and not pool then return nil,"No longer in touch." end
        local p=if pool then pool[slot] else S.identity(w,owner,id)
        if p.fallen or p.due then return nil,"Unavailable." end
        return p,nil,pool,slot,if bond=="Ally" then 2 else 1
    end
    -- Menu previews never alter the person, the source roster or the campaign RNG.
    function M.offer(w,r)
        local p,reason,_,_,trust=candidate(w,r)
        if not p then return nil,reason end
        local preview=table.clone(p)
        preview.originCrew=r.owner
        preview.trust=trust
        if r.owner=="Civilian" then preview.name=r.name end
        return preview
    end
    local function reserve(w,p,why)
        w.crew=w.crew or {}
        table.insert(w.crew,p)
        if S.onCrew then S.onCrew(p,0,why) end
    end
    local function say(w,text)
        S.say(w,"Crew",text)
        return true,text
    end
    function M.hire(w,r)
        local p,why,pool,n,trust=candidate(w,r)
        if not p then return false,why end
        if pool then
            table.remove(pool,n)
            if pool==w.displaced and #pool==0 then w.displaced=nil end
        else p.name=r.name end
        S.forgetLocal(w,p.uid)
        p.originCrew=r.owner
        p.trust=trust
        p.trustProgress=nil
        if p.look then p.guardModel=p.look end
        if S.hired then S.hired(p) elseif S.retireRival then S.retireRival(p) end
        p.family,p.origin,p.look,p.tier,p.grudge=nil,nil,nil,nil,0
        p.oldRank,p.rankAt=nil,nil
        reserve(w,p,"Joined")
        w.signingFees=(w.signingFees or 0)+signing
        return say(w,name(p).." joined. $"..signing.." from operation income, then $"..wage.." per cycle.")
    end
    function M.release(w,id)
        local p,_,n=M.find(w,id)
        if not p then return false,"Select a recruit." end
        if not n then return false,"Recall this manager first." end
        if present(id) then return false,"Wait until the encounter ends." end
        table.remove(w.crew,n)
        if S.onCrew then S.onCrew(p,0,"Released") end
        return say(w,name(p).." left your crew.")
    end
    function M.protected(w,i)
        return w.hq==i and w.bases[i]~=nil and w.bases[i].owner==crew
    end
    function M.homeWait(w)
        local minutes=math.ceil(((w.homeMoveAt or 0)-(w.world or 0))/60)
        if minutes>0 then return string.format("%dh %02dm",math.floor(minutes/60),minutes%60) end
        return nil
    end
    function M.homeBlock(w,i)
        local b=w.bases[i]
        if not b or b.owner~=crew or C.sites[i].retired then return "Choose an owned site." end
        if w.hq==i then return "Already home." end
        if w.war and w.war.site==i then return "Raid in progress here." end
        if w.plan and w.plan.site==i then return "A raid is scheduled here." end
        if busy(w,i) or w.hq and busy(w,w.hq) then return "Wait for the handoff or raid to end." end
        local wait=M.homeWait(w)
        return if wait then "Home can move in "..wait.."." else nil
    end
    function M.home(w,i)
        local why=M.homeBlock(w,i)
        if why then return false,why end
        w.hq=i
        w.homeMoveAt=w.world+86400
        return say(w,C.sites[i].label.." is now home.")
    end

    local function locked(w,i)
        local b=w.bases[i]
        if not b or b.owner~=crew then return "Choose an owned site." end
        if busy(w,i) then return "Wait until the raid ends." end
        if type(b.head)=="table" and present(b.head.uid) then return "Leave the site before changing managers." end
        return nil
    end
    -- Put the previous foreman back on duty if they still serve here.
    function M.relief(b)
        for n,p in ipairs(b.vets or {}) do if p.relief then return p,n end end
        return nil
    end
    local function relieve(w,i)
        local b=w.bases[i]
        local replacement,n=M.relief(b)
        if n then table.remove(b.vets,n) end
        S.city.track(w,i)
        b.head=replacement or S.newMember(w,crew)
        b.head.relief=nil
        S.city.track(w,i)
        if S.onPromotion then S.onPromotion(i,b.head,"Foreman") end
    end
    -- Resolve away from the scene. Reserve a place before removing anyone
    -- from a post so a full family cannot evict a veteran or lose the mover.
    function M.defect(w,r)
        local id=r.uid
        if r.dead then return false end
        if present(id) then return nil end
        local p,from,n=M.find(w,id)
        local at=if from and from>0 then from else r.leaveSite
        if not C.sites[at] then at=w.hq or S.land(w,crew)[1] end
        if busy(w,at) then return nil end
        local base,site=w.bases[at],C.sites[at]
        if base and base.owner==crew then p=p or S.roster(w,at,id) end
        if p and p.fallen then return false end
        local prior=(p and p.originCrew) or r.priorCrew or (site and site.owner)
        local to,best,home
        for i,b in ipairs(w.bases) do
            if b.owner==crew or b.vacantUntil then continue end
            if S.roster(w,i,id) then return false end
            if b.head.due or b.tasks or busy(w,i) then continue end
            local q=C.sites[i]
            local d=if site then (site.x-q.x)^2+(site.y-q.y)^2 else i
            local original=b.owner==prior
            if not to or original and not home or original==home and d<best then
                to,best,home=i,d,original
            end
        end
        if not to then return nil end
        local target=w.bases[to]
        local full=target.vets and #target.vets>=8
        if full and w.displaced and #w.displaced>=18 then return nil end
        if not p then
            p=S.identity(w,crew,id,nil,nil,nil,r.name)
            p.trait=r.leaveTrait or p.trait
        elseif n then table.remove(w.crew,n)
        elseif base.head.uid==id then relieve(w,at)
        else S.replace(w,at,id) end
        if p.originCrew=="Civilian" then p.recruited=true end
        p.originCrew,p.trust,p.trustProgress,p.relief=nil,nil,nil,nil
        p.look,p.grudge,p.hurtAt=r.leaveModel or p.look,math.max(1,p.grudge),w.t
        if full then p=S.displace(w,at,p,target.owner) else S.contact(w,to,p) end
        S.say(w,"Crew",name(p).." defected to "..C.groups[target.owner].label..".")
        return p,to
    end
    function M.assign(w,id,i)
        local p,from,n=M.find(w,id)
        if not p then return false,"Select a recruit." end
        if from==i then return false,"Already managing this site." end
        local why=locked(w,i) or (from>0 and locked(w,from))
        if why then return false,why end
        if present(id) then return false,"Let this person leave the scene first." end
        if from>0 then relieve(w,from) else table.remove(w.crew,n) end
        local b=w.bases[i]
        local prior=b.head
        S.city.track(w,i)
        b.head=p
        S.city.track(w,i)
        if type(prior)=="table" then
            if prior.originCrew then
                if not prior.fallen then reserve(w,prior,"Reserve") end
            elseif not prior.due then
                for _,q in ipairs(b.vets or {}) do q.relief=nil end
                prior.relief=true
                S.contact(w,i,prior)
            end
        end
        if S.onCrew then S.onCrew(p,i,"Manager") end
        return say(w,name(p).." now runs "..C.sites[i].label..".")
    end
    -- A cleared site stays secured until a real team of recruits from the
    -- reserve is paid to take it over. Larger operations need more people.
    function M.staffNeed(i)
        local rate=C.sites[i].rate
        return if rate<=85 then 1 elseif rate<=105 then 2 else 3
    end
    function M.deployEach(i)
        return math.floor(C.sites[i].rate*deployRate/50)*50
    end
    function M.deployCost(w,i)
        return M.deployEach(i)*M.staffNeed(i)
    end
    function M.reserves(w)
        local rows={}
        local active=S.guard and S.guard.active and S.guard.active()
        for _,p in ipairs(w.crew or {}) do
            if not p.fallen and p.uid~=active then table.insert(rows,p) end
        end
        return rows
    end
    function M.deployBlock(w,id,i)
        local site,b=C.sites[i],w.bases[i]
        if not b or not site or site.retired or b.owner~="Vacant" or not b.vacantUntil then
            return "This site is not waiting for staff."
        end
        if b.staffDue then return "Staff are already on their way." end
        if w.claim and w.claim.site==i then return "Finish your current takeover first." end
        if w.war and w.war.site==i then return "Wait until the fighting here ends." end
        if S.guard and S.guard.active and S.guard.active()==id then return "Dismiss this bodyguard first." end
        local rows=M.reserves(w)
        local need=M.staffNeed(i)
        if #rows==0 then return "No staff in reserve. Recruit someone in Crew > Recruit first." end
        if #rows<need then return "Need "..need.." staff in reserve ("..#rows.." available). Recruit more in Crew > Recruit." end
        local at
        for n,q in ipairs(rows) do if q.uid==id then at=n break end end
        if not at then return "Select an available recruit." end
        local team={}
        for k=0,need-1 do
            local p=rows[(at-1+k)%#rows+1]
            if present(p.uid) then return "Let "..name(p).." leave the scene first." end
            table.insert(team,p)
        end
        local cost=M.deployCost(w,i)
        local f=w.families[crew]
        if f.funds<cost then return "Short by "..cash(cost-f.funds)..". Add money in Crew > Funds." end
        return nil,cost,team
    end
    function M.deploy(w,id,i,save)
        local why,cost,team=M.deployBlock(w,id,i)
        if why then return false,why end
        local f=w.families[crew]
        local funds,change,reason=f.funds,f.change,f.reason
        local base=w.bases[i]
        local before=w.crew
        local removing={}
        for _,p in ipairs(team) do removing[p.uid]=true end
        local remaining={}
        for _,p in ipairs(before or {}) do if not removing[p.uid] then table.insert(remaining,p) end end
        w.crew=remaining
        f.funds=f.funds-cost
        f.change,f.reason=-cost,"Staff deployment"
        local dispatched=table.clone(base)
        dispatched.staff=team
        dispatched.staffDue=w.world+(S.staffDelay or 3600)
        w.bases[i]=dispatched
        if save and not save() then
            w.bases[i]=base
            w.crew=before
            f.funds,f.change,f.reason=funds,change,reason
            return false,"Could not save this deployment. Your balance is unchanged."
        end
        local lead=name(team[1])
        local who=if #team==1 then lead else lead.." and "..(#team-1).." more"
        local text=who.." dispatched to "..C.sites[i].label..". "..cash(cost).." paid from crew reserves. Arrival in 1 game hour."
        S.say(w,"Crew",text)
        return true,text,cost,team
    end
    -- Called by the campaign clock once the paid team's travel time is over.
    function M.arrive(w,i)
        local b=w.bases[i]
        local team=b and type(b.staff)=="table" and b.staff or nil
        if not team or #team==0 then return false end
        local extras={}
        for k=2,#team do table.insert(extras,team[k]) end
        b.owner=crew
        b.vacantUntil=nil
        b.staffDue=nil
        b.head=team[1]
        b.staff=if #extras>0 then extras else nil
        b.paidAt,b.since=w.t,w.t
        if S.city and S.city.track then S.city.track(w,i) end
        w.takes=(w.takes or 0)+1
        w.families[crew].wins=(w.families[crew].wins or 0)+1
        if S.onCrew then for _,p in ipairs(team) do S.onCrew(p,i,"Manager") end end
        S.news(w,"Crew arrival","",i)
        S.say(w,"Crew",C.sites[i].label.." is yours. $"..C.sites[i].rate.." per cycle.")
        return true
    end
    function M.recall(w,i)
        local why=locked(w,i)
        if why then return false,why end
        local p=manager(w.bases[i])
        if not p then return false,"No manager assigned." end
        relieve(w,i)
        reserve(w,p,"Reserve")
        return say(w,name(p).." returned to reserve.")
    end
    -- Called after the old roster is logged, just before the site changes owner.
    function M.lost(w,i)
        if w.hq==i then w.hq=nil w.homeMoveAt=nil end
        local p=manager(w.bases[i])
        if p then reserve(w,p,"Reserve") end
        for _,q in ipairs(staffList(w.bases[i])) do reserve(w,q,"Reserve") end
    end
    function M.dead(w,id)
        local p,_,n=M.find(w,id)
        if p then
            p.fallen=true
            if n then table.remove(w.crew,n) end
            return
        end
        -- Posted recruits and travelling teams are crew members too. A fallen
        -- recruit must not keep a crew place, a wage or a posted row. If the
        -- whole travelling team dies, the site simply waits for another one.
        for _,b in ipairs(w.bases) do
            if type(b)~="table" then continue end
            local staff=staffList(b)
            local removed=false
            for k=#staff,1,-1 do
                if staff[k].uid==id then
                    staff[k].fallen=true
                    table.remove(staff,k)
                    removed=true
                end
            end
            if removed and #staff==0 then
                b.staff=nil
                if b.staffDue then b.staffDue=nil end
            end
        end
    end

    -- Shared by the Crew preview and the one-time bodyguard spawn. Returns
    -- the armour points granted, not a health multiplier.
    function M.guardArmor(p)
        local kit=Armor.GUARD
        local base=kit[p.trait] or kit.base
        return base+(math.clamp(p.trust or 1,1,5)-1)*kit.trust
    end
    function M.guardAim(p)
        return if p.trait=="Bold" then 100 else 60+7*(math.clamp(p.trust or 1,1,5)-1)
    end
    -- Income per cycle and extra defense points in off-screen disputes only.
    function M.role(p)
        local level=(p.trust or 1)-1
        if p.trait=="Resourceful" then
            return p.trait,15+level,level
        elseif p.trait=="Cautious" or p.trait=="Loyal" then
            return p.trait,10+level,4+level
        end
        return p.trait,5+level,8+level
    end
    -- The foreman's actual contribution also includes experience and recent injuries.
    function M.personal(w,p,defending)
        if type(p)~="table" or p.due then return 0 end
        local n=math.min(4,p.wins or 0)
        if p.trait=="Bold" then n+=2 end
        if defending and p.trait=="Loyal" then n+=4 end
        if p.hurtAt and not p.lastWin and w.t-p.hurtAt<300 then n-=4 end
        return n
    end
    function M.output(w,i,p)
        local extra,points=0,0
        if p and p.originCrew and not p.fallen then
            local _,money,defense=M.role(p)
            extra,points=money,defense
        end
        return C.sites[i].rate+extra,points+(if M.protected(w,i) then 4 else 0)
    end
    function M.rate(w,i)
        local rate=M.output(w,i,manager(w.bases[i]))
        return rate
    end
    -- Preview one full income cycle. Do not scan People or mutate a preview.
    function M.budget(w,preview)
        local idle=#(w.crew or {})+(if preview then 1 else 0)
        local count,gross=idle,0
        for i,b in ipairs(w.bases) do
            if type(b)~="table" then continue end
            if b.owner~=crew or C.sites[i].retired then continue end
            if manager(b) then count+=1 end
            count+=#staffList(b)
            if not b.vacantUntil and not b.tasks then gross+=M.rate(w,i) end
        end
        local wages=count*wage
        local net=math.max(0,gross-wages)
        local fees=(w.signingFees or 0)+(if preview then signing else 0)
        return {gross=gross,count=count,reserves=idle,wages=wages,net=net,fees=fees,
            next=math.max(0,net-fees),wage=wage,signing=signing}
    end
    -- Different sites pay at different offsets. Charge one roster per
    -- ten-minute campaign window, sharing the deduction across its receipts.
    -- Missed wages expire with the window. Only the one-time fee carries.
    -- This never touches a pending transaction, contract reward or bank account.
    function M.takeHome(w,gross,period,cycles,wages)
        if gross<=0 then return 0 end
        -- Each cycle in this run has identical receipts. Complete any open
        -- window first, then charge each new one independently. An unpaid
        -- portion may carry to another site in the same window only.
        local rate=gross/cycles
        local fresh=if w.wagePeriod then math.clamp(period-w.wagePeriod,0,cycles) else cycles
        local net=rate*(cycles-fresh)
        if fresh<cycles and period>=w.wagePeriod then
            local left=w.wageLeft or 0
            net-=math.min(rate,left)
            w.wageLeft=if left>rate then left-rate else nil
        end
        if fresh>0 then
            local cost=wages or M.budget(w).wages
            net+=math.max(0,rate-cost)*fresh
            w.wageLeft=if cost>rate then cost-rate else nil
            w.wagePeriod=period
        end
        local fees=w.signingFees or 0
        w.signingFees=if fees>net then fees-net else nil
        return math.max(0,net-fees)
    end
    function M.defense(w,i)
        local b=w.bases[i]
        if b.owner~=crew then return 0 end
        local _,points=M.output(w,i,manager(b))
        return points
    end
    function M.paid(w,i,elapsed)
        local p=manager(w.bases[i])
        if not p then return end
        local progress=(p.trustProgress or 0)+elapsed*(if w.hq==i then 2 else 1)
        p.trust=math.min(5,p.trust+math.floor(progress/4))
        p.trustProgress=if p.trust<5 and progress%4>0 then progress%4 else nil
        if p.trust>=3 and not p.nickname and S.trusted then S.trusted(p) end
    end
    -- Record the actual due windows, not the frame that observed them.
    -- A site has at most five rates as its manager advances through Trust.
    function M.accrue(w,i,first,elapsed,changes)
        local p=manager(w.bases[i])
        local amount=0
        for phase=1,5 do
            local span=elapsed
            if phase<5 and p and p.trust<5 then
                local step=if w.hq==i then 2 else 1
                span=math.clamp(math.ceil((4-(p.trustProgress or 0))/step),1,elapsed)
            end
            local rate=M.rate(w,i)
            changes[first]=(changes[first] or 0)+rate
            first+=span
            changes[first]=(changes[first] or 0)-rate
            amount+=rate*span
            M.paid(w,i,span)
            elapsed-=span
            if elapsed<=0 then break end
        end
        return amount
    end
    function M.settle(w,changes)
        local dates={}
        for period in pairs(changes) do table.insert(dates,period) end
        table.sort(dates)
        local rate,net=0,0
        local wages=M.budget(w).wages
        for k=1,#dates-1 do
            local date,after=dates[k],dates[k+1]
            rate+=changes[date]
            local cycles=after-date
            if rate>0 then net+=M.takeHome(w,rate*cycles,after-1,cycles,wages) end
        end
        return net
    end
    return M
end
