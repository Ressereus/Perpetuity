-- Standalone Luau CLI. Exercise the offer and receipt code without a runner or game save.
local H=require("../src/hunts")
local Mail=require("../src/mail")
local C=require("../src/catalog")
local S=require("../src/sim")(C,require("../src/config"))
local venues=require("../src/venues")
local old=require("../src/districts")
local tips=require("../src/tips")

-- VISE returns a one-based catalog but a zero-based active flow snapshot.
-- Include a high unsigned hash, a nameless story row, and unrelated side nodes.
local ids={0x5C26B547,0xE825169C,0xB2150F00,0xF43E37C2,0x9897C896}
local catalog={{node=80,category="Task",chapter=5},{node=81,category="Character",chapter=5},
    {node=82,category="Contact",chapter=4},{node=83,category="Story",chapter=3.5},
    {node=0,category="Story",chapter=5}}
for i,id in ipairs(ids) do table.insert(catalog,{node=id,chapter=i,category="Story"}) end
local active={}
local refreshed,first,last
local api={}
function api.list_missions() return catalog end
function api.flow_refresh() refreshed=true return true end
function api.flow_active_count() return #active end
function api.flow_active_node(i)
    assert(i>=0 and i<#active)
    first=first or i
    last=i
    return active[i+1]
end
do
    local w={}
    assert(H.chapter(nil,w)==1 and H.chapter(api,w)==1)
    active={80,81,82,83,0,123456}
    assert(H.chapter(api,w)==1 and refreshed and first==0 and last==#active-1)
    active={ids[2],80,81,82}
    assert(H.chapter(api,w)==2)
    active={ids[1],80,ids[4],ids[3]}
    assert(H.chapter(api,w)==4)
    active={ids[1]}
    assert(H.chapter(api,w)==4 and H.chapter(nil,w)==4)
    active={ids[5]}
    assert(H.chapter({flow_refresh=function()return false end},w)==4)
    assert(H.chapter({flow_active_count=function()error("outside tick") end},w)==4)
    local missing=table.clone(api)
    missing.flow_active_count=function()return 4097 end
    assert(H.chapter(missing,w)==4)
    missing=table.clone(api)
    missing.flow_refresh=nil
    assert(H.chapter(missing,w)==5)
    assert(H.chapter(nil,{storyRate=4.5})==1 and H.chapter(nil,{storyRate="5"})==1)
    assert(H.chapter(nil,{})==1,"different campaign inherited another save's tier")
end
local function restore(w)
    local state=Mail.storage(w)
    Mail.restore(state)
    Mail.init(state)
    S.updateNames(state)
    assert(S.valid(state))
    return state
end
local tiers={1,2.25,4,7,12}
for i,expected in ipairs({1600,3600,6400,11200,19200}) do
    local fee,bonus=H.quote(1600,i)
    assert(fee==expected and bonus==expected/2)
end
local fee,bonus=H.quote(2250,5)
assert(fee==25000 and bonus==12500)
fee,bonus=H.quote(1425,2)
assert(fee==3200 and bonus==1600)

-- Identical contracts and RNG across progress tiers. An offer is locked on
-- issue, even if the story advances during the delay after a pass.
local capped=false
for chapter=1,50 do
    local template
    for tier,factor in ipairs(tiers) do
        local w={rng=157,t=10,rep=25,dogSent=chapter*2-1,serial=61}
        active={80,ids[tier]}
        assert(H.chapter(api,w)==tier)
        local j=H.make(w,chapter)
        template=template or j
        assert(w.rng==157 and j.storyRate==tier and H.valid(j))
        assert(j.hunt.index==template.hunt.index and j.hunt.seed==template.hunt.seed)
        assert(j.name==template.name and j.model==template.model and j.hunt.guards==template.hunt.guards)
        assert(table.concat(j.bonuses)==table.concat(template.bonuses))
        local base=math.min(25000,math.floor(template.fee*factor/25+.5)*25)
        assert(j.fee==base and j.reward==math.floor(base/50+.5)*25)
        local total,n=S.value(j,true)
        assert(n==2 and total==base+j.reward*2 and total<=50000)
        if total==50000 then capped=true end
    end
end
assert(capped,"no live offer reached the cap")
do
    local w=S.new(470)
    active={ids[2]}
    H.chapter(api,w)
    w.job=H.make(w,Mail.open(w))
    local j=w.job
    S.pass(w)
    active={ids[5]}
    H.chapter(api,w)
    w=restore(w)
    assert(w.storyRate==5 and w.retired.status=="Passed")
    assert(w.retired.storyRate==2 and w.retired.fee==j.fee and w.retired.reward==j.reward)
    local replacement=H.make(w,1,{active=true,fee=1725,reward=425,bonuses={"public","clean"}})
    assert(replacement.active and replacement.fee==1725 and replacement.reward==425)
    assert(replacement.bonuses[1]=="identify" and replacement.bonuses[2]=="clean")
end
print("PASS story snapshots, independent saves, 250 offers, rounded bonuses, cap and locked terms")

local areas,near,used={},0,{}
for installment=1,50 do
    local w=S.new(124)
    Mail.init(w)
    w.dogSent=2*installment-2
    w.letters=nil
    Mail.init(w)
    local j=H.make(w,Mail.open(w))
    w.job=j
    local h=j.hunt
    local i=h.index
    local v=assert(venues[i])
    assert(not used[i] and h.edition==2 and h.label==v.label and h.x==v.x and h.y==v.y and h.z==v.z)
    assert(not h.tip and not h.area and not h.poi and h.radius==v.radius and h.limit==v.limit)
    assert(v.radius>=128 and v.radius<=180 and v.tip:match("^[^.!?]+%.$"))
    if v.area=="island" then assert(v.limit>=30 and v.limit<=38)
    else assert(v.limit>=32 and v.limit<=55) end
    areas[v.area]=(areas[v.area] or 0)+1
    local nearest=math.huge
    for _,s in ipairs(C.sites) do nearest=math.min(nearest,(s.x-v.x)^2+(s.y-v.y)^2) end
    assert(nearest>=150^2)
    if nearest>=200^2 and nearest<=460^2 then near+=1 end
    for _,p in pairs(used) do assert((p.x-v.x)^2+(p.y-v.y)^2>160^2 and p.label~=v.label) end
    used[i]=v
    for edition=2,1,-1 do
        local p=if edition==2 then v else old[i]
        local tip=if edition==2 then v.tip else tips[i]
        local copy=table.clone(j)
        copy.hunt=table.clone(p)
        local q=copy.hunt
        q.index,q.seed,q.guards=i,h.seed,h.guards
        q.edition=if edition==2 then 2 else nil
        q.tip,q.area,q.poi=nil,nil,nil
        q.radius,q.limit=17,1000
        q.found,q.losses,q.lastX=true,1,p.x+2
        local save=table.clone(w)
        save.letters=table.clone(w.letters)
        save.job=copy
        save.reply={hunt=table.clone(q)}
        save=restore(save)
        assert(save.reply.hunt.radius==p.radius and save.reply.hunt.limit==p.limit)
        copy=save.job
        q=copy.hunt
        assert(q.radius==p.radius and q.limit==p.limit and q.lastX==p.x+2 and q.losses==1 and q.found)
        assert(H.brief(q,installment):find(tip,1,true))
        assert(Mail.finish(save,copy,copy.fee,0,true)==installment)
        local key=Mail.details(save,installment)
        assert(key==100*edition+i and H.archive(key)==p)
        assert(H.brief(H.archive(key),installment):find(tip,1,true),"lost tip at receipt "..key)
    end
end
assert(areas.city==26 and areas.keys==10 and areas.county==11 and areas.island==3 and near>=20)
assert(not H.archive(100) and not H.archive(200) and not H.archive(251))
assert(H.archive(243).label=="Leonida Truck Stop" and H.archive(243).radius==165)
print("PASS 50 new venues, 100 receipt and reload checks, terrain limits and operation spacing")
