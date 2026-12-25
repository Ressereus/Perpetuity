local M={}
local installed="__PERPETUITY_VERSION__"
local checkRow=18
local resetRow=checkRow+2

-- A check belongs to the running script, never to a campaign or a save slot.
local function version(s)
    local a,b,c=s:match("^(%d+)%.(%d+)%.(%d+)$")
    if a and #a<=5 and #b<=5 and #c<=5 then return (tonumber(a)*100000+tonumber(b))*100000+tonumber(c) end
end
local function excerpt(notes)
    if type(notes)~="string" or #notes>4096 then return nil end
    local plain=notes:gsub("%[([^%]]+)%]%([^%)]*%)","%1"):gsub("[*#\096]","")
    -- Skip the installer preamble in release posts when there are actual changes below it.
    plain=plain:match("^Already have Setup .-\r?\n\r?\n(.+)") or plain
    plain=plain:gsub("[%c%s]+"," "):match("^%s*(.-)%s*$")
    return if plain~="" then plain else nil
end
function M.updates(vise)
    local events=vise.events
    local seq=0
    local u={state="Not checked",hint="Check GitHub for the latest Windows release and preview its notes. Nothing will be installed."}
    local function fail(message)
        u.waiting=nil
        u.changed=true
        u.state="Unavailable"
        u.hint=message
    end
    local function response(r)
        if not u.waiting or type(r)~="table" or r.id~=seq then return end
        u.waiting=nil
        u.changed=true
        local tag=if type(r.tag)=="string" and #r.tag<=24 then r.tag else ""
        local number=tag:match("^v([%d.]+)%-alpha$") or tag:match("^v([%d.]+)$")
        local latest=number and version(number)
        if not latest then
            fail(if r.error=="package" then "The latest Windows release isn't ready. Try again later."
                else "Couldn't check GitHub. You can keep playing offline and try again later.")
            return
        end
        u.latest=number..(if tag:find("-alpha",1,true) then " Alpha" else "")
        u.notes=excerpt(r.notes)
        if latest>version(installed) then
            u.state="Update available"
            u.hint="Close GTA and your runner, then run the Perpetuity installer again to update."
        elseif latest==version(installed) then
            u.state="Up to date"
            u.hint="You're running the latest release of Perpetuity."
        else
            u.state="Newer build"
            u.hint="Your installed build is newer than the latest public release."
        end
    end
    local ready,listener=false,nil
    if events and events.on and events.emit then
        ready,listener=pcall(events.on,"inperpetuity.update.result",response)
    end
    function u.check()
        if u.waiting then return end
        u.latest=nil u.notes=nil
        seq+=1
        u.state="Checking..."
        u.hint="Checking GitHub. You can leave this menu and come back."
        u.waiting=vise.perf.now_ms()+18000
        if ready and listener~=false then
            local ok,result=pcall(events.emit,"inperpetuity.update.check",{id=seq})
            if ok and result~=false then return end
        end
        fail("Update check unavailable. You can still check from Install Perpetuity.exe.")
    end
    function u.refresh()
        if u.waiting and vise.perf.now_ms()>=u.waiting then
            fail("No response. Try again later or check from Install Perpetuity.exe.")
        end
        local changed=u.changed
        u.changed=nil
        return changed
    end
    return u
end
function M.load(w,padInput,C)
    local o=if type(w.options)=="table" then w.options else {}
    -- Upgrade the old label experiment once. Preserve an explicit Off and all later preferences.
    local prev=tonumber(o.names) or 2
    local names=if o.labelVersion==3 then prev elseif prev==1 then 1 elseif o.labelVersion==2 and prev>2 then 3 else 2
    local who=if o.labelVersion==3 then tonumber(o.who) or 1 elseif o.labelVersion~=2 then 1 elseif prev==3 then 4 elseif prev==4 then 3 else 1
    w.options={sites=o.sites~=false,names=math.clamp(math.floor(names),1,3),who=math.clamp(math.floor(who),1,4),labelVersion=3,alerts=o.alerts~=false,receipts=o.receipts~=false,testMode=if type(o.testMode)=="boolean" then o.testMode else nil}
    w.options.opacity=math.clamp(math.floor((tonumber(o.opacity) or 100)/10+.5)*10,20,100)
    w.options.nameRange=C.nameRanges[table.find(C.nameRanges,o.nameRange) or 1]
    w.options.nameSize=C.nameSizes[table.find(C.nameSizes,o.nameSize) or 3]
    w.options.nameHeight=C.nameHeights[table.find(C.nameHeights,o.nameHeight) or 3]
    w.options.discovered=o.discovered==true
    w.options.searchTips=o.searchTips~=false
    w.options.easy=o.easy==true
    w.options.diagnostics=o.diagnostics==true
    w.options.sounds=o.sounds~=false
    w.options.menuKey=padInput.bind(o.menuKey)
