-- Luau CLI only. Exercise the campaign and packed journal without VISE or disk storage.
local campaign=require("../src/sim")
local C=require("../src/catalog")
local config=require("../src/config")
local data=require("../src/givennames")
local Journal=require("../src/history")
local Mail=require("../src/mail")
local S=campaign(C,config)
local function slot()
    local values={}
    return {
        get=function(k) return values[k] end,
        set=function(k,v) values[k]=table.clone(v) return true end,
    }
end
local function load(w,storage)
    local j=Journal.new(storage)
    assert(not j.locked)
    S.bindNames(w,j)
    return j
end
local function record(j,p,t)
    assert(j:record({uid=p.uid,name=p.name,t=t,site=0,role="Local",owner="Civilian",status="Met"}))
end
-- Measure full pairs, not just a surname that several neighborhoods might share.
local function matches(name,id,male)
    local a,b=name:match("^(%S+) (%S+)$")
    local pool,group=data[id] or data.General,C.groups[id]
    local function includes(word,n,extra)
        return (" "..pool[n].." "):find(" "..word.." ",1,true) or (extra and table.find(extra,word))
    end
    return a and b and includes(a,if male then 2 else 1,if male then group.first else nil)
        and includes(b,3,group.last)
end
local function bias(id,hit,n)
    print(string.format("%s   %d/%d local pairs   %.1f%%",id,hit,n,100*hit/n))
    assert(hit>=.65*n and hit<=.95*n,"expected a local majority and some visitors in "..id)
end
local seed=1729
local w,storage=S.new(seed),slot()
local j=load(w,storage)
local serial,rng=w.serial,w.rng
local seen,expected={},{}
local n=0
local function batch(id,x,y,count)
    local hit=0
    for _=1,count do
        n+=1
        local male=n%2==0
        local p=S.identity(w,"Civilian",nil,male,x,y)
        local key=p.name:lower()
        assert(p.uid==serial+n and not seen[key],"duplicate civilian "..p.name.." at "..n)
        assert(S.identity(w,"Civilian",p.uid,not male).name==p.name,"name changed before first record")
        seen[key],expected[p.uid]=true,p.name
        if id and matches(p.name,id,male) then hit+=1 end
        record(j,p,n)
        if n==5000 then
            assert(j:save())
            w=Mail.storage(w)
            Mail.restore(w)
            assert(S.valid(w))
            j=load(w,storage)
            assert(j.total==n and w.rng==rng)
            for name in pairs(seen) do assert(j.names[name],"lost reservation for "..name) end
        end
    end
    if id then bias(id,hit,count) end
end
batch("Guardia",-1053,212,1500)
batch("S4S",-629,1645,5000) -- One crowded block, spanning the reload.
batch("M7",-2966,-3442,1500)
batch("PTT",-1707,-1772,1500)
batch(nil,1814,602,500)
assert(j.total==10000 and w.rng==rng and j:save())
local batched=Journal.new(storage,nil,true)
assert(batched.loading and batched.total>0 and batched.total<=1024)
while batched.loading do
    local count=batched.total
    batched:loadNext()
    assert(batched.total>count and batched.total-count<=1024)
end
assert(batched.total==10000 and not batched.locked)
for uid,name in pairs(expected) do
    assert(S.identity(w,"Civilian",uid,nil,0,0).name==name,"stored identity changed for "..uid)
    assert(batched:lookup(uid).name==name and batched.names[name:lower()])
