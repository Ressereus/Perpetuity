-- Bases view model. A pure projection of the campaign for the Bases tab.
--
-- This module reads state and returns fresh tables. It never writes to `w`,
-- `S`, `C` or `Fronts`, never draws a random number, never calls a native
-- function and never requires `vise` or `Team`. It only relies on the public
-- crew helpers exposed on the `S.crew` table it is given (rate, defense,
-- personal, budget, homeBlock, homeWait, staffNeed, deployEach, deployCost,
-- reserves, protected) plus `S.displayName` when present and the pure
-- `Fronts.baseCap`. Stock is read directly from `w.fronts.stock[i]`:
-- `Fronts.stock`/`Fronts.ensure` are never called because they may create
-- fields in the campaign state.
--
-- Public surface (exported table `B`):
--
--   B.status(w, S, C, i) -> {key, label, priority, tone} | nil
--       Status of site `i`, or nil when the site/base does not exist.
--       Tests run in this exact order; the first match wins:
--         under_raid     "Under raid"      priority 1  red    w.war.site == i
--         raid_due       "Raid due"        priority 2  red    w.plan.site == i
--         objectives     "Objectives"      priority 3  gold   b.tasks or (w.claim on i with tasks)
--         claim_pending  "Claim pending"   priority 3  lilac  w.claim on i without tasks
--         staff_needed   "Staff needed"    priority 4  gold   owner Vacant, b.vacantUntil, no b.staffDue
--         staff_en_route "Staff en route"  priority 5  blue   owner Vacant, b.vacantUntil and b.staffDue
--         vacant         "Vacant"          priority 6  gold   owned site whose b.head.due is set
--         home           "Home"            priority 7  mint   owned, not vacant, w.hq == i
--         operating      "Operating"       priority 8  mint   owned site in normal operation
--       Any other existing site falls through to `operating`; `B.project`
--       never emits such a row because it only lists the player scope below.
--       `B.status`/`B.base` remain usable on any existing site.
--
--   B.base(w, S, C, Fronts, i, opts?) -> row | nil
--       Full row for one site (nil when the site/base does not exist). This
--       presenter does not apply the visibility filter; `B.project` does.
--       It evaluates `S.crew.budget(w)` once for the row's wage metadata.
--
--   B.project(w, S, C, Fronts, opts?) -> {summary = ..., rows = {...}, count = #rows}
--       Builds every player-scope row (see Scope below). `S.crew.budget(w)` is
--       evaluated exactly once and reused for every row and the summary. Rows
--       are sorted by priority ascending, then `row.rate` descending, then
--       name ascending, then id ascending. `count` equals `#rows`.
--
-- `opts` is optional and never modified:
--   outlook   optional trait -> text table used for manager.outlook
--             (the runtime passes Team.management; Team is not required here)
--   distance  optional function(i) -> any value stored as row.distance
--
-- Row fields:
--   id, name, storefront, distance, status, statusKey, priority, tone,
--   owned, secured, enRoute, home, protected, baseRate, rate, incomeBonus,
--   defense, stock, stockCap, manager, posted, enRouteStaff, etaSeconds,
--   etaMinutes, vacancy, homeBlock, homeWait, actions.
--
--   owned      b.owner == C.player
--   secured    owner Vacant, b.vacantUntil set, no b.staffDue
--   enRoute    boolean: owner Vacant, b.vacantUntil set, b.staffDue set
--   home       w.hq == i
--   protected  owned and S.crew.protected(w, i) == true
--   baseRate   C.sites[i].rate, the catalogue rate, for every row
--   rate       S.crew.rate(w, i) for an OWNED site, otherwise 0. A secured,
--              en route or claim row never advertises income as acquired;
--              use baseRate for the catalogue value.
--   incomeBonus owned and rate - baseRate, otherwise 0. Only a Manager
--              (originCrew head) raises it; a local Foreman yields 0.
--   defense    owned and S.crew.defense(w, i) + S.crew.personal(w, b.head, true),
--              otherwise 0. Posted staff never add defense here.
--   stock      w.fronts.stock[i] when that table and value exist, else 0
--   stockCap   Fronts.baseCap(C.sites[i])
--
--   manager    always a table.
--     Active owned head:
--       {role="Manager"|"Foreman", name, trait, outlook, trust, trustMax=5,
--        trustProgress, trustNext, wage, income=incomeBonus, defense=row.defense}
--       Manager: b.head.originCrew is truthy and not b.head.fallen.
--         trust=b.head.trust, trustProgress=b.head.trustProgress,
--         wage=budget.wage, trustNext=ceil((4-(trustProgress or 0))/(2 if
--         Home else 1)) (same formula as Team.view), trustMax=5.
--       Foreman: local head (not originCrew), not due, not fallen.
--         trust=nil, trustProgress=nil, trustNext=nil, wage=0, trustMax=5.
--       outlook = opts.outlook and opts.outlook[b.head.trait].
--     Owned site without an active head (due, fallen or missing):
--       {role="Vacant", name=nil, wage=0, income=0, defense=0} plus nil
--       trait/outlook/trust/trustMax/trustProgress/trustNext.
--     Site not owned:
--       same shape with role="None" (the fields above are present and nil).
--
--   posted       array (always present) of recruits posted at an OWNED site
--                without b.staffDue: {uid, name, trait, wage=budget.wage,
--                income=0, defense=0}. They carry a wage but no bonus.
--   enRouteStaff array (always present) of the people in b.staff while the
--                row is en route (owner Vacant, b.vacantUntil, b.staffDue):
--                {uid, name, trait, trust=p.trust, wage=budget.wage,
--                first=(k==1), futureRole=(if k==1 then "Manager" else "Staff")}.
--                Empty otherwise. Note: the spec named both the boolean and
--                this array `enRoute`; the boolean keeps that name and the
--                array is exposed as `enRouteStaff`.
--   etaSeconds   en route only: max(0, b.staffDue - w.world); else nil
--   etaMinutes   en route only: ceil(etaSeconds / 60); else nil
--   vacancy      only when statusKey == "staff_needed":
--                {need=S.crew.staffNeed(i), each=S.crew.deployEach(i),
--                 total=S.crew.deployCost(w, i), available=#S.crew.reserves(w),
--                 funds=w.families[C.player].funds}; nil otherwise.
--   homeBlock    S.crew.homeBlock(w, i) for an owned site, else nil
--   homeWait     S.crew.homeWait(w) for every row (string or nil)
--   actions      ordered array of {id, label}:
--                  gps        "GPS site"        always
--                  history    "Site history"    always
--                  manage     "Assign Crew"     owned only
--                  home       "Move Home here" when w.hq is set, otherwise
--                             "Set as Home"; owned only, when i ~= w.hq and
--                             S.crew.homeBlock(w, i) == nil
--                  send_staff "Send staff"      statusKey == "staff_needed"
--                No other action exists.
--
-- Scope of `B.project`: ONLY every non-retired site where the player owns the
-- base (b.owner == C.player), the site is secured or has a team en route
-- (b.owner == "Vacant" with b.vacantUntil), or a takeover is in progress
-- (b.tasks or w.claim on that site). These sites are visible by nature and
-- are never filtered by S.known. Rival sites that are merely known are NOT
-- listed: they stay on Map/Operations. An unknown site is therefore never
-- returned. `summary.total` counts only this player scope.
--
-- Summary:
--   held        number of rows owned by C.player
--   secured     number of rows with statusKey == "staff_needed"
--   enRoute     number of rows with statusKey == "staff_en_route"
--   total       #rows (player scope only: owned, secured/en route, takeovers)
--   gross, wages, net, fees, next, wage, signing   copied from M.budget(w)
--   reserveCount                                   budget.reserves (a head count
--                                                  of idle recruits, NOT money)
--   funds       w.families[C.player].funds (crew reserves money)
local B={}

local STATUS={
    under_raid={key="under_raid",label="Under raid",priority=1,tone="red"},
    raid_due={key="raid_due",label="Raid due",priority=2,tone="red"},
    objectives={key="objectives",label="Objectives",priority=3,tone="gold"},
    claim_pending={key="claim_pending",label="Claim pending",priority=3,tone="lilac"},
    staff_needed={key="staff_needed",label="Staff needed",priority=4,tone="gold"},
    staff_en_route={key="staff_en_route",label="Staff en route",priority=5,tone="blue"},
    vacant={key="vacant",label="Vacant",priority=6,tone="gold"},
    home={key="home",label="Home",priority=7,tone="mint"},
    operating={key="operating",label="Operating",priority=8,tone="mint"},
}

-- First match wins. Raids and scheduled raids outrank every other state.
local function statusKey(w,C,i)
    if type(w)~="table" or type(w.bases)~="table" then return nil end
    local b=w.bases[i]
    if type(b)~="table" then return nil end
    if w.war and w.war.site==i then return "under_raid" end
    if w.plan and w.plan.site==i then return "raid_due" end
    local claim=w.claim and w.claim.site==i and w.claim
    if b.tasks or (claim and claim.tasks) then return "objectives" end
    if claim then return "claim_pending" end
    if b.owner=="Vacant" and b.vacantUntil~=nil then
        if b.staffDue~=nil then return "staff_en_route" end
        return "staff_needed"
    end
    local owned=b.owner==C.player
    if owned and b.head and b.head.due then return "vacant" end
    if owned and w.hq==i then return "home" end
    return "operating"
end

function B.status(w,S,C,i)
    local key=statusKey(w,C,i)
    if not key then return nil end
    return table.clone(STATUS[key])
end

local function displayName(S,p)
    local name=S.displayName and S.displayName(p)
    return name or p.name
end

-- `budget` is computed by the caller: once for B.base, once for B.project.
local function build(w,S,C,Fronts,i,opts,budget)
    local site=C.sites[i]
    local b=w.bases[i]
    local key=statusKey(w,C,i)
    local st=STATUS[key]
    local owned=b.owner==C.player
    local secured=b.owner=="Vacant" and b.vacantUntil~=nil and b.staffDue==nil
    local travelling=b.owner=="Vacant" and b.vacantUntil~=nil and b.staffDue~=nil
    local home=w.hq==i
    local baseRate=site.rate
    local protected=owned and S.crew.protected(w,i)==true
    -- Only an owned site has acquired income. Secured, en route and claim
    -- rows report rate=0 and keep the catalogue value in baseRate.
    local rate=if owned then S.crew.rate(w,i) else 0
    local incomeBonus=if owned then rate-baseRate else 0
    local defense=0
    if owned then defense=S.crew.defense(w,i)+S.crew.personal(w,b.head,true) end
    local stock=0
    local fronts=w.fronts
    if type(fronts)=="table" and type(fronts.stock)=="table" then
        local amount=fronts.stock[i]
        if amount~=nil then stock=amount end
    end
    local stockCap=Fronts.baseCap(site)
    -- Missing or malformed staff lists read as empty, like S.crew.budget.
    local staff=if type(b.staff)=="table" then b.staff else {}

    local head=b.head
    local role=nil
    if owned and type(head)=="table" then
        if head.originCrew and not head.fallen then
            role="Manager"
        elseif not head.originCrew and not head.due and not head.fallen then
            role="Foreman"
        end
    end
    local outlook=opts.outlook
    local manager
    if role then
        local isManager=role=="Manager"
        local progress=if isManager then head.trustProgress else nil
        manager={
            role=role,
            name=displayName(S,head),
            trait=head.trait,
            outlook=if outlook and head.trait then outlook[head.trait] else nil,
            trust=if isManager then head.trust else nil,
            trustMax=5,
            trustProgress=if isManager then progress else nil,
            -- Same number of paid cycles as Team.view shows for the next tier.
            trustNext=if isManager then math.ceil((4-(progress or 0))/(if home then 2 else 1)) else nil,
            wage=if isManager then budget.wage else 0,
            income=incomeBonus,
            defense=defense,
        }
    else
        manager={
            role=if owned then "Vacant" else "None",
            name=nil,trait=nil,outlook=nil,trust=nil,trustMax=nil,trustProgress=nil,trustNext=nil,
            wage=0,income=0,defense=0,
        }
    end

    -- Named hires posted at an owned base. A local foreman is not staff and
    -- never appears here. Posted recruits earn their wage but no bonus.
    local posted={}
    if owned and not b.staffDue then
        for _,p in ipairs(staff) do
            table.insert(posted,{uid=p.uid,name=displayName(S,p),trait=p.trait,wage=budget.wage,income=0,defense=0})
        end
    end

    -- The paid team is still travelling: not owned yet, no income or defense.
    local enRouteStaff={}
    local etaSeconds,etaMinutes
    if travelling then
        for k,p in ipairs(staff) do
            table.insert(enRouteStaff,{
                uid=p.uid,name=displayName(S,p),trait=p.trait,trust=p.trust,wage=budget.wage,
                first=k==1,futureRole=if k==1 then "Manager" else "Staff",
            })
        end
        etaSeconds=math.max(0,b.staffDue-(w.world or 0))
        etaMinutes=math.ceil(etaSeconds/60)
    end

    local vacancy=nil
    if key=="staff_needed" then
        local family=type(w.families)=="table" and w.families[C.player] or nil
        vacancy={
            need=S.crew.staffNeed(i),
            each=S.crew.deployEach(i),
            total=S.crew.deployCost(w,i),
            available=#S.crew.reserves(w),
            funds=if type(family)=="table" and family.funds then family.funds else 0,
        }
    end

    local homeBlock=if owned then S.crew.homeBlock(w,i) else nil
    local homeWait=S.crew.homeWait(w)

    local actions={}
    table.insert(actions,{id="gps",label="GPS site"})
    table.insert(actions,{id="history",label="Site history"})
    if owned then
        table.insert(actions,{id="manage",label="Assign Crew"})
        if i~=w.hq and homeBlock==nil then
            table.insert(actions,{id="home",label=if w.hq then "Move Home here" else "Set as Home"})
        end
    end
    if key=="staff_needed" then
        table.insert(actions,{id="send_staff",label="Send staff"})
    end

    return {
        id=i,
        name=site.label,
        storefront=site.storefront,
        distance=if opts.distance then opts.distance(i) else nil,
        status=st.label,
        statusKey=key,
        priority=st.priority,
        tone=st.tone,
        owned=owned,
        secured=secured,
        enRoute=travelling,
        home=home,
        protected=protected,
        baseRate=baseRate,
        rate=rate,
        incomeBonus=incomeBonus,
        defense=defense,
        stock=stock,
        stockCap=stockCap,
        manager=manager,
        posted=posted,
        enRouteStaff=enRouteStaff,
        etaSeconds=etaSeconds,
        etaMinutes=etaMinutes,
        vacancy=vacancy,
        homeBlock=homeBlock,
        homeWait=homeWait,
        actions=actions,
    }
end

function B.base(w,S,C,Fronts,i,opts)
    if type(w)~="table" or type(w.bases)~="table" or type(C.sites[i])~="table" then return nil end
    if type(w.bases[i])~="table" then return nil end
    local budget=S.crew.budget(w)
    return build(w,S,C,Fronts,i,opts or {},budget)
end

function B.project(w,S,C,Fronts,opts)
    opts=opts or {}
    -- One payroll evaluation for the whole projection, reused by every row.
    local budget=S.crew.budget(w)
    local rows={}
    local held,secured,enRoute=0,0,0
    for i,site in ipairs(C.sites) do
        if not site.retired then
            local b=w.bases[i]
            if type(b)=="table" then
                local owned=b.owner==C.player
                local waiting=b.owner=="Vacant" and b.vacantUntil~=nil
                -- Truthiness matches statusKey: a false tasks value is not a
                -- takeover in progress.
                local taking=b.tasks or (w.claim~=nil and w.claim.site==i)
                -- Player scope only: owned, secured/en route and takeovers.
                -- Rival sites that are merely known stay on Map/Operations.
                if owned or waiting or taking then
                    local row=build(w,S,C,Fronts,i,opts,budget)
                    table.insert(rows,row)
                    if owned then held+=1 end
                    if row.statusKey=="staff_needed" then secured+=1
                    elseif row.statusKey=="staff_en_route" then enRoute+=1 end
                end
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.rate~=b.rate then return a.rate>b.rate end
        if a.name~=b.name then return a.name<b.name end
        return a.id<b.id
    end)
    local family=type(w.families)=="table" and w.families[C.player] or nil
    local summary={
        held=held,
        secured=secured,
        enRoute=enRoute,
        total=#rows,
        gross=budget.gross,
        wages=budget.wages,
        net=budget.net,
        fees=budget.fees,
        next=budget.next,
        reserveCount=budget.reserves,
        wage=budget.wage,
        signing=budget.signing,
        funds=if type(family)=="table" and family.funds then family.funds else 0,
    }
    return {summary=summary,rows=rows,count=#rows}
end

return B
