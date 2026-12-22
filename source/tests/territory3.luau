-- Standalone Luau CLI. Run node build.cjs first to exercise the shipped module.
local L=require("../release/Perpetuity/scripts/lib/inperpetuity_people").localSpawns
local C=require("../src/catalog")
local posts=require("../src/residents")
local crew,s4s=0x4FC29B0A,0x35ABD691
local function norm(id) return type(id)=="string" and id:upper() or "" end
do
    local loaded={}
    local use=L(C,loaded,function() error("native in spawn callback") end,nil,nil,nil,nil,norm)
    local owners=table.clone(C.rivals)
    table.insert(owners,C.player)
    local sites,sets=0,0
    for i,p in ipairs(C.sites) do
        if p.retired then continue end
        sites+=1
        local model,xyz=next(posts[i])
        local x,y,z=p.x+xyz[1]/10,p.y+xyz[2]/10,p.z+xyz[3]/10
        assert(use.authored(i,model,x,y,z) and not use.authored(i,model,x,y,z+100))
        for _,owner in ipairs(owners) do
            if owner==p.owner then continue end
            local models=C.groups[owner].models
            table.clear(loaded)
            loaded[models[1]]=true
            assert(use.appearance(owner,2,x,y)==nil,"duplicate leader")
            loaded[models[3]]=true
            assert(use.appearance(owner,2,x,y)==models[3])
            loaded[models[2]]=true
            if owner==C.player then
                assert(use.appearance(owner,1,x,y)==models[1])
                assert(use.appearance(owner,2,x,y)==models[3],"existing look changed after streaming")
                for _,id in ipairs(models) do loaded[id]=true end
                local previous={}
                for j=2,3*#models do
                    local id=assert(use.appearance(owner,3,x+j,y))
                    assert(id~=models[1] and table.find(models,id))
                    local pool=if C.womanModel(id) then "women" else "men"
                    assert(previous[pool]~=id,"reused a look before another compatible guard")
                    previous[pool]=id
                end
            else
                for slot=1,3 do assert(use.appearance(owner,slot,x,y)==models[slot]) end
            end
            sets+=1
        end
    end
    assert(sites==38 and sets==342)
    print("PASS",sites,"active sites and",sets,"changed-owner model choices, cold guard fallback and exact posts")
end
do
    local q={x=0,y=0,z=0,me="P"}
    local base={owner=C.player}
    local w={t=0,world=86400,takes=1,bases={{},{},{},base}}
    local S={city={timeline=function() return {{at=86400,owner=C.player},{at=0,owner="Vacant"}} end}}
    local site=C.sites[4]
    q.x=site.x+300 q.y=site.y
    local recovery,reset,done,flag=130000,131000,nil,true
    local reads,writes,releases=0,0,0
    local function call(key,_,id,b,c)
        if key:find("COMPOUND",1,true) then assert(id==site.compound) end
        if key=="MISC::_GET_RECOVERY_TIME_OF_COMPOUND" then reads+=1 return recovery end
        if key=="MISC::_GET_RESET_TIME_OF_COMPOUND" then return reset end
        if key=="MISC::_SET_RECOVERY_TIME_OF_COMPOUND" then writes+=1 recovery=b return end
        if key=="MISC::_SET_SCHEDULED_RESET_TIME_OF_COMPOUND" then writes+=1 reset=b return end
        if key=="MISC::_GET_CURRENT_NUMBER_OF_TASKS_IN_COMPOUND" then return 3 end
        if key=="MISC::_GET_COMPOUND_NUM_COMPLETED_TASKS" then return done end
        if key=="MISC::_IS_STATE_FLAG_OF_COMPOUND_SET" then return ({[10]=flag,[11]=true,[6]=false})[b] end
        if key=="MISC::_SET_STATE_FLAG_OF_COMPOUND" then
            assert(b==10 and c==false and recovery==reset and recovery==99999 and done==3)
            flag=false releases+=1 return
        end
        if key=="PLAYER::GET_PLAYER_WANTED_LEVEL" or key=="PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS" then return 0 end
        if key=="PED::IS_PED_SHOOTING" or key=="PED::IS_PED_IN_MELEE_COMBAT" or key=="CLOCK::_IS_NIGHT_TIME" then return false end
        error(key)
    end
    local outside=L(C,{},call,nil,nil,nil,nil,norm,function() end)
    local function try(t) w.t=t outside.reopen(w,S,q,100000,215) end
    for n=0,270 do try(n) end
    assert(reads==6 and writes==0 and releases==0,"backoff or disagreement")
    reset=recovery
    try(390) assert(writes==0,"missing task result")
    done=1 try(510) assert(writes==0,"incomplete tasks")
    done=3 try(630) assert(writes==0,"first quiet paired observation")
    recovery+=1 reset+=1 try(633) assert(writes==0,"moving target")
    w.war={site=4} try(637) assert(writes==0)
    w.war=nil try(640)
    assert(writes==2 and releases==1 and base.reopened and base.regroupDone)
    try(1000) assert(writes==2 and releases==1)
    print("PASS delayed clock recovery, unreadable/incomplete tasks, stable pair, raid guard and one verified release")
