-- All open screens share a 1440 x 900 design area centered in the live viewport.
-- Rendering is read-only. Only the game tick talks to native game functions.
local Display={}
local white,body,muted={.985,.987,1},{.862,.878,.91},{.659,.685,.737}
local ink,panel,tile,rule={.058,.063,.08},{.105,.111,.139},{.166,.179,.216},{.216,.23,.26}
local mint,gold,red={.30,.87,.70},{1,.76,.285},{1,.409,.383}
local focusBlue={.086,.427,.859}
local pink,lilac={.34,.692,1},{.763,.79,.864}
local night,slate,highlight,hairline=ink,panel,tile,rule
local signalColor={War=red,Planned=red,Takeover=mint,Down=gold,Objectives={1,.57,.24},Contract=gold,Pinned={.32,.87,1},Intel={.91,.89,.79}}
local officerPerk={Cautious="Spots threats from farther away",Hotheaded="Spots threats sooner",
    Loyal="Stronger on defense",Bold="Stronger in turf wars",Resourceful="Brings in extra family funds"}
local questioning={Cautious="More open to a way out",Hotheaded="Resists demands from you",
    Loyal="Less likely to give up a tip",Bold="Harder to intimidate",Resourceful="Often spots a bluff"}
local scarlet={.84,.15,.23}
local symbolPrefix={Cross="",Circle="",["A/Cross"]="A/",["B/Circle"]="B/"}
local colors={Crew=mint,S4S={1,.46,.73},M7={.99,.62,.26},Kingfishers={.27,.77,1},
    FinalChapter={.74,.60,1},Kolt={.93,.87,.37},Polilla={.26,.85,.86},PTT={.64,.86,.33},
    Guardia={.54,.62,1},Independent={.87,.86,.84},Vacant={.45,.52,.59}}
-- Preserve family colors in mixed sentences, including both sides of disputes.
local names={}
function Display.useGroups(groups)
    table.clear(names) names.s4s=colors.S4S
    for id,g in pairs(groups) do
        if id~="Vacant" and colors[id] then names[g.label:lower()]=colors[id] end
    end
end
local function mentions(s)
    local lower=s:lower()
    local hits
    for name,color in pairs(names) do
        local at=1
        while true do
            local a,b=lower:find(name,at,true)
            if not a then break end
            at=b+1
            if (a==1 or not lower:sub(a-1,a-1):match("%w")) and not lower:sub(at,at):match("%w") then
                hits=hits or {}
                table.insert(hits,{a,b,color})
            end
        end
    end
    if hits and #hits>1 then table.sort(hits,function(a,b) return a[1]<b[1] end) end
    return hits
end
local tabs={[1]="Contracts",[3]="Crew",[4]="Map",[5]="People",[6]="News",[7]="Options",[8]="Fronts",[9]="Living",[10]="Tests",[11]="Bases"}
local categories={"All","Gang members","Civilians","Animals","Dead","Rivals"}
local categoryWidths={65,161,109,107,81,122}
Display.order={1,3,11,4,5,6,8,9,10,7}
Display.tabCount=#Display.order
Display.noticeCount=4
local portrait={}
do
    local spans="__CONTACT_SPANS__"
    local x,y=0,0
    for i=1,#spans,4 do
        local n,r,g,b=string.byte(spans,i,i+3)
        local stop=x+n-35
        table.insert(portrait,{x,y,stop,(r-35)/85,(g-35)/85,(b-35)/85})
        x=stop
        if x==80 then x=0 y+=1 end
    end
    assert(x==0 and y==80,"Portrait data incomplete")
end
local sites=components.siteView
local shore,landColor,coastline,landBands=sites.shore,sites.land,sites.coastline,sites.bands
local fontCache={}
local function font(ui,px,bold)
    if not ui.load_font then return nil end
    local key=if bold==2 then 1000+px elseif bold then -px else px
    if fontCache[key]==nil then
        local file=if bold==2 then "BarlowCondensed-Bold.ttf" elseif bold then "Inter-SemiBold.ttf" else "Inter-Regular.ttf"
        local ok,id=pcall(ui.load_font,"InPerpetuityFonts/"..file,px)
        fontCache[key]=if ok and id then id else false
    end
    local id=fontCache[key]
    if id and ui.measure_text("M",id)>0 then return id end
    return nil
end

