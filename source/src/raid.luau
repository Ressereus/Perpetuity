-- A local raid has its own cast. Residents always defend the site. Keep
-- quotas, losses and reinforcement timing in the campaign, never handles.
-- Minimum attackers by site. tests/waves4.luau recomputes every tier from
-- resident footprint, span, vertical range and number of authored positions.
-- Nova's observed opposition overrides its narrow footprint. La Cascara's
-- stacked floors explain why counting only the ground area missed it.
local attackers={
    [2]=6,[3]=6,[11]=6,[13]=6,[16]=6,[25]=6,[27]=6,[29]=6,[31]=6,[37]=6,[38]=6,
    [4]=8,[5]=8,[6]=8,[7]=8,[8]=8,[12]=8,[19]=8,[20]=8,[21]=8,[24]=8,[26]=8,[30]=8,[39]=8,
    [1]=10,[10]=10,[15]=10,[22]=10,[28]=10,[34]=10,[35]=10,
    [9]=12,[17]=12,[18]=12,[23]=12,[32]=12,[33]=12,[36]=12,
}
local defense={[6]=3,[8]=5,[10]=6,[12]=6}
local minGap,maxGap=8,25
local function pushGap(war) return maxGap-3*math.clamp(war.support or 0,0,3) end
local function new(C,NPC,rt,walkable,register,exists,dead,log,call)
    -- The map pin may sit behind a motel wall or over water at a dock.
    -- Approach from a flank of a live post on its own floor. Bound the
    -- snap so a route across the building cannot win the first probe.
    local function flank(s,n)
        local count=#rt.actors
        for j=1,count do
            local r=rt.actors[1+(n+j-1)%count]
            if r.owner~=s.owner or r.down or r.killed or r.prone or not exists(r.h) then continue end
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",r.h,true)
            if not z or (x-s.center.x)^2+(y-s.center.y)^2>38^2 then continue end
            local axis=math.atan2(rt.y-y,rt.x-x)
            local offset=1.1+(n%4-1.5)*.32
            for k=0,5 do
                local a=axis+(if (k+math.floor(n/4))%2==0 then offset else -offset)+k*.21
                local radius=if k<2 then 14 elseif k<4 then 10 else 16
                local u,v=x+radius*math.cos(a),y+radius*math.sin(a)
                local p=walkable(u,v,z,s.center,if k<2 then nil elseif k<4 then "terrain" else "mesh")
                if not p or p.interior or math.abs(p.z-z)>2.5 then continue end
                local d=(p.x-x)^2+(p.y-y)^2
                if d>=8^2 and d<=19^2 and (p.x-rt.x)^2+(p.y-rt.y)^2>=12^2 then return p end
            end
            return
        end
    end
    local function point(s,defending)
        local site=s.center
        local angle=math.atan2(site.y-rt.y,site.x-rt.x)
        local n=s.raidProbe or 0
        s.raidProbe=n+1
        if not defending then
            local p=flank(s,n)
            if p then return p end
        end
        -- Prefer one approach with room for the whole group, then widen the
        -- search around the operation. Each probe uses the contract ground checks.
        -- The inner three posts need wider angles to clear the director's
        -- 2.8 m search radius. The next three start on a second ring.
        local offset=if defending then (n%3-1)*.68 else (n%6-2.5)*.23
        for k=0,11 do
            local r=if defending then 5+3*(k%4)+math.min(18,math.floor(n/3)*6) else 19+5*(k%4)
            local a=angle+math.floor(n/6)*2.399963+offset+(if k<4 then .08*k else k*2.399963)
            local mode=if k<4 then nil elseif k<6 then "auto" elseif k<9 then "mesh" else "terrain"
            local p=walkable(site.x+math.cos(a)*r,site.y+math.sin(a)*r,site.z,site,mode)
            if p and not p.interior then return p end
        end
    end

    -- Start only once a resident or a newly created lead has been identified.
    -- Keep guard requests separate so loading one never delays the target scan.
    local pending=NPC.Director.new({auto_cleanup_on_unload=false})
    local function accompany(w,s,lead,staffing)
        -- A friendly guard belongs to this visit, never to an unrelated job.
        local j=if staffing then {} else w.job
        local title=if staffing then "Crew guard" else "Contract guard"
        local limit=if staffing then (if rt.independent then (defense[attackers[s.i]] or 3)-1 else 1) elseif j.rank=="Boss" then 4 elseif j.rank=="Captain" then 3 else 2
        local nextTry,remaining=w.t,j.escortCount or limit
        local existing,accepting
        local interior
        local sent,probe,tries,timeouts=0,0,0,0
        local missedLook=false
        local function loss()
            j.escortCount=math.max(0,(j.escortCount or limit)-1)
            rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
        end
        local function enlist(a)
            if a.onDefeat==loss then return end
            remaining-=1
            a.onDefeat=loss
            if a.killed then loss() end
        end
        local function posts(x,y,z)
            -- A local guard fills one post for the visit, even if they move
            -- away. Only confirmed casualties reduce the next visit's quota.
            for _,a in ipairs(rt.actors) do
                if remaining<=0 then break end
                if a.h~=lead and a.owner==s.owner and (a.role=="guard" or a.role=="officer")
                    and a.onDefeat~=loss and exists(a.h) then
                    local u,v,h=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",a.h,true)
                    if staffing and (a.down or a.prone or dead(a.h)~=false
                        or (a.staff and s.returningGuard)
                        or (a.resident and call("PED::IS_PED_FLEEING","h->b",a.h))) then continue end
                    -- A guard on another floor or out at the gate can defend
                    -- that post without displacing the foreman's own detail.
                    if h and math.abs(h-z)<=4 and (u-x)^2+(v-y)^2<=22^2 then
                        local room=call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",u,v,h)
                        if room==interior or ((not room or room<=0) and not interior) then enlist(a) end
                    end
                end
            end
        end
        local function nearby(x,y,z)
            -- The lead can be well outside the compound. A path search can
            -- also snap far away, so check its result against the actual lead.
            for k=1,5 do
                probe+=1
                local a,r=probe*2.399963,4+probe%5
                local mode=if k<=2 then nil elseif k==3 then "mesh" else "terrain"
                local p=walkable(x+r*math.cos(a),y+r*math.sin(a),z,s.center,mode)
                if p and math.abs(p.z-z)<=3.5 and (p.interior==interior or not staffing and tries>3) then
                    local d=(p.x-x)^2+(p.y-y)^2
                    if d>=9 and d<=14^2 then return p end
                end
            end
        end
        local function arrived(h,err)
            -- Never claim a resident who walked into the director's query.
            -- A newly spawned escort may already have been seen by the
            -- resident probe. Only the pre-request snapshot proves ownership.
            if h and existing[h] then pending:untrack(h) return end
            if not accepting or rt.scene~=s or rt.focus~=lead or (not staffing and w.job~=j)
                or w.bases[s.i].head.uid~=s.uid or w.bases[s.i].owner~=s.owner then return end
            if not h then
                missedLook=true
                -- Limit duplicate risk if an accepted creation arrives late.
                if err=="spawned ped did not arrive before timeout" then timeouts+=1 end
                nextTry=w.t+math.min(3,.4*tries)
                log(title.." deferred / "..s.center.label.." / "..tostring(err))
                return
            end
            if not s.roster[h] and remaining<=0 then pending:delete(h) return end
            pending:untrack(h)
            if not exists(h) then return end
            s.guest:track(h)
            if dead(h)==true then remaining-=1 loss() return end
            register(s,h,s.owner,"guard")
            if not s.roster[h] then return end
            if staffing then s.roster[h].onDuty=true end
            enlist(s.roster[h])
            tries=0
            sent+=1
            missedLook=false
            log(title.." arrived / "..s.center.label.." / "..sent)
        end
        return function(dt,active)
            local ended=not active or (not staffing and j~=w.job) or rt.focus~=lead or not exists(lead) or dead(lead)~=false
            -- GTA can flag a brief fall. Pause arrivals but keep this visit's
            -- filled posts and casualty count in case the lead gets back up.
            if ended or (s.roster[lead] and s.roster[lead].prone)
                or call("PED::IS_PED_INCAPACITATED","h->b",lead)==true then
                if pending:pending_count()>0 then
                    -- Collect a creation already queued last frame without
                    -- issuing a new request or adding it to a frozen takeover.
                    accepting=false
                    pending:tick(dt)
                    pending:cleanup("delete")
                end
                if active and ended then s.escort=nil end
                return
            end
            if w.t<nextTry then return end
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",lead,true)
            if not z then return end
            local room=call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z)
            interior=if room and room>0 then room else nil
            posts(x,y,z)
            if pending:pending_count()>0 then
                pending:tick(dt)
                if pending:pending_count()>0 or w.t<nextTry then return end
            end
            if remaining<=0 or timeouts>=2 then s.escort=nil return end
            local models=C.groups[s.owner].models
            local slot=2+(sent+tries)%(if staffing and rt.independent then #models-1 else 2)
            local alternate=if sent==0 and s.returningGuard then nil else C.pickWoman(s.owner,s.uid*31+sent)
            local model=if s.guardModel and sent==0 and not missedLook then s.guardModel
                elseif alternate and not missedLook and call("STREAMING::HAS_MODEL_LOADED","u64->b",alternate)==true then alternate
                else models[slot]
            if call("STREAMING::HAS_MODEL_LOADED","u64->b",model)~=true then
                model=models[if slot==2 then 3 else 2]
                if call("STREAMING::HAS_MODEL_LOADED","u64->b",model)~=true then nextTry=w.t+.25 return end
            end
            tries+=1
            local p=nearby(x,y,z)
            if not p then nextTry=w.t+math.min(1,.25*tries) return end
            existing=table.clone(s.roster)
            accepting=true
            pending:spawn_async({model=model,x=p.x,y=p.y,z=p.z,heading=math.atan2(p.x-x,y-p.y),
                snap_ground=false,behavior="none",block_non_temp_events=staffing,search_radius=2.8,
                async_candidates=if staffing and rt.staffCandidates then rt.staffCandidates(model) else rt.asyncCandidates,timeout_ms=3500},arrived)
            pending:tick(dt)
        end
    end

    local function standEasy(row)
        row.against=nil row.nextTask=nil row.objective=nil row.retryCombat=nil
        row.closeAt=nil row.pushAfter=nil row.gap=nil row.progressAt=nil
    end
    -- Finishing a defense is not leaving the block. Retain every defender
    -- (including the injured) under the site's normal cleanup director.
    local function standDown(s,winner)
        -- On a transfer only the incoming side stays. Detach the winning
        -- visitors before normal cleanup restores the outgoing site's posts.
        if winner then
            local kept={}
            for n=#rt.actors,1,-1 do
                local row=rt.actors[n]
                if row.role=="raider" and row.owner==winner and not row.down
                    and exists(row.h) and dead(row.h)==false then
                    s.wave:untrack(row.h)
                    standEasy(row)
                    row.blip=nil
                    row.role="guard" row.arrived=true
                    -- Only a winning raider who stays on the block becomes
                    -- a sentry. Station orders cannot attack rival posts.
                    if winner==C.player then
                        row.homePost=true
                        row.station=rt.independent
                    end
                    table.insert(kept,table.remove(rt.actors,n))
                end
            end
            return function(scene)
                scene.guest=NPC.Director.new({auto_cleanup_on_unload=false})
                for _,row in ipairs(kept) do
                    scene.guest:track(row.h)
                    scene.roster[row.h]=row
                    table.insert(rt.actors,row)
                end
            end
        end
        for n=#rt.actors,1,-1 do
            local row=rt.actors[n]
            if row.role=="raider" then
                if row.blip and not row.down then rt.marks:remove_blip(row.blip) end
                s.roster[row.h]=nil
                table.remove(rt.actors,n)
            else
                if row.reinforcement and s.wave then
                    s.wave:untrack(row.h)
                    s.guest=s.guest or NPC.Director.new({auto_cleanup_on_unload=false})
                    if exists(row.h) then s.guest:track(row.h) end
                    row.reinforcement=nil
                end
                standEasy(row)
            end
        end
        if s.wave then
            if rt.cleanupCast then rt.cleanupCast(s.wave) else s.wave:cleanup("delete") end
        end
        s.wave=nil s.sentLeader=nil s.battle=nil s.engaged=nil s.defenseSize=nil s.raiders=0
        s.intruders=nil s.flank=nil s.watchVisitor=nil
        s.priorLosses=nil s.raidProbe=nil s.raidStart=nil s.nextArrival=nil s.retries=nil s.guardFailures=nil
    end

    -- GTA doesn't repeat a spawn callback when a resident is still loaded
    -- on a quick return. Only reattach the same resident during this war.
    local function residents(s,war,leaving,radius)
        if leaving then
            local list={war=war}
            for _,row in ipairs(rt.actors) do
                if row.resident and not row.transferred and not row.down and exists(row.h) then
                    table.insert(list,{row.h,call("ENTITY::GET_ENTITY_MODEL","h->u64",row.h),row.role})
                end
            end
            rt.raidLocals=list
            return
        end
        local list=rt.raidLocals
        if not list or list.war~=war then return end
        rt.raidLocals=nil
        for _,v in ipairs(list) do
            local h=v[1]
            if not v[2] or not exists(h) or call("ENTITY::GET_ENTITY_MODEL","h->u64",h)~=v[2]
                or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then continue end
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            local p=s.center
            if z and (x-p.x)^2+(y-p.y)^2+(z-p.z)^2<=radius^2 then
                register(s,h,s.owner,if v[3]=="head" then "officer" else v[3],true)
            end
        end
    end

    -- Divide the remaining attackers evenly across groups of at most four.
    -- Keep at least one group in reserve on every new raid, even a 2+1.
    local function release(w,s,war,posts)
        local sent=war.released or 0
        local remaining=war.wave-sent
        local groups=math.max(if sent==0 then 2 else 1,math.ceil(remaining/4))
        local count=math.ceil(remaining/groups)
        war.released=sent+count
        war.nextPush=nil
        if war.released<war.wave then
            war.pushLoss=war.defeated
            war.pushPosts=posts
        else
            war.pushLoss=nil war.pushPosts=nil
        end
        rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
        log("Turf war / "..s.center.label.." / "..C.groups[war.attacker].label.." sending "..count
            .." / "..war.released.." of "..war.wave.." committed")
    end
    local function raid(w,s,war,dt,defenders)
        if w.war~=war then return end
        -- The remote countdown starts long before the site streams. Allow
        -- one late arrival enough time for both sides and their reserves.
        -- Never reset it on a return, a saved wave or an expired battle.
        local minimum=attackers[s.i] or 6
        local window=if minimum>8 or defenders>8 then 90 else 60
        if not war.wave and not war.extended and war.ends>w.t and war.ends<w.t+window then
            war.extended=true
            war.ends=w.t+window
            rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
            log("Turf war / "..s.center.label.." / late arrival, "..window.." seconds remaining")
        end
        local elapsed=w.t-(s.raidStart or s.since)
        if elapsed<2 then return end
        if s.wave and s.wave:pending_count()>0 then
            s.wave:tick(dt)
            return
        end
        -- A live raid still owes its remaining waves after the remote deadline.
        if w.t<(s.nextArrival or 0) then return end
        s.priorLosses=s.priorLosses or war.defeated
        local sent=s.raiders+s.priorLosses
        if war.wave and sent>=war.wave then return end
        -- Old saves without released already committed the full attacking force.
        -- Rebuild only surviving members of committed groups before advancing.
        local waiting=war.released and sent>=war.released
        if waiting and not war.nextPush then
            war.nextPush=w.t+pushGap(war)
            rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
        end
        -- A saved wave without a post count predates sized raids. It keeps
        -- its original three posts even when the site's new quota is higher.
        local quota=if war.wave then war.posts or 3 else defense[minimum]
        -- The opening detail includes residents, injured defenders and
        -- confirmed losses. Never refill a casualty by recounting survivors.
        local posts,onlyStaff=war.lost,true
        for _,row in ipairs(rt.actors) do
            -- Rows whose handles streamed out are marked down, unlike
            -- wounded posts (prone). Count confirmed deaths via war.lost.
            if row.role~="raider" and not row.down and not row.killed then
                posts+=1
                if not row.staff then onlyStaff=false end
            end
        end
        -- Transferred guards must stay members. Even at a fully staffed post,
        -- allow the current owner's officer to join the opening detail.
        local lead=(posts<quota or (onlyStaff and posts>war.lost)) and not rt.focus
            and not war.leaderDown and not s.sentLeader and not rt.failed
            and not w.bases[s.i].head.due and (s.owner==C.player or not s.original or s.stock)
        if not war.wave then
            if posts<quota and elapsed<2.5 then return end
            war.posts=quota
            war.wave=math.clamp(posts+(if lead then 1 else 0),minimum,12)
            log("Turf war / "..s.center.label.." / "..defenders.." defenders present, "..quota.." posts")
            release(w,s,war,math.max(quota,posts+(if lead then 1 else 0)))
        end
        if sent>=war.wave then return end
        local defending=(posts<quota or lead) and (s.guardFailures or 0)<3
        -- On re-entry the defending survivors still need their posts even
        -- when every raider in the previous group has already fallen.
        if waiting and not defending then
            if w.t<war.nextPush-pushGap(war)+minGap then return end
            if w.t<war.nextPush and war.defeated<=(war.pushLoss or war.defeated)
                and posts<=(war.pushPosts or posts) then return end
            release(w,s,war,posts)
        end
        lead=lead and defending
        local p=point(s,defending)
        if not p and defending then
            -- Use a wider outdoor position on the same side of the site.
            p=point(s,false)
        end
        if not p then
            s.nextArrival=w.t+.5
            if w.t>=(s.raidWarning or 0) then
                log("Turf war / "..s.center.label.." / looking for a clear arrival point")
                s.raidWarning=w.t+12
            end
            return
        end
        local owner=if defending then s.owner else war.attacker
        local models=C.groups[owner].models
        local index=if defending then posts+32 else sent
        local model=if lead then models[1] else models[2+(index+(s.retries or 0))%2]
        if not lead and (s.retries or 0)==0 then
            model=C.pickWoman(owner,math.floor(war.ends*10)*97+s.i*71+index) or model
        elseif lead and s.original then
            if C.isWoman(w.bases[s.i].head) then
                model=if (s.retries or 0)==0 then s.original else C.women[owner][1]
            elseif (s.retries or 0)==0 and call("STREAMING::HAS_MODEL_LOADED","u64->b",s.original) then model=s.original end
        end
        if defending and not lead and s.guardModel and posts==1 and (s.retries or 0)==0
            and call("STREAMING::HAS_MODEL_LOADED","u64->b",s.guardModel) then model=s.guardModel end
        s.wave=s.wave or NPC.Director.new({auto_cleanup_on_unload=false})
        s.nextArrival=w.t+.15
        local role=if lead then "officer" elseif defending then "guard" else "raider"
        local existing=table.clone(s.roster)
        local wave=s.wave
        -- Friendly reinforcements on either side use the same model-specific
        -- census as site staff. They only engage on explicit assault orders.
        local localCrew=owner==C.player
        wave:spawn_async({model=model,x=p.x,y=p.y,z=p.z,heading=math.atan2(p.x-s.center.x,s.center.y-p.y),
            snap_ground=false,behavior="none",block_non_temp_events=localCrew,search_radius=2.8,
            async_candidates=if localCrew and rt.staffCandidates then rt.staffCandidates(model) else rt.asyncCandidates,timeout_ms=3500},function(h,err)
            if h and (existing[h] or s.roster[h]) then wave:untrack(h) return end
            if rt.scene~=s or w.war~=war or s.wave~=wave then return end
            if not h or not exists(h) or dead(h)~=false then
                if defending then s.guardFailures=(s.guardFailures or 0)+1 end
                s.retries=(s.retries or 0)+1
                s.nextArrival=w.t+.5
                log("Turf war / "..s.center.label.." / arrival deferred / "..tostring(err))
                return
            end
            register(s,h,owner,role)
            local row=s.roster[h]
            if not row or row.owner~=owner or row.role~=role or row.resident then s.wave:untrack(h) return end
            if localCrew and not defending and call("PED::GET_PED_CONFIG_FLAG","h,i32->b",h,33)==true then
                row.attackFriends=true
                call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",h,33,false)
            end
            -- The director's "none" behavior does not grant equipment.
            -- Only prepare our own newly arrived fighters, never residents.
            local preset=NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
            if not row.station and preset and NPC.give_loadout then pcall(NPC.give_loadout,h,preset) end
            call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,2)
            for _,k in ipairs({7,8,65}) do call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,k,k==7) end
            call("PED::SET_PED_FLEE_ATTRIBUTES","h,i32,b->",h,0,false)
            s.retries=nil
            if defending then
                row.reinforcement=true
                if lead then s.sentLeader=h end
                log("Turf war / "..s.center.label.." / "..role.." arrived / "..owner)
            else
                local timing=if w.t>=war.ends then "overtime" else math.ceil(war.ends-w.t).." s left"
                log("Turf war / "..s.center.label.." / "..owner.." raider "..s.raiders..
                    " arrived / "..timing.." / "..tostring(p.source))
            end
            if not defending and war.released and war.released<war.wave
                and s.raiders+s.priorLosses>=war.released and not war.nextPush then
                -- Start the gap only after the last arrival. Slow streaming
                -- cannot collapse two groups into a single rush.
                war.nextPush=w.t+pushGap(war)
                rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
            elseif s.raiders+s.priorLosses>=war.wave then
                log("Turf war / "..s.center.label.." / "..s.raiders.." attackers arrived, "..s.priorLosses.." prior losses")
            end
        end)
        s.wave:tick(dt)
    end
    return raid,accompany,standDown,residents
end
return new
