-- Contract-specific rules. All handles, sampling clocks and partial stakeouts
-- belong to a visit. Identity, terms and the outcome survive the visit.
return function(C,cfg,S)
    local D={}
    function D.read(p)
        return if S.rivalRead and p then S.rivalRead(p.uid) else nil
    end
    function D.cool(w,p)
        local r=D.read(p)
        return r and r.spared and r.pressure<0 and w.jobs-r.spared<2
    end
    -- Reserve an occasional offer for someone with actual unfinished business.
    -- Preserve the discovered-sites filter, real leadership and deferred jobs.
    function D.personal(w,fresh)
        if w.jobs%3~=2 then return end
        local best,score=nil,-1
        for i,b in ipairs(w.bases) do
            if not fresh(i,b) or b.head.fallen then continue end
            local p=b.head
            local r=D.read(p)
            if (not p.tier and not (r and r.pressure>0)) or (S.peaceful and S.peaceful(p.uid)) then continue end
            local n=(p.tier or 0)*4+(p.grudge or 0)+(if r and r.pressure>0 then 5 else 0)
            if n>score then best,score=i,n end
        end
        return best
    end
    function D.terms(w,j,p,first)
        if first then return end
        local r=D.read(p)
        local k
        if r and r.pressure>0 then
            k="solo"
        elseif w.jobs%4==1 then k="study"
        elseif w.jobs%4==2 and cfg.streetGroups and cfg.encounters then k="public"
        elseif w.jobs%4==3 then k="solo" end
        if not k then return end
        -- A public opportunity requires time to leave and wait for a street.
        if k=="public" and j.bonuses[1]=="fast" then j.bonuses[1]="cold" end
        j.bonuses[2]=k j.flags[k]=true
    end
    function D.start(w,j,p)
        if j.active then return end
        local r=D.read(p)
        if r and r.escort then
            j.prepared=true
            j.escortCount=if j.rank=="Boss" then 4 else 3
        end
    end
    function D.contact(j,withGuard)
        if j.flags.solo and withGuard then j.flags.solo=false end
    end
    function D.finish(j,street)
        if j.flags.public then j.flags.public=street==true end
        if j.flags.study then j.flags.study=j.scouted==true end
    end
    -- A single short record per location, separate from ownership changes.
    -- A leader can be spared, survive a contract, or die away from the site
    -- without changing who owns the operation.
    function D.record(w,j,outcome)
        local site=tostring(j.site)
        local row=table.concat({site,math.floor(w.world),j.uid,outcome,(j.name:gsub("[~|]"," "))},"|")
        w.contractSites="~"..row..((w.contractSites or ""):gsub("~"..site.."|[^~]*",""))
    end
    function D.last(w,i)
        if type(w.contractSites)~="string" then return end
        local at,uid,event,name=w.contractSites:match("~"..i.."|(%d+)|(%d+)|(%w+)|([^~]+)")
        if not at then return end
        local label=({mercy="Spared",escape="Survived a contract",street="Street contract",site="On-site contract"})[event]
        if label then return label.."   /   "..name.."   /   "..S.city.age(w.world-tonumber(at)) end
    end
    function D.survey(w,s,j,rt,h,call,pos,open)
        if j.scouted or w.t<(s.scanAt or 0) then return end
        local now=w.t
        s.scanAt=now+.2
        if not h or s.alert or open or not j.flags.quiet or not j.flags.clean or s.battle
            or call("ENTITY::IS_ENTITY_DEAD","h->b",h)~=false
            or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false then s.study=nil return end
        local x,y,z=pos(h)
        local d=z and ((x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2)
        if not d or d<18^2 or d>85^2 or call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)~=true
            or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)~=true then
            s.study=nil return
        end
        local v=s.study
        if not v or v.h~=h or v.job~=j or now-v.last>.6 then
            s.study={h=h,job=j,since=now,last=now}
            return
        end
        v.last=now
        if now-v.since<5 then return end
        s.study=nil
        j.scouted=true
        if not j.hunt and cfg.streetGroups and cfg.encounters then j.outing=true end
        rt.dirtyAt=math.min(rt.dirtyAt or now,now)
        S.say(w,"Contracts",if j.outing then "Route spotted. Get over 260 m from all sites for a street opportunity." else "Target studied. Stay out of sight.")
    end
    function D.hint(w,j)
        if not j.active then return end
        if j.hunt then
            if not j.hunt.found then return S.hunts.reminder end
            if j.scouted then return "Target identified and studied." end
            return "Target identified. Watch unseen for 5s at 18–85 m to study."
        end
        if j.scouted then
            if j.outing then return "Stay over 260 m from all operations and within 1.25 km of the target site." end
            return "Target studied. A site kill can open a claim."
        end
        if j.flags.quiet and j.flags.clean then
            return "Watch unseen for 5s at 18–85 m"..(if cfg.streetGroups and cfg.encounters then " for a street opportunity." else ".")
        end
        return "Question a living, incapacitated target on site to spare them for $0."
    end
    return D
end