function Display.draw(ui,v,angle)
    if not v.open and not v.toast and not v.notices and not v.tags and not v.contact and not v.talk and not v.ask and not v.siteCard and not v.diagnostic then return end
    local sw,sh=ui.viewport_size()
    if sw<320 or sh<200 then return end
    local scale=math.min(sw*.90/1440,sh*.845/900)
    local left,top=(sw-1440*scale)/2,(sh-900*scale)/2
    local alpha=if v.open or v.talk then 1 else v.opacity or 1
    local function rect(x,y,w,h,c,r,a)
        ui.draw_rect(left+x*scale,top+y*scale,w*scale,h*scale,c[1],c[2],c[3],(a or 1)*alpha,(r or 0)*scale)
    end
    local function dot(x,y,r,c) rect(x-r,y-r,r*2,r*2,c,r) end
    local function line(x,y,u,z,c,thick)
        ui.draw_line(left+x*scale,top+y*scale,left+u*scale,top+z*scale,c[1],c[2],c[3],alpha,math.max(1,(thick or 1)*scale))
    end
    -- Limit near-identical sizes across tabs. VISE has 32 custom font slots.
    local function face(n,bold)
        if bold==2 then
            n=if n<=24 then 23 elseif n<=27 then 26 elseif n<=30 then 29 elseif n<=34 then 31 elseif n<=40 then 37 else 43
        elseif bold then
            n=if n<20 then 18 elseif n<=21 then 20 elseif n<=23 then 22 elseif n<=26 then 24 elseif n<=30 then 28 elseif n<=36 then 32 elseif n<=40 then 37 else 42
        else
            n=if n<=19 then 18 elseif n<=21 then 20 elseif n<=24 then 23 else 26
        end
        return font(ui,math.clamp(math.floor(n*scale+.5),10,128),bold)
    end
    local small,normal,strong,big=face(23),face(26),face(28,true),face(39,true)
    local function heading(n) return face(n,true) end
    local function width(s,f) return ui.measure_text(s,f)/scale end
    local function fit(s,span,f)
        if width(s,f)<=span then return s end
        local function shorten(n)
            while n>0 and n<#s and math.floor(string.byte(s,n+1)/64)==2 do n-=1 end
            return s:sub(1,n).."..."
        end
        local lo,hi=0,#s
        while lo<hi do
            local n=math.ceil((lo+hi)/2)
            if width(shorten(n),f)<=span then lo=n else hi=n-1 end
        end
        return shorten(lo)
    end
    -- Small, texture-free silhouettes sized for the radar key, headers and alerts.
    local function badge(kind,x,y,r,owner)
        local c=signalColor[kind] or owner or white
        local u=r/16
        dot(x,y,r+2,night)
        dot(x,y,r,if kind=="War" or kind=="Planned" then scarlet else c)
        if kind=="War" then
            for sign=-1,1,2 do
                local d=sign*u
                line(x-6*d,y+9*u,x+5*d,y-9*u,white,2.6*u)
                line(x+4*d,y-7*u,x+10*d,y-3*u,white,4*u)
                line(x+2*d,y-4*u,x+8*d,y,white,3*u)
            end
        elseif kind=="Planned" then
            rect(x-2*u,y-10*u,4*u,12*u,white,u)
            dot(x,y+7*u,2.4*u,white)
        elseif kind=="Intel" then
            dot(x,y-5*u,4.5*u,night)
            rect(x-8*u,y+u,16*u,7*u,night,3*u)
        elseif kind=="Takeover" then
            dot(x,y,13*u,night)
            line(x,y+u,x,y-6*u,c,2.5*u)
            line(x-u,y-u,x+5*u,y+3*u,c,2.5*u)
        elseif kind=="Objectives" then
            line(x,y-9*u,x,y+2*u,night,3*u)
            dot(x,y+8*u,2*u,night)
        elseif kind=="Down" then
            rect(x-6*u,y-10*u,2.6*u,20*u,night)
            rect(x-4*u,y-9*u,12*u,9*u,night)
        elseif kind=="Pinned" then
            dot(x,y-3*u,8*u,night)
            line(x-4*u,y+2*u,x+u,y+10*u,night,3*u)
            line(x+4*u,y+2*u,x-u,y+10*u,night,3*u)
            dot(x,y-3*u,3*u,c)
        elseif kind=="Contract" then
            rect(x-10*u,y-7*u,20*u,14*u,night,1)
            line(x-10*u,y-6*u,x,y+u,c,2*u) line(x,y+u,x+10*u,y-6*u,c,2*u)
        else
            rect(x-8*u,y-4*u,16*u,12*u,night)
            line(x-9*u,y-3*u,x+u,y-9*u,night,3*u) line(x-u,y-9*u,x+9*u,y-3*u,night,3*u)
            rect(x-5*u,y,10*u,8*u,c)
            rect(x-5*u,y+3*u,10*u,1.6*u,night)
        end
    end
    local onBlue=false
    local function label(s,x,y,w,c,f,align)
        if not s or s=="" then return end
        -- Keep family-colored names legible on white selections in both palettes.
        local hits=if c==ink or c==night then nil else mentions(s)
        s=fit(s,w,f)
        if align then x+=(w-width(s,f))*align end
        local function draw(a,b,tone)
            if b<a then return end
            local px=x+(if a==1 then 0 else width(s:sub(1,a-1),f))
            local r,g,bv=tone[1],tone[2],tone[3]
            if onBlue then
                if tone==white or tone==ink or tone==night then r,g,bv=1,1,1
                elseif tone==muted or tone==body or tone==lilac then r,g,bv=.87,.93,1
                else r,g,bv=.68+.32*r,.68+.32*g,.68+.32*bv end

            end
            ui.draw_text(math.floor(left+px*scale),math.floor(top+y*scale),s:sub(a,b),r,g,bv,alpha,f)
        end
        local start=1
        if hits then
            for _,h in ipairs(hits) do
                if h[1]>#s then break end
                draw(start,h[1]-1,c)
                draw(h[1],h[2],h[3])
                start=h[2]+1
            end
        end
        draw(start,#s,c)
    end
    local function paragraph(s,x,y,w,c,f,row,limit,align)
        local n,part=1,""
        local hits=mentions(s)
        if hits then
            for _,h in ipairs(hits) do
                s=s:sub(1,h[1]-1)..s:sub(h[1],h[2]):gsub(" ","\1")..s:sub(h[2]+1)
            end
        end
        for gap,word in s:gmatch("(%s*)(%S+)") do
            if hits then word=word:gsub("\1"," ") end
            local t=if part=="" then word else part..gap..word
            if n<limit and part~="" and width(t,f)>w then
                label(part,x,y,w,c,f,align)
                y+=row n+=1 part=word
            else part=t end
        end
        label(part,x,y,w,c,f,align)
        return y+row
    end
    local function attitude(d)
        if d=="Hates you" or d=="Dislikes you" or d=="Rival" then return red end
        if d=="Likes you" or d=="Respects you" then return mint end
        return body
    end
    -- The overlay font may lack PlayStation glyphs. Reserve the same space for either shape.
    local function keyWidth(key,f)
        local prefix=symbolPrefix[key]
        if prefix then return if prefix=="" then 24 else width(prefix,f)+27 end
        return width(key,f)
    end
    local function keyText(key,x,y,w,c,f,bg)
        local prefix=symbolPrefix[key]
        if not prefix then label(key,x,y,w,c,f,.5) return end
        local span=keyWidth(key,f)
        x+=(w-span)/2
        if prefix~="" then label(prefix,x,y,span-24,c,f) end
        x+=span-12 y+=12
        if key=="Cross" or key=="A/Cross" then
            line(x-8,y-8,x+8,y+8,c,3.5)
            line(x-8,y+8,x+8,y-8,c,3.5)
        else
            dot(x,y,11,c)
            dot(x,y,7.5,bg)
        end
    end
    if v.talk then
        local t=v.talk
        local tone=colors[t.owner] or mint
        local items=if t.sub then t.approaches else t.items
        -- Keep the camera and the subject visible. Both columns share one baseline.
        local y=734-45*#items
        local l,w=-left/scale,sw/scale
        for i=1,20 do rect(l,y-146+6*i,w,6,night,0,.042*i) end
        rect(l,y-20,w,(sh-top)/scale-y+20,night,0,.88)
        local function signed(n) return if n==0 then "0" else (if n>0 then "+" else "")..n end
        label(t.name,28,y-3,451,white,if width(t.name,big)>451 then strong else big)
        label(t.group,29,y+47,450,tone,face(24,true))
        label(t.rank.."  /  "..t.trait.."  /  "..(if t.down==false then "Wounded" else "Incapacitated"),29,y+81,461,body,face(20))
        local mood=if t.fear>=80 then "Terrified" elseif t.fear>=55 then "Shaken" else "Guarded"
        label("Fear  "..t.fear,28,y+137,127,gold,face(22,true))
        label(mood..(if t.cue then "  /  "..t.cue else ""),160,y+140,315,body,face(19),1)
        rect(29,y+175,446,6,hairline,3)
        rect(29,y+175,4.46*t.fear,6,gold,3)
        label("Willingness   "..(t.resolve or t.fear).." / 100",28,y+202,451,white,face(22,true))
        label("Trust   "..signed(t.trust or 0).."     /     Loyalty   "..signed(t.loyalty or 0),28,y+235,451,muted,face(20))
        if t.sub and questioning[t.trait] and (t.actor.identity.tier or (t.trait~="Hotheaded" and t.trait~="Resourceful")) then
            label(t.trait.."    /    "..questioning[t.trait],28,y+273,470,lilac,face(20))
        end
        if t.revealed and not t.sub then
            label(t.revealed,550,y,842,mint,face(22,true))
            paragraph(t.prompt,550,y+32,842,white,face(20),23,3)
        else
            paragraph(t.prompt,550,y+4,842,white,normal,31,3)
        end
        for i,item in ipairs(items) do
            local y=y+109+45*(i-1)
            local active=i==(t.sub or t.row)
            local chance=not t.sub and t.chances[i]
            local note,style=nil,muted
            if chance then
                local why=chance.reason
                if not why then note=chance.odds.."% chance" style=gold
                elseif why=="told" then note="Answered" style=mint
                elseif why=="wait" then note="Wait   "..chance.seconds.."s"
                elseif why=="unknown" then note="0%   /   No raid intel"
                elseif why=="noVacancy" then note="0%   /   No vacancies"
                elseif why=="vacant" then note="0%   /   No boss"
                elseif why=="noLead" then note="No new leads"
                elseif chance.required then
                    note="0%   /   "..(if why=="repeatAsk" then "Retry at " else "Need ")..chance.required.." fear"
                else note="0%   /   Refused" end
            elseif item.press and t.press then note="Already used" end
            if active then
                rect(526,y,888,41,focusBlue,10)
            elseif i>1 and i-1~=(t.sub or t.row) then line(550,y-2,1390,y-2,rule) end
            local title=if item.mercy and t.confirmMercy then "Confirm truce   /   Close contract without payment" elseif item.topic=="locate" then t.lookup or item[1] else item[1]
            onBlue=active
            label(title,550,y+7,if note then 542 else 840,if active then white else body,face(22,active))
            if note then label(note,1110,y+8,280,if active then white else style,face(20,true),1) end
            onBlue=false
        end
        local f=face(20)
        local back=if t.sub then "Back" else "Leave"
        if v.buttons then
            local parts={"D-pad    Move",v.buttons.accept,"Select",v.buttons.back,back}
            local gaps={48,15,48,15,0}
            local x=970
            for i,key in ipairs(parts) do x-=(keyWidth(key,f)+gaps[i])/2 end
            for i,key in ipairs(parts) do
                local w=keyWidth(key,f)
                keyText(key,x,858,w,white,f,night)
                x+=w+gaps[i]
            end
        else
            label("Arrows    Move         Enter    Select         Backspace    "..back,526,858,888,muted,f,.5)
        end
        return
    end
    -- Placement uses pixel coordinates so a crowded group stays readable at low resolutions.
    local function tagText(s,x,y,c,f)
        x=math.floor(x+.5) y=math.floor(y+.5)
        local d=math.max(1,math.floor(scale+.5))
        ui.draw_text(x-d,y-d,s,0,0,0,alpha*.72,f)
        ui.draw_text(x+d,y+d,s,0,0,0,alpha*.97,f)
        ui.draw_text(x,y,s,c[1],c[2],c[3],alpha,f)
    end
    -- Keep a name out of the alert column and the interaction controls.
    local occupied={}
    local function reserve(x,y,h)
        table.insert(occupied,{left=x-6,top=y-4,bottom=y+h+4})
    end
    local function nameplates(tags)
        -- Size and offset are screen-space controls. Keep the lens, line of
        -- sight, distance checks and subject coordinates independent.
        local size=(v.nameSize or 90)/100
        local lift=(v.nameHeight or 0)*scale
        local title=font(ui,math.max(10,math.floor(math.max(13,18*scale)*size+.5)),true)
        local caption=font(ui,math.max(10,math.floor(math.max(11,14*scale)*size+.5)),false)
        local row=math.max(12,math.ceil(math.max(16,21*scale)*size))
        local height=row*2+3
        local used={}
        local function free(x,y,r)
            if x-r<4 or x+r>sw-4 or y<4 or y+height>sh-4 then return false end
            for _,u in ipairs(used) do
                if math.abs(x-u.x)<r+u.half and math.abs(y-u.y)<height then return false end
            end
            return true
        end
        for _,t in ipairs(tags) do
            if not (t.x and t.y and t.x>0 and t.x<1 and t.y>0 and t.y<1) then continue end
            local name=t.name
            local info=(if t.job then "Target / " else "")..t.info
            local tone=if t.job then gold else colors[t.owner] or body
            local attitudeText=t.disposition
            local wa=ui.measure_text(name,title)
            local wb=ui.measure_text(info,caption)
            local wc=if attitudeText then ui.measure_text(attitudeText,caption)+math.ceil(14*scale*size) else 0
            local half=math.min((sw-16)/2,math.ceil(math.max(wa,wb+wc)/2)+6)
            local x,y=t.x*sw,t.y*sh-lift
            local origin=math.clamp(y-height-5,5,sh-height-5)
            local mid=math.clamp(x,half+5,sw-half-5)
            local px,py
            -- First try the same height beside a neighbor. Raise only as far as necessary.
            local step=(half+6)*(if mid<sw/2 then -1 else 1)
            for _,dir in ipairs({-1,1}) do
                for n=0,#used do
                    local a=origin+dir*n*height
                    if a<4 or a+height>sh-4 then break end
                    local limit=sw-4-half
                    for _,b in ipairs(occupied) do
                        if a+height>b.top and a<b.bottom then limit=math.min(limit,b.left-half) end
                    end
                    local anchor=math.min(mid,limit)
                    if free(anchor,a,half) then px=anchor
                    elseif anchor+step<=limit and free(anchor+step,a,half) then px=anchor+step
                    elseif anchor-step<=limit and free(anchor-step,a,half) then px=anchor-step end
                    if px then py=a break end
                end
                if px then break end
            end
            if not py then continue end
            table.insert(used,{x=px,y=py,half=half})
            if px~=mid or py~=origin then
                local tip=if py>origin then py-3 else py+height-3
                local edge=math.clamp(x,px-half+9,px+half-9)
                local dist=math.min(1,row/math.max(1,math.abs(y-tip),math.abs(x-edge)))
                ui.draw_line(edge,tip,edge+(x-edge)*dist,tip+(y-tip)*dist,tone[1],tone[2],tone[3],alpha*.76,1)
            end
            tagText(name,px-wa/2,py,if t.job then gold else white,title)
            tagText(info,px-(wb+wc)/2,py+row,tone,caption)
            if attitudeText then tagText(attitudeText,px+(wb+wc)/2-ui.measure_text(attitudeText,caption),py+row,attitude(attitudeText),caption) end
            if t.job and t.focus and x>15 and x<sw-15 and y>2 and y<sh-10 then
                for _,d in ipairs({-1,1}) do ui.draw_line(x+7*d*size,y,x,y+5*size,gold[1],gold[2],gold[3],alpha,2*size) end
            end
        end
    end
    if not v.open and v.contact then
        local p=v.contact
        local x,y=.86*sw,.953*sh
        local f=face(20,true)
        reserve(x-math.max(ui.measure_text(p.name,f),ui.measure_text(p.disposition or "",face(18))),y-24*scale,44*scale)
        tagText(p.name,x-ui.measure_text(p.name,f),y-24*scale,white,f)
        f=face(18)
        if p.disposition then tagText(p.disposition,x-ui.measure_text(p.disposition,f),y,attitude(p.disposition),f) end
    end
    local function alerts()
        if v.ask then
            local prompt="Question     "..v.ask.." or LT/L2 + D-pad Right"
            local f=face(21,true)
            local span=width(prompt,f)+36
            left=sw-(span+29)*scale
            top=sh-217*scale
            reserve(left,top,46*scale)
            rect(0,0,span,46,night,23,.82)
            label(prompt,0,11,span,white,f,.5)
        end
        local bottom=if v.contact or v.ask then 242 else 36
        if v.diagnostic then
            left=sw-477*scale
            top=sh-(bottom+120)*scale
            reserve(left-15*scale,top-10*scale,140*scale)
            rect(-15,-10,464,140,night,15,.91)
            for n,t in ipairs(v.diagnostic) do
                label(t,0,(n-1)*24,433,if n==1 then mint else body,face(if n==1 then 21 else 18,n==1))
            end
            bottom+=162
        elseif v.siteCard then
            left=sw-407*scale
            local height=if v.siteCard.frontStats then 171 elseif v.siteCard.attackers or v.siteCard.breakdown then 145 else 119
            local lift=(v.siteCard.lift or 0)*scale
            top=sh-(bottom+height)*scale-lift
            reserve(left,top,height*scale)
            sites.draw(v.siteCard,face,width,rect,dot,line,label,content.emblems,colors,night,white,body,mint,red,gold)
            bottom+=height+9+(v.siteCard.lift or 0)
        end
        local notices=v.notices or (v.toast and {v.toast})
        if not notices then return end
        Notices.draw(notices,Display.noticeCount,bottom,face,width,rect,line,label,paragraph,badge,
            function(w,offset,h,opacity,dx)
                left=sw-(w+29-dx)*scale
                top=sh-offset*scale
                alpha=opacity
                reserve(left,top,h*scale)
            end)
        alpha=1
    end
    if not v.open then
        alpha=1
        alerts()
        alpha=v.opacity or 1
        if v.tags then nameplates(v.tags) end
        return
    end
    ui.draw_rect(0,0,sw,sh,.008,.012,.028,.52,0)
    local section=heading(29)
    local function headingFit(text,x,y,span,fg,size,align)
        local f=heading(size)
        if width(text,f)>span then f=heading(math.max(17,math.floor(size*span/width(text,f)))) end
        label(text,x,y,span,fg,f,align)
    end
    rect(-1,-1,1442,892,rule,32,.78)
    rect(0,0,1440,890,night,31)
    content.brand(rect,dot,line,night,white)
    local split=if v.naming or v.atlas then nil elseif v.inbox then 490 elseif v.settings then 812 elseif v.inspect then 848
        elseif v.tree then nil else 682
    if split then
        rect(1,108,split-1,681,panel,0,.66)
        line(split,108,split,789,rule)
    end
    line(34,106,1406,106,rule)
    line(34,790,1406,790,rule)
    local prev,nextTab=(if v.buttons then v.buttons.tabs else "A / E"):match("(%w+)%s*/%s*(%w+)")
    local function shoulder(x,s)
        if not s then return end
        rect(x,35,37,35,tile,10)
        label(s,x,42,37,body,face(18,true),.5)
    end
    shoulder(216,prev) shoulder(1144,nextTab)
    content.navigation(v,tabs,rect,dot,line,label,face,night,muted,white,focusBlue,pink,rule,Display.order)
    if v.alert then
        
        paragraph(v.alert,1200,14,230,red,face(20),23,3)
    elseif v.conflict then
        local e=v.conflict
        local c=signalColor[e.kind]
        local hot=e.kind=="War"
        line(1194,20,1194,86,rule)
        badge(e.kind,1222,27,16)
        headingFit(if hot then "Turf war" else "Raid tip",1245,15,96,c,22)
        if hot then label(e.time,1359,17,67,white,face(22,true),1) end
        local lines=width(e.place,face(20,true))>218
        if hot then paragraph(e.place,1212,if lines then 49 else 56,218,white,face(20,true),23,2)
        else
            label(e.short,1337,18,96,white,face(18),1)
            paragraph(e.place,1212,if lines then 40 else 46,218,white,if lines then face(18,true) else face(20,true),20,2)
            label(e.time,1212,if lines then 81 else 72,218,body,face(19))
        end
    elseif v.crewLabel then
        label(v.crewLabel,1194,22,210,mint,face(24,true),1)
        label(v.held..(if v.held==1 then " operation" else " operations"),1194,57,210,muted,face(19),1)
    end
    local pad=v.buttons
    local find=v.people and v.find
    local confirm=if pad then pad.accept else "Enter"
    local back=if pad then pad.back elseif v.naming then "Esc" else "Backspace"
    local function keycap(x,key,verb,w,primary)
        local button=pad and (key==confirm or key==back)
        local f=face(20,true)
        local dpad=pad and (key=="Up" or key=="Down" or key=="Left" or key=="Right" or key=="Left / Right" or key=="Up / Down" or key=="D-pad")
        local kw=if dpad then 38 else math.max(38,keyWidth(key,f)+(if button then 15 else 18))
        local span=w-kw-15
        local vf=face(if primary then 22 else 21,true)
        if width(verb,vf)>span then vf=face(18,true) end
        if primary then
            x+=math.max(0,span-width(verb,vf))
            rect(x-10,815,kw+math.min(span,width(verb,vf))+39,57,focusBlue,19)
        end
        rect(x,825,kw,37,if primary then white else body,if button then 19 else 9)
        if dpad then
            local function arm(name,a,b,w,h)
                rect(x+a,825+b,w,h,if key=="D-pad" or key:find(name,1,true) then night else {.71,.72,.77},1)
            end
            arm("Up",14,4,10,10) arm("Down",14,23,10,10)
            arm("Left",5,14,10,9) arm("Right",23,14,10,9)
            rect(x+14,839,10,9,if key=="D-pad" then night else {.71,.72,.77})
        else keyText(key,x,832,kw,night,f,white) end
        label(verb,x+kw+12,832,span,if primary then white else body,vf)
    end
    if v.inbox then
        if v.pane=="payment" then
            keycap(40,back,v.back,227)
            keycap(285,confirm,"Review payment",330)
            label(v.ledger,620,832,440,body,face(20),1)
            rect(1090,818,310,50,white,15)
            label(v.review,1096,827,298,ink,heading(26),.5)
        elseif v.pane=="review" then
            keycap(40,back,"Cancel",274)
            label(v.review.."    /    Check BuckMe before confirming",311,830,555,gold,face(21))
            keycap(875,if v.secondarySelected then "<" else confirm,v.paid,248,not v.secondarySelected)
            keycap(1141,if v.secondarySelected then confirm else ">",v.retry,259,v.secondarySelected)
        else
            keycap(40,back,v.back,227)
            if v.tabs then
                keycap(285,"Down","Inbox",255)
                keycap(570,confirm,"Open Contracts",321,true)
            else
                if v.pane~="text" and v.pane~="tools" then keycap(285,confirm,"Select",195) end
                if v.pane=="text" then
                    keycap(285,"Left","List",182)
                    keycap(490,"Up / Down",if v.scroll.last>0 then "Scroll" else "Move",274)
                    if v.primary then keycap(770,confirm,"Actions",212) end
                elseif v.pane=="actions" then
                    keycap(490,"Left","List",168)
                    keycap(678,"Up",if v.scroll.last>0 then "Letter" else "Tabs",254)
                elseif v.pane=="list" then keycap(490,"Right","Open contract",358)
                else keycap(490,"Up","List",271) end
            end
            label(v.ledger,950,if v.review or v.credit then 817 else 832,447,body,face(20),1)
            label(if v.review then "Down    "..v.review else v.credit,997,847,400,if v.review then gold else muted,face(19),1)
        end
    else
        keycap(40,back,v.back,258)
        if v.atlas then
            if v.tabs then keycap(316,"Down","Owners",260)
            elseif v.atlas.selectedSite then
                keycap(316,"Up / Down","Site",305)
                keycap(668,"Right","Owners",315)
            else
                keycap(316,"Up / Down","Owner",305)
                keycap(668,"Left","Sites",315)
            end
        elseif v.tree then
            if v.tree.focus then
                keycap(316,"Up / Down",v.nav,352)
                keycap(705,"Left","Sites",302)
            elseif v.tree.operation then
                keycap(311,"Up / Down",v.nav,310)
                if not v.tree.crew then keycap(646,"Left","Raid",200) end
                keycap(868,"Right","Officers",225)
            end
        elseif v.tabs then keycap(316,if pad then "D-pad" else "<  >","Change tab",410)
        elseif v.naming then
            if pad then keycap(316,"D-pad","Move",330) else keycap(316,"Backspace","Erase",330) end
        elseif v.team then
            if v.team.cash and v.team.cash.picking then
                if not v.team.cash.confirm then keycap(313,"Up / Down","Amount",316) end
            elseif v.team.cursor then keycap(313,"Down","Open",295)
            else keycap(313,"Up / Down","Move",295) end
            if not v.team.posting and not v.team.manage and not (v.team.cash and v.team.cash.picking) then keycap(626,"Left / Right","Section",389) end
        elseif v.inspect then
            if v.selectHit then keycap(316,"Up / Down","Choose hit",420)
            else
                keycap(316,"Left / Right","Rotate",364)
                keycap(713,"Up / Down","Zoom",334)
            end
        elseif v.nav then
            local across=v.editing or v.filterCursor or (find and find.col and find.enabled and not find.choices)
            keycap(316,if across then "Left / Right" elseif find and find.choices then "Up / Down" elseif pad then "D-pad" else "Up / Down",v.nav,478)
            if find and not v.filterCursor and not find.col and v.first==1 and v.selected==1 then
                keycap(792,"Up","Sort & filter",287)
            end
        elseif v.secondary then keycap(316,"<  >","Choose",390) end
        if v.tabs then
            keycap(1055,confirm,if v.atlas then "Choose owner" else "Open "..tabs[v.tab],345,true)
        elseif v.primary and v.secondary then
            keycap(856,if v.secondarySelected then "<" else confirm,v.primary,245,not v.secondarySelected)
            keycap(1123,if v.secondarySelected then confirm else ">",v.secondary,277,v.secondarySelected)
        elseif v.primary then
            keycap(1095,confirm,v.primary,305,true)
        elseif v.foot then label(v.foot,if v.earlier then 1000 else 866,831,if v.earlier then 400 else 534,muted,small,1) end
    end

    local function rail(x,y,h,n,start,total)
        if not total or total<=n then return end
        local thumb=math.max(28,h*n/total)
        rect(x-1,y+(h-thumb)*(start-1)/(total-n),5,thumb,muted,3,.65)
    end
    local function listRow(i,selected,y,w,h,inactive)
        local active=selected==i
        onBlue=active and not v.tabs and not inactive
        if active then
            rect(40,y,w,h,if onBlue then focusBlue else tile,13)
        elseif i+1~=selected then rect(59,y+h+2,w-33,1,muted,0,.22) end
        return active
    end
    local function pages(x,w,n)
        local unit=if v.ops then "sites" elseif v.people then (if n==1 then "person" else "people") else (if n==1 then "story" else "stories")
        label(if n==v.total then n.." "..unit else v.first.." - "..(v.first+n-1).." of "..v.total,x,147,w,muted,small,1)
    end
    local function locator(x,y,w,h,z)
        return sites.locator(rect,line,label,face,muted,x,y,w,h,z)
    end
    if v.order then return components.orders.draw(v.order,rect,line,dot,label,paragraph,face,headingFit,colors,locator,ink,white,muted,body,rule,mint,gold,red) end
    if v.legend then return content.mapKey(v.legend,rect,dot,line,label,face,colors,night,white,body,muted,rule,badge) end
    if v.atlas or v.ops then return components.atlas(v,rect,dot,line,label,face,heading,colors,landBands,coastline,shore,landColor,night,rule,white,muted,pink,badge,paragraph,width,rail,listRow,signalColor,mint,gold,body,locator,content.emblems) end
    if v.naming then return personnel.crewName.draw(v.naming,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac) end
    if v.business then return components.fronts.draw(v.business,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,v.tabs) end
    if v.team then return content.crewPanel(v.team,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,v.tabs,locator,components.funds) end
    if v.bases then
        -- Bases: an operational command post. The view model is projected by the
        -- pure Display.bases presenter; this branch only lays it out and reads it.
        local b=v.bases
        local rows=b.rows or {}
        local sel=math.clamp(b.sel or 1,1,math.max(1,#rows))
        local row=rows[sel]
        local s=b.summary or {}
        local sky=pink
        local toneColor={red=red,gold=gold,blue=sky,mint=mint,lilac=lilac}
        local function money(n)
            n=math.floor((n or 0)+.5)
            local m=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
            return (if n<0 then "-$" else "$")..m
        end
        local function signed(n,unit)
            n=n or 0
            return (if n<0 then "-" elseif n>0 then "+" else "")..(if unit then "$" else "")..math.abs(n)
        end
        -- Names, traits and messages come from generated people and campaign
        -- text, not from a fixed catalogue. Prefer a smaller real face over a
        -- clipped label when the shared faces are too wide for the column.
        local function fitBold(s,span,size)
            local f=face(size or 18,true)
            if width(s,f)<=span then return f end
            f=face(18,true)
            if width(s,f)<=span then return f end
            for _,px in ipairs({16,14,12}) do
                local g=font(ui,math.clamp(math.floor(px*scale+.5),10,128),true)
                if g and width(s,g)<=span then return g end
            end
            return f
        end
        local function fitRegular(s,span,size)
            local f=face(size or 18)
            if width(s,f)<=span then return f end
            for _,px in ipairs({16,14,12}) do
                local g=font(ui,math.clamp(math.floor(px*scale+.5),10,128),false)
                if g and width(s,g)<=span then return g end
            end
            return nil
        end
        local function statusBadge(text,tone,x,y)
            local f=face(18,true)
            local w=math.ceil(width(text,f))+24
            rect(x,y,w,24,tone,12,.2)
            label(text,x+12,y+3,w-24,tone,f)
            return w
        end
        -- Operational banner: crew perimeter counts and the shared payroll.
        rect(40,116,1350,94,panel,18)
        local function summaryMetric(x,caption,value,color,w)
            label(caption,x,128,w,muted,fitRegular(caption,w,18) or face(18))
            local f=heading(29)
            if width(value,f)>w then f=heading(26) end
            if width(value,f)>w then f=heading(22) end
            if width(value,f)>w then f=heading(18) end
            label(value,x,151,w,color or white,f)
        end
        summaryMetric(60,"Bases held",tostring(s.held or 0),mint,105)
        summaryMetric(174,"Secured",tostring(s.secured or 0),gold,105)
        summaryMetric(286,"Teams en route",tostring(s.enRoute or 0),sky,146)
        line(436,130,436,198,rule)
        summaryMetric(456,"Gross / cycle",money(s.gross),white,134)
        summaryMetric(595,"Wages / cycle",if (s.wages or 0)>0 then "-"..money(s.wages) else money(0),body,136)
        local net=s.net or 0
        summaryMetric(736,"Net / cycle",money(net),if net>0 then mint else white,134)
        summaryMetric(875,"Fees remaining",money(s.fees),if (s.fees or 0)>0 then gold else muted,144)
        summaryMetric(1024,"Reserve recruits",tostring(s.reserveCount or 0),lilac,152)
        summaryMetric(1181,"Crew reserves",money(s.funds),mint,196)
        local RX,RW=706,684
        local function drawMessage()
            if b.msg and b.msg~="" then
                local tone=if b.good then mint else red
                rect(RX,748,RW,36,panel,12)
                dot(RX+18,766,4,tone)
                label(b.msg,RX+32,756,RW-48,tone,fitBold(b.msg,RW-48,20))
            end
        end
        label("Operations",50,220,260,white,heading(29))
        if not row then
            label("No operations yet",40,370,620,white,big,.5)
            paragraph("Clear a site, then send a recruited team from your crew reserves to take charge. Your owned bases, secured sites, travelling teams and takeovers in progress will appear here.",96,432,508,muted,face(20),28,5,.5)
            rect(RX,262,RW,210,panel,18)
            label("Your command post",RX+24,286,RW-48,white,heading(26))
            paragraph("Once you hold an operation, select it to see its manager, posted staff, dirty stock and defense. Staff you send travel here from reserve and take charge after one game hour.",RX+24,334,RW-48,body,face(20),29,6)
            drawMessage()
            return
        end
        label(if #rows==1 then "1 operation" else #rows.." operations",360,228,300,muted,face(18),1)
        local visible=6
        local first=math.clamp(sel-3,1,math.max(1,#rows-visible+1))
        for n=first,math.min(#rows,first+visible-1) do
            local r=rows[n]
            local y=258+(n-first)*86
            listRow(n,sel,y,620,82)
            local tone=toneColor[r.tone] or body
            statusBadge(r.status or r.statusKey or "",tone,58,y+8)
            if r.distance then label(r.distance,470,y+12,172,muted,face(18),1) end
            local nameSpan=372
            local nf=face(24,true)
            if width(r.name or "",nf)>nameSpan then nf=face(22,true) end
            if width(r.name or "",nf)>nameSpan then nf=face(20,true) end
            if width(r.name or "",nf)>nameSpan then nf=fitBold(r.name or "",nameSpan,20) end
            label(r.name or "Operation",58,y+35,nameSpan,white,nf)
            local rateTone=if r.owned and (r.rate or 0)>0 then mint else muted
            label("$"..(r.rate or 0).." / cycle",480,y+38,162,rateTone,face(22,true),1)
            local m=r.manager or {}
            local who,whoTone
            if r.owned then
                if m.role=="Manager" then
                    who="Manager: "..(m.name or "Unknown") whoTone=lilac
                    if width(who,face(18))>310 then who=m.name or "Manager" end
                elseif m.role=="Foreman" then
                    who="Foreman: "..(m.name or "Unknown") whoTone=lilac
                    if width(who,face(18))>310 then who=m.name or "Foreman" end
                else who="Post vacant" whoTone=gold end
            elseif r.statusKey=="staff_en_route" then
                local team=r.enRouteStaff or {}
                if #team>0 then
                    who="Team: "..(team[1].name or "Recruit")
                    if #team>1 then who..=" +"..(#team-1) end
                    whoTone=sky
                    if width(who,face(18))>310 then who="Team of "..#team.." recruits" end
                else who="Team en route" whoTone=sky end
            elseif r.statusKey=="staff_needed" then who="Secured  /  no team yet" whoTone=gold
            elseif r.statusKey=="claim_pending" then who="Takeover pending" whoTone=lilac
            elseif r.statusKey=="objectives" then who="Objectives pending" whoTone=gold
            else who="No team assigned" whoTone=muted end
            local whoFont=fitRegular(who,310,18)
            if not whoFont then
                -- Even the smallest readable face cannot fit this generated
                -- name in a list row; the detail heading still shows it in full.
                who=if r.owned then (if m.role=="Foreman" then "Foreman" else "Manager") else "Operation"
                whoFont=face(18)
            end
            label(who,58,y+60,310,whoTone,whoFont)
            local posted=#(r.posted or {})
            label("Posted "..posted,374,y+60,88,if posted>0 then lilac else muted,face(18))
            label(money(r.stock or 0).." / "..money(r.stockCap or 0),468,y+60,174,if (r.stock or 0)>0 then gold else muted,face(18),1)
        end
        onBlue=false
        -- rail expects the number of visible rows, not the total: passing
        -- #rows for both made total<=n and hid the scroll thumb entirely.
        rail(665,258,512,visible,first,#rows)
        -- Detail: header, activity and the named chain of command.
        local tone=toneColor[row.tone] or body
        statusBadge(row.status or row.statusKey or "",tone,RX,220)
        if row.distance then label(row.distance,RX+400,224,RW-400,muted,face(20),1) end
        headingFit(row.name or "Operation",RX,250,RW,white,37)
        local hasStorefront=row.storefront and row.storefront~=""
        if hasStorefront then label(row.storefront,RX,294,RW,sky,fitRegular(row.storefront,RW,20) or face(20)) end
        local divY=if hasStorefront then 324 else 302
        line(RX,divY,RX+RW,divY,rule)
        local ay=divY+12
        label("Activity",RX,ay,RW,white,heading(24))
        local top=ay+32
        rect(RX,top,RW,118,panel,15)
        local c1,c2,c3=RX+16,RX+232,RX+458
        local function metric(x,ly,caption,value,color,f,w)
            label(caption,x,ly,w or 210,muted,face(18))
            label(value,x,ly+20,w or 210,color or white,f or face(22,true))
        end
        metric(c1,top+10,"Base rate","$"..(row.baseRate or 0).." / cycle",white)
        metric(c2,top+10,"Manager bonus",signed(row.incomeBonus,true).." / cycle",if (row.incomeBonus or 0)>0 then mint else muted)
        metric(c3,top+10,"Current rate","$"..(row.rate or 0).." / cycle",if row.owned and (row.rate or 0)>0 then mint else muted)
        local protected=row.home and row.protected
        metric(c1,top+64,"Defense",if protected then "Protected" else tostring(row.defense or 0),if protected then mint else white)
        metric(c2,top+64,"Dirty stock",money(row.stock or 0).." / "..money(row.stockCap or 0),if (row.stock or 0)>0 then gold else white,face(20,true),210)
        local homeY=top+124
        local homeText,homeColor
        if row.home then
            homeText="Current Home"
            if row.homeWait then homeText..="  /  Next move in "..row.homeWait end
            homeColor=mint
        elseif row.homeBlock then homeText=row.homeBlock homeColor=gold
        elseif row.homeWait then homeText="Next move in "..row.homeWait homeColor=gold
        elseif row.owned then homeText="Available to move here" homeColor=sky
        else homeText="Not available yet" homeColor=muted end
        label("Home",RX,homeY,100,muted,face(18))
        label(homeText,RX+104,homeY-2,RW-104,homeColor,face(20,true))
        local oy=homeY+34
        local m=row.manager or {}
        local orgTitle="Chain of command"
        if m.role~="Manager" and m.role~="Foreman" then
            if row.vacancy then orgTitle="Secured post"
            elseif row.statusKey=="staff_en_route" or row.enRoute then orgTitle="Team en route"
            elseif m.role~="Vacant" then orgTitle="Takeover in progress" end
        end
        label(orgTitle,RX,oy,RW,white,heading(24))
        local cardTop=oy+30
        local cardBottom
        if m.role=="Manager" then
            rect(RX,cardTop,RW,116,panel,15)
            label("Manager",RX+16,cardTop+10,200,mint,face(18,true))
            label("Wage "..money(m.wage).." / cycle",RX+300,cardTop+10,RW-316,gold,face(18,true),1)
            headingFit(m.name or "Manager",RX+16,cardTop+30,RW-32,white,26)
            label((m.trait or "Unknown")..(if m.outlook then "  /  "..m.outlook else ""),RX+16,cardTop+62,RW-32,lilac,face(18))
            local ty=cardTop+84
            local trust=math.clamp(m.trust or 0,0,m.trustMax or 5)
            label("Trust",RX+16,ty,58,muted,face(18))
            for j=1,(m.trustMax or 5) do rect(RX+74+(j-1)*28,ty+7,24,7,if j<=trust then pink else rule,4) end
            label(trust.." / "..(m.trustMax or 5),RX+218,ty,76,white,face(18,true))
            local cx=RX+320
            label("Income",cx,ty,70,muted,face(18))
            label(signed(m.income,true).." / cycle",cx+74,ty,126,if (m.income or 0)>0 then mint else muted,face(18,true))
            label("Defense",cx+208,ty,78,muted,face(18))
            label(tostring(m.defense or 0),cx+288,ty,60,white,face(18,true))
            cardBottom=cardTop+116
        elseif m.role=="Foreman" then
            rect(RX,cardTop,RW,116,panel,15)
            label("Foreman",RX+16,cardTop+10,160,lilac,face(18,true))
            label("Wage $0  /  Outside crew quota",RX+180,cardTop+10,RW-196,gold,face(18,true),1)
            headingFit(m.name or "Foreman",RX+16,cardTop+30,RW-32,white,26)
            label((m.trait or "Unknown")..(if m.outlook then "  /  "..m.outlook else ""),RX+16,cardTop+62,RW-32,lilac,face(18))
            local ty=cardTop+84
            label("Defense only",RX+16,ty,150,muted,face(18))
            label(tostring(m.defense or row.defense or 0),RX+170,ty-1,80,white,face(22,true))
            label("No income bonus",RX+300,ty,RW-316,muted,face(18),1)
            cardBottom=cardTop+116
        elseif m.role=="Vacant" then
            rect(RX,cardTop,RW,92,panel,15)
            label("Manager post vacant",RX+16,cardTop+12,RW-32,gold,face(20,true))
            label("No one is assigned to this operation.",RX+16,cardTop+40,RW-32,body,face(20))
            label("Choose Assign Crew to place a recruited manager or recall one.",RX+16,cardTop+66,RW-32,muted,face(18))
            cardBottom=cardTop+92
        elseif row.vacancy then
            local v=row.vacancy
            rect(RX,cardTop,RW,122,panel,15)
            local x1,x2=RX+16,RX+350
            local function kv(x,ly,caption,value,color)
                label(caption,x,ly,168,muted,face(18))
                label(value,x+168,ly-1,150,color or white,face(20,true),1)
            end
            kv(x1,cardTop+12,"Assigned","No one yet",white)
            kv(x2,cardTop+12,"Staff required",tostring(v.need or 0),white)
            kv(x1,cardTop+46,"Fee per person",money(v.each),white)
            kv(x2,cardTop+46,"Total fee",money(v.total),gold)
            kv(x1,cardTop+80,"Recruits available",tostring(v.available or 0),if (v.available or 0)>=(v.need or 0) then white else gold)
            kv(x2,cardTop+80,"Crew reserves",money(v.funds),if (v.funds or 0)>=(v.total or 0) then mint else gold)
            cardBottom=cardTop+122
        elseif row.statusKey=="staff_en_route" or row.enRoute then
            local team=row.enRouteStaff or {}
            local eta=row.etaSeconds
            local etaText
            if eta==nil then etaText="Arrival time unavailable"
            elseif eta<=0 then etaText="Arrival imminent"
            elseif eta<60 then etaText="Arrives in "..math.ceil(eta).." s"
            else
                local mins=row.etaMinutes or math.ceil(eta/60)
                etaText="Arrives in "..mins..(if mins==1 then " minute" else " minutes")
            end
            local h=48+math.max(1,#team)*40+10
            rect(RX,cardTop,RW,h,panel,15)
            label(etaText,RX+16,cardTop+12,RW-32,sky,face(22,true))
            for k,p in ipairs(team) do
                -- Names get the full card width on their own line: generated
                -- people can carry a long nickname between first and last name.
                local py=cardTop+44+(k-1)*40
                label(p.name or "Recruit",RX+16,py,RW-32,white,fitBold(p.name or "Recruit",RW-32,21))
                label(p.trait or "Unknown",RX+16,py+24,140,lilac,face(18))
                local role=if p.futureRole=="Manager" then "Future Manager" elseif p.futureRole=="Staff" then "Future Staff" else tostring(p.futureRole or "Team member")
                label(role,RX+170,py+24,160,if p.futureRole=="Manager" then mint else lilac,face(18,true))
                label(money(p.wage).." / cycle",RX+500,py+24,152,muted,face(18),1)
            end
            if #team==0 then label("Team details unavailable.",RX+16,cardTop+46,RW-32,muted,face(18)) end
            cardBottom=cardTop+h
        else
            rect(RX,cardTop,RW,92,panel,15)
            label(if row.statusKey=="objectives" then "Site objectives pending" else "Takeover pending",RX+16,cardTop+12,RW-32,tone,face(20,true))
            label("This operation is not yours yet.",RX+16,cardTop+40,RW-32,body,face(20))
            label("No manager or staff is assigned here.",RX+16,cardTop+66,RW-32,muted,face(18))
            cardBottom=cardTop+92
        end
        if row.owned and not row.enRoute then
            local posted=row.posted or {}
            local py=cardBottom+8
            label("Posted staff",RX+16,py,160,lilac,face(20,true))
            if #posted>0 then
                -- A base can hold up to twelve recruits. Only the rows that fit
                -- above the message line and the footer are drawn; the heading
                -- states how many are shown and where the full roster lives.
                local function wrapped(p)
                    local name=p.name or "Recruit"
                    if width(name,face(21,true))<=300 then return false end
                    return width(name,face(18,true))>300
                end
                local function rowHeight(p) return if wrapped(p) then 42 else 21 end
                local bottomLimit=if b.msg and b.msg~="" then 747 else 788
                local startY=py+24
                local shown,endY=0,startY
                for k=1,#posted do
                    local h=rowHeight(posted[k])
                    local bottom=endY+h-1
                    if bottom>bottomLimit then break end
                    endY+=h shown=k
                end
                local note=if shown<#posted then "Showing "..shown.." of "..#posted..". See Crew > Roster." else "Wage only: no income or defense bonus today."
                label(note,RX+180,py+2,RW-196,if shown<#posted then gold else muted,face(18),1)
                local ry=startY
                for k=1,shown do
                    local p=posted[k]
                    local name=p.name or "Recruit"
                    if wrapped(p) then
                        label(name,RX+16,ry,RW-32,white,fitBold(name,RW-32,21))
                        label(p.trait or "Unknown",RX+16,ry+22,140,lilac,face(18))
                        label(money(p.wage).." / cycle",RX+170,ry+22,130,gold,face(18,true))
                        label("Wage only",RX+320,ry+22,180,muted,face(18))
                    else
                        local pf=face(21,true)
                        if width(name,pf)>300 then pf=face(18,true) end
                        label(name,RX+16,ry,300,white,pf)
                        label(p.trait or "Unknown",RX+324,ry+2,116,lilac,face(18))
                        label(money(p.wage).." / cycle",RX+448,ry+2,106,gold,face(18,true),1)
                        label("Wage only",RX+562,ry+2,106,muted,face(18),1)
                    end
                    ry+=rowHeight(p)
                end
            else
                label("No staff posted at this site.",RX+180,py+2,RW-196,muted,face(18),1)
            end
        end
        drawMessage()
        local actions=b.actions or row.actions
        if b.action and actions and #actions>0 then
            local n=#actions
            local rowH=34
            local h=62+n*rowH
            local popTop=786-h
            rect(RX-2,popTop-2,RW+4,h+4,rule,19)
            rect(RX,popTop,RW,h,panel,17)
            label("Actions",RX+20,popTop+12,180,white,heading(24))
            label(row.name or "",RX+200,popTop+17,RW-220,muted,face(18),1)
            for k,a in ipairs(actions) do
                local y=popTop+50+(k-1)*rowH
                local active=k==b.action
                if active then rect(RX+12,y,RW-24,rowH-4,focusBlue,10) end
                onBlue=active
                label(a.label or a.id or "Action",RX+30,y+4,RW-60,if active then white else body,face(22,active))
                onBlue=false
            end
        end
        return
    end
    if v.inbox then
        local function drawContact()
            local px,py,step=math.round(left+523*scale),math.round(top+128*scale),64*scale/80
            for _,s in ipairs(portrait) do
                local dx=math.sqrt(1600-(s[2]+.5-40)^2)
                local x,y=math.round(math.max(40-dx,s[1])*step),math.round(s[2]*step)
                local w,h=math.round(math.min(40+dx,s[3])*step)-x,math.round((s[2]+1)*step)-y
                if w>0 and h>0 then ui.draw_rect(px+x,py+y,w,h,s[4],s[5],s[6],1,0) end
            end
        end
        return content.inbox(v,portrait,rect,dot,line,label,paragraph,face,width,rail,listRow,
            white,body,muted,ink,panel,tile,rule,focusBlue,pink,mint,gold,red,scale,drawContact)
    end
    if v.testlab then
        local t=v.testlab
        local rows=t.rows or {}
        local choice=math.clamp(t.choice or 1,1,math.max(1,#rows))
        label(t.title or "Tests",50,137,299,white,heading(32))
        paragraph(t.intro or "",50,182,594,body,small,24,3)
        for i,r in ipairs(rows) do
            local y=270+(i-1)*43
            local active=listRow(i,choice,y,594,38)
            label(r.label or r.id or "Test",66,y+8,562,if active and not v.tabs then white else body,face(21,true))
        end
        line(707,140,1387,140,rule)
        local sel=rows[choice]
        if sel then
            label("Test action",852,150,534,pink,face(20,true))
            label(sel.label or sel.id or "Test",852,182,534,white,face(30,true))
            paragraph(sel.desc or "",852,228,534,body,small,26,4)
        else
            label("No test actions available.",852,182,534,muted,normal)
        end
        line(707,360,1387,360,rule)
        label("Price test mode",852,378,534,muted,face(20,true))
        local on=t.mode==true
        label(if on then "Test mode: ON - prices divided by "..tostring(t.scale or 1000) else "Test mode: OFF - normal prices",852,410,534,if on then gold else body,face(22,true))
        paragraph("Front, home and garage purchase prices use the test scale. Income and upkeep stay unchanged.",852,445,534,muted,small,24,2)
        line(707,512,1387,512,rule)
        label("Last result",852,530,534,muted,face(20,true))
        local msg=t.msg
        local tone=muted
        if msg then
            if t.good then tone=mint else tone=red end
        end
        paragraph(msg or "Choose a test action and press Enter.",852,562,534,tone,face(21,true),27,4)
        paragraph("Test facts are real Memory facts. Reset erases all campaign memory, not fronts or money.",852,700,534,muted,small,23,3)
        return
    end
    local function affiliation(p)
        return if p.role=="Police officer" then p.role else p.group.."    /    "..p.role
    end
    local function condition(t)
        return if t=="Dead" then red elseif t=="Wounded" or t=="Incapacitated" then gold else mint
    end
    local function health(p)
        return if p.status=="Dead" then "Dead" else (p.report and p.report.outcome) or p.status
    end
    local function hitCaption(item)
        if item.caption then return (if item.equipped then "Equipped   /   " else "Weapon   /   ")..item.caption end
        return nil
    end
    local function lastSeen(p,x,y,w)
        local state=health(p)
        headingFit(state,x,y,w*.48,condition(state),31)
        local age="Last seen  /  "..p.age
        label(if width(age,face(20))>w*.52 then p.age else age,x+w*.48,y+7,w*.52,muted,face(20),1)
        label(p.where,x,y+37,w,body,small)
    end
    local function contact(p,x,y)
        dot(x,y,35,tile)
        local c=colors[p.owner] or muted
        rect(x-35,y-35,70,70,c,35,.23)
        if p.owner=="Animal" then
            for _,a in ipairs({-1.1,-.36,.36,1.1}) do dot(x+20*math.sin(a),y-17*math.cos(a),5,white) end
            rect(x-13,y+2,26,18,white,9)
        else
            -- Keep UTF-8 continuation bytes with accented initials.
            local first=p.name:match("^.[\128-\191]*") or ""
            local last=p.name:match("%s(.[\128-\191]*)%S*$") or ""
            label((first..last):upper(),x-33,y-16,66,white,strong,.5)
        end
    end
    if v.inspect then
        local p=v.inspect
        local r=p.report or {}
        local state=health(p)
        local tint=condition(state)
        local frames=r.frames
        local multi=frames and #frames>1
        local hit=if frames then frames[v.frame] or r else r
        local offset=if multi then 278 else 0
        if multi then
            label("Hit history",45,143,175,white,face(26,true))
            label((#frames+1-v.frame).." / "..#frames,219,146,73,body,small,1)
            local slot=260/#frames
            for i=1,#frames do rect(40+(i-1)*slot,186,slot-4,4,if i==v.frame then pink else rule) end
            for i,item in ipairs(frames) do
                local top=207+(i-1)*96
                local on=i==v.frame
                local active=on and v.selectHit
                if on then rect(40,top,260,88,if active then focusBlue else tile,12) else line(99,top+91,299,top+91,rule) end
                label(tostring(#frames+1-i),55,top+27,32,if active then white elseif on then pink else muted,strong,.5)
                label(item.part or "Unknown",99,top+15,194,if on then white else body,face(21,true))
                label(if i==1 then "Latest" elseif frames[1].t==item.t then "Same second" else (frames[1].t-item.t).."s earlier",99,top+48,191,if active then white else muted,face(20))
            end
        end
        local mode,direction,located,estimated=Figure.draw(line,dot,rect,41+offset,139,782-offset,575,hit,Figure.subject(p),state=="Dead",angle or .38,v.zoom)
        label(mode or "Pose unavailable",45+offset,730,356,muted,small)
        label(string.format("%.2fx",v.zoom),692,729,130,white,face(22,true),1)
        label("Encounter journal",873,141,359,muted,face(22,true))
        label("#"..p.uid,1234,145,154,muted,small,1)
        headingFit(p.name,873,176,515,white,43)
        label(affiliation(p),873,227,515,colors[p.owner] or body,small)
        line(873,267,1388,267,rule)
        lastSeen(p,873,277,515)
        line(873,357,1388,357,rule)
        local which=if multi then "Hit "..(#frames+1-v.frame).." of "..#frames else "Hit"
        label(if hit.region then which.."    /    "..(hit.part or hit.region) elseif r.outcome then "Impact location unknown" else "No injury recorded",873,373,515,if hit.region then white else muted,if hit.region then strong else small)
        local caption=hitCaption(hit)
        if caption then label(caption,873,411,515,body,face(21)) end
        if hit.injury then
            label(if hit.path then "Simulated path" else "Estimated injury",873,457,280,muted,face(22,true))
            if hit.severity then
                label(({"Minor","Moderate","Severe","Critical"})[hit.severity],1176,456,210,if hit.severity==4 then red elseif hit.severity==3 then gold else body,face(22,true),1)
            end
            paragraph(hit.path or hit.injury,873,488,515,white,face(24,true),26,2)
        end
        if direction then
            for i=0,4 do line(873+i*10,562,879+i*10,562,tint,2.5) end
            label(if estimated then "Estimated point and direction" else "Estimated direction",940,549,433,muted,face(21))
        elseif hit.region then
            label(if located then "Direction unavailable" else "Region only   /   No exact impact point",873,549,515,muted,face(21))
        end
        local y=if hit.region then 608 elseif caption then 478 else 447
        local lines=math.floor((758-y-36)/24)
        line(873,y-16,1388,y-16,rule)
        if r.answer and r.answer~="Refused to talk" then
            label("Questioning",873,y,512,muted,face(22,true))
            y+=35
            for tip in r.answer:gmatch("[^\n]+") do
                y=paragraph(tip,873,y,515,body,face(18),19,2)+2
            end
        elseif p.life then
            label("John Dog's file",873,y,512,white,face(24,true))
            paragraph(p.life..(if p.sighting then "  "..p.sighting.text else ""),873,y+34,512,body,face(21),24,lines)
        elseif p.sighting then
            label("Binocular sighting",873,y,512,white,face(24,true))
            paragraph(p.sighting.where..". "..p.sighting.text,873,y+34,512,body,small,27,3)
        else
            if v.selectHit then
                label("Select a hit to rotate and zoom.",873,661,515,body,normal)
            elseif multi then
                label("Back returns to hit history.",873,661,515,body,normal)
            end
        end
        return
    end
    if v.news then
        local stories=v.news
        label("Leonida News",50,137,299,white,heading(32))
        local p=stories[v.history]
        if not p then label("No activity yet",711,410,675,white,big,.5) return end
        pages(337,293,#stories)
        rail(657,194,569,#stories,v.first,v.total)
        for i,r in ipairs(stories) do
            local y=193+(i-1)*96
            listRow(i,v.history,y,594,91)
            local title=r.headline or r.place or r.who
            local span=width(title,face(24,true))
            local single=span<=552
            local top=y+(if single then 14 else 6)
            label(r.topic or r.who,61,top,411,signalColor[r.signal] or muted,face(20,true))
            label(r.age,479,top,134,muted,face(20),1)
            paragraph(title,61,top+(if single then 30 else 26),552,white,face(if span>925 then 20 elseif single then 24 else 22,true),25,2)
        end
        onBlue=false
        local title=p.headline or p.place or p.who
        local x=717
        if p.signal then badge(p.signal,733,155,16) x=760 end
        label(p.topic or p.who,x,140,476,signalColor[p.signal] or pink,face(24,true))
        label(p.age,1243,141,143,muted,small,1)
        local long=width(title,heading(42))>1200
        local y=paragraph(title,715,178,672,white,if long then big else heading(42),if long then 43 else 49,3)+14
        if p.place and not title:find(p.place,1,true) then
            label(p.place,717,y,669,lilac,face(22,true))
            y+=35
        end
        line(717,y,1386,y,rule)
        y+=18
        local bottom=if v.earlier then 660 else 765
        local reserve=if p.context then 106 else 0
        local rows=math.floor((bottom-y-reserve)/35)
        local compact=width(p.body,normal)>rows*585
        local step=if compact then 27 else 32
        y=paragraph(p.body,717,y,669,white,if compact then small else normal,step,math.max(1,math.floor((bottom-y-reserve)/step)))
        if p.context then y=paragraph(p.context,717,y+14,669,muted,small,28,math.max(1,math.floor((bottom-y-14)/28))) end
        if v.earlier then
            local topY=math.min(y+23,664)
            rect(708,topY,684,108,panel,15)
            label("Earlier report",730,topY+12,599,pink,face(20,true))
            paragraph(v.earlier,730,topY+41,608,white,face(22,true),25,2)
            line(1356,topY+46,1364,topY+54,pink,2) line(1364,topY+54,1356,topY+62,pink,2)
        end
        return
    end
    if v.people then
        local items,sel=v.people,v.selected
        label("People",50,140,299,white,section)
        do
            local x,from,to=707,707,707
            local previous=v.filterFrom or v.filter
            local cursor=v.filterCursor or v.filter
            rect(707,130,681,51,panel,12)
            for i,name in ipairs(categories) do
                local w=categoryWidths[i]
                local selected=i==v.filter
                local focused=i==v.filterCursor
                if i==previous then from=x end
                if i==cursor then to=x end
                if focused then rect(x,131,w,49,focusBlue,11)
                elseif selected then rect(x+2,132,w-4,47,tile,10) end
                label(name,x,142,w,if focused or selected then white else body,face(20,true),.5)
                x+=w+7
            end
            local p=1-(1-(v.filterSlide or 1))^3
            local oldSpan=categoryWidths[previous]
            rect(from+(to-from)*p+12,178,oldSpan+(categoryWidths[cursor]-oldSpan)*p-24,3,pink,1)
            if v.filterCursor then
                label("Up    Tabs        Down    Results",984,729,401,body,small,1)
            elseif not (find and find.col) then
                label("Left / Right    Categories",984,729,401,body,small,1)
            elseif not find.choices then
                label("Up    Categories        Down    Results",984,729,401,body,small,1)
            end
        end
        local choices=find and find.choices
        if find then
            local x=40
            for i,w in ipairs({158,242,178}) do
                local focused=find.col==i
                local enabled=i==1 or find.enabled
                local tone=if focused then white elseif not enabled then muted elseif i==2 then colors[find.color] or pink else pink
                if focused then rect(x,187,w,45,focusBlue,10) else line(x,232,x+w,232,rule) end
                label(find.labels[i],x+14,198,w-49,tone,face(20,true))
                if enabled then
                    local d=if focused and choices then -3 else 3
                    local cx=x+w-21
                    line(cx-7,210-d,cx,210+d,tone,2.5)
                    line(cx,210+d,cx+7,210-d,tone,2.5)
                end
                x+=w+8
            end
            -- The menu replaces the result rows while open. Keep the count and preview in place.
            if choices then
                rect(40,241,594,#choices*47+8,panel)
                for i,s in ipairs(choices) do
                    local y=245+(i-1)*47
                    local on=i==find.choice
                    if on then
                        rect(44,y,586,46,focusBlue,9)
                    end
                    label(s,66,y+10,502,if on then white else body,face(22,true))
                    if i==find.committed then
                        local c=if on then white else pink
                        line(590,y+22,597,y+29,c,3) line(597,y+29,612,y+14,c,3)
                    end
                end
            end
        end
        if find and (#items==0 or find.loading) then
            if not find.loading then label("0 results",337,147,293,muted,small,1) end
            label(if find.loading then "Sorting..." elseif find.active then "No matches" elseif v.filter==6 then "No active rivals" else "No encounters here yet",710,405,672,white,big,.5)
            if v.filter==6 and not find.active and not find.loading then
                label("A rival must beat you once or survive two fights with you.",708,465,678,muted,small,.5)
            elseif find.active and not find.loading then
                label("Try a different family or rank.",710,466,672,muted,normal,.5)
            end
            return
        elseif #items==0 then
            label("No encounters here yet",150,410,1140,white,big,.5)
            return
        end
        pages(337,293,#items)
        if not choices then rail(657,if find then 244 else 200,if find then 516 else 551,#items,v.first,v.total) end
        for i,r in ipairs(items) do
            if choices then break end
            local y=if find then 244+(i-1)*87 else 198+(i-1)*94
            local active=listRow(i,sel,y,594,if find then 81 else 86,v.filterCursor or (find and find.col))
            if find then y-=4 end
            label(r.name,66,y+10,if find then 383 else 448,if active then white else body,if width(r.name,strong)>383 then face(20,true) else strong)
            label(r.age,if find then 455 else 518,y+14,if find then 154 else 91,muted,face(20),1)
            local police=r.role=="Police officer"
            local who=if police then r.role elseif colors[r.owner] then r.group.."  /  "..r.role else r.group
            label(who,66,y+49,350,if police then {.53,.78,1} else colors[r.owner] or muted,if width(who,small)>350 then face(20) else small)
            local state=health(r)
            label(state,427,y+49,181,condition(state),face(20,true),1)
        end
        onBlue=false
        local p=items[sel]
        do
            local tone=colors[p.owner] or body
            local m=v.memory
            if v.formerGang then m=m or {} end
            contact(p,743,233)
            headingFit(p.name,795,195,592,white,43)
            label(affiliation(p),796,246,387,tone,small)
            label("Journal ID   #"..p.uid,1189,248,199,muted,face(20),1)
            -- Keep the person's name and last encounter anchored when
            -- moving between short records and long-running rivalries.
            local notes,rows={},0
            local function note(title,text)
                if not text then return end
                local lines=if width(text,face(20))>513 then 2 else 1
                rows+=lines
                table.insert(notes,{title,text,lines})
            end
            if type(v.causalMemory)=="table" then
                local shown=0
                for _,text in ipairs(v.causalMemory) do
                    if shown>=3 then break end
                    if type(text)=="string" and text~="" then
                        note(if shown==0 then "Memory" else "",text)
                        shown+=1
                    end
                end
            end
            if m then
                note("First meeting",m.first)
                note("Former gang",v.formerGang)
                note("Turning point",m.change or m.turn)
                if m.read then note(m.read.tag,m.read.cue)
                elseif m.arc and m.arc~=m.trait then note("Personality",m.arc) else note("Latest",m.latest) end
                local hint=if p.owner=="Crew" then Team.management[m.trait] else questioning[m.trait]
                if hint then note("Trait",m.trait.."   /   "..hint) end
                note(if m.rival then "Rival" else "Relationship",m.detail or m.bond)
                note("Nickname",m.earned)
            end
            for k=#notes,1,-1 do
                if rows<=9 then break end
                if notes[k][3]==2 then rows-=1 notes[k][3]=1 end
            end
            local r=p.report or {}
            local beside=rows>0 and #notes<=3 and not (p.life or p.sighting or r.outcome or r.region or r.answer or r.joined or r.personal)
            local step=math.min(32,math.floor(200/math.max(1,rows)))
            local bottom=if rows==0 or beside then 710 else 702-rows*step
            local y=bottom+13
            if rows>0 and not beside then
                line(707,bottom,1388,bottom,rule)
                for _,note in ipairs(notes) do
                    label(note[1],710,y,155,muted,face(18,true))
                    paragraph(note[2],872,y,515,body,face(20),step,note[3])
                    y+=step*note[3]
                end
            end
            local state=health(p)
            line(707,284,1387,284,rule)
            local mode=Figure.draw(line,dot,rect,707,301,244,bottom-316,r,Figure.subject(p),state=="Dead",angle or .38,1)
            local x=975
            lastSeen(p,x,301,412)
            line(x,379,1387,379,rule)
            y=393
            local spacing=math.min(30,math.floor((bottom-y-5)/5))
            local function detail(t,c)
                if t then label(t,x,y,412,c or body,face(20)) y+=spacing end
            end
            if r.region then
                local hits=if r.frames and #r.frames>1 then #r.frames.." hits" else "Hit"
                detail(hits.."    /    "..(r.part or r.region),if state=="Dead" then red else gold)
            elseif r.outcome then detail("Impact location unknown",muted)
            elseif not p.life and not p.sighting then detail("No injury recorded",muted) end
            detail(hitCaption(r),white)
            if r.personal and p.status~="Dead" then detail(if p.waiting then "Outcome pending" else "Remembers you",gold) end
            if r.joined then detail("Recruited by "..r.joined,tone) end
            if r.answer then
                local tips=string.split(r.answer,"\n")
                detail(if #tips>1 then #tips.." answers   /   Inspect for details" else tips[1],body)
            end
            if beside then
                for _,note in ipairs(notes) do
                    line(x,y+7,1387,y+7,rule)
                    label(note[1],x,y+17,412,muted,face(20))
                    y=paragraph(note[2],x,y+44,412,white,small,25,2)+3
                end
            elseif (p.life or p.sighting) and y+80<=bottom then
                label(if p.life then "John Dog's file" else "Through binoculars",x,y,412,white,face(24,true))
                paragraph(p.life or p.sighting.text,x,y+32,412,body,face(21),24,math.floor((bottom-y-32)/24))
            end
            label(mode or "Pose unavailable",710,729,273,muted,small)
        end
        return
    end

    if v.settings then
        local s,k=v.settings,v.selected
        local groups=v.featureGroups or {[1]="Gameplay and display",[9]="Alerts and contracts",[13]="System"}
        local switches=Display.switches or {}
        Display.switches=switches
        local y=if v.featureGroups then 119 else 106
        local step=if v.featureGroups then 36 else 33
        local head=if v.featureGroups then 30 else 27
        local rowHeight=if v.featureGroups then 34 else 33
        local group,selectedGroup
        for i,opt in ipairs(s) do
            if groups[i] then
                group=groups[i]
                label(groups[i],57,y+7,370,muted,face(20,true))
                if not v.featureGroups and i==13 then
                    label(v.slot,461,y+8,194,muted,face(19),1)
                    label("v"..v.installed,662,y+8,98,muted,face(19),1)
                end
                y+=head
            end
            local danger=not v.featureGroups and i>=#s-1
            if i==k then selectedGroup=group listRow(i,k,y,738,rowHeight)
            elseif not groups[i] and i~=k+1 then line(58,y-2,760,y-2,rule) end
            label(opt[1],58,y+5,363,if danger then red elseif v.featureGroups and opt[4] then muted else white,face(24,i==k))
            local value=opt[2]
            if (v.featureGroups or i>=9) and (value=="On" or value=="Off") then
                local target=if value=="On" then 1 else 0
                local channel=if v.featureGroups then -i else i
                local p=if onBlue then target+((switches[channel] or target)-target)*.68 else target
                switches[channel]=p
                rect(702,y+3,58,31,{.29-.1*p,.3+.49*p,.33+.05*p},16)
                dot(718+26*p,y+18.5,12.5,white)
            elseif i==1 or i==15 then
                local ink=if i==k then white else muted
                line(748,y+12,754,y+18,ink,2)
                line(754,y+18,748,y+24,ink,2)
            else
                local editing=i==k and v.editing
                label(if editing then "<   "..value.."   >" else value,420,y+6,340,if danger then red else body,small,1)
            end
            onBlue=false
            y+=step
        end
        local opt=s[k]
        label(selectedGroup,853,140,530,pink,face(20,true))
        label(opt[1],852,175,536,white,if width(opt[1],big)>536 then strong else big)
        local nextY=paragraph(opt[3],853,231,534,if v.update and v.update.state=="Update available" then gold else body,small,29,7)
        if v.update then
            local u=v.update
            line(853,nextY+16,1387,nextY+16,rule)
            label("Installed",853,nextY+36,196,muted,small)
            label(v.installed.." Alpha",1050,nextY+36,337,white,small,1)
            label("Latest release",853,nextY+75,196,muted,small)
            label(u.latest or "Unknown",1050,nextY+75,337,if u.latest then mint else muted,small,1)
            if u.notes then
                label("Release notes",853,nextY+141,534,pink,face(24,true))
                paragraph(u.notes,853,nextY+185,534,body,small,29,8)
            end
            return
        end
        if v.featureGroups then
            line(853,nextY+16,1387,nextY+16,rule)
            label(opt[2],853,nextY+38,530,if opt[2]=="On" then mint else muted,face(28,true))
            paragraph(v.featureNote or "Saved separately for each Story Mode slot.",853,nextY+92,531,if v.featureNote then gold else muted,small,29,4)
            return
        end
        if k==1 then
            line(853,nextY+16,1387,nextY+16,rule)
            label("Contracts only",853,nextY+41,530,mint,face(25,true))
            paragraph("Play John Dog's jobs without running territory, gang wars or street encounters. Switch back to restore your choices.",853,nextY+86,531,body,small,29,5)
            return
        end
        if k>=#s-1 then
            line(853,nextY+16,1387,nextY+16,rule)
            label("Campaign",853,nextY+33,230,muted,small)
            label(v.slot,1089,nextY+33,297,white,small,1)
            return
        end
        if k==15 then return end
        if k==16 then
            local x=853
            for _,key in ipairs(v.hotkeys) do
                local span=if #key<3 then 72 else 140
                local selected=key==opt[2]
                rect(x,nextY+25,span,50,if selected then focusBlue else tile,11)
                label(key,x,nextY+37,span,if selected then white else body,face(21,true),.5)
                x+=span+9
            end
            label("Current key",853,nextY+103,230,muted,small)
            label(v.activeKey,1089,nextY+103,297,white,small,1)
            return
        end
        -- Preview follows the description, even for the one-line settings.
        top+=math.min(0,nextY+33-461)*scale
        label("Preview",853,461,228,white,face(22,true))
        local valueColor=if opt[2]=="On" then mint elseif opt[2]=="Off" then muted else pink
        label(opt[2],1077,458,310,valueColor,face(24,true),1)
        line(853,498,1387,498,rule)
        local x=1120
        if k>=3 and k<=8 then
            rect(853,520,534,165,panel,17)
            if s[3][2]=="Off" and k<=6 then
                label("Floating names are off",854,603,532,muted,small,.5)
            else
                local who=s[4][2]
                local all=who=="Everyone nearby"
                local target=who=="Contract targets"
                if k==8 then
                    for _,d in ipairs({-1,1}) do line(x+188*d,650,x+235*d,650,muted,2) end
                end
                alpha=v.opacity
                nameplates({{name=if all then "Maya Cruz" else "Noel Pierre",owner=if all then "Civilian" else "S4S",
                    info=if all then "Civilian / Met" elseif target then "Under escort" else "San4San / Captain",
                    job=target,disposition=if all then "Likes you" else "Hates you",
                    x=(left+x*scale)/sw,y=(top+650*scale)/sh}})
                alpha=1
            end
            if k>=5 then
                local n=if k==5 then (v.opacity-.2)/.8 elseif k==6 then (tonumber(opt[2]:match("%d+"))-15)/45
                    elseif k==7 then (v.nameSize-70)/60 else (v.nameHeight+20)/80
                rect(874,707,492,7,rule,4)
                rect(874,707,492*n,7,pink,4)
                dot(874+492*n,711,12,white)
                label(({"20%","15 m","70%","-20"})[k-4],865,734,115,muted,face(18))
                label(({"100%","60 m","130%","+60"})[k-4],1262,734,115,muted,face(18),1)
            end
        elseif k==2 or k==12 or opt[1]=="Contract sites" then
            rect(853,522,534,211,panel,17)
            for _,d in ipairs({-174,-75,35,151}) do line(x+d,526,x+d+44,729,rule,8) end
            line(857,652,1383,573,rule,11)
            line(857,725,1383,646,rule,7)
            if k~=12 then
                content.emblems.mask(955,660,19,{.32,.87,1},night,rect,dot,line)
                if k==2 then badge("Planned",x,610,20) end
                if opt[2]:find("^All") then
                    content.emblems.draw("M7",1034,569,19,colors.M7,rect,dot,line)
                    content.emblems.draw("Crew",1280,650,19,mint,rect,dot,line)
                end
            elseif opt[2]=="On" then
                content.emblems.target(x,628,27,white,rect,dot,line)
            else
                rect(x-83,545,166,166,gold,83,.34)
                dot(x,628,19,gold)
                label("?",x-18,613,36,night,face(28,true),.5)
            end
        else
            local sample=({
                [10]={"BuckMe","Last credit   +$120"},[11]={"Search area","Look for the person in the letter."},
                [14]={"Menu open","New message from John Dog","Promotion, loss or revenge"},
                [13]={"Nova Auto Junkyard","GTA tasks 3   /   Regroup no","Defenders 8   /   Reassigned 0   /   Raiders 0"}})[k]
            if k==17 then
                rect(853,522,534,104,panel,18)
                label("Test mode",875,540,490,white,face(23,true))
                label(if opt[2]=="On" then "Purchase prices divided by 1000." else "Normal purchase prices.",875,572,490,body,face(20))
                label("Fronts, homes and garages only.",875,604,490,body,face(20))
            elseif opt[2]=="Off" then label("Hidden during play",854,556,532,muted,small,.5)
            elseif k==9 then
                left+=925*scale top+=522*scale
                sites.draw({id="M7",owner="M7",title="Nova Auto Junkyard",action="Alerted",status="Leader active",remaining=8},
                    face,width,rect,dot,line,label,content.emblems,colors,night,white,body,mint,red,gold)
            else
                rect(853,522,534,40+32*#sample,panel,18)
                for i,text in ipairs(sample) do
                    label(text,875,540+32*(i-1),490,if i==1 then white else body,face(if i==1 then 23 else 20,i==1))
                end
            end
        end
        return
    end
    if v.tree then
        return personnel.familyView(v,rect,line,dot,label,paragraph,headingFit,face,width,badge,colors,ink,panel,rule,white,body,muted,
            focusBlue,mint,red,gold,pink,lilac,officerPerk,Team.management,locator)
    end
    label(v.kicker,55,162,1300,mint,normal)
    label(v.title,55,216,1312,white,big)
    local y=304
    for i,s in ipairs(v.lines) do
            local active=not v.tabs and i==v.history
            rect(50,y,1338,72,if active then tile elseif i%2==1 then panel else ink,0)
            paragraph(s,71,y+12,1290,body,normal,28,2)
            y+=78
    end
end

return Display
