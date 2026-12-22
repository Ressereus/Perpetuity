local Systems,C,cfg,_,_,mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local s=Systems(C,cfg)
local stories=require("../src/cases")
local originals=require("../src/dispatches")
local places=require("../src/venues")
assert(cfg.hunts and #stories==50 and #places==50)
local function round(seed)
    local w=s.new(seed)
    local seen,names,locations,first={},{},{},nil
    local chiefs={}
    for i,b in ipairs(w.bases) do chiefs[i]=b.head.uid end
    for n=1,100 do
        local ch=(n-1)%50+1
        if ch==1 then seen={} names={} end
        s.offer(w)
        local j=assert(w.job)
        local h=j.hunt
        local story=stories[ch]
        assert(j.chapter==ch and j.name==story.name and j.site==0 and j.owner=="Civilian")
        assert(not seen[h.index] and not names[j.name] and h.edition==2 and h.label==places[h.index].label)
        seen[h.index]=true names[j.name]=true
        if ch==1 and n==1 then first=h.index end
        local slip=s.hunts.brief(h,ch)
        for _,str in ipairs({h.label,j.name,story.life,story.lie,places[h.index].tip}) do assert(slip:find(str,1,true)) end
        for k=2*ch-1,2*ch do
            for i=1,4 do assert(originals[k][i]==mail.read(k)[i]) end
        end
        if n==1 then
            s.pass(w) assert(not w.job)
            s.offer(w) assert(not w.job)
            w.world=w.offerWorld
            s.offer(w) assert(w.job==j and w.job.hunt.index==h.index)
        end
        assert(s.accept(w))
        h.found=true h.lastX=h.x+20 h.lastY=h.y h.lastZ=h.z
        h.losses=1
        local copy=mail.storage(w)
        mail.restore(copy) mail.init(copy)
        assert(s.valid(copy) and copy.job.hunt.found and copy.job.hunt.losses==1)
        w=copy j=w.job
        local paid=w.pending
        assert(s.completeHunt(w,j) and not s.completeHunt(w,j))
        assert(not w.claim and w.pending-paid>=j.fee and w.jobs==n)
        for i,b in ipairs(w.bases) do assert(chiefs[i]==b.head.uid) end
        local index,amount,_,_,who=mail.details(w,ch)
        assert(index==200+h.index and s.hunts.archive(index).label==h.label and who==j.name and tonumber(amount)==w.pending-paid)
        assert(s.hunts.brief(s.hunts.archive(index),ch):find(places[h.index].tip,1,true))
        locations[ch]=h.label
        w.world=w.offerWorld
    end
    assert(mail.rows(w)==50)
    for i=1,50 do
        local key,closed=mail.thread(w,i)
        local ch=(key+1)/2
        assert(closed and s.hunts.archive(mail.details(w,ch)).label==locations[ch])
    end
    return first
end
assert(round(22)~=round(71))
local old=table.clone(cfg)
old.hunts=false
local legacy=Systems(C,old)
local w=legacy.new(18)
legacy.offer(w)
local before=w.job
assert(legacy.accept(w))
local boss=w.bases[before.site].head.uid
s.resumeTarget(w)
assert(w.job.active and w.job.hunt and w.job.uid~=boss and w.job.chapter==before.chapter and w.job.fee==before.fee)
assert(w.bases[before.site].head.uid==boss)
print("PASS 200 independent contract settlements, 2 seeds, 50 chapters, replay, defer, migration and unchanged original correspondence")
