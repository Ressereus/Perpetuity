-- Reinforcements must belong to the current defenders. People resolves
-- faction models, previously seen members and GTA's own faction labels.
local raid={}
function raid.discover(w,s,rt,call,exists,dead,pos,closest,ownerOf,register,radius,crew)
    if w.t<(s.sweepAt or 0) then return end
    s.sweepAt=w.t+.38
    local c=s.center
    local n=s.search or 0
    s.search=n+1
    local rad=if n%3==0 then 0 elseif n%3==1 then 19 else math.min(37,radius-10)
    local x,y,z=c.x+math.cos(n*2.4)*rad,c.y+math.sin(n*2.4)*rad,c.z
    if n%4==0 and (rt.x-c.x)^2+(rt.y-c.y)^2<radius^2 then x,y,z=rt.x,rt.y,rt.z end
    local checked={}
    local function member(h)
        if not h or checked[h] or h==rt.me or s.roster[h] or (rt.guard and rt.guard.h==h)
            or (rt.outside and rt.outside[h]) or not exists(h) or dead(h)~=false then return end
        checked[h]=true
        local u,v,q=pos(h)
        if not q or (u-c.x)^2+(v-c.y)^2>radius^2 or math.abs(q-c.z)>12 then return end
        if call("PED::IS_PED_HUMAN","h->b",h)~=true or call("PED::_IS_PED_A_COP","h->b",h)~=false
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then return end
        local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        if type(id)~="string" or id=="" then return end
        local owner=ownerOf(h,id:upper())
        if owner~=s.owner then
            if crew and s.owner==crew and owner then
                -- Pass a lead, never an order. People checks authored posts,
                -- ongoing fights, truces and the current identity first.
                s.flank=s.flank or {}
                if #s.flank<8 then table.insert(s.flank,h) end
            end
            return
        end
        register(s,h,s.owner,"guard",true,true)
    end
    local capacity,attack=0,{}
    for _,p in ipairs(rt.actors) do
        if p.down then continue end
        if p.role~="raider" then capacity+=1
        elseif not p.prone then table.insert(attack,p.h) end
    end
    local function sweep(u,v,q,flank)
        if not q or capacity>=18 or #rt.actors>=48 then return end
        local nearby=rt.candidates and rt.candidates(u,v,q,16)
        if not nearby or #nearby==0 then
            if not closest then return end
            -- A closest-ped probe on the raider's own feet returns himself.
            if flank then u+=6*math.cos(n*2.4) v+=6*math.sin(n*2.4) end
            nearby={closest(u,v,q,16,true)}
        end
        for i=1,math.min(#nearby,8) do
            if capacity>=18 or #rt.actors>=48 then break end
            local before=#rt.actors
            member(nearby[(n*7+i-1)%#nearby+1])
            capacity+=#rt.actors-before
        end
    end
    -- Scan a moving flank alongside the regular site and player sweep.
    if #attack>0 then
        local h=attack[n%#attack+1]
        if exists(h) then
            local u,v,q=pos(h)
            sweep(u,v,q,true)
        end
    end
    sweep(x,y,z,false)
end

-- A combat order can be accepted even when the actor has no shot and
-- never moves. Let the game's pathfinder close the gap to a living target.
function raid.advance(w,s,rt,call,pos,engage)
    if w.t<(s.assaultAt or 0) then return end
    s.assaultAt=w.t+.44
    local attack,defend={},{}
    for _,p in ipairs(rt.actors) do
        if p.down or p.prone or p.killed or s.roster[p.h]~=p or p.h==rt.me or (rt.guard and p.h==rt.guard.h) then continue end
        if p.role=="raider" then
            if p.owner==s.owner or (s.battle and p.owner~=s.battle) then continue end
        elseif p.owner~=s.owner then continue end
        local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h)
        if type(model)~="string" or model=="" then continue end
        p.raidModel=p.raidModel or p.model or model:upper()
        if model:upper()~=p.raidModel:upper() then continue end
        local x,y,z=pos(p.h)
        if z then
            table.insert(if p.role=="raider" then attack else defend,{p=p,x=x,y=y,z=z,load=0})
        end
    end
    if #defend==0 or (#attack==0 and not (s.intruders and next(s.intruders))) then return end
    local function sight(h,row)
        return call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,row.p.h,true,false)
    end
    local function order(row,opposition,push)
        local p=row.p
        local best,score,dist=nil,math.huge,0
        local alt,second,range=nil,math.huge,0
        for _,other in ipairs(opposition) do
            local gap=math.sqrt((row.x-other.x)^2+(row.y-other.y)^2+(row.z-other.z)^2)
            -- Share distant objectives. In close contact, even an enemy
            -- already engaged by a teammate is an immediate threat.
            local close=gap<=12
            local weight=gap+(if close then math.min(2,other.load*.7)-9 else other.load*8)
            if p.objective==other.p.h then weight-=if close then 1 else 4 end
            if weight<score then
                alt,second,range=best,score,dist
                best,score,dist=other,weight,gap
            elseif weight<second then alt,second,range=other,weight,gap end
        end
        -- Bound LOS queries to two per actor, even at a crowded site.
        local clear=sight(p.h,best)
        if clear==false and alt and range<=math.max(16,dist+7) and sight(p.h,alt)==true then
            best,dist,clear=alt,range,true
        end
        best.load+=1
        local foe=best.p.h
        if p.objective~=foe then
            p.objective=foe p.closeAt=nil p.pushAfter=nil p.progressAt=w.t p.gap=dist
            p.against=nil p.nextTask=nil
        end
        if p.against==foe and call("PED::IS_PED_SHOOTING","h->b",p.h)==true then
            local current=not p.station and call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",p.h)
            if not current or current==foe then p.progressAt=w.t p.gap=dist return end
        end
        if dist<=p.gap-2 then p.progressAt=w.t p.gap=dist end
        local pressing=push and (clear==false and dist>4 or dist>16 and w.t-p.progressAt>3.8)
        if p.closeAt and w.t<p.closeAt and dist>4 and (clear==false or dist>13) then return end
        if pressing and not p.closeAt and w.t>=(p.pushAfter or 0) then
            p.closeAt=w.t+4.5 p.pushAfter=w.t+6
            p.against=nil p.nextTask=nil
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",p.h,foe,4500,if dist<=7 then 2 else 5,2)
            return
        end
        if p.closeAt then p.closeAt=nil p.progressAt=w.t end
        -- A combat flag can stay set on an idle ped. Give a fresh order
        -- after a stall, without restarting active fire or every animation.
        if p.against==foe then
            if w.t<(p.retryCombat or 0) then return end
            if w.t-p.progressAt<2.5 and call("PED::IS_PED_IN_COMBAT","h,h->b",p.h,foe)==true then return end
            p.against=nil p.nextTask=nil
        end
        engage(p,foe)
        p.retryCombat=w.t+2.5
    end
    for _,row in ipairs(attack) do order(row,defend,true) end
    -- An outsider never enters the roster, reinforcement count or result.
    -- Pair one nearby defender per verified threat and keep the other posts
    -- fighting the actual wave. Never chase passersby away from the site.
    if s.battle and s.intruders then
        for h,p in pairs(s.intruders) do
            if s.roster[h] or w.t>p.untilTime or h==rt.me or (rt.guard and h==rt.guard.h) or (rt.outside and rt.outside[h])
                or not p.victim
                or call("ENTITY::DOES_ENTITY_EXIST","h->b",h)~=true
                or call("ENTITY::IS_ENTITY_DEAD","h->b",h)~=false
                or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
                or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then continue end
            local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            if type(id)~="string" or id:upper()~=p.model then continue end
            local x,y,z=pos(h)
            if not z then continue end
            local enemy={p=p,x=x,y=y,z=z,load=0}
            local closest,best,alt,second=nil,math.huge,nil,math.huge
            for _,row in ipairs(defend) do
                if row.taken or row.p.owner==p.owner then continue end
                local d=(row.x-x)^2+(row.y-y)^2+(row.z-z)^2
                if d>38^2 then continue end
                if row.p.h==p.victim then d-=2000 elseif row.p.objective==h then d-=100 end
                if d<best then alt,second=closest,best closest,best=row,d
                elseif d<second then alt,second=row,d end
            end
            -- Two probes per entrant even on a large, crowded compound.
            if closest and sight(closest.p.h,enemy)~=true then
                closest=if alt and sight(alt.p.h,enemy)==true then alt else nil
            end
            if closest then
                closest.taken=true
                order(closest,{enemy},false)
            end
        end
    end
    if #attack>0 then
        for _,row in ipairs(defend) do if not row.taken then order(row,attack,false) end end
    end
end
return raid