end
function M.view(v,w,S,cfg,ui,slot,operations,padInput)
    if ui.features then Features.view(v,ui,w) return end
    local o=ui.setting or w.options
    v.editing=ui.setting~=nil
    v.title="Options"
    v.slot=slot
    v.installed=installed
    local u=ui.updates
    -- The campaign's saved choice wins; a campaign without one uses the build default.
    local testMode=if type(o.testMode)=="boolean" then o.testMode else cfg.testMode~=false
    v.hotkeys,v.activeKey=padInput.hotkeys,padInput.keyName
    local seen=0
    for _,i in ipairs(operations) do if S.discovered(w,i) then seen+=1 end end
    local found,_,total=S.explored(w)
    local iconText=if o.sites then found.." of "..total.." operations visible, "..(total-found).." hidden; "..seen.." discovered by you. Approach an operation to discover it. Changed owners and tracked sites or disputes always stay visible."
        else "Only tracked sites and disputes stay on the game map. "..seen.." of "..total.." operations discovered by you so far."
    v.settings={
        {"Gameplay","Open","Choose Contracts only or switch features on and off individually for this campaign."},
        {"Operation icons",if o.sites then "Discovered sites" else "Tracked only",iconText},
        {"Floating names",({"Off","During Focus","Constant"})[o.names],"Hold binoculars steady to record a person in People. Their name stays visible within your normal range. Off hides labels and stops new sightings."},
        {"Show names for",({"Everyone nearby","Gang members","Nearby leaders","Contract targets"})[o.who],"Choose whose names you see. Gang members includes your crew. Everyone nearby also includes civilians and animals you interact with."},
        {"Label opacity",o.opacity.."%","Adjust names, roles and disposition together. Lower values make the text more transparent."},
        {"Name distance",o.nameRange.." m","Applies after lowering binoculars. Binocular range starts at 150 m and increases with zoom up to 300 m. Both require a clear view."},
        {"Label size",o.nameSize.."%","Resize floating names and details, including through binoculars. The default is 90%. Choose 100% for the original size."},
        {"Label height",if o.nameHeight==0 then "0" else string.format("%+d",o.nameHeight),"Raise or lower the whole label above each head. Positive values move it up. Zero restores the usual position."},
        {"Brief alerts",if o.alerts then "On" else "Off","Show jobs, disputes and takeovers. At hostile sites, see the owner and remaining defenders."},
        {"Last credit",if o.receipts then "On" else "Off","Show the latest confirmed BuckMe deposit in the corner of Contracts."},
        if cfg.hunts then {"Search reminders",if o.searchTips==false then "Off" else "On","Show a reminder when you enter a contract area."} else {"Contract sites",if o.discovered then "Discovered only" else "All "..#operations,seen.." of "..#operations.." discovered. Visit a site in free roam and let its local gang appear. Existing offers and jobs stay open."},
        {"Easy contract mode",if o.easy then "On" else "Off","Show the crosshair as soon as you accept a contract. It points to the search area from a distance and follows the target once they appear."},
        {"Site diagnostics",if o.diagnostics then "On" else "Off","Show nearby ownership, GTA objectives, regrouping and guard counts in the lower right."},
        {"Menu and event sounds",if o.sounds~=false then "On" else "Off","Play a short sound when you open the menu, receive a contract or hear major news."},
        {"Map Key","Open","See which gang owns each crest and how to recognize raids, encounters and contract markers."},
        {"Menu hotkey",o.menuKey,"Choose the key that opens and closes Perpetuity in this save slot. The controller shortcut stays the same."},
        {"Test mode",if testMode then "On" else "Off","Temporarily divide the purchase prices of fronts, homes and garages by 1000 for manual testing. Resale values follow the price paid. Rent, upkeep and other costs stay unchanged."},
        {"Check for updates",u.state,u.hint},
        {"Restart mod",if ui.restartConfirm then "Confirm restart" else "Perpetuity",
            ui.restartError or (if ui.restartConfirm then "Restart now? Your campaign will be saved. Nearby characters may return in new positions. Go back to cancel."
                else "Save and restart Perpetuity without leaving GTA. Contracts, territory and earnings carry over. Nearby encounters can restart."),true},
        {"Reset campaign",if ui.resetConfirm then "Confirm reset" else "Erase campaign",
            ui.resetError or (if ui.resetConfirm then "Erase everything now? Territory, crew, fronts, cash, journal, reports and news for this save slot will be permanently deleted. This cannot be undone. Go back to cancel."
                else "Erase this save slot's Perpetuity campaign and start a brand-new one. GTA saves, money already paid into your bank and other Story Mode slots are untouched."),true},
    }
    if not Features.on(w,"sites") then
        v.settings[2][3]="Operations are paused. Your choice takes effect when you turn them back on in Gameplay."
        v.settings[13][3]=v.settings[2][3]
    end
    if Features.on(w,"only") then
        v.settings[4][3]="Contracts only limits labels to targets. Turn it off in Gameplay to use this selection."
    end
    v.selected=ui.option
    v.nav="Setting"
    v.primary=if ui.option==#v.settings-1 then (if ui.restartConfirm then "Confirm" else "Restart") elseif ui.option==#v.settings then (if ui.resetConfirm then "Confirm" else "Reset") elseif ui.option==1 or ui.option==15 then "Open" elseif ui.option>=3 and ui.option<=8 or ui.option==16 then "Choose" else "Toggle"
    if ui.option==checkRow then
        v.update=u
        v.primary=if u.waiting then nil elseif u.state=="Not checked" then "Check" else "Check again"
    end
    if ui.setting then v.nav="Value" v.primary="Apply" v.back="Cancel" end
    if ui.restartConfirm or ui.resetConfirm then v.back="Cancel" end
end
function M.apply(ui,w,S,cfg,map,save,padInput,rt)
    local o=w.options
    if ui.option==2 then o.sites=not o.sites map.resetSites(w.job and w.job.active and w.job.site)
    elseif ui.option>=3 and ui.option<=8 or ui.option==16 then
        if not ui.setting then ui.setting=table.clone(o) return end
        w.options=ui.setting
        if ui.option==16 then
            if not save() then w.options=o return end
            padInput.bind(w.options.menuKey,rt.notices)
            ui.setting=nil
            return
        end
        ui.setting=nil
    elseif ui.option==9 then o.alerts=not o.alerts rt.notices=nil
    elseif ui.option==10 then o.receipts=not o.receipts
    elseif ui.option==11 then
        if cfg.hunts then o.searchTips=o.searchTips==false else S.filterOffers(w,not o.discovered) end
    elseif ui.option==12 then o.easy=not o.easy
    elseif ui.option==13 then o.diagnostics=not o.diagnostics
    elseif ui.option==14 then o.sounds=not o.sounds
    elseif ui.option==17 then
        local current=if type(o.testMode)=="boolean" then o.testMode else cfg.testMode~=false
        local on=not current
        cfg.testMode=on
        o.testMode=on
    else return end
    save()
end
function M.input(ui,dy,dx,enter,padInput,C,action)
    if dy~=0 then ui.restartConfirm=nil ui.restartError=nil ui.resetConfirm=nil ui.resetError=nil end
    if ui.setting then
        local temp=ui.setting
        if enter then action(true)
        elseif dx~=0 then
            if ui.option==3 then temp.names=(temp.names-1+dx)%3+1
            elseif ui.option==4 then temp.who=(temp.who-1+dx)%4+1
            elseif ui.option==5 then temp.opacity=20+(temp.opacity-20+dx*10)%90
            elseif ui.option==16 then
                local keys=padInput.hotkeys
                temp.menuKey=keys[(table.find(keys,temp.menuKey)-1+dx)%#keys+1]
            else
                local field=({"nameRange","nameSize","nameHeight"})[ui.option-5]
                local values=C[field.."s"]
                temp[field]=values[(table.find(values,temp[field])-1+dx)%#values+1]
            end
        end
    elseif dy<0 and ui.option==1 then ui.tabs=true
    elseif dy~=0 then ui.option=math.clamp(ui.option+dy,1,resetRow)
    elseif ui.option==1 then
        if enter then ui.features=1 padInput.gate() end
    elseif ui.option==15 then
        if enter then ui.legend=true padInput.gate() end
    elseif ui.option==checkRow then
        if enter then ui.updates.check() end
    elseif ui.option==checkRow+1 then
        if enter then
            ui.restartError=nil
            if ui.restartConfirm then ui.restartConfirm=nil ui.restart=true
            else ui.restartConfirm=true end
        end
    elseif ui.option==resetRow then
        if enter then
            ui.resetError=nil
            if ui.resetConfirm then ui.resetConfirm=nil ui.reset=true
            else ui.resetConfirm=true end
        end
    elseif enter then action(true) end
end
return M
