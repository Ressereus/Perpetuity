-- Crew uses a segmented picker. Selecting a person or a site opens the
-- same staffing comparison, with the selected property kept by identity.
local tabs={"Recruit","Roster","Assignments","Name","Funds"}
local tabX={41,162,273,446,548,649}
local function signed(n,cash)
    return (if n<0 then "-" elseif n>0 then "+" else "")..(if cash then "$" else "")..math.abs(n)
end
local function dollars(n)
    return (if n<0 then "-$" else "$")..math.abs(n)
end
local red,amber,blue={1,.41,.38},{1,.77,.32},{.086,.427,.859}
local fill,track={.105,.111,.14},{.15,.16,.193}
local function friendly(s)
    if s and s:match("^%u+$") then return s:sub(1,1)..s:sub(2):lower() end
    return s
end
return function(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs,locator,funds)
    local sm,base,bold=face(20),face(23),face(22,true)
    local function title(s,x,y,span)
        local f=face(39,true)
        if width(s,f)>span then f=face(32,true) end
        if width(s,f)>span then f=face(28,true) end
        label(s,x,y,span,white,f)
    end
    local function tone(s)
        if s=="Under raid" or s=="Raid due" then return red end
        if s=="Home" or s=="MANAGER" or s=="Manager" then return mint end
        if s=="Vacant" or s=="BUSY" then return amber end
        if s=="Foreman" or s=="Staff" then return lilac end
        if s=="BODYGUARD" or s=="RESERVE" then return pink end
        return muted
    end
    local function group(y,h)
        rect(720,y,676,h,fill,19)
    end
    local function ruleAt(y) line(741,y,1376,y,rule) end
    local function field(y,key,val,c,weight)
        label(key,741,y,176,muted,sm)
        local f=if weight then bold else base
        label(val,917,y-1,459,c or white,if width(val,f)>459 then sm else f,1)
    end
    local function trust(y,n,info)
        label("Trust",741,y,92,muted,sm)
        for j=1,5 do rect(834+(j-1)*30,y+8,25,7,if j<=n then pink else rule,4) end
        label(n.." / 5",999,y,76,white,bold)
        label(info,1077,y,299,lilac,sm,1)
    end
    if a.manage or a.posting then
        label(if a.operation then "Assign Crew" elseif a.manage then "Assignments" else "Roster",48,133,592,pink,sm)
        label(a.manage or a.title,48,160,595,white,face(28,true))
    else
        rect(40,132,610,59,track,17)
        for k,s in ipairs(tabs) do
            local x=tabX[k]
            local active=k==a.tab
            local w=tabX[k+1]-x
            if active then rect(x+3,136,w-6,51,if a.cursor then blue else {.265,.277,.321},14)
            elseif k>1 and k-1~=a.tab then line(x,150,x,174,rule) end
            label(s,x,150,w,if active then white else lilac,face(20,true),.5)
        end
    end
    if a.cash then return funds.draw(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs) end
    if a.tab==4 then
        label("Current name",52,230,558,muted,sm)
        title(a.name,52,266,583)
    elseif a.n==0 then
        label(if a.operation then "No available members" else "No entries",52,240,550,muted,base)
    else
        local sites=a.tab==3 or a.posting
        if sites and not a.manage then
            label("Operation",62,209,255,muted,sm)
            label("In charge",349,209,185,muted,sm)
            label("Income",541,209,92,muted,sm,1)
        else
            label(if a.manage then "Available crew" elseif a.tab==1 then "Candidate" else "Name",62,209,340,muted,sm)
            label(if a.manage or a.tab==1 then "Trait" else "Role",418,209,119,muted,sm,1)
            if a.manage or a.tab==2 then label(if a.manage then "Income" else "Net",541,209,92,muted,sm,1) end
        end
    end
    local c=a.compare
    if not a.foreman then
        label(if c then "Staffing change" elseif a.localSite then "Site staff" elseif a.after then "Recruit" else a.name,722,132,430,mint,bold)
        label(a.count.." hired",1148,134,243,muted,sm,1)
        title(if c then c.site else a.title,721,165,670)
    end
    if c then
        local b,p=c.before,c.after
        local function side(x,caption,d,color)
            label(caption,x,224,292,color,face(20,true))
            paragraph(d.name,x,253,292,white,face(24,true),26,2)
        end
        side(724,"Current",b,muted)
        line(1025,261,1045,261,pink,2)
        line(1038,254,1045,261,pink,2) line(1038,268,1045,261,pink,2)
        side(1070,"Proposed",p,pink)
        group(320,215)
        local function metric(y,key,now,proposed,d,unit)
            label(key,741,y,148,muted,sm)
            label(now,891,y,151,lilac,sm,1)
            label(proposed,1049,y,168,white,bold,1)
            if d~=nil then
                label(if d==0 then "Even" else signed(d,unit),1225,y,151,
                    if d==0 then muted elseif d>0 then mint else red,bold,1)
            end
        end
        label("Current",891,332,151,muted,face(18,true),1)
        label("Proposed",1049,332,168,pink,face(18,true),1)
        label("Change",1225,332,151,muted,face(18,true),1)
        metric(364,"Trait",b.trait or "None",p.trait or "None")
        metric(399,"Trust",if b.trust then b.trust.." / 5" else "N/A",if p.trust then p.trust.." / 5" else "N/A")
        ruleAt(433)
        metric(446,"Per cycle","$"..b.income,"$"..p.income,p.income-b.income,true)
        if c.protected then metric(484,"Defense","Protected","Protected")
        else metric(484,"Defense",signed(b.defense),signed(p.defense),p.defense-b.defense) end
        paragraph(c.note,724,553,663,white,base,27,2)
        if c.from then
            label(c.from,724,618,669,lilac,bold)
            label(signed(c.money,true).." per cycle    "..(if c.points then signed(c.points).." defense" else "Protected"),724,650,668,muted,sm)
        else paragraph("Each level of Trust adds $1 per cycle and one defense point.",724,618,660,muted,sm,25,2) end
    elseif a.localSite then
        label(if a.crewStaff then "Site staff" else "Foreman",724,220,310,lilac,bold)
        label(if a.crewStaff then "Paid recruit" else "No wages or crew slot",1038,220,352,mint,sm,1)
        group(268,151)
        field(283,"Operation",a.localSite,white,true)
        ruleAt(318)
        field(331,"Trait",a.trait or "Unknown")
        if a.crewStaff then
            field(376,"Role","Posted with the manager")
            label("Part of the site team",724,452,668,white,face(26,true))
            paragraph("This recruit left the reserve with the manager, earns wages and returns to reserve if the site is lost.",724,493,658,lilac,base,29,3)
        else
            field(376,"Defense",signed(a.defense).." points")
            label("Included with the site",724,452,668,white,face(26,true))
            paragraph("This foreman stays at the operation. Assign a hired manager to take over and earn Trust.",724,493,658,lilac,base,29,3)
            label("Bodyguard duty",724,604,661,pink,bold)
            paragraph("Choose a hired member in reserve to travel with you.",724,640,666,lilac,sm,25,2)
        end
    elseif a.foreman then
        -- Every owned site belongs on the locator, even below the scroll fold.
        -- Draw the selected site last so nearby operations cannot obscure it.
        local project=locator(1054,132,342,304,.75)
        for _,id in ipairs(a.owned) do
            if id==a.site then continue end
            local x,y=project(a.sites[id])
            dot(x,y,4.2,night) dot(x,y,3.1,mint)
        end
        local x,y=project(a.sites[a.site])
        rect(x-16,y-16,32,32,pink,16,.24)
        dot(x,y,10,night) dot(x,y,8.5,white) dot(x,y,6,blue)
        local status=if a.status=="Operating" then mint else tone(a.status)
        dot(731,150,5,status)
        label(a.status,746,137,138,status,bold)
        label(a.count.." hired",884,138,150,muted,face(18),1)
        local f=if width(a.title,face(32,true))>525 then face(28,true) else face(32,true)
        local after=paragraph(a.title,722,176,317,white,f,35,2)
        label(a.distance and a.distance.." away",724,after+5,296,lilac,sm)
        local money=dollars(a.income)
        label(money,722,304,300,mint,face(37,true))
        label("per 10 min",733+width(money,face(37,true)),318,160,muted,sm)
        line(724,365,1024,365,rule)
        dot(732,401,8,white) dot(732,401,5.5,blue)
        label("Selected",750,389,117,white,sm)
        dot(878,401,4,mint)
        label("Other sites",891,389,150,lilac,sm)

        group(452,134)
        label(a.position,741,466,165,tone(a.position),bold)
        label(if a.position=="Vacant" then "No one assigned" else a.foreman,910,464,465,white,
            if width(a.foreman,face(24,true))>465 then sm else face(24,true),1)
        ruleAt(500)
        if a.managerTrust then trust(511,a.managerTrust,a.managerTrait or "")
        else field(511,"Trait",a.managerTrait or "Unassigned") end
        field(549,"Defense",if a.held then "Protected" else signed(a.defense).." points",if a.held then mint else white,true)
        local hint=if a.manage then "Moving Home shifts protection and locks it for 24 in-game hours."
            elseif a.position=="Foreman" then "Foremen cost no wages. A hired manager can build Trust."
            elseif a.position=="Manager" then "Recall this manager to return them to reserve."
            elseif a.inReserve>0 then "Assign someone from reserve to fill this post."
            else "Recruit someone or recall a manager to fill this post."
        if not a.msg then paragraph(hint,724,599,668,lilac,sm,24,2) end
        local home=if a.msg then 606 else 664
        line(723,home-15,1393,home-15,rule)
        label("Home",724,home,109,white,face(24,true))
        label(a.home or "Not set",835,home+1,558,if a.home then mint else muted,bold,1)
        local lock=if a.wait then "Can move in "..a.wait elseif a.held then "Choose another operation to move Home."
            elseif a.block then a.block elseif a.home then "Available to move here" else "Available to set here"
        label(lock,724,home+36,668,if a.wait or a.block and not a.held then amber else pink,bold)
        if not a.msg then label("Safe from raids. Managers build Trust twice as fast.",724,home+72,669,muted,sm) end
    elseif a.after then
        local b,f=a.budget,a.after
        label(a.source,724,220,333,muted,base)
        label(a.trait.."   /   Trust "..a.trust.." of 5",1060,220,333,pink,bold,1)
        group(263,104)
        field(277,"As manager",signed(a.income,true).." per cycle     "..signed(a.defense).." defense",mint,true)
        ruleAt(314)
        field(328,"As bodyguard",a.perk,white,true)
        label("Signing fee",725,390,220,muted,sm)
        label("$"..b.signing,725,417,260,white,face(32,true))
        line(1027,394,1027,448,rule)
        label("Wages per cycle",1060,390,300,muted,sm)
        label("$"..b.wage,1060,417,275,white,face(32,true))
        group(475,176)
        local function balance(y,text,now,after,total)
            local fnt=if total then bold else sm
            label(text,741,y,337,if total then white else muted,fnt)
            label(now,1063,y,118,muted,fnt,1)
            label(after,1187,y,187,if total then (if f.next<0 then red else mint) else white,fnt,1)
        end
        balance(487,"Operations","Now","With hire")
        balance(525,"Net per 10-minute cycle",dollars(b.net),dollars(f.net))
        balance(563,"Signing fees due",dollars(b.fees),dollars(f.fees))
        ruleAt(595)
        balance(610,"First cycle after fees",dollars(b.next),dollars(f.next),true)
    elseif a.trust then
        local role=if a.guardChoice or a.deployed then "Bodyguard" elseif a.managing then "Manager" else "Reserve"
        label(role,724,218,300,if a.managing then mint else pink,bold)
        label(a.trait,1030,218,361,lilac,bold,1)
        local last=paragraph(a.hint,724,256,666,lilac,sm,25,3)
        local progress=if a.trust==5 then "Maximum" elseif a.guardChoice or a.deployed then "+1 per job nearby"
            elseif not a.managing then "Duty or contracts" else "Next in "..a.cycles..(if a.cycles==1 then " cycle" else " cycles")
        local y=last+18
        group(y,if a.guardChoice then 182 else 143)
        trust(y+15,a.trust,progress)
        ruleAt(y+49)
        field(y+62,"Guard perk",a.perk,white,true)
        if a.guardChoice then
            field(y+101,"Armor",a.armor.." points",mint,true)
            field(y+139,"Accuracy",(a.aim or 60).." / 100",pink,true)
            paragraph("Each Trust level adds 10 armor points on the next call.",724,y+199,664,muted,sm,26,2)
        elseif a.budget then
            local b=a.budget
            local value=(if a.managing then a.income else 0)-b.wage
            field(y+103,"Net contribution",signed(value,true).." per cycle",if value>0 then mint elseif value<0 then red else white,true)
            y+=165
            label("Crew income",725,y,341,white,face(24,true))
            label("Per 10-minute cycle",1050,y+3,339,muted,sm,1)
            local reserves=if a.active and b.reserves>0 then (b.reserves-1).." in reserve + 1 guard" else b.reserves.." in reserve"
            label("Operations",725,y+44,181,muted,sm)
            label(dollars(b.gross),1177,y+44,210,white,bold,1)
            label("Wages",725,y+80,110,muted,sm)
            label(reserves,850,y+80,365,lilac,sm)
            label(signed(-b.wages,true),1214,y+80,173,white,bold,1)
            line(724,y+115,1390,y+115,rule)
            label("Net",725,y+133,162,white,bold)
            label(dollars(b.net),1105,y+125,282,if b.net>0 then mint elseif b.net<0 then red else white,face(32,true),1)
            if not a.msg then
                label("Fees due    $"..b.fees,725,y+178,325,muted,sm)
                label("After fees    "..dollars(b.next),1050,y+178,337,white,sm,1)
            end
        else
            field(y+103,"Manager",signed(a.income,true).." per cycle    "..signed(a.defense).." defense")
        end
    else
        paragraph(a.hint,725,249,655,lilac,base,31,6)
        if a.budget then
            local b=a.budget
            group(488,162)
            field(507,"Income","$"..b.gross.." per cycle",mint,true)
            field(555,"Signing fee","$"..b.signing.." once")
            field(602,"Wages","$"..b.wage.." per cycle")
            if b.fees>0 then label("Outstanding signing fees    $"..b.fees,725,670,665,white,sm) end
        end
    end
    if a.msg then
        rect(720,706,676,68,if a.confirm then {.1,.18,.29} else fill,15)
        paragraph(a.msg,739,716,640,if a.good then mint elseif a.confirm then white else amber,sm,24,2)
    elseif a.after then
        paragraph(a.hint,725,672,664,muted,sm,24,2)
    end
    rail(665,245,513,#a.rows,a.first,a.n)
    for n,r in ipairs(a.rows) do
        local y=241+(n-1)*75
        local sites=a.tab==3 or a.posting
        local selected=listRow(n,a.at-a.first+1,y,611,72,a.cursor)
        local primary=if selected then white else lilac
        if r.position then
            local status=if r.tag~=r.position then r.tag else nil
            local big=face(24,true)
            local wraps=width(r.label,big)>265
            if wraps and not status then
                paragraph(r.label,62,y+9,265,white,if width(r.label,big)>425 then bold else big,26,2)
            else
                label(r.label,62,y+(if status then 6 else 21),265,white,if wraps then face(20,true) else big)
                if status then label(status,62,y+39,256,tone(status),face(18,true)) end
            end
            line(334,y+13,334,y+59,rule)
            if r.position=="Vacant" then
                label("Vacant",349,y+24,195,amber,sm)
            else
                label(r.note,349,y+10,202,lilac,if width(r.note,sm)>202 then face(18) else sm)
                label(r.position,349,y+39,202,tone(r.position),face(17,true))
            end
            label("$"..r.rate,553,y+23,80,mint,bold,1)
            continue
        end
        local right=if sites or a.tab==2 then 537 else 633
        local titleSpan=if r.tag then right-197 else 559
        local f=if width(r.label,face(22,true))>titleSpan then face(20,true) else face(22,true)
        label(r.label,62,y+9,titleSpan,white,f)
        label(friendly(r.tag),right-129,y+10,129,tone(r.tag),sm,1)
        label(r.detail or r.note,62,y+39,if r.flow then 391 else 541,if selected then primary else muted,sm)
        if r.rate then label("$"..r.rate,544,y+9,89,mint,bold,1)
        elseif r.flow then label(signed(r.flow,true),542,y+9,91,if r.flow>0 then mint else primary,bold,1)
        elseif r.tag=="Foreman" then label("$0",542,y+9,91,muted,sm,1) end
    end
end
