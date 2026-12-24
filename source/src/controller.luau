-- GTA and VISE can report the same physical press on different ticks.
return function(input,cfg,call,log,events)
    local c={key=cfg.key,keyName=cfg.key,hotkeys={cfg.key,"F1","F2","Page Up","Page Down"}}
    local loggedPad=false
    local held,wait,neutral,first,age=nil,0,false,nil,0
    local directions={"DPAD_LEFT","DPAD_RIGHT","DPAD_UP","DPAD_DOWN"}
    local xbox={accept="A",back="B",tabs="LB / RB",ask="X",filter="X",stick="RS",acceptGlyph="a",backGlyph="b",askGlyph="x"}
    local playstation={accept="X",back="O",tabs="L1 / R1",ask="Square",filter="X",stick="R3",acceptGlyph="cross",backGlyph="circle",askGlyph="square"}
    local nintendo={accept="B",back="A",tabs="L / R",ask="Y",filter="Y",stick="RS",acceptGlyph="b",backGlyph="a",askGlyph="y"}
    local generic={accept="A/Cross",back="B/Circle",tabs="L1/R1",ask="X / Square",filter="X",stick="R3",acceptGlyph="cross",backGlyph="circle",askGlyph="square"}
    -- VISE ui_kit_game menu, script pad and frontend bindings, plus the
    -- script/menu right-stick click and dedicated left-stick controls.
    local aliases={
        DPAD_UP={0x911CB09E,0x0DC15ADD,0x6319DB71,0x8CFFE0A1,0x9CA97399},
        DPAD_DOWN={0x4403F97F,0xB1DA5574,0x05CA7C52,0x78114AB3,0x63898D36},
        DPAD_LEFT={0xAD7FCC5B,0x1AF81D9E,0xA65EBAB4,0x06C089D4},
        DPAD_RIGHT={0x65F9EC5B,0x82A9B758,0xDEB34313,0x5BDBE841},
        A={0x43DBF61F,0x37933367,0xC7B5340A},
        B={0x308588E6,0x22A3B800,0x156F7119},
        -- These buttons are tracked only for release before returning to GTA.
        X={0xFBD7B3E6,0xA4DB0458,0x6DB8C62F},
        Y={0xD596CFB0,0x771D6E13,0x7C0162C0},
        LB={0xCBD5B26E,0xE624C062,0xE885EF16},
        RB={0x110AD1D2,0x91E9231C,0x17BEC168},
        RS={0x89EA3FA5,0xD04E9FE2,0x9959A6F0},
        LT={0x2B314A1E,0xF84FA74F,0xF8982F00,0xC13A6564},
    }
    local down,edge,seen,keys,muted,pulse={},{},{},{},{},{}
    -- Use a single source per key. Delayed GTA actions must never repeat
    -- a physical press or carry an accept over to GPS.
    local bits={A=1,B=2,LB=4,RB=8,DPAD_UP=16,DPAD_DOWN=32,DPAD_LEFT=64,DPAD_RIGHT=128,RS=256,LT=512}
    local queryTap=false
    local watching,renew,ttl,mask,pending,coverage=false,0,0,0,0,0
    local function forget()
        ttl=0 mask=0 pending=0 coverage=0 queryTap=false
    end
    if events and events.on and events.emit then
        events.on("inperpetuity.pad.cross",function(msg)
            if not watching or type(msg)~="table" or type(msg.down)~="boolean" then return end
            if (msg.drive==true)~=(watching=="drive") then return end
            local full=type(msg.nav)=="number"
            if msg.query and watching~="query" then return end
            if watching=="query" then
                if not full then return end
                -- Older bridges only report Right. GTA still supplies L2.
                coverage=if msg.query then 640 else 128
            else
                coverage=if not full then 1 elseif watching=="drive" then 288 else 511
            end
            local current=if full then bit32.band(msg.nav,coverage) elseif msg.down then 1 else 0
            if ttl>0 then
                if current==640 and mask~=640 then queryTap=true end
                pending=bit32.bor(pending,bit32.band(current,bit32.bnot(mask)))
            else
                -- The initial report is a baseline. Don't reuse the opener
                -- or a button already held while moving into the menu.
                for key,flag in pairs(bits) do
                    if bit32.btest(current,flag) then muted[key]=true end
                end
            end
            mask=current
            ttl=.8
        end)
    end
    function c.listen(menu,dt,car,ask)
        if not events or not events.emit or not input.pad_connected then return end
        local want=false
        if (menu or (car and cfg.padOpen) or ask) and not input.pad_connected() then
            want=if menu then "menu" elseif car and cfg.padOpen then "drive" else "query"
        end
        renew-=dt or 0
        ttl=math.max(0,ttl-(dt or 0))
        if ttl==0 or want~=watching then forget() end
        if want~=watching or (want and renew<=0) then
            watching=want renew=.4
            pcall(events.emit,"inperpetuity.pad.watch",{active=want~=false,drive=if want=="drive" then true else nil,query=if want=="query" then true else nil})
        end
    end
    local mirrors={A="ENTER",B="BACKSPACE",DPAD_UP="UP",DPAD_DOWN="DOWN",DPAD_LEFT="LEFT",DPAD_RIGHT="RIGHT",RB="Q"}
    -- Driving can swap out the gameplay layer while the runner still has
    -- no raw pad. Read the mapped actions before falling back to script
    -- buttons. Frontend navigation and stick axes would also match steering.
    local driving={
        DPAD_DOWN={0x0F39B3D4,0x972F8D1E}, -- radar mode, character wheel
        RS={0xCAE9B017,0x7DA48D2A}, -- INPUT_VEH_LOOK_BEHIND, INPUT_FRONTEND_RS
    }
    local function sample(b,limit,car)
        local raw=input.pad_is_down(b)
        local state=raw
        local src=if car then "VISE vehicle" else "VISE"
        local bit=bits[b]
        local direct=ttl>0 and bit and bit32.btest(coverage,bit) and not raw
        if direct then
            src=if car then "DualSense vehicle" else "DualSense"
            state=bit32.btest(mask,bit)
        elseif not raw then
            for i,h in ipairs(aliases[b]) do
                if limit and i>limit then break end
                if call("0x6A8DA5B50C5DE432","i32,u32->b",0,h)==true then
                    state=true src=if car then "GTA vehicle "..i else "GTA" break
                end
            end
            if car and not state then
                for i,h in ipairs(driving[b]) do
                    if call("0x6A8DA5B50C5DE432","i32,u32->b",0,h)==true then
                        state=true src="Vehicle action "..i break
                    end
                end
                if not state then
                    local value=call("0x13ADF63AA47B2F63","i32,u32->f32",0,aliases[b][2])
                    state=type(value)=="number" and value>.55
                    src="Vehicle script"
                end
            end
        end
        -- Vodka and TrueKeys can echo keyboard presses through different GTA aliases.
        local k=mirrors[b]
        local key=k and (input.is_down(k) or input.just_pressed(k))
        if b=="DPAD_RIGHT" or (b=="RB" and not raw) then key=key or input.is_down("E") or input.just_pressed("E") end
        if not raw then
            if b=="A" then key=key or input.is_down("SPACE") or input.just_pressed("SPACE") end
            if b=="LB" then key=key or input.is_down("Q") or input.just_pressed("Q") or input.is_down("A") or input.just_pressed("A") end
            if b=="RB" then key=key or input.is_down("A") or input.just_pressed("A") end
        end
        local tapped=input.pad_just_pressed(b)
        if direct then
            tapped=bit32.btest(pending,bit)
            pending=bit32.band(pending,bit32.bnot(bit))
            -- A release and another tap can both arrive between game ticks.
            muted[b]=state and not tapped and muted[b]
            edge[b]=tapped
        else
            muted[b]=state and (key or keys[b] or muted[b] or (not raw and pulse[b]))
            edge[b]=(state or tapped) and not down[b] and not muted[b]
        end
        pulse[b]=tapped and not state
        keys[b]=key
        down[b]=state
        if edge[b] and not seen[src..b] then
            seen[src..b]=true
            log("Pad "..src.." / "..b.." / "..tostring(input.pad_type and input.pad_type()))
        end
    end
    local x,y,vehicle=0,0,false
    function c.sample(menu,car,dt,ask)
        vehicle=not not car
        c.listen(menu,dt,car,ask)
        if not menu then
            if cfg.padOpen then sample("DPAD_DOWN",3,car) sample("RS",nil,car) end
            sample("LT")
            if down.LT or watching=="query" then sample("DPAD_RIGHT",3) else down.DPAD_RIGHT=false edge.DPAD_RIGHT=false end
            return
        end
        for b in pairs(aliases) do sample(b) end
        x=if input.pad_axis then input.pad_axis("LX") else 0
        y=if input.pad_axis then -input.pad_axis("LY") else 0
        if math.max(math.abs(x),math.abs(y))<=.30 then
            x=call("0xACD84A9C13C36472","i32,u32->f32",0,0x1F8EEF84) or 0
            y=call("0xACD84A9C13C36472","i32,u32->f32",0,0x5418D8AB) or 0
        end
    end
    function c.question()
        local hit=queryTap or (down.LT and edge.DPAD_RIGHT)
        queryTap=false
        return hit
    end
    function c.help()
        sample("DPAD_LEFT",3)
        return edge.DPAD_LEFT
    end
    function c.pressed(b) return edge[b] end
    function c.down(b) return down[b] or input.pad_is_down(b) end
    function c.labels()
        local kind=if input.pad_type then input.pad_type() else nil
        local name=if input.pad_name then input.pad_name() else nil
        if not loggedPad then
            loggedPad=true
            if log then log("Pad identity / type="..tostring(kind).." / name="..tostring(name).." / backend="..tostring(input.pad_backend and input.pad_backend())) end
        end
        if type(name)=="string" then
            local n=name:lower()
            if n:find("dualsense",1,true) or n:find("dualshock",1,true) or n:find("playstation",1,true) or n:find("ps5",1,true) or n:find("ps4",1,true) or n:find("wireless controller",1,true) or n:find("sony",1,true) then return playstation end
            if n:find("xbox",1,true) or n:find("xinput",1,true) then return xbox end
            if n:find("nintendo",1,true) or n:find("switch",1,true) or n:find("joy-con",1,true) then return nintendo end
        end
        if kind=="dualsense" or kind=="dualshock" then return playstation end
        if kind=="nintendo" then return nintendo end
        if kind=="xbox" then return xbox end
        -- Vodka's GameInput fallback reports a PS5 pad as a generic
        -- "GameInput Controller". Its face buttons arrive in PlayStation
        -- positions (Square is reported as X), so use PlayStation prompts.
        if kind=="generic" and input.pad_backend and input.pad_backend()=="gameinput" then return playstation end
        if ttl>0 then return playstation end
        return generic
    end
    function c.opener()
        if not cfg.padOpen then return c.keyName end
        local chord=c.labels().stick.." + D-pad Down"
        -- Vodka can send GTA controls without reporting a connected pad to VISE.
        if input.pad_connected and input.pad_connected() then return chord end
        return chord.."   /   "..c.keyName
    end
    function c.openHint()
        return "Press "..c.opener():gsub("   /   "," or ").." to open."
    end
    -- Keep the readable key name in this campaign. VISE uses PAGEUP and
    -- PAGEDOWN without spaces. Never pass a raw save value to input.
    local waiting=false
    function c.bind(key,notices)
        c.keyName=c.hotkeys[table.find(c.hotkeys,key) or 1]
        c.key=c.keyName:upper():gsub(" ","")
        waiting=input.is_down(c.key)
        for _,n in ipairs(notices or {}) do
            if n.title=="Perpetuity loaded" then n.body=c.openHint()
            elseif n.title=="New message from "..cfg.broker then n.shortcut=c.opener() end
        end
        return c.keyName
    end
    function c.keyPressed()
        if waiting then waiting=input.is_down(c.key) return false end
        return input.just_pressed(c.key)
    end
    function c.reset()
        first=nil held=nil neutral=false
    end
    -- Prompt stick first. Input events can still reach the mod in either order.
    function c.open(dt)
        if not cfg.padOpen then return false end
        local a,b="DPAD_DOWN","RS"
        local left,right=edge[a],edge[b]
        age+=dt
        if first and (age>(if first==b and not vehicle then .8 else .18) or not down[first]) then first=nil end
        if (left and right) or (first==a and right) or (first==b and left) then
            c.reset()
            return true
        end
        if left or right then first=if left then a else b age=0 end
        return false
    end
    function c.gate()
        held=nil
        neutral=false
        for _,b in ipairs(directions) do if down[b] then neutral=true end end
        if math.max(math.abs(x),math.abs(y))>.30 then neutral=true end
    end
    -- One axis per step, with a lower release threshold so a shaky thumb won't double-step.
    function c.move(dt,repeatX,repeatY)
        local dx,dy,fresh,turned=0,0,false,false
        for i,b in ipairs(directions) do
            if edge[b] then
                fresh=true
                dx=if i==1 then -1 elseif i==2 then 1 else 0
                dy=if i==3 then -1 elseif i==4 then 1 else 0
                break
            end
        end
        if not fresh then
            if down.DPAD_LEFT and not muted.DPAD_LEFT then dx=-1
            elseif down.DPAD_RIGHT and not muted.DPAD_RIGHT then dx=1
            elseif down.DPAD_UP and not muted.DPAD_UP then dy=-1
            elseif down.DPAD_DOWN and not muted.DPAD_DOWN then dy=1
            else
                local ax,ay=math.abs(x),math.abs(y)
                if math.max(ax,ay)>(if held or neutral then .30 else .58) then
                    if ax>ay then dx=math.sign(x) else dy=math.sign(y) end
                    turned=held and ((dx~=0 and math.abs(held)==2) or (dy~=0 and math.abs(held)==1))
                        and math.max(ax,ay)>.58 and math.abs(ax-ay)>.25
                end
            end
        end
        if dx==0 and dy==0 then held=nil neutral=false return 0,0 end
        if neutral and not fresh then return 0,0 end
        neutral=false
        local dir=2*dy+dx
        if fresh or not held or dir==-held or turned then
            held=dir wait=.36
            return dx,dy
        end
        if dir~=held then return 0,0 end
        wait-=dt
        if wait<=0 and ((dx~=0 and repeatX) or (dy~=0 and repeatY)) then
            wait=.115
            return dx,dy
        end
        return 0,0
    end
    return c
end
