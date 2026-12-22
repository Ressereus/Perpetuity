-- VISE loads string and buffer but omits Luau's optional utf8 library.
-- Validate the short localized names before sending them to the UI or save store.
return function(s)
    local i=1
    while i<=#s do
        local a=string.byte(s,i)
        i+=1
        if a<128 then continue end
        if a<194 or a>244 then return false end
        local n=if a<224 then 1 elseif a<240 then 2 else 3
        if i+n-1>#s then return false end
        local b=string.byte(s,i)
        if (a==224 and b<160) or (a==237 and b>=160) or (a==240 and b<144) or (a==244 and b>=144) then return false end
        for j=i,i+n-1 do
            local c=string.byte(s,j)
            if c<128 or c>191 then return false end
        end
        i+=n
    end
    return true
end
