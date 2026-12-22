-- VISE exposes keyboard edges, not a text-input event. Keep both input
-- paths on the same alphabet so every saved name is editable on a pad.
local Name={}
local limit=22
local rows={"1234567890","QWERTYUIOP","ASDFGHJKL'","ZXCVBNM-.,","!@$&()_+?="}
local actions={"Case","Space","Backspace","Cancel","Save"}
local last=#rows+1
local keys={}
for i=1,26 do
    local k=string.char(64+i)
    table.insert(keys,{k,k:lower(),k})
end
local shiftedDigits={[0]=")",[1]="!",[2]="@",[4]="$",[7]="&",[9]="("}
for i=0,9 do
    local k=tostring(i)
    table.insert(keys,{k,k,shiftedDigits[i]})
    table.insert(keys,{"NUMPAD"..k,k,k})
end
for _,key in ipairs({{"SPACE"," "," "},{"APOSTROPHE","'"},{"MINUS","-","_"},
    {"COMMA",","},{"PERIOD","."},{"EQUALS","=","+"},{"SLASH",nil,"?"}}) do
    table.insert(keys,key)
end

function Name.clean(value)
    if type(value)~="string" then return "" end
    local s=value:gsub("[^%w '.,!@$&()_+?=%-]",""):gsub(" +"," "):gsub("^ ","")
    return (s:sub(1,limit):gsub(" $",""))
end

function Name.open(currentName)
    return {text=if currentName=="Your crew" then "" else Name.clean(currentName),
        row=2,col=1,upper=true}
end

local function edit(s,key)
    if key=="Cancel" then return false end
    if key=="Save" then
        local text=Name.clean(s.text)
        if text~="" then return text end
        s.warning="Enter a crew name first"
    elseif key=="Case" then s.upper=not s.upper
    elseif key=="Backspace" then
        s.text=s.text:sub(1,-2)
        s.warning=nil
    else
        if key=="Space" then key=" " end
        if key==" " and (s.text=="" or s.text:sub(-1)==" ") then return nil end
        if #s.text>=limit then
            s.warning="Name is full"
        else
            s.text..=key
            s.warning=nil
        end
    end
    return nil
end

local function keyAt(s,row,col)
    if row==last then return actions[col] end
    local key=rows[row]:sub(col,col)
    return if s.upper then key else key:lower()
end

function Name.input(s,input,dx,dy,enter,gamepad)
    local pressed=input.just_pressed
    if pressed("ESC") then return false end
    if pressed("BACKSPACE") or pressed("DELETE") then return edit(s,"Backspace") end
    if not input.is_down("CTRL") and not input.is_down("ALT") then
        local shifted=input.is_down("SHIFT")
        for _,key in ipairs(keys) do
            if pressed(key[1]) then
                local ch=if shifted then key[3] else key[2]
                if ch then edit(s,ch) end
            end
        end
    end
    if enter then
        return edit(s,if gamepad then keyAt(s,s.row,s.col) else "Save")
    end
    -- Action keys span two columns. Preserve the exact column on a
    -- vertical round trip so a quick trip to Space doesn't drift left.
    local row=(s.row-1+dy)%last+1
    if row==last and s.row~=last then
        s.side=(s.col-1)%2
        s.col=math.ceil(s.col/2)
    elseif row~=last and s.row==last then
        s.col=2*s.col-1+s.side
    end
    s.row=row
    s.col=(s.col-1+dx)%(if row==last then #actions else #rows[row])+1
    return nil
end

function Name.draw(s,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac)
    local x,w=120,1200
    label("Crew name",x,137,300,white,heading(31))
    label(s.warning or "Type a name or select keys below",x+310,152,w-310,
        if s.warning then pink else muted,face(20),1)
    rect(x,192,w,80,rule,17,.56)
    label(if s.text=="" then "Your crew" else s.text,x+24,209,w-200,
        if s.text=="" then muted else white,face(39,true))
    label(tostring(#s.text).." / "..limit,x+w-144,220,120,
        if #s.text==limit then pink else muted,face(20,true),1)
    local letters,commands=face(28,true),heading(29)
    for row=1,last do
        local command=row==last
        local count=if command then #actions else #rows[row]
        local step=(w+8)/count
        local y=296+(row-1)*74+(if command then 12 else 0)
        for col=1,count do
            local key=keyAt(s,row,col)
            local selected=row==s.row and col==s.col
            local left=x+(col-1)*step
            rect(left,y,step-8,64,if selected then {.086,.427,.859} else rule,13,if selected then 1 elseif command then .4 else .66)
            local color=if selected then white elseif key=="Save" then mint
                elseif command then lilac else white
            label(key,left+8,y+16,step-24,color,if command then commands else letters,.5)
        end
    end
end

return Name
