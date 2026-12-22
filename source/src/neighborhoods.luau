-- Civilian catchments use fixed local POIs, never current territory,
-- appearance, or the relationship system. Each has a mixed visiting population.
local landmarks={
    {"Guardia",-1053,212},{"Guardia",-1298,443},{"Guardia",-1829,357},
    {"Guardia",-2750,918},{"Guardia",-2068,1145},
    {"S4S",-1134,1208},{"S4S",-629,1645},{"S4S",-622,1918},
    {"PTT",-1411,-1281},{"PTT",-1707,-1772},{"PTT",-1653,-2047},{"PTT",-1756,-2422},
    {"M7",-2966,-3442},{"M7",-2613,-3592},{"M7",-2574,-3051},{"M7",-2223,-3188}
}
local mix={"General","Guardia","S4S","PTT","M7","Polilla"}
local function district(x,y)
    local best,key=625^2,nil
    if x and y then
        for _,p in ipairs(landmarks) do
            local d=(x-p[2])^2+(y-p[3])^2
            if d<best then best,key=d,p[1] end
        end
    end
    return key
end
local function combine(words,more)
    local seen,list={},{}
    for _,source in ipairs({string.split(words," "),more or {}}) do
        for _,v in ipairs(source) do
            if v~="" and not seen[v] then
                table.insert(list,v)
                seen[v]=true
            end
        end
    end
    return list
end
return function(C,data)
    local pools={}
    for id,r in pairs(data) do
        local g=C.groups[id] or C.groups.Crew
        pools[id]={combine(r[1]),combine(r[2],g.first),combine(r[3],g.last)}
    end
    for id,g in pairs(C.groups) do
        if g.first and not pools[id] then
            pools[id]={pools.General[1],combine(data.General[2],g.first),combine(data.General[3],g.last)}
        end
    end
    return function(w,used,labels)
        local cache={}
        local function keep(p)
            if not p or not p.name then return end
            local key=p.name:lower()
            used[key]=true
            -- The campaign can have saved before its journal. Preserve a
            -- repaired roster name if the corresponding journal is stale.
            if p.uid and key~="" and not labels[key] and not cache[p.uid] then cache[p.uid]=p.name end
        end
        for _,b in ipairs(w.bases) do
            keep(b.head) keep(b.localMember)
            for _,p in ipairs(b.vets or {}) do keep(p) end
        end
        for _,list in ipairs({w.crew or {},w.locals or {},w.displaced or {},w.links or {}}) do
            for _,p in ipairs(list) do keep(p) end
        end
        keep(w.job)
        return function(id,owner,male,x,y)
            if cache[id] then return cache[id] end
            local n=(48271*id+43)%2147483647
            local function roll(limit)
                n=(n*48271)%2147483647
                return n%limit+1
            end
            local who=if male==false then 1 elseif male==true or owner~="Civilian" then 2 else roll(2)
            local family=pools[owner]
            local area=not family and district(x,y)
            local localPool=family or (area and roll(100)<=75 and pools[area])
            local function draw(pool)
                local given,last=pool[who],pool[3]
                local a,b=given[roll(#given)],last[roll(#last)]
                local name=a.." "..b
                local key=name:lower()
                if a==b or used[key] then return end
                used[key]=true
                cache[id]=name
                return name
            end
            -- Bounded work even with a full journal or a long session in one block.
            for k=1,64 do
                local pool=if localPool and k<=16 then localPool
                    elseif not area and not family and k<=8 and roll(2)==1 then pools.General
                    else pools[mix[roll(#mix)]]
                local name=draw(pool)
                if name then return name end
            end
            local p=localPool or pools.General
            local name=p[who][roll(#p[who])].." "..p[3][roll(#p[3])].."-"..p[3][roll(#p[3])]
            cache[id]=name used[name:lower()]=true
            return name
        end,cache
    end
end
