-- Run against the compiled placement decoder and affinity code, using the
-- uncompressed tables as the independent source of expected positions.
local LocalSpawns=require("../release/Perpetuity/scripts/lib/inperpetuity_people").localSpawns
local C=require("../src/catalog")
local residents=require("../src/residents")
local workers=require("../src/workers")
local species=require("../src/species")
local ambient=require("../src/ambient")
local groups={Kingfishers=0x0072A73D,S4S=0x35ABD691,Guardia=0x2B2C5C38,M7=0x618CAA60,
    Polilla=0x6548CAB1,PTT=0x701A77A4,FinalChapter=0x8C74960F,Kolt=0xCC7D7358,
    Independent=0xB85C6736,Crew=0x4FC29B0A}
local criminal=0xB94FC338
local roles={}
for _,owner in ipairs(C.rivals) do
    for slot,id in ipairs(C.groups[owner].models) do
        roles[id:upper()]={owner=owner,slot=if owner=="Independent" or owner=="PTT" then 3 else math.min(3,slot)}
    end
end
for id,owner in pairs(C.members) do roles[id:upper()]={owner=owner,slot=3} end
-- Independent compound uniforms are registered separately in runtime.
for i,layout in pairs(residents) do
    if C.sites[i].owner=="Independent" then
        for id in pairs(layout) do roles[id]={owner="Independent",slot=3} end
    end
end
local p={}
local function api(k,_,h,v,b)
    if k=="ENTITY::GET_ENTITY_MODEL" then return p.model end
    if k=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return if h=="me" then 555 else p.g end
    if k=="PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then return p.base end
    if k=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then assert(h=="ped") p.g=v return end
    if k=="PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then assert(h=="ped") p.base=v return end
    if k=="PED::ADD_RELATIONSHIP_GROUP" then return true end
    if k=="PED::_IS_REGISTERED_RELATIONSHIP_GROUP" then return h~=groups.Crew end
    if k=="PED::SET_RELATIONSHIP_BETWEEN_GROUPS" then
        assert(v==groups.Crew or b==groups.Crew,"changed two GTA factions")
        assert(v~=criminal and b~=criminal and v~=groups.Independent and b~=groups.Independent,"global shared group")
        return
    end
    if k=="PED::IS_PED_A_PLAYER" then return h=="me" end
    if k=="PED::IS_PED_HUMAN" then return not species[p.model] end
    if k=="PED::_IS_PED_A_COP" then return p.cop==true end
    if k=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return p.scripted end
end
local function exists(h) return h=="ped" or h=="me" end
local function pos() return p.x,p.y,p.z end
local function nearest(x,y,z,r)
    if (x-p.x)^2+(y-p.y)^2+(z-p.z)^2<=r*r then return "ped" end
end
local L=LocalSpawns(C,{},api,exists,function() return false end,pos,nearest,string.upper,function() end)
local rt={me="me",actors={},guard={h="bodyguard"}}
local function register(s,h,owner,role,resident,confirmed)
    assert(h=="ped" and not s.roster[h] and role=="guard" and resident and confirmed)
    local a={h=h,owner=owner,role=role,resident=true,staff=true,transferred=true}
    s.roster[h]=a
    L.affinity(a,h,rt.me,s.i,true,true)
end
local function setup(i,owner)
    local center=C.sites[i]
    local s={i=i,owner=owner,center=center,roster={},postAt=1}
    rt.scene=s
    rt.x,rt.y,rt.z=center.x+400,center.y,center.z
    L.posts(s,rt,roles,register,function() return p.named,p.label end)
    return s
end
local function bind(s) return s.bind("ped",p.model,pos()) end
local function accept(s,why,probe)
    local g,base=p.g,p.base
    if probe then g,base=criminal,criminal end
    local row=assert(if probe then s.roster.ped else bind(s),why)
    local team=groups[s.owner]
    assert(row.staff and row.transferred and row.origin==s.center.owner and row.site==s.i,why)
    assert(row.group==team and p.g==team and p.base==team,why.." affiliation")
    assert(not bind(s),"duplicate")
    L.restore("ped",row)
    assert(p.g==g and p.base==base,why.." restore")
    s.roster.ped=nil
end
local function reject(s,why)
    local g,base=p.g,p.base
    assert(not bind(s) and not s.roster.ped and p.g==g and p.base==base,why)
