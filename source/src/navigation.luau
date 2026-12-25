-- Outline symbols at the same optical size, with one moving selection.
return function(v,tabs,rect,dot,line,label,face,ink,muted,white,blue,accent,rail,order)
    local function symbol(i,x,y,c,bg)
        local function stroke(a,b,d,e) line(x+a,y+b,x+d,y+e,c,2.2) end
        local function box(a,b,w,h,r)
            rect(x+a,y+b,w,h,c,r)
            rect(x+a+2,y+b+2,w-4,h-4,bg,math.max(1,r-2))
        end
        local function person(a,b)
            dot(x+a,y+b-5,4.6,c)
            rect(x+a-8,y+b+1,16,9,c,5)
            rect(x+a-8,y+b+6,16,4,c,2)
        end
        if i==1 then
            box(-15,-10,30,21,4) stroke(-13,-7,0,2) stroke(0,2,13,-7)
        elseif i==3 then
            person(7,-1) dot(x-5,y-4,7,bg) rect(x-15,y,20,13,bg,6) person(-5,1)
        elseif i==4 then
            for k=-1,1 do
                local a,b=k*9-4.5,k==0 and -12 or -8
                stroke(a,b,a,b+20) stroke(a,b,a+9,-20-b) stroke(a,b+20,a+9,-b)
            end
            stroke(13.5,-12,13.5,8)
        elseif i==5 then
            box(-11,-13,22,27,5) dot(x,y-4,3.6,c) rect(x-6,y+1,12,7,c,3)
            for k=-1,1 do stroke(-14,k*7,-8,k*7) end
        elseif i==6 then
            box(-13,-11,26,23,3) rect(x-9,y-7,9,8,c,1)
            stroke(3,-6,9,-6) stroke(3,-1,9,-1) stroke(-9,6,9,6)
        elseif i==8 then
            rect(x-14,y-11,28,23,c,3)
            rect(x-14,y-11,28,5,c,2)
            for k=-1,1 do rect(x+k*7-2,y+1,4,10,bg,1) end
        elseif i==9 then
            stroke(-15,-1,0,-14) stroke(0,-14,15,-1)
            rect(x-11,y-2,22,15,c,2)
            rect(x-8,y,16,11,bg,1)
            rect(x-3,y+4,6,7,c,1)
        elseif i==10 then
            -- Tests: a short checklist, distinct from the Options sliders.
            for k=-1,1 do
                local yy=k*8
                stroke(-15,yy+1,-11,yy+5) stroke(-11,yy+5,-5,yy-3)
                stroke(2,yy,15,yy)
            end
        elseif i==11 then
            -- Bases: a command briefcase, distinct from the Fronts storefront and Living house.
            rect(x-7,y-12,14,9,c,4)
            rect(x-4,y-9,8,5,bg,1)
            rect(x-15,y-5,30,19,c,4)
            rect(x-13,y-3,26,15,bg,2)
            rect(x-3,y+1,6,7,c,1)
            dot(x,y+3,1.5,bg)
        else
            for k=-1,1 do
                local a=k*6
                stroke(-13,k*9,13,k*9)
                dot(x+a,y+k*9,4.5,c) dot(x+a,y+k*9,2,bg)
            end
        end
    end
    local x=266
    -- Ten tabs share the bar between the two shoulder hints. Widths are keyed
    -- by the stable tab id; the visible sequence comes from Display.order.
    -- Summed in any order, the row still ends before the right shoulder at x=1144.
    local widths={[1]=110,[3]=72,[4]=62,[5]=92,[6]=76,[7]=96,[8]=84,[9]=92,[10]=64,[11]=84}
    local function center(index)
        local at=266
        for _,i in ipairs(order) do
            if i==index then break end
            at+=widths[i]+4
        end
        return at+widths[index]*.5
    end
    local old=v.previous or v.tab
    local p=if v.previous then (1-(v.slide or 1))^3 else 0
    local w=widths[v.tab]+(widths[old]-widths[v.tab])*p
    local cx=center(v.tab)+(center(old)-center(v.tab))*p
    local fill=if v.tabs then blue else {.105,.195,.31}
    rect(cx-w/2,13,w,80,fill,20)
    for _,i in ipairs(order) do
        local title=tabs[i]
        local selected=i==v.tab
        local c=if selected then (if v.tabs then white else accent) else muted
        symbol(i,center(i),38,c,if selected then fill else ink)
        label(title,x,60,widths[i],c,face(20,true),.5)
        x+=widths[i]+4
    end
end