end
-- A duplicate found in the last batch cannot overwrite the original data.
local corrupt=table.clone(storage.get("inPerpetuityJournalV1"))
corrupt[#corrupt]=corrupt[1]
local failed=Journal.new({get=function(key) if key=="inPerpetuityJournalV1" then return corrupt end end,
    set=function() error("partial journal was saved") end},nil,true)
assert(failed.loading)
while failed.loading do failed:loadNext() end
assert(failed.locked and not failed:save() and failed.total==0 and not next(failed.index) and not next(failed.names))
assert(w.serial==serial+n and w.rng==rng)

-- Another slot, same seed. Reserve the first possible generated name as a
-- native name, then ensure a new civilian cannot take it upon loading.
local other,disk=S.new(seed),slot()
local fixed=expected[serial+1]
local native=S.identity(other,"Civilian",4294967371,true,0,0,fixed)
assert(native.name==fixed)
local saved=Journal.new(disk)
record(saved,native,1)
assert(saved:save())
local legacy=load(other,disk)
local newcomer=S.identity(other,"Civilian",nil,false,-1053,212)
assert(newcomer.uid==serial+1 and newcomer.name~=fixed)
assert(S.identity(other,"Civilian",native.uid,false).name==fixed)
assert(legacy.total==1 and not legacy.dirty and other.rng==rng)

-- Changing who controls La Perle cannot change the area's civilian pool.
local i=6
local site=C.sites[i]
assert(other.bases[i].owner=="S4S" and S.change(other,i,"Guardia",other.bases[i].head.uid,"Dispute"))
local before,hits=other.rng,0
for k=1,500 do
    local male=k%2==0
    local p=S.identity(other,"Civilian",nil,male,site.x,site.y)
    if matches(p.name,"S4S",male) then hits+=1 end
end
bias("La Perle after Guardia takeover",hits,500)
local checked=0
for _,owner in ipairs(C.rivals) do
    for k=1,48 do
        local male=k%2==0
        local p=S.identity(other,owner,nil,male,site.x,site.y)
        assert(matches(p.name,owner,male),owner.." used a name outside its pool: "..p.name)
        checked+=1
    end
end
assert(other.rng==before and legacy:lookup(native.uid).name==fixed)
print("PASS",n,"distinct civilians across reload,",checked,"gang names, native reservation and stable simulation RNG")

-- A recruited survivor, four legacy civilians and one member shared a GTA label.
local Team=require("../src/team")
local Connections=require("../src/connections")
local stage=S.new(seed)
local backing=slot()
local key="inPerpetuityJournalV1"
local old="~89|GM|6105|0|Crew|San4San|Reserve~185|GW|5794|0|S4S|San4San|Member~184|CS|5775|0|Civilian|San4San|Local~182|CD|5731|0|Civilian|San4San|Member~181|CW|5731|0|Civilian|San4San|Local~183|CD|5729|0|Civilian|San4San|Local"
backing.set(key,{old})
stage.crew={{uid=89,originCrew="S4S",trust=1,trait="Bold",name="San4San"}}
stage.links={{uid=89,name="San4San",first="Met on the street",turn="Joined your crew"}}
local names={}
for pass=1,3 do
    if pass==3 then backing.set(key,{old}) end -- partial write, only the roster saved
    local journal=load(stage,backing)
    S.updateNames(stage)
    local who=stage.crew[1]
    assert(who.name==journal:lookup(89).name and who.name==stage.links[1].name)
    assert(who.name~="San4San" and journal:lookup(89).owner=="Crew")
    local memory=Connections(C,S,stage)
    assert(memory.view(89).priorCrew=="S4S" and memory.view(89).turn=="Joined your crew")
    local state=Team.open(stage,S,C,journal)
    local v={}
    local original=C.groups.Crew.label
    for _,label in ipairs({"Coastline","Market Street"}) do
        C.groups.Crew.label=label
        Team.view(v,state,stage,S,C,journal)
        assert(v.team.title==who.name and v.team.source==label and v.team.owner=="Crew")
        assert(v.team.rows[1].owner=="Crew" and v.team.rows[1].note=="Reserve")
    end
    C.groups.Crew.label=original
    assert(#journal:page("Gang",1,6)==6 and #journal:page("Civilian",1,6)==0)
    assert(journal:lookup(181).status=="Wounded" and journal:lookup(182).status=="Dead")
    local distinct={[who.name]=true}
    for i=181,185 do
        local r=journal:lookup(i)
        assert(r.owner=="S4S" and r.role=="Member" and matches(r.name,"S4S",i==185))
        assert(not distinct[r.name] and (not names[i] or pass==3 or names[i]==r.name))
        distinct[r.name]=true names[i]=r.name
    end
    assert(journal.dirty or pass==2)
    assert(journal:save())
end
print("PASS faction-label migration, recruited Rival history, partial save and dynamic roster name")
