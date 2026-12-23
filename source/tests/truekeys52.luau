-- Offline only. Simulate keyboard edges, delayed GTA aliases and a real pad.
local Controller=require("../src/controller")
local ControlPass=require("../src/controlpass")
local key,button,alias
local function keyboard(k) return key==k end
local function physical(b) return button==b end
local input={is_down=keyboard,just_pressed=keyboard,pad_is_down=physical,pad_just_pressed=physical}
local blocked={}
local function call(name,_,group,id)
    if name=="0x6A8DA5B50C5DE432" then return alias==id end
    if name=="0xACD84A9C13C36472" then return 0 end
    assert(group==0 or group==2)
    assert(name=="PAD::DISABLE_CONTROL_ACTION" or name=="PAD::SET_INPUT_EXCLUSIVE")
    blocked[id]=true
end
local block,guard=ControlPass({native={call=call},input=input},error)
local function tick(capturing,k)
    key=k
    table.clear(blocked)
    if capturing then block() end
    guard(capturing,.02)
    for _,id in ipairs({0x43DBF61F,0x308588E6,0x37933367,0x22A3B800,0xC7B5340A,0x156F7119,
        0x911CB09E,0x4403F97F,0xAD7FCC5B,0x65F9EC5B,0x1F8EEF84,0x5418D8AB,
        0xCBD5B26E,0x110AD1D2,0xE624C062,0x91E9231C,0xE885EF16,0x17BEC168,0x8CC9CD42}) do
        assert(not blocked[id],"blocked menu navigation")
    end
end
for _,k in ipairs({"E","Q","A","SPACE","ENTER","BACKSPACE","RIGHT","LEFT","UP","DOWN"}) do
    tick(false,k) assert(not next(blocked),"captured free-roam "..k)
end
for k,id in pairs({Q=0x970EED9E,RIGHT=0x35FE20E3,LEFT=0xCD5E4FF4,UP=0x59E9DC49,DOWN=0x7DBCD016,BACKSPACE=0xF1142FE4}) do
    tick(true,k) assert(blocked[id],"unprotected action on "..k)
    tick(false) assert(not next(blocked),"unnecessary capture after "..k)
end
tick(true,"A")
assert(blocked[0x970EED9E],"AZERTY Q position unprotected")
tick(false) assert(not next(blocked),"unnecessary capture after A")
tick(true,"E")
assert(blocked[0x8FD015D8] and blocked[0x41AC83D1],"missing movement or loot guard")
for n=1,16 do
    tick(false)
    if n<=10 then assert(blocked[0x41AC83D1],"late E loot escaped") end
    assert(not blocked[0x8FD015D8] and not blocked[0x07CE1E61] and not blocked[0xF84FA74F],"movement, fire or aim leaked into release guard")
end
assert(not next(blocked),"E release guard failed to expire")
tick(true,"SPACE") tick(false)
assert(not next(blocked),"Space started an E release guard")

local pad=Controller(input,{padOpen=true},call,function() end)
local function sample(k,id,b)
    key,alias,button=k,id,b
    pad.sample(true,false,.02)
end
local function mirror(k,id,b)
    sample(k)
    assert(not pad.pressed(b))
    sample(nil,id)
    assert(not pad.pressed(b),"delayed GTA alias duplicated "..k)
    sample(nil,id)
    assert(not pad.pressed(b))
    for _=1,16 do sample() end
    sample(nil,nil,b)
    assert(pad.pressed(b),"real pad input lost after "..k)
    sample()
end
mirror("E",0x17BEC168,"RB")
mirror("Q",0xE885EF16,"LB")
mirror("A",0x17BEC168,"RB")
mirror("A",0xE885EF16,"LB")
mirror("SPACE",0xC7B5340A,"A")
print("PASS TrueKeys capture, E release window, menu controls, E/RB and Space/A aliases, real controller")
