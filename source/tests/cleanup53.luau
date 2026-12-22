-- Standalone Luau. Exercise upgrades against isolated in-memory storage.
local Journal=require("../src/history")
local key="inPerpetuityJournalV1"
local function packed(uid,name,state,site,owner,role)
    return table.concat({"~"..uid,state or "CS",uid*4,site or 0,owner or "Civilian",name,role or "Local"},"|")
end
local function note(uid)
    return "~"..uid.."|1|Nova Auto Junkyard|"..(if uid%2==0 then "6:30 AM" else "").."|82|On foot"
end
local function fixture(blocks,report,unreadable)
    local storage={[key]=blocks,encounterReports=report}
    local writes={}
    local disk={
        get=function(k)
            if k=="encounterReports" and unreadable then error("unavailable") end
            return storage[k]
        end,
        set=function(k,v)
            writes[k]=(writes[k] or 0)+1
            storage[k]=table.clone(v)
            return true
        end,
    }
    return disk,storage,writes
end
local vehicles={"'95 Impaler SZ","'98 Stanier","Stanier G2","D7700","Allander"}
local trash,notes={},{}
for uid,name in ipairs(vehicles) do
    trash[uid],notes[uid]=packed(uid,name),note(uid)
end
local cases={
    packed(10,"Stanier G2 Jr."),packed(11,"Allander"),packed(12,"D7700"),packed(13,"A. Allander"),
    packed(14,"'95 Impaler SZ","CM"),packed(15,"D7700","CW"),packed(16,"Allander","CD"),
    packed(17,"'98 Stanier","GS",0,"M7","Member"),packed(18,"D7700","AS",0,"Animal","Wildlife"),
    packed(19,"Stanier G2","CS",3),packed(20,"'98 Stanier","CS",0,"Civilian","Contact"),
    packed(21,"Example Person"),packed(22,"Allander"),packed(23,"Allander"),packed(24,"allander"),
}
local kept={}
for uid=10,24 do
    if uid==22 then continue end -- no corresponding field note
    table.insert(kept,if uid==23 then "~23|incomplete" else note(uid))
end
local expected=table.concat(kept)..note(99)
local disk,data,writes=fixture({
    trash[1]..cases[1]..trash[2],trash[3],table.concat(cases,"",2,9)..trash[4],
    trash[5]..table.concat(cases,"",10),
},{{uid=11,track="unrelated injury"}})
local w={job={uid=12},sightings=notes[3]..kept[1]..notes[2]..notes[4]..table.concat(kept,"",2)..notes[1]..notes[5]..note(99)}
local j=Journal.new(disk)
assert(j.total==20 and not j.locked)
j.search={keys={"stale"}}
j:cleanSightings(w)
assert(j.total==#cases and j.dirty and not j.search and not j.reportsDirty)
assert(w.sightings==expected and w.job.uid==12 and j:detail(11).track=="unrelated injury")
for uid=1,5 do assert(not j:lookup(uid)) end
for uid=10,24 do assert(j:lookup(uid).uid==uid) end
for filter,count in pairs({All=15,Civilian=13,Gang=1,Animal=1,Dead=1}) do
    local rows,total=j:page(filter,1,100)
    assert(total==count and #rows==count,filter)
end
assert(j:save() and writes[key]==1 and not writes.encounterReports)
assert(table.concat(data[key])==table.concat(cases),"changed the order or text of retained records")
j=Journal.new(disk)
j:cleanSightings(w)
assert(j.total==15 and not j.dirty and w.sightings==expected and j:save() and writes[key]==1)
print("PASS exact vehicle labels removed, all other journal data, field notes, reports and job retained")

-- Incremental and failed reads never authorize removal from a partial index.
local many={}
for uid=1,10 do many[uid]=packed(uid,"D7700") end
for _,unreadable in ipairs({true,false}) do
    local slot=fixture(many,nil,unreadable)
    local journal=Journal.new(slot,nil,true)
    local campaign={sightings=note(1)}
    assert(journal.loading)
    journal:cleanSightings(campaign)
    assert(campaign.sightings==note(1) and not journal.dirty)
    journal:loadNext()
    journal:cleanSightings(campaign)
    if unreadable then
        assert(journal.total==10 and not journal.dirty and campaign.sightings==note(1))
    else
        assert(journal.total==9 and journal.dirty and campaign.sightings=="")
    end
end
local broken=Journal.new((fixture({trash[1],trash[1]})))
local campaign={sightings=notes[1]}
broken:cleanSightings(campaign)
assert(broken.locked and not broken.dirty and campaign.sightings==notes[1])
print("PASS loading, unreadable reports and corrupt journals preserve original records")

local empty,storage,counts=fixture({trash[1]})
j=Journal.new(empty)
j:cleanSightings(campaign)
assert(campaign.sightings=="" and not j:lookup(1) and j.total==0 and #j.blocks==0 and not next(j.index))
assert(j:save() and counts[key]==1 and type(storage[key])=="table" and next(storage[key])==nil)
j=Journal.new(empty)
assert(not j.locked and j.total==0 and not next(j.index) and not next(j.names))
assert(j:record({uid=77,name="Example Person",owner="Civilian",role="Local",status="Seen",site=0,t=120}))
assert(j:save() and Journal.new(empty):lookup(77).name=="Example Person")
print("PASS removing the final entry leaves an empty, writable journal after reload")
