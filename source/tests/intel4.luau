-- Standalone Luau CLI. Only the marker transport is stubbed. The real
-- campaign chooses, discloses, persists and eventually retires each lead.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
local S=require("../src/sim")(C,cfg)
local Mail=require("../src/mail")
local function copy(v,lock)
    if type(v)~="table" then return v end
    local t={}
    for k,x in pairs(v) do t[k]=copy(x,lock) end
    return if lock then table.freeze(t) else t
end
local function reload(w,packed)
    local save=copy(Mail.storage(w))
    if packed then assert(save.memory18,"expected compact save") end
    Mail.restore(save)
    Mail.init(save)
    assert(S.valid(save) and save.rng==w.rng and save.serial==w.serial)
    return save
end
local live,title=nil,nil
local tracker={}
function tracker:add_coord_blip(x,y,z)
    assert(not live,"duplicated officer pin")
    live={x=x,y=y,z=z}
    return 1
end
function tracker:remove_blip(id)
    assert(id==1 and live)
    live,title=nil,nil
end
local nav={BlipTracker={new=function() return tracker end},COLORS={WHITE=1,YELLOW=2,RED=3}}
local vise={
    gameui={text_key=function(s) title=s return 101 end,text_key_release=function() end},
    native={call=function(k)
        if k=="MAP::GET_BLIP_COORDS" and live then return live.x,live.y,live.z end
    end},
}
local markers=require("../src/markers")(vise,nav,C,function() end,S,cfg)
local function visible(w,i,kind,show)
    local safe=copy(w,true)
    local b,site=safe.bases[i],C.sites[i]
    assert(markers.kind(safe,i)==kind,site.label.." map state")
    assert(not not S.located(safe,i)==show,site.label.." identity")
    markers.leader(safe,"officer",i,site.x,site.y,site.z)
    assert((live~=nil)==show,site.label.." streamed pin")
    if show then assert(title:find(b.head.name,1,true) and live.x==site.x and live.y==site.y) end
end
local w=S.new(81)
local family="S4S"
local order=S.command(w,family)
local first,rival,site,source=order[1],order[2],order[3],order[4]
local function uid(i) return w.bases[i].head.uid end
assert(S.findLead(w,family,uid(source))==first)
w.bases[rival].head.grudge=2
assert(S.findLead(w,family,uid(source))==rival)
w.seek=uid(site)
assert(S.findLead(w,family,uid(site))==rival,"source revealing themself")
w.claim={site=site}
assert(S.findLead(w,family,uid(source))==rival,"active claim")
w.claim=nil
local target=w.seek
w=reload(w)
assert(w.seek==target and S.findLead(w,family,uid(source))==site)
assert(S.findLead(w,"M7",uid(source))~=site and not S.findLead(w,"Vacant"))
visible(w,site,"Operation",false)
local witness=w.bases[source].head
local record={}
w.rng=100
local safe,untouched=copy(w,true),table.freeze({})
for _=1,5 do
    local chance,reason,_,which=S.questionChance(safe,safe.bases[source].head,family,"Officer","locate",100,untouched)
    assert(chance>0 and not reason and which==site and safe.rng==100 and safe.seek==target)
end
local declined=copy(w)
local refused={}
assert(not S.question(declined,declined.bases[source].head,family,"Officer","locate",0,refused))
assert(declined.seek==target and declined.rng==100 and not S.informed(declined,site))
local i,text,kind=S.question(w,witness,family,"Officer","locate",100,record)
assert(i==site and kind=="name" and text:find(w.bases[site].head.name,1,true))
assert(text:find(C.sites[site].label,1,true) and record.answer:find(C.sites[site].label,1,true))
assert(not w.seek and S.informed(w,site) and w.bases[site].tipUid==target)
assert(S.findLead(w,family,uid(source))==rival)
assert(not S.located(w,source) and not S.informed(w,rival))
visible(w,site,"Intel",true)
local seed=w.rng
local _,_,again=S.question(w,witness,family,"Officer","locate",100,record)
assert(again=="told" and w.rng==seed)
-- Force the compact save path with populated rosters. The pin belongs
-- to this site and UID even if the witness's journal isn't loaded.
assert(S.answers(record)[2]==-1)
for n,base in ipairs(w.bases) do
    if C.sites[n].retired then continue end
    for _=1,4 do S.contact(w,n,S.identity(w,base.owner)) end
end
w=reload(w,true)
assert(S.informed(w,site))
visible(w,site,"Intel",true)
-- A vacant office and even an old save retaining tipUid must not leak
-- the replacement. Questioning someone else can locate that new officer.
S.successor(w,site,target)
local b=w.bases[site]
assert(b.head.due and not S.informed(w,site))
visible(w,site,"Operation",false)
w.world=b.head.due
S.update(w,0,0,0)
assert(not b.head.due and b.head.uid~=target)
b.tipUid=target
w=reload(w,true)
visible(w,site,"Operation",false)
w.seek=uid(site)
assert(S.findLead(w,family,uid(source))==site)
w.rng=100
assert(S.question(w,w.bases[source].head,family,"Officer","locate",100,{})==site)
visible(w,site,"Intel",true)
assert(S.change(w,site,C.player,uid(site),"Dispute"))
local owned=w.bases[site]
owned.owner,owned.vacantUntil=C.player,nil
owned.head=S.newMember(w,C.player)
owned.paidAt,owned.since=w.t,w.t
S.city.track(w,site)
assert(not S.informed(w,site) and not S.findLead(w,C.player))
visible(w,site,"Operation",true)
-- An accepted job reveals one specific UID only for the duration of the
-- contract. Its offer grants no free intel, nor does it unlock the family.
w=S.new(86)
w.job={site=site,uid=uid(site),owner=family,name=w.bases[site].head.name,rank=S.rank(w,site),
    chapter=1,fee=800,bonuses={"fast","solo"},flags={fast=true,solo=true}}
w.seek=uid(site)
visible(w,site,"Operation",false)
assert(S.findLead(w,family,uid(source))==site)
assert(S.accept(w) and not S.informed(w,site))
w=reload(w)
visible(w,site,"Contract",true)
assert(S.findLead(w,family,uid(source))~=site and not S.located(w,first))
w.job.uid=uid(rival)
assert(not S.located(w,site) and not S.located(w,rival))
w.job=nil
visible(w,site,"Operation",false)
for _,n in ipairs(order) do w.bases[n].tipUid=uid(n) end
assert(not S.findLead(w,family,uid(source)))
local chance,reason=S.questionChance(w,w.bases[source].head,family,"Officer","locate",100,{})
assert(chance==0 and reason=="noLead")
print("PASS officer selection, immutable preview, earned map pins, compact reload, succession, crew and contract visibility")