end
local n,guards,workersTested,locations,independent,s4s,farm=0,0,0,0,0,0,0
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    local owner=site.owner
    n+=1
    if owner=="Independent" then independent+=1 end
    if owner=="S4S" then s4s+=1 end
    if site.label=="Farm Fix Meth Lab" then farm+=1 end
    local s=setup(i,C.player)
    assert(s.bind and setup(i,owner).bind,site.label)
    rt.scene=s
    local count=0
    local visitor
    for model in pairs(ambient) do
        if not species[model] and not roles[model] and not (workers[i] and workers[i][model]) then visitor=model break end
    end
    assert(visitor)
    local function check(layout,worker)
        for id,v in pairs(layout) do
            if species[id] then continue end
            local name=site.label.." "..id
            assert(#v>0 and #v%3==0 and id==id:upper(),name)
            if not worker then assert(roles[id] and roles[id].owner==owner,name) end
            local top=-math.huge
            for k=1,#v,3 do
                p={x=site.x+v[k]/10,y=site.y+v[k+1]/10,z=site.z+v[k+2]/10,model=id,
                    scripted=true,g=groups[owner],base=groups[owner]}
                top=math.max(top,p.z)
                count+=1
                if worker then
                    workersTested+=1
                else
                    guards+=1
                    local ok,d=L.authored(i,id,pos())
                    assert(ok and d<1e-8,name.." decoded incorrectly")
                end
                accept(s,name)
                if worker or owner=="Independent" then
                    p.g,p.base=criminal,criminal
                    accept(s,name.." shared criminal")
                end
                if worker and not ambient[id] then
                    -- A catalogued compound model can be treated as a
                    -- civilian by the game, including at JanJak's Garage.
                    p.g,p.base=777,777
                    accept(s,name.." scripted compound worker without faction")
                end
            end
            p.cop=true reject(s,name.." police") p.cop=false
            p.named=true reject(s,name.." named") p.named=false
            s.battle=owner s.wave={pending_count=function() return 1 end}
            reject(s,name.." returning raid")
            s.battle=nil s.wave=nil
            local z=p.z
            p.z=top+25 reject(s,name.." other floor") p.z=z
            local enemy=if owner=="Kolt" then groups.M7 else groups.Kolt
            p.g,p.base=enemy,enemy reject(s,name.." other faction")
            p.g,p.base=777,777
            p.model=visitor reject(s,name.." ordinary ambient") p.model=id
            if worker then
                p.scripted=false reject(s,name.." passing worker") p.scripted=true
                if ambient[id] then
                    reject(s,name.." unrelated ambient")
                else
                    p.z=top+1.6 reject(s,name.." scripted worker on next floor") p.z=z
                end
                p.g,p.base=criminal,criminal
                p.model="0XAAAAAAAA12345678" reject(s,name.." other criminal model") p.model=id
                p.x+=100 reject(s,name.." same model away from post") p.x-=100
                p.g,p.base=groups[owner],groups[owner]
                p.scripted=false
                if ambient[id] then reject(s,name.." unscripted ambient")
                else accept(s,name.." same faction on precise worker post") end
                p.scripted=true
            else
                reject(s,name.." unrelated civilian")
                p.g,p.base=groups[owner],groups[owner]
                p.model="0XAAAAAAAA12345678" p.scripted=false reject(s,name.." passerby")
                p.model=id p.scripted=true
            end
        end
    end
    check(assert(residents[i],site.label),false)
    assert(count>0,site.label)
    -- Ownership can change again after the player leaves.
    local newOwner=if owner=="Kolt" then "M7" else "Kolt"
    local rival=setup(i,newOwner)
    accept(rival,site.label.." new faction")
    rt.scene=s
    if workers[i] then
        local before=workersTested
        check(workers[i],true)
        if workersTested>before then
            locations+=1
            -- Player too far away for immediate detection. The rotating
            -- post scan itself must find a human on the last worker post.
            p.g,p.base=criminal,criminal
            for _=1,count+1 do
                s.probePosts()
                if s.roster.ped then break end
            end
            accept(s,site.label.." worker sweep",true)
        end
    end
end
assert(n==38 and independent>0 and s4s==5 and farm==1)
assert(locations>=36 and workersTested>=206 and guards>=1171,"missing authored staff")
assert(#workers[4]["0XE8A11EA55C95E245"]==12 and workers[28],"JanJak's and Farm Fix")
print(("PASS %d operations, %d guard placements, %d human worker placements at %d sites, handoffs, exclusions and restores"):format(n,guards,workersTested,locations))
-- Exercise a late stream during a raid for every possible changed owner.
-- The director's own raiders always retain their registered role.
local total,canine,chatfield=0,0,0
local kennels=require("../src/kennels")
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    for owner in pairs(groups) do
        if owner==site.owner then continue end
        local s=setup(i,owner)
        s.battle=if owner~="Kolt" and site.owner~="Kolt" then "Kolt" elseif owner~="M7" and site.owner~="M7" then "M7" else "Guardia"
        for _,layout in ipairs({residents[i],workers[i] or {}}) do
            for id,v in pairs(layout) do
                if species[id] then continue end
                for k=1,#v,3 do
                    p={model=id,x=site.x+v[k]/10,y=site.y+v[k+1]/10,z=site.z+v[k+2]/10,
                        g=groups[site.owner],base=groups[site.owner],scripted=true}
                    local invader={owner=s.battle,role="raider"}
                    s.roster.ped=invader
                    assert(not bind(s) and p.g==groups[site.owner],site.label.." reserved raid actor")
                    assert(s.roster.ped==invader)
                    s.roster.ped=nil
                    accept(s,site.label.." / "..owner.." / "..id)
                    total+=1
                    if i==24 and owner=="Crew" then chatfield+=1 end
                end
            end
        end
        for id,v in pairs(kennels[i] or {}) do
            if species[id]~="Dog" then continue end
            s=setup(i,owner)
            s.battle=if owner~="Kolt" and site.owner~="Kolt" then "Kolt" elseif owner~="M7" and site.owner~="M7" then "M7" else "Guardia"
            p={model=id,x=site.x+v[1]/10,y=site.y+v[2]/10,z=site.z+v[3]/10,
                g=groups[site.owner],base=groups[site.owner],scripted=true}
            bind(s)
            local dog=assert(s.dogs and s.dogs.ped,site.label.." canine")
            -- Only actual owned posts (including dogs) adopt the player's
            -- relationship group. The generic human fixture omits homePost.
            local expected=if owner==C.player then 555 else groups[owner]
            assert(dog.owner==owner and dog.group==expected and p.g==expected and p.base==expected)
            L.restore("ped",dog)
            assert(p.g==groups[site.owner] and p.base==p.g)
            canine+=1
        end
    end
end
assert(total==9*(guards+workersTested) and canine>0 and chatfield>0)
print("PASS late posts in raids",total,"canine",canine,"Chatfield Crew positions",chatfield)
-- The original Chatfield security models can move to a neighboring post.
-- Unknown models need both the native faction label and a scripted post.
local s=setup(24,"Crew")
local c=s.center
s.battle="FinalChapter"
p={model="0X708B2157705DF8BC",x=c.x-38.2,y=c.y+18.7,z=c.z-4.3,g=criminal,base=criminal,scripted=true}
assert(not L.authored(24,p.model,pos()))
accept(s,"Chatfield patrol at neighbor post")
p.model="0XFFFFFFFF12345678"
reject(s,"generic security alone")
p.label="Independent" p.scripted=false reject(s,"passing stranger")
p.scripted=true p.named=true reject(s,"named cast")
p.named=nil p.cop=true reject(s,"law enforcement")
p.cop=nil accept(s,"confirmed scripted replacement with native Independent label")
s.battle=c.owner s.wave={pending_count=function() return 1 end}
reject(s,"unresolved attacker protected")
p.x+=70 s.battle=nil reject(s,"wanderer")
print("PASS Chatfield patrol and native faction fallback, unrelated actors and raid reservations")
-- Exercise the actual streaming loop without the model replacement
-- callback. Every exterior post gets an unrelated active raid as well.
local anchors=require("../src/anchors")
local outside=0
for model,positions in pairs(anchors) do
    for k=1,#positions,4 do
        local site=positions[k]
        local location=C.sites[site]
        local g=groups[location.owner]
        for owner in pairs(groups) do
            if owner==location.owner then continue end
            local attacker=if owner~="Kolt" and location.owner~="Kolt" then "Kolt" elseif owner~="M7" and location.owner~="M7" then "M7" else "Guardia"
            local w={bases={[site]={owner=owner}},t=0,war={site=site,attacker=attacker}}
            p={model=model,g=g,base=g,scripted=true,x=positions[k+1]/10,y=positions[k+2]/10,z=positions[k+3]/10}
            local context={me="me",actors={},x=location.x,y=location.y,z=location.z,
                scene={i=site,owner=owner,battle=attacker,roster={}}}
            local function step()
                w.t+=.1
                L.update(w,context,nil,function() return false end)
            end
            context.scene.roster.ped={role="raider",owner=attacker}
            for _=1,24 do step() end
            assert(p.g==g and not context.outside,"stole raider")
            context.scene.roster.ped=nil
            for _=1,24 do
                step()
                if context.outside and context.outside.ped then break end
            end
            local expected=if owner==C.player then 555 else groups[owner]
            assert(context.outside and context.outside.ped and context.outside.ped.owner==owner
                and p.g==expected and p.base==expected,location.label.." exterior "..owner)
            L.clear()
            assert(p.g==g and p.base==g)
            outside+=1
        end
    end
end
assert(outside==165*9)
print("PASS exterior post handoffs in raids, reserved actors and cleanup",outside)