end
do
    local site=C.sites[4]
    local model,xyz=next(posts[4])
    local origin={x=site.x+xyz[1]/10,y=site.y+xyz[2]/10,z=site.z+xyz[3]/10}
    local scene={i=4,owner=C.player,center=site,roster={},postAt=1}
    local donor=C.groups[C.player].models[2]
    local peds={
        old={id=model,group=s4s,male=true}, hidden={id=model,group=s4s,male=true},
        female={id=model,group=s4s,male=false}, named={id=model,group=s4s,male=true},
        P={id="PLAYER",group=777,male=true}, donor={id=donor,group=crew,male=true},
    }
    local w={bases={{},{},{},{owner=C.player}},t=0}
    local rt={me="P",x=site.x,y=site.y,z=site.z,scene=scene,actors={{h="donor",owner=C.player,role="guard"}}}
    local loaded,registered,sweeps=false,false,0
    local allocated,released,applied,allied,enemies=0,0,0,false,0
    local coll={}
    local function native(key,sig,h,b,c)
        local row=peds[h]
        if key=="ENTITY::GET_ENTITY_MODEL" then return row.id end
        if key=="PED::IS_PED_MALE" then return row.male end
        if key=="PED::IS_PED_HUMAN" then return true end
        if key=="PED::IS_PED_A_PLAYER" then return h=="P" end
        if key=="PED::_IS_PED_A_COP" then return false end
        if key=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return true end
        if key=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return row.group end
        if key=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then row.group=b return end
        if key=="PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then return nil end
        if key=="PED::_IS_REGISTERED_RELATIONSHIP_GROUP" then return h==s4s and registered end
        if key=="PED::ADD_RELATIONSHIP_GROUP" then return true end
        if key=="PED::SET_RELATIONSHIP_BETWEEN_GROUPS" then
            assert(b==crew or c==crew)
            if h==5 then assert(b==s4s or c==s4s) enemies+=1 end
            if h==1 and b==777 then allied=true end
            return
        end
        if key=="PED::REMOVE_RELATIONSHIP_GROUP" then assert(h==crew) return end
        if key=="MISC::_REQUEST_OUTFIT_COLLECTION" then allocated+=1 return allocated end
        if key=="MISC::_COPY_PED_OUTFIT_TO_COLLECTION" then coll[b]=h return true end
        if key=="VISE::_LOAD_OUTFIT_COLLECTION" then return true end
        if key=="MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION" then return string.format("%016d",h) end
        if key=="MISC::_HAS_OUTFIT_REQUEST_LOADED" then return loaded end
        if key=="INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED" then
            assert((h=="old" or h=="hidden") and c==false)
            row.wears=assert(coll[tonumber(b)]) applied+=1 return true
        end
        if key=="MISC::_RELEASE_OUTFIT_COLLECTION" then assert(coll[h]) coll[h]=nil released+=1 return end
        error(key)
    end
    local function exists(h) return peds[h]~=nil end
    local function pos() return origin.x,origin.y,origin.z end
    local out=L(C,{},native,exists,function() return false end,pos,function() return "old" end,norm,function() end)
    rt.candidates=function() sweeps+=1 return {"P","old","hidden","female","named"} end
    out.posts(scene,rt,{[model]={owner=site.owner,slot=3}},function(s,h,owner)
        local a={h=h,owner=owner,role="guard",transferred=true,staff=true}
        s.roster[h]=a table.insert(rt.actors,a)
        out.affinity(a,h,rt.me,s.i,true,true)
    end,function(h) return h=="named" end)
    scene.probePosts() scene.probePosts()
    assert(sweeps==1 and scene.roster.hidden and not scene.roster.named)
    assert(allied and enemies==0 and peds.hidden.group==crew)
    local function update(t) w.t=t out.update(w,rt) end
    update(0)
    assert(allocated==2 and applied==0)
    update(.2) assert(applied==0)
    loaded=true update(.5) assert(applied==1)
    update(1.25) update(1.5) update(2.5)
    assert((peds.hidden.wears=="donor")~=(peds.old.wears=="donor"),"one outfit cloned across all guards")
    assert(allocated==2)
    peds.second={id=C.groups[C.player].models[3],group=crew,male=true}
    table.insert(rt.actors,{h="second",owner=C.player,role="guard"})
    update(4) update(4.5)
    assert(peds.hidden.wears and peds.old.wears and peds.old.wears~=peds.hidden.wears)
    assert(not peds.named.wears and not peds.female.wears and allocated==4)
    registered=true update(9) update(21) assert(enemies==2,"late rival should link once both ways")
    out.endDress()
    assert(applied==4 and released==allocated and peds.old.wears=="old" and peds.hidden.wears=="hidden")
    update(23) assert(allocated==6)
    rt.scene=nil out.clear()
    assert(released==allocated and applied==4,"leaked collection or stale apply")
    print("PASS crowded posts, owner appearance, delayed streaming, compatible human donors, rollback, cancellation and late rivalry")
