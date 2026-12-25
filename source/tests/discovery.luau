-- Standalone Luau. Undiscovered operations must stay out of the map and menus,
-- while active contracts, tips and owned sites remain visible and countable.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
local S=require("../src/sim")(C,cfg)
local make=require("../src/markers")
local Fronts=require("../src/frontsui").fronts
local drawAtlas=require("../src/atlas")
local drawKey=require("../src/mapkey")
local siteView=require("../src/siteview")

local function count(t)
    local n=0
    for _ in pairs(t) do n+=1 end
    return n
end
local active={}
for i,site in ipairs(C.sites) do if not site.retired then table.insert(active,i) end end
assert(#active==38)
local function world(seed)
    local w=S.new(seed)
    w.job,w.war,w.plan,w.claim=nil,nil,nil,nil
    w.options={sites=true}
    return w
end
local function harness(w)
    local emitted,nextId={},10
    local tracker={}
    function tracker:add_coord_blip(x,y,z,opts)
        nextId+=1
        emitted[nextId]={x=x,y=y,z=z,opts=opts}
        return nextId
    end
    function tracker:remove_blip(id) emitted[id]=nil end
    function tracker:tick() end
    function tracker:cleanup() assert(not next(emitted),"leaked blip") end
    local nav={BlipTracker={new=function() return tracker end},COLORS={RED=1,YELLOW=2,WHITE=3}}
    local vise={native={call=function(name,sig,h)
        if name=="MAP::GET_BLIP_COORDS" then
            local p=emitted[h]
            if p then return p.x,p.y,p.z end
        elseif name=="MAP::DOES_BLIP_EXIST" then return emitted[h]~=nil end
    end}}
    local map=make(vise,nav,C,function()end,S,cfg)
    local function spin(n)
        for _=1,n or 1 do w.t+=.02 map.update(w,nil,0,0) end
        return emitted
    end
    return map,emitted,spin
end

-- A fresh campaign knows nothing. Discovery opens one site without leaking others.
do
    local w=world(101)
    local found,remaining,total=S.explored(w)
    assert(found==0 and remaining==38 and total==38)
    for _,i in ipairs(active) do assert(not S.known(w,i)) end
    local map,blips,spin=harness(w)
    spin(30)
    assert(count(blips)==0,"an undiscovered operation reached the map")
    local i=active[1]
    for _,k in ipairs(active) do
        if #S.command(w,w.bases[k].owner)>1 then i=k break end
    end
    S.discover(w,i) S.discover(w,i)
    found,remaining,total=S.explored(w)
    assert(found==1 and remaining==37 and total==38)
    local owner=w.bases[i].owner
    local full,seen=S.command(w,owner),S.command(w,owner,true)
    assert(#full>1 and #seen==1 and seen[1]==i,"family menu leaked hidden sites")
    spin(30)
    assert(count(blips)==1)
    local _,row=next(blips)
    assert(row.x==C.sites[i].x and row.y==C.sites[i].y)
    assert(S.known(w,i) and not S.known(w,active[2]))

    -- An accepted contract names its site, even before the player visits it.
    local j
    for _,k in ipairs(active) do if k~=i then j=k break end end
    w.job={site=j,uid=w.bases[j].head.uid,active=true}
    assert(S.known(w,j) and not S.discovered(w,j))
    found,remaining=S.explored(w)
    assert(found==2 and remaining==36)
    spin(30)
    assert(count(blips)==2 and map.kind(w,j)=="Contract")
    w.job=nil
    spin(30)
    assert(count(blips)==1 and not S.known(w,j))

    -- A raid tip is temporary knowledge and disappears with the event.
    local k
    for _,n in ipairs(active) do if n~=i and n~=j then k=n break end end
    w.plan={site=k,at=3600,attacker=w.bases[k].owner,uid=w.bases[k].head.uid}
    assert(S.known(w,k))
    spin(30)
    assert(count(blips)==2)
    w.plan=nil
    spin(30)
    assert(count(blips)==1 and not S.known(w,k))

    -- Winning a site records it as discovered permanently.
    local m
    for _,n in ipairs(active) do
        if n~=i and n~=j and n~=k and #S.command(w,w.bases[n].owner)>1 then m=n break end
    end
    assert(S.change(w,m,"Crew",w.bases[m].head.uid,"Takeover"))
    assert(S.discovered(w,m) and S.known(w,m))
    spin(30)
    assert(count(blips)==2)
    map.stop()
end

-- Territory overview and map key count and draw only discovered sites.
do
    local w=world(202)
    local i=active[1]
    S.discover(w,i)
    local a=S.city.overview(w)
    assert(a.sites==38 and a.found==1 and a.hidden==37)
    assert(count(a.owners)==1 and a.owners[i]==w.bases[i].owner)
    local total=0
    for _,n in pairs(a.counts) do total+=n end
    assert(total==1)
    local words,pins={},0
    local function rect(x,y,w,h,c) assert(c and w>0 and h>0) end
    local function dot(x,y,r,c) if r==6.5 and x<672 then pins+=1 end end
    local function label(s,x,y,w,c,f) assert(s) words[s]=true end
    local function font(size) return size end
    drawAtlas({sites=C.sites,atlas=a},rect,dot,function()end,label,font,font,C.groups,{},{},1,1,1,1,1,1,1)
    assert(pins==1,"territory overview drew a hidden site")
    assert(words["1 of 38 shown   /   37 hidden"])
    local key={}
    local emblems={draw=function()end,target=function()end,mask=function()end}
    drawKey(emblems,a,function()end,function()end,function()end,function(s) key[s]=true end,font,C.groups,1,1,1,1,function()end,function()end)
    assert(key["1 of 38 shown   /   37 hidden"])
end

-- Options expose the same count and no longer advertise all locations.
do
    local o={sites=true,names=2,who=1,opacity=100,nameRange=45,nameSize=90,nameHeight=0,alerts=true,
        receipts=true,searchTips=true,easy=false,diagnostics=false,sounds=true,menuKey="F3"}
    local ui={restartConfirm=false,resetConfirm=false}
    local rows=Fronts.options(ui,o,cfg,0,38,1)
    assert(rows[1][1]=="Operation icons" and rows[1][2]=="Discovered sites")
    assert(rows[1][3]:find("1 of 38 operations visible, 37 hidden; 0 discovered by you",1,true))
    assert(rows[1][3]:find("Approach an operation to discover it",1,true))
    o.sites=false
    rows=Fronts.options(ui,o,cfg,0,38,1)
    assert(rows[1][2]=="Tracked only")
    assert(rows[1][3]:find("0 of 38 operations discovered by you so far",1,true))
end

-- Operations rows mark a site the player has discovered without hiding the
-- live event status, and the list header counts shown and discovered sites.
do
    local w=world(404)
    local i=active[1]
    local map={kind=function() return "Operation" end,timing=function() return "" end}
    local function rowFor() return siteView.operation(w,C,S,map,{pin=nil},i,function() return "12 m" end,function() return "" end) end
    assert(not rowFor().discovered)
    S.discover(w,i)
    local row=rowFor()
    assert(row.discovered and row.kind=="Operation" and row.status=="")
    local words={}
    local function noop() end
    local function rect() end
    local function dot() end
    local function line() end
    local function label(s) assert(s) words[s]=true end
    local function face(size) return function(s) return #s*size*.5 end end
    local function width(s) return #s*8 end
    local function listRow() return false end
    local function paragraph(_,y) return y end
    local function locator() return function() return 0,0 end end
    local emblems={draw=function() end}
    local v={ops={row},first=1,total=1,selected=1,found=1,discovered=1,remaining=37,all=38,sites=C.sites}
    drawAtlas(v,rect,dot,line,label,face,face,{},{},{},1,1,1,1,1,1,1,noop,paragraph,width,noop,listRow,{},1,1,1,locator,emblems)
    assert(words["Discovered"],"a discovered operation was not marked in the list")
    assert(words["1 of 38 shown   /   1 discovered   /   37 hidden"],"the list header did not count discovered operations")
end

-- Older saves recover only direct traces of the player's own presence. Family
-- grudges, simulated wins, garrison survivors and nearby locals never count.
do
    local w=world(303)
    local a,b,c,d,e,f,g,h=active[15],active[16],active[17],active[18],active[19],active[20],active[21],active[22]
    local p,q,r,s,k=active[23],active[24],active[25],active[26],active[27]
    assert(S.explored(w)==0)
    w.bases[a].head.hurtAt=10
    w.bases[b].head.beat=1
    w.bases[c].vacantUntil=1234
    w.bases[d].tipUid=w.bases[d].head.uid
    w.bases[h].owner=C.player
    w.losses={{site=e,name="Fallen",owner="Independent",uid=9002}}
    w.contacts="You fought them at "..C.sites[f].label.."."
    local journal={blocks={{data="~1|GS|100|"..g.."|Independent|Witness|Member"}}}
    -- Simulated or inherited traces are decoys.
    w.bases[p].head.grudge=1
    w.bases[q].head.wins=2
    w.bases[r].vets={{uid=9001,name="Survivor"}}
    w.locals={{site=s,name="Resident",owner="Independent",uid=9003}}
    -- The provisional dd477cd recovery is discarded, not trusted.
    w.seenSites=","..p..","..q..","
    local added=S.recoverDiscovery(w,journal)
    assert(added==8 and w.discoveryVersion==2)
    for _,i in ipairs({a,b,c,d,e,f,g,h}) do assert(S.discovered(w,i) and S.known(w,i)) end
    for _,i in ipairs({p,q,r,s,k}) do assert(not S.discovered(w,i) and not S.known(w,i)) end
    local found,remaining,total=S.explored(w)
    assert(found==8 and remaining==30 and total==38)
    -- Once migrated, real discoveries made in play are preserved on later loads.
    S.discover(w,k)
    assert(S.recoverDiscovery(w,journal)==0,"recovery must be idempotent")
    assert(S.discovered(w,k) and S.known(w,k))
    found,remaining=S.explored(w)
    assert(found==9 and remaining==29)
    -- A brand-new campaign is stamped immediately so its first real finds persist.
    local fresh=world(304)
    assert(S.recoverDiscovery(fresh,nil)==0 and fresh.discoveryVersion==2 and S.explored(fresh)==0)
    S.discover(fresh,a)
    assert(S.recoverDiscovery(fresh,nil)==0 and S.discovered(fresh,a))
end
print("PASS discovered operations only on the map and menus, active events and owned sites visible, remaining count shared")