end
do
    local team,model,mission,cleared=s4s,C.groups.Crew.models[3],false,0
    local function native(k,_,h,b)
        if k=="ENTITY::GET_ENTITY_MODEL" then return model end
        if k=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return mission end
        if k=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return if h=="P" then 777 else team end
        if k=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then team=b return end
        if k=="PED::GET_CURRENT_TARGET_FOR_PED" then assert(h=="G") return "P" end
        if k=="PED::IS_PED_INCAPACITATED" then return false end
    end
    local w={t=0,bases={{},{},{},{owner="Crew"}}}
    local rt={me="P",x=10,y=20,z=0}
    local NPC={clear_tasks=function(h) assert(h=="G") cleared+=1 end}
    local out=L(C,{[model]=true},native,function(h) return h=="G" end,function() return false end,
        function() return 10,20,0 end,function() return "G" end,norm,function() end)
    assert(out.swap(w,rt,4,{owner="S4S",slot=3})==model)
    out.update(w,rt,NPC)
    assert(cleared==1 and team==777,"first hostile order must be stopped at admission")
    w.t=1 out.update(w,rt,NPC)
    assert(cleared==2 and team==777,"newly reissued order must also be stopped")
    mission=true w.t=2 out.update(w,rt,NPC)
    assert(cleared==2,"mission-owned street guard was interrupted")
    out.clear()
    assert(team==s4s)
    print("PASS exterior guard retains handle for friendly-fire protection, mission exclusion and restoration")
end
