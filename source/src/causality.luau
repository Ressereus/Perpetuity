-- Pure causal feedback presenter. Normalized facts, reports and decisions in;
-- bounded English UI lines out. No VISE, no natives, no handles, no mutation.
-- The input schema and channel budgets are documented in MEMORY_FEEDBACK.md.
local C={}
C.version=1
local tones={info=true,positive=true,negative=true,rumour=true}
C.tones={info=true,positive=true,negative=true,rumour=true}
C.factKinds={"favor","grievance","defended","betrayal","humiliation","interrogation","recruitment","loss"}
local factKinds={}
for _,k in ipairs(C.factKinds) do factKinds[k]=true end
C.defaultChannel="news"

local limits={
    toast={title=32,body=88,reason=64},
    menu={title=40,body=140,reason=96},
    feed={title=48,body=180,reason=150},
    news={title=64,body=300,reason=170},
    chronicle={title=64,body=360,reason=180},
}
C.limits={}
for name,b in pairs(limits) do C.limits[name]={title=b.title,body=b.body,reason=b.reason} end

local function clean(value)
    local s=if type(value)=="string" then value elseif type(value)=="number" then tostring(value) else ""
    s=s:gsub("[%c%s]+"," ")
    return (s:gsub("^%s+",""):gsub("%s+$",""))
end

-- UTF-8 byte cap. Never cuts a multi-byte sequence; the ellipsis is ASCII.
local function clip(text,limit)
    local s=clean(text)
    if #s<=limit then return s end
    local n=math.max(1,limit-3)
    while n>0 do
        local b=string.byte(s,n+1)
        if b and b>=128 and b<192 then n-=1 else break end
    end
    local out=(s:sub(1,n):gsub("%s+$",""))
    if out=="" then out=s:sub(1,n) end
    return out.."..."
end

local function fit(text,limit,fallback)
    local s=clip(text,limit)
    if s~="" then return s end
    return clip(fallback,limit)
end

local function upperFirst(s)
    local b=string.byte(s,1)
    if b and b>=97 and b<=122 then return string.char(b-32)..s:sub(2) end
    return s
end

local function terminate(s)
    if s=="" then return s end
    local last=s:sub(-1)
    if last=="." or last=="!" or last=="?" then return s end
    return s.."."
end

-- Only the player's own label is made lower-case mid-sentence. Proper names
-- and accents are returned verbatim; no string.lower on a display name.
local function inline(name)
    if name=="You" then return "you" end
    if name:sub(1,5)=="Your " then return "your "..name:sub(6) end
    return name
end

local function isEntityId(s)
    -- Memory entity keys: p<uid>, l<site>, f<family token>, d<district token>.
    -- Unmapped keys are never printed as display names.
    return s:match("^[pl]%d+$")~=nil or s:match("^[fd][A-Z0-9]")~=nil
end

local function isPlaceRef(ref)
    if type(ref)=="string" then return ref:match("^l%d+$")~=nil end
    if type(ref)=="table" then
        if ref.kind=="place" then return true end
        local id=if ref.id~=nil then ref.id else ref.uid
        return type(id)=="string" and id:match("^l%d+$")~=nil
    end
    return false
end

local function lookupName(ref,ctx)
    if ref==nil then return nil end
    local t=type(ref)
    if t=="string" or t=="number" then
        local mapped=ctx.names[ref]
        if mapped==nil and t=="number" then mapped=ctx.names[tostring(ref)] end
        if mapped~=nil then
            local m=clean(mapped)
            if m~="" then return m end
        end
        if t=="string" then
            local s=clean(ref)
            if s~="" and not isEntityId(s) then return s end
        end
        return nil
    elseif t=="table" then
        local name=ref.name or ref.label
        if name~=nil then
            local s=clean(name)
            if s~="" then return s end
        end
        -- Memory witnesses are tables: {person="p42",trait=...,loyalty=...}.
        local id=if ref.id~=nil then ref.id elseif ref.uid~=nil then ref.uid else ref.person
        if id~=nil then return lookupName(id,ctx) end
    end
    return nil
end

local function nameOf(ref,ctx,fallback)
    local s=lookupName(ref,ctx)
    if s and s~="" then return s end
    return fallback
end

local function idText(value)
    if type(value)=="string" then
        local s=clean(value)
        if s~="" then return s end
    elseif type(value)=="number" and value==value then
        return tostring(value)
    end
    return nil
end

local function refKey(ref)
    if type(ref)=="table" then
        local id=idText(ref.id) or idText(ref.uid) or idText(ref.person)
        if id then return id end
        return idText(ref.name) or idText(ref.label) or "?"
    end
    return idText(ref) or "?"
end

local function normalizeContext(context)
    local raw=if type(context)=="table" then context else {}
    local channel=raw.channel
    if type(channel)~="string" or not limits[channel] then channel=C.defaultChannel end
    local date
    if raw.date~=nil then
        local d=clip(raw.date,40)
        if d~="" then date=d end
    end
    return {channel=channel,limits=limits[channel],names=if type(raw.names)=="table" then raw.names else {},
        place=raw.place,date=date,records=if type(raw.records)=="table" then raw.records else nil,
        causes=if type(raw.causes)=="table" then raw.causes else nil}
end

local function factKind(record)
    local k=record.kind or record.type
    if k=="front_defended" then k="defended"
    elseif k=="questioning" then k="interrogation"
    elseif k=="grudge" then k="grievance" end
    if type(k)=="string" and factKinds[k] then return k end
    return nil
end

local function recordKind(record)
    if type(record)~="table" then return "incident" end
    if record.kind=="report" or record.kind=="propagation" or record.kind=="rumour" or record.kind=="rumor" or record.kind=="gossip" then
        return "report"
    end
    -- Real Memory.settle delivery: {fact=<source id>,type=<fact type>,to=...,channel=...,confirmed,rumor}.
    if record.fact~=nil and (record.to~=nil or record.channel~=nil) then return "report" end
    local k=record.kind or record.type
    if k=="decision" or k=="choice" then return "decision" end
    if k=="chain" then return "chain" end
    return "fact"
end

local function placeOf(record,ctx,fallback)
    local ref=record.place
    if ref==nil then ref=ctx.place end
    local s=if ref~=nil then lookupName(ref,ctx) else nil
    if s and s~="" then return s end
    return fallback
end

local function factKey(record)
    local kind=factKind(record) or "incident"
    return table.concat({kind,refKey(record.actor),refKey(record.target),refKey(record.place),refKey(record.victim)},"|")
end

local function causeIds(record)
    local out={}
    local raw=record.cause
    if type(raw)=="table" then
        if raw.id~=nil or raw.kind~=nil or raw.type~=nil then
            local id=idText(raw.id)
            if id then table.insert(out,id) end
        else
            for _,v in ipairs(raw) do
                local id=if type(v)=="table" then idText(v.id) else idText(v)
                if id then table.insert(out,id) end
            end
        end
    else
        local id=idText(raw)
        if id then table.insert(out,id) end
    end
    return out
end

local function witnessesOf(record,ctx)
    local raw=record.witnesses
    local names,total={},0
    if type(raw)=="table" then
        total=#raw
        for i=1,total do
            local n=lookupName(raw[i],ctx)
            if n and n~="" then table.insert(names,n) end
        end
    elseif type(raw)=="number" and raw>0 then
        total=math.floor(raw)
    elseif type(raw)=="string" then
        local n=lookupName(raw,ctx)
        if n then total=1 table.insert(names,n) end
    end
    return names,total
end

local function witnessSentence(names,total)
    if total<=0 then return "No witnesses." end
    if #names==0 then return total==1 and "1 witness." or total.." witnesses." end
    if total==1 then return names[1].." saw it." end
    if #names>=2 then
        if total==2 then return names[1].." and "..names[2].." saw it." end
        local extra=total-2
        return names[1]..", "..names[2].." and "..extra..(if extra==1 then " other" else " others").." saw it."
    end
    local extra=total-1
    return names[1].." and "..extra..(if extra==1 then " other" else " others").." saw it."
end

local factTitle={favor="Favor done",grievance="Grievance recorded",defended="Front defended",betrayal="Betrayal recorded",
    humiliation="Humiliation recorded",interrogation="Interrogation recorded",recruitment="Recruitment recorded",loss="A loss to remember"}
local factTone={favor="positive",defended="positive",recruitment="positive",grievance="negative",betrayal="negative",
    humiliation="negative",loss="negative",interrogation="info"}

local function atPlace(place)
    return if place then " at "..place else ""
end

-- Lower-case clause used after "that", "says" and "Because". Past tense and
-- modals keep every name usable without subject-verb agreement changes.
local function eventClause(fact,ctx)
    local kind=factKind(fact)
    local actor=inline(nameOf(fact.actor,ctx,"someone"))
    local target=inline(nameOf(fact.target,ctx,"someone"))
    local place=placeOf(fact,ctx,nil)
    if kind=="favor" then
        return actor.." did "..target.." a favor"..atPlace(place)
    elseif kind=="grievance" then
        local where=if place then " over what happened at "..place else ""
        return target.." took offense at "..actor..where
    elseif kind=="defended" then
        if isPlaceRef(fact.target) then
            -- Memory.settle / Memory.emit shape: target is the defended place.
            local front=lookupName(fact.target,ctx) or "a local front"
            local where=placeOf(fact,ctx,nil)
            local tail=if where and where~=front then " at "..where else ""
            return actor.." defended "..front..tail
        end
        -- Normalized presenter shape: target is the attacker, place the front.
        local front=placeOf(fact,ctx,"a local front")
        local against=if lookupName(fact.target,ctx) then " against "..target else ""
        return actor.." defended "..front..against
    elseif kind=="betrayal" then
        return actor.." betrayed "..target..atPlace(place)
    elseif kind=="humiliation" then
        return actor.." humiliated "..target..atPlace(place)
    elseif kind=="interrogation" then
        return actor.." questioned "..target..atPlace(place)
    elseif kind=="recruitment" then
        return actor.." recruited "..target..atPlace(place)
    elseif kind=="loss" then
        return target.." lost "..nameOf(fact.victim,ctx,"someone close")
    end
    return actor.." was involved in an incident"..atPlace(place)
end

local function directReason(fact,ctx)
    local kind=factKind(fact)
    local actor=inline(nameOf(fact.actor,ctx,"Someone"))
    local target=nameOf(fact.target,ctx,"Someone")
    local targetInline=inline(nameOf(fact.target,ctx,"someone"))
    local front=placeOf(fact,ctx,"the front")
    if kind=="favor" then return target.." will remember the favor."
    elseif kind=="grievance" then return target.." will remember it."
    elseif kind=="defended" then
        if isPlaceRef(fact.target) then
            local front=lookupName(fact.target,ctx)
            return if front then front.." held." else "The front held."
        end
        if lookupName(fact.target,ctx) then return target.." failed to take "..front.."." end
        return "The front held."
    elseif kind=="betrayal" then return target.." will remember the broken trust."
    elseif kind=="humiliation" then return target.." will remember the humiliation."
    elseif kind=="interrogation" then return "Answers were demanded from "..targetInline.."."
    elseif kind=="recruitment" then return target.." will remember who made the offer."
    elseif kind=="loss" then
        if lookupName(fact.actor,ctx) then return target.." blames "..actor.."." end
        return target.." will not forget."
    end
    return "No reliable details are available yet."
end

local function emit(ctx,fields)
    local lim=ctx.limits
    local parents={}
    for i,p in ipairs(fields.parents or {}) do parents[i]=tostring(p) end
    local line={
        id=tostring(fields.id or "event"),
        kind=fields.kind or "incident",
        title=fit(fields.title,lim.title,"Incident recorded"),
        body=fit(fields.body,lim.body,"An event was recorded, but its details are unclear."),
        reason=fit(fields.reason,lim.reason,"No further explanation was recorded."),
        tone=if tones[fields.tone] then fields.tone else "info",
        parents=parents,
        confirmed=fields.confirmed~=false,
        channel=ctx.channel,
        count=fields.count or 1,
        key=fields.key or "",
        dedup=fields.key or "",
    }
    if ctx.date then line.date=ctx.date end
    if fields.basedOnRumour then line.basedOnRumour=true end
    return line
end

local function buildFact(record,id,ctx)
    local kind=factKind(record)
    if not kind then
        local actor=nameOf(record.actor,ctx,"Someone")
        return emit(ctx,{id=id,kind="incident",title="Incident recorded",
            body=actor.." was involved in an incident, but its details are unclear.",
            reason="No reliable details are available yet.",tone="info",parents=causeIds(record),confirmed=true,count=1,key=factKey(record)})
    end
    local names,total=witnessesOf(record,ctx)
    local body=upperFirst(eventClause(record,ctx))..". "..witnessSentence(names,total)
    return emit(ctx,{id=id,kind=kind,title=factTitle[kind],body=body,reason=directReason(record,ctx),tone=factTone[kind],
        parents=causeIds(record),confirmed=true,count=1,key=factKey(record)})
end

local function buildAggregate(entries,ctx)
    local first=entries[1].record
    local kind=factKind(first)
    local count=#entries
    local actor=inline(nameOf(first.actor,ctx,"someone"))
    local target=inline(nameOf(first.target,ctx,"someone"))
    local targetStart=nameOf(first.target,ctx,"Someone")
    local place=placeOf(first,ctx,nil)
    local title,body,reason,tone
    if kind=="favor" then
        title=count.." favors remembered"
        body=upperFirst(actor.." did "..target.." "..count.." favors"..atPlace(place)).."."
        reason=targetStart.." will remember each one."
        tone="positive"
    elseif kind=="grievance" then
        title=count.." grievances recorded"
        local where=if place then " over what happened at "..place else ""
        body=upperFirst(target.." logged "..count.." grievances against "..actor..where).."."
        reason="None of them has been settled."
        tone="negative"
    elseif kind=="defended" then
        if isPlaceRef(first.target) then
            local front=lookupName(first.target,ctx) or "a local front"
            title=count.." defenses recorded"
            body=upperFirst(actor.." defended "..front.." "..count.." times").."."
            reason="The front kept holding."
            tone="positive"
        else
        local front=placeOf(first,ctx,"a local front")
        title=count.." fronts defended"
        local against=if lookupName(first.target,ctx) then " against "..target else ""
        body=upperFirst(actor.." defended "..front.." "..count.." times"..against).."."
        reason=if lookupName(first.target,ctx) then targetStart.." failed "..count.." times to take it." else "The front kept holding."
        tone="positive"
        end
    elseif kind=="betrayal" then
        title=count.." betrayals recorded"
        body=upperFirst(actor.." betrayed "..target.." "..count.." times"..atPlace(place)).."."
        reason=targetStart.." will not forget any of them."
        tone="negative"
    elseif kind=="humiliation" then
        title=count.." humiliations recorded"
        body=upperFirst(actor.." humiliated "..target.." "..count.." times"..atPlace(place)).."."
        reason=targetStart.." will remember every one."
        tone="negative"
    elseif kind=="interrogation" then
        title=count.." interrogations recorded"
        body=upperFirst(actor.." questioned "..target.." "..count.." times"..atPlace(place)).."."
        reason="Answers were demanded from "..target.." more than once."
        tone="info"
    elseif kind=="recruitment" then
        title=count.." recruitments recorded"
        body=upperFirst(actor.." recruited "..target.." "..count.." times"..atPlace(place)).."."
        reason=targetStart.." will remember who made the offer."
        tone="positive"
    elseif kind=="loss" then
        title=count.." losses remembered"
        body=upperFirst(target.." lost "..count.." people close to them").."."
        reason=targetStart.." will carry every loss."
        tone="negative"
    else
        title=count.." incidents recorded"
        body=upperFirst("there were "..count.." incidents involving "..actor..atPlace(place)).."."
        reason="Details are limited."
        tone="info"
    end
    local parents={}
    for _,e in ipairs(entries) do table.insert(parents,e.id) end
    return emit(ctx,{id="summary:"..entries[1].id,kind=kind or "incident",title=title,body=body,reason=reason,tone=tone,
        parents=parents,confirmed=true,count=count,key=factKey(first)})
end

local function buildIndex(entries,ctx)
    local index={}
    if ctx.records then
        for i=1,#ctx.records do
            local r=ctx.records[i]
            if type(r)=="table" then
                local id=idText(r.id)
                if id and index[id]==nil then index[id]=r end
            end
        end
    end
    for _,e in ipairs(entries) do
        if (e.kind=="fact" or e.kind=="report") and e.record.id~=nil then index[e.id]=e.record end
    end
    return index
end

local function resolveRecord(id,index,ctx)
    if id==nil then return nil end
    local rec=index[id]
    if rec then return rec end
    if ctx.causes then
        local c=ctx.causes[id]
        if c==nil then c=ctx.causes[tostring(id)] end
        if type(c)=="table" and (c.kind~=nil or c.type~=nil) then return c end
    end
    return nil
end

local function resolveLabel(id,ctx)
    if ctx.causes then
        local c=ctx.causes[id]
        if type(c)=="string" then
            local s=clean(c)
            if s~="" then return s end
        end
    end
    return nil
end

local function factFromRef(ref,index,ctx)
    if type(ref)=="table" then
        if recordKind(ref)=="fact" then return ref end
        return nil
    end
    local id=idText(ref)
    if not id then return nil end
    local r=resolveRecord(id,index,ctx)
    if r and recordKind(r)=="fact" then return r end
    return nil
end

local function reportClaim(record,ctx,index)
    local fact=factFromRef(record.fact,index,ctx)
    if fact then return eventClause(fact,ctx) end
    local claim=clean(record.claim)
    if claim~="" then return claim end
    return "something happened, but the details are unclear"
end

local function reportCauseClause(record,ctx,index)
    local clause=reportClaim(record,ctx,index)
    local witness=lookupName(record.witness or record.via or record.source,ctx)
    if record.confirmed==true then
        if witness then return "a witness account from "..inline(witness).." says "..clause end
        return "a confirmed report says "..clause
    end
    if witness then return "a rumor attributed to "..inline(witness).." says "..clause end
    return "an unconfirmed rumor says "..clause
end

local function buildReport(record,id,ctx,index)
    local fact=factFromRef(record.fact,index,ctx)
    local clause=reportClaim(record,ctx,index)
    local witness=lookupName(record.witness or record.via or record.source,ctx)
    local holderRef=record.holder or record.knownBy or record.to
    local holder=lookupName(holderRef,ctx)
    local holderIsPlace=isPlaceRef(holderRef)
    local confirmed=record.confirmed==true
    local wit=if witness then inline(witness) else nil
    local title,body,reason
    if confirmed then
        title=if witness then "Witness account" else "Confirmed report"
        if witness and holder then
            body=holder.." heard from "..wit.." that "..clause.."."
        elseif witness then
            body="According to "..wit..", "..clause.."."
        elseif holder then
            if holderIsPlace then
                body="Confirmed at "..holder..": "..clause.."."
            else
                body=holder.." received confirmation that "..clause.."."
            end
        else
            body="It is confirmed that "..clause.."."
        end
        reason=if witness then "Named source: "..wit.."."
            elseif holderIsPlace and holder then "Confirmed at "..holder.."."
            else "Confirmed, but no source was named."
    else
        title=if holder then "Rumor reaches "..inline(holder) else "Unconfirmed rumor"
        if witness and holder then
            body="Rumor from "..wit.." reaches "..inline(holder)..": "..clause.."."
        elseif witness then
            body="A rumor attributed to "..wit.." says "..clause.."."
        elseif holder then
            body="An unconfirmed rumor reached "..inline(holder)..": "..clause.."."
        else
            body="An unconfirmed rumor says "..clause.."."
        end
        reason=if witness then "Unconfirmed; attributed to "..wit.."." else "Unconfirmed; no source was named."
    end
    local parents={}
    if fact then
        table.insert(parents,idText(fact.id) or (id..":fact"))
    elseif record.fact~=nil then
        if type(record.fact)=="table" then
            table.insert(parents,idText(record.fact.id) or (id..":fact"))
        else
            local fid=idText(record.fact)
            if fid then table.insert(parents,fid) end
        end
    end
    local causeId=idText(record.cause)
    if not causeId and fact then causeId=idText(fact.cause) end
    if causeId and causeId~=parents[1] then table.insert(parents,causeId) end
    local fkey=if type(record.fact)=="table" then (idText(record.fact.id) or "inline") else (idText(record.fact) or "?")
    local key="report|"..fkey.."|"..refKey(holderRef).."|"..tostring(confirmed)
    local factType=if fact then factKind(fact) else nil
    if confirmed and not witness and factType and factType~="defended" then
        -- A direct delivery of a non-defended fact is the fact itself for the
        -- player, not a generic wire confirmation. Keep defended unchanged.
        return emit(ctx,{id=id,kind="report",title=factTitle[factType],
            body=upperFirst(eventClause(fact,ctx))..".",reason=directReason(fact,ctx),
            tone=factTone[factType] or "info",parents=parents,confirmed=true,count=1,key=key})
    end
    return emit(ctx,{id=id,kind="report",title=title,body=body,reason=reason,tone=if confirmed then "info" else "rumour",
        parents=parents,confirmed=confirmed,count=1,key=key})
end

local function causeClause(entry,index,ctx,fallbackId)
    local id
    if type(entry)=="table" then
        local k=recordKind(entry)
        if k=="report" then return reportCauseClause(C.fromReport(entry),ctx,index) end
        if k=="decision" then return "an earlier decision" end
        if factKind(entry) then return eventClause(entry,ctx) end
        local label=clean(entry.label or entry.title or entry.text)
        if label~="" then return label end
        id=idText(entry.id) or fallbackId
    else
        id=idText(entry)
    end
    if id then
        local rec=resolveRecord(id,index,ctx)
        if rec then
            local k=recordKind(rec)
        if k=="report" then return reportCauseClause(C.fromReport(rec),ctx,index) end
            if k=="fact" and factKind(rec) then return eventClause(rec,ctx) end
            if k=="decision" then return "an earlier decision" end
        end
        local label=resolveLabel(id,ctx)
        if label then return label end
    end
    return "of an earlier event"
end

local function decisionCauses(record)
    local raw=if record.causes~=nil then record.causes elseif record.because~=nil then record.because else record.motives
    if type(raw)=="table" then
        if raw.id~=nil or raw.kind~=nil or raw.type~=nil then return {raw} end
        return raw
    elseif raw~=nil then
        return {raw}
    end
    return {}
end

local function buildDecision(record,id,ctx,index)
    local decider=nameOf(record.decider or record.by or record.actor,ctx,"Someone")
    local action=clean(record.action or record.change or record.text)
    if action=="" then action="made a different call" end
    action=(action:gsub("%.$",""))
    local title=decider.." "..action
    local body=terminate(title)
    local effect=clean(record.effect or record.outcome or record.result)
    if effect~="" then body..=" "..terminate(effect) end
    local list=decisionCauses(record)
    local clauses,parents={},{}
    local rumour=false
    for i,entry in ipairs(list) do
        local fallback=id..":cause:"..i
        table.insert(clauses,causeClause(entry,index,ctx,fallback))
        local cid=if type(entry)=="table" then (idText(entry.id) or fallback) else idText(entry)
        if cid then table.insert(parents,cid) end
        local rec=if type(entry)=="table" then entry else resolveRecord(idText(entry),index,ctx)
        if rec and recordKind(rec)=="report" and rec.confirmed~=true then rumour=true end
    end
    local reason
    if #clauses==0 then reason="Because the reason was not recorded."
    elseif #clauses==1 then reason="Because "..clauses[1].."."
    else
        local joined=if #clauses==2 then clauses[1].." and "..clauses[2]
            else table.concat(clauses,", ",1,#clauses-1).." and "..clauses[#clauses]
        reason="Because "..joined.."."
    end
    local tone=record.tone
    if tone~="info" and tone~="positive" and tone~="negative" then tone="info" end
    return emit(ctx,{id=id,kind="decision",title=title,body=body,reason=reason,tone=tone,parents=parents,confirmed=true,
        count=1,key="decision|"..refKey(record.decider or record.by or record.actor).."|"..action,basedOnRumour=rumour or nil})
end

local function emptyLine(ctx)
    return emit(ctx,{id="empty",kind="empty",title="Nothing to report",body="No event was recorded.",
        reason="No cause was given.",tone="info",parents={},confirmed=true,count=1,key="empty"})
end

local function listFrom(input)
    if type(input)~="table" then return nil end
    if input.kind=="chain" or input.type=="chain" then
        local list={}
        if type(input.steps)=="table" and #input.steps>0 then
            for i=1,#input.steps do table.insert(list,input.steps[i]) end
        else
            for _,rows in ipairs({input.facts,(if input.reports~=nil then input.reports else (input.rumours or input.rumors)),input.decisions}) do
                if type(rows)=="table" then for i=1,#rows do table.insert(list,rows[i]) end end
            end
        end
        return list
    end
    if #input>0 then
        local list={}
        for i=1,#input do list[i]=input[i] end
        return list
    end
    if input.kind~=nil or input.type~=nil then return {input} end
    return {}
end

function C.present(input,context)
    local ctx=normalizeContext(context)
    local list=listFrom(input)
    if not list or #list==0 then return {emptyLine(ctx)} end
    local entries,counters={},{}
    for i=1,#list do
        local r=list[i]
        if type(r)=="table" and recordKind(r)=="report" then r=C.fromReport(r) end
        local kind=recordKind(r)
        counters[kind]=(counters[kind] or 0)+1
        local id=if type(r)=="table" then idText(r.id) else nil
        if not id then
            local prefix=if kind=="decision" then "decision" elseif kind=="report" then "report" elseif kind=="fact" then "fact" else "incident"
            id=prefix..":"..counters[kind]
        end
        entries[i]={record=r,id=id,kind=kind}
    end
    local index=buildIndex(entries,ctx)
    local lines={}
    local i=1
    while i<=#entries do
        local e=entries[i]
        if e.kind=="fact" then
            local key=factKey(e.record)
            local group={e}
            local j=i+1
            while j<=#entries and entries[j].kind=="fact" and factKey(entries[j].record)==key do
                table.insert(group,entries[j]) j+=1
            end
            if #group==1 then table.insert(lines,buildFact(e.record,e.id,ctx))
            else table.insert(lines,buildAggregate(group,ctx)) end
            i=j
        elseif e.kind=="report" then
            table.insert(lines,buildReport(e.record,e.id,ctx,index)) i+=1
        elseif e.kind=="decision" then
            table.insert(lines,buildDecision(e.record,e.id,ctx,index)) i+=1
        else
            table.insert(lines,emit(ctx,{id=e.id,kind="incident",title="Incident recorded",
                body="Someone was involved in an incident, but its details are unclear.",
                reason="No reliable details are available yet.",tone="info",parents={},confirmed=true,count=1,key="incident"})) i+=1
        end
    end
    if #lines==0 then table.insert(lines,emptyLine(ctx)) end
    return lines
end

function C.line(record,context) return C.present(record,context)[1] end
function C.fact(fact,context) return C.line(fact,context) end
function C.report(report,context) return C.line(report,context) end
function C.decision(decision,context) return C.line(decision,context) end
function C.chain(chain,context) return C.present(chain,context) end
function C.aggregate(facts,context) return C.present(facts,context) end

-- Adapter from the real Memory fact shape
-- {id,type,at,actor?,target,place?,district?,value,note?,cause?,settled,
--  witnesses={{person,trait,loyalty,family?,district?,kin?}},deliveries}
-- to the normalized presenter record. No Memory module is imported.
function C.fromMemory(entry)
    if type(entry)~="table" then return entry end
    local kind=entry.kind or entry.type
    if kind=="report" or kind=="propagation" or kind=="rumour" or kind=="rumor" then
        return {kind="report",id=entry.id,fact=entry.fact,claim=entry.claim,witness=entry.witness or entry.via or entry.source,
            holder=entry.holder or entry.knownBy or entry.to,confirmed=entry.confirmed,cause=entry.cause,
            channel=entry.channel,trait=entry.trait,loyalty=entry.loyalty}
    end
    -- A real Memory.settle report entry carries the source fact id in `fact`
    -- and its delivery in `to`/`channel`/`confirmed`.
    if entry.fact~=nil and (entry.to~=nil or entry.channel~=nil) then return C.fromReport(entry) end
    if kind=="decision" or kind=="choice" then
        return {kind="decision",id=entry.id,decider=entry.decider or entry.by,action=entry.action or entry.change,
            target=entry.target,effect=entry.effect,causes=entry.causes or entry.because or entry.motives,tone=entry.tone,confirmed=entry.confirmed}
    end
    return {kind=kind,id=entry.id,actor=entry.actor,target=entry.target,victim=entry.victim,place=entry.place,witnesses=entry.witnesses,
        at=entry.at,note=entry.note,value=entry.value,district=entry.district,cause=entry.cause}
end

-- Adapter for one delivery entry returned by Memory.settle(mem,tick):
-- {fact,type,at,actor?,target,place?,district?,value,note?,cause?,settled,
--  to,via,channel,trait?,loyalty?,confirmed,rumor}
-- `via` is empty on confirmed target/place deliveries. `to` is the recipient
-- (holder); `via` is the named witness on family/district/kin deliveries.
-- The source fact is embedded inline so a report can be presented without a
-- separate record index. `cause` is kept on both the report and its fact.
function C.fromReport(entry)
    if type(entry)~="table" then return entry end
    if entry.kind=="report" or entry.kind=="propagation" or entry.kind=="rumour" or entry.kind=="rumor" then
        return entry
    end
    local source=entry.fact
    local sourceId=if type(source)=="table" then (source.id or source.fact) else source
    local via=entry.via
    if via=="" then via=nil end
    local confirmed=entry.confirmed==true and entry.rumor~=true
    local reportId="report:"..tostring(sourceId or "?")..":"..tostring(entry.to or "?")..":"..tostring(entry.channel or "?")
    local inline={id=sourceId,kind=entry.type or entry.kind,actor=entry.actor,target=entry.target,place=entry.place,
        district=entry.district,value=entry.value,note=entry.note,cause=entry.cause}
    return {kind="report",id=reportId,fact=inline,source=sourceId,cause=entry.cause,
        witness=via,holder=entry.to,confirmed=confirmed,channel=entry.channel,
        trait=entry.trait,loyalty=entry.loyalty,at=entry.at,settled=entry.settled}
end

-- Anti-spam selection for one Memory.settle report (one entry per delivery).
-- Pure and stateless: the caller may pass opts.seen to skip keys already shown.
local function reportEntries(input)
    if type(input)~="table" then return {} end
    if input.kind=="report" or input.kind=="propagation" or input.kind=="rumour" or input.kind=="rumor"
        or (input.fact~=nil and (input.to~=nil or input.channel~=nil)) then
        return {input}
    end
    if #input>0 then
        local out={}
        for i=1,#input do out[i]=input[i] end
        return out
    end
    return {}
end

local function reportSourceId(record,index)
    local fact=record.fact
    local id
    if type(fact)=="table" then id=idText(fact.id) or idText(record.source) or idText(record.factId)
    else id=idText(fact) or idText(record.source) or idText(record.factId) end
    return id or ("#"..tostring(index))
end

local function reportCauseId(record)
    local cause=idText(record.cause)
    if not cause and type(record.fact)=="table" then cause=idText(record.fact.cause) end
    return cause
end

local function joinList(items)
    if #items==0 then return "" end
    if #items==1 then return items[1] end
    if #items==2 then return items[1].." and "..items[2] end
    return table.concat(items,", ",1,#items-1).." and "..items[#items]
end

local function spreaderPhrase(names,total)
    if total<=0 or #names==0 then return nil end
    local items={}
    local shown=math.min(#names,2)
    for i=1,shown do items[#items+1]=names[i] end
    local extra=total-shown
    if extra>0 then items[#items+1]=extra..(if extra==1 then " other" else " others") end
    local verb=if total==1 then " is spreading the word that " else " are spreading the word that "
    return joinList(items)..verb
end

local function recipientPhrase(names,total)
    if total<=0 or #names==0 then return "Unconfirmed; no recipient was named." end
    local items={}
    local shown=math.min(#names,4)
    for i=1,shown do items[#items+1]=names[i] end
    local extra=total-shown
    if extra>0 then items[#items+1]=extra..(if extra==1 then " other" else " others") end
    return "Unconfirmed; reaching "..joinList(items).."."
end

local function addUnique(order,ref,ctx)
    if ref==nil or ref=="" then return end
    local key=refKey(ref)
    if key=="?" or key=="" or order.map[key] then return end
    order.map[key]=true
    order.total+=1
    local name=lookupName(ref,ctx)
    if name then order.names[#order.names+1]=name end
end

local function spreadLine(group,ctx,index)
    local first=group[1]
    local clause=reportClaim(first,ctx,index or {})
    local witnesses={names={},map={},total=0}
    local recipients={names={},map={},total=0}
    local count=0
    for _,rec in ipairs(group) do
        if rec.confirmed~=true then
            count+=1
            addUnique(witnesses,rec.witness or rec.via or rec.source,ctx)
            addUnique(recipients,rec.holder or rec.knownBy or rec.to,ctx)
        end
    end
    local subject=spreaderPhrase(witnesses.names,witnesses.total)
    local body
    if subject then body=upperFirst(subject..clause..".")
    else body="An unconfirmed rumor is spreading that "..clause.."." end
    local reason=recipientPhrase(recipients.names,recipients.total)
    local sourceId=reportSourceId(first,1)
    local parents={sourceId}
    local cause=reportCauseId(first)
    if cause and cause~=sourceId then parents[#parents+1]=cause end
    return emit(ctx,{id="spread:"..sourceId,kind="report",title="Word is spreading",body=body,reason=reason,
        tone="rumour",parents=parents,confirmed=false,count=count,key="spread|"..sourceId})
end

function C.select(report,context,options)
    local ctx=normalizeContext(context)
    local opts=if type(options)=="table" then options else {}
    if opts.channel and limits[opts.channel] then
        ctx.channel=opts.channel
        ctx.limits=limits[opts.channel]
    end
    local raw=reportEntries(report)
    if #raw==0 then return {} end
    local index={}
    if ctx.records then
        for _,r in ipairs(ctx.records) do
            if type(r)=="table" then
                local id=idText(r.id)
                if id then index[id]=r end
            end
        end
    end
    local groups,groupIndex={},{}
    for i=1,#raw do
        local entry=raw[i]
        local rec
        if type(entry)=="table" and (entry.kind=="report" or entry.kind=="propagation" or entry.kind=="rumour" or entry.kind=="rumor") then
            rec=entry
        else
            rec=C.fromReport(entry)
        end
        if type(rec)=="table" then
            local sid=reportSourceId(rec,i)
            local group=groupIndex[sid]
            if not group then
                group={id=sid,entries={},order=#groups+1}
                groupIndex[sid]=group
                groups[#groups+1]=group
            end
            group.entries[#group.entries+1]=rec
        end
    end
    local candidates={}
    for _,group in ipairs(groups) do
        local confirmed
        local rumours={}
        for _,rec in ipairs(group.entries) do
            if rec.confirmed==true then
                local rank=if rec.channel=="target" then 1 elseif rec.channel=="place" then 2 else 3
                if not confirmed or rank<confirmed.rank then confirmed={rec=rec,rank=rank} end
            else
                rumours[#rumours+1]=rec
            end
        end
        if confirmed then
            local line=C.report(confirmed.rec,ctx)
            candidates[#candidates+1]={line=line,priority=1,order=group.order}
        end
        if #rumours>0 then
            local line=spreadLine(rumours,ctx,index)
            candidates[#candidates+1]={line=line,priority=2,order=group.order}
        end
    end
    table.sort(candidates,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.order~=b.order then return a.order<b.order end
        return a.line.id<b.line.id
    end)
    local max=if type(opts.max)=="number" and opts.max==opts.max then math.floor(opts.max) else 2
    max=math.clamp(max,1,8)
    local seen=if type(opts.seen)=="table" then opts.seen else nil
    local lines={}
    for _,candidate in ipairs(candidates) do
        if #lines>=max then break end
        local key=candidate.line.dedup or candidate.line.key
        if not (seen and seen[key]) then lines[#lines+1]=candidate.line end
    end
    return lines
end

-- Copy for one notice card. The card renders only title and body, never the
-- presenter reason, so an unconfirmed rumour must say so on the card itself.
-- The presenter line stays unchanged for News, chronicles and menus.
function C.toast(line)
    if type(line)~="table" then return {title="",body=""} end
    local title=if type(line.title)=="string" then line.title else ""
    local body=if type(line.body)=="string" then line.body else ""
    if line.tone=="rumour" then title="Unconfirmed rumor" end
    return {title=title,body=body}
end

-- Runtime feedback helpers. Pure functions: the caller supplies Memory, the
-- catalogue, groups and safe callbacks; nothing here reads a native or a save.
local function finiteNumber(n)
    return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge
end

local function traitKnown(M,trait)
    if type(trait)~="string" or type(M.traits)~="table" then return false end
    for _,t in ipairs(M.traits) do if t==trait then return true end end
    return false
end

-- Build the entity-key -> display-name map used by Memory facts and reports.
-- data: {player, groups, catalog, people?, rows?, crew?, links?, bases?,
--        displaced?}. The player family is always "You" so direct feedback
-- reads in the second person. No native call and no iteration-order output.
function C.memoryNames(data)
    local names={}
    if type(data)~="table" then return names end
    local player=data.player
    if player~=nil then names["f"..tostring(player)]="You" end
    if type(data.groups)=="table" then
        for id,g in pairs(data.groups) do
            if type(id)=="string" and id~="Vacant" and id~="Civilian" and id~="Animal" then
                local label=if type(g)=="table" and g.label~=nil then clean(g.label) else ""
                if label~="" then names["f"..id]=if id==player then "You" else label end
            end
        end
    end
    if type(data.catalog)=="table" then
        for id,row in ipairs(data.catalog) do
            if type(row)=="table" then
                local label=clean(row[1])
                if label~="" then names["l"..tostring(id)]=label end
                local area=clean(row[3])
                if area~="" then names["d"..area]=area end
            end
        end
    end
    local function person(uid,name)
        local n=idText(uid)
        local s=clean(name)
        local value=if n then tonumber(n) else nil
        if n and value and value>=1 and value%1==0 and s~="" then names["p"..n]=s end
    end
    local function list(rows,kind)
        if type(rows)~="table" then return end
        for _,p in ipairs(rows) do
            if type(p)=="table" then
                if kind=="rows" then
                    if type(p.identity)=="table" then person(p.identity.uid,p.identity.name) end
                else
                    person(p.uid or p.id,p.name or p.label)
                end
            end
        end
    end
    if type(data.people)=="table" then
        list(data.people,"people")
        for k,v in pairs(data.people) do
            if type(k)=="string" and k:match("^p%d+$") then
                local s=if type(v)=="string" then clean(v)
                    elseif type(v)=="table" then clean(v.name or v.label)
                    else ""
                if s~="" then names[k]=s end
            elseif type(k)=="number" and type(v)=="string" then
                person(k,v)
            end
        end
    end
    list(data.rows,"rows")
    list(data.crew,"crew")
    list(data.links,"links")
    list(data.displaced,"displaced")
    if type(data.bases)=="table" then
        for _,b in ipairs(data.bases) do
            if type(b)=="table" then
                if type(b.head)=="table" then person(b.head.uid,b.head.name) end
                if type(b.vets)=="table" then list(b.vets,"vets") end
            end
        end
    end
    for k,v in pairs(C.testNames or {}) do if names[k]==nil then names[k]=v end end
    return names
end

-- Build a real Memory.emit event for a successful Defend outcome.
-- outcome: {action="Defend", id=<front id>, ok=true}
-- rows: runtime actor rows (rt.actors); opts: {M, player, now, me, catalog,
-- groups, exists?, dead?, pos?, attitude?, radius?, limit?, x?, y?, z?}
-- Witnesses are living, present, non-player people within radius (default 60 m)
-- of the front, sorted by distance then uid, capped at M.limits.witnesses.
function C.defendFact(outcome, rows, opts)
    if type(outcome)~="table" or outcome.action~="Defend" or outcome.ok~=true then return nil end
    if type(opts)~="table" or type(opts.M)~="table" then return nil end
    local M=opts.M
    local id=outcome.id
    if not finiteNumber(id) or id%1~=0 or id<1 then return nil end
    local target=M.place(id)
    if not target then return nil end
    local limits=if type(M.limits)=="table" then M.limits else {}
    local actor=if opts.player~=nil then M.family(opts.player) else nil
    local row=if type(opts.catalog)=="table" then opts.catalog[id] else nil
    local area=if type(row)=="table" then clean(row[3]) else ""
    local district=if area~="" then M.district(area) else nil
    local note=clean(opts.note or "Held the front")
    local noteMax=if finiteNumber(limits.note) then limits.note else 24
    if #note<1 or #note>noteMax or note:find("[|~;,:^=+]") then note="Held the front" end
    local now=if finiteNumber(opts.now) then math.clamp(math.floor(opts.now),0,1000000000) else 0
    local cx,cy,cz=opts.x,opts.y,opts.z
    if type(row)=="table" and finiteNumber(row[4]) and finiteNumber(row[5]) and finiteNumber(row[6]) then
        cx,cy,cz=row[4],row[5],row[6]
    end
    local hasCenter=finiteNumber(cx) and finiteNumber(cy) and finiteNumber(cz)
    local radius=if finiteNumber(opts.radius) then opts.radius else 60
    local limitValue=if finiteNumber(opts.limit) then opts.limit
        elseif finiteNumber(limits.witnesses) then limits.witnesses else 6
    local limit=math.max(0,math.floor(limitValue))
    local playerUid=if finiteNumber(opts.playerUid) then opts.playerUid else nil
    local candidates,seenUid={},{}
    for _,actorRow in ipairs(type(rows)=="table" and rows or {}) do
        if type(actorRow)=="table" then
            local identity=actorRow.identity
            local uid=if type(identity)=="table" then tonumber(identity.uid) else nil
            local valid=type(identity)=="table" and uid~=nil and uid>=1 and uid%1==0 and uid~=playerUid
                and actorRow.owner~="Animal" and not actorRow.killed and actorRow.lastState~="Dead"
                and not (type(actorRow.observation)=="table" and actorRow.observation.outcome=="Dead")
                and not seenUid[uid]
            if valid then
                local h=actorRow.h
                local present=not opts.me or h~=opts.me
                if present and opts.exists then present=opts.exists(h)==true end
                if present and opts.dead then present=opts.dead(h)==false end
                if present then
                    local x,y,z
                    if opts.pos then x,y,z=opts.pos(h) else x,y,z=actorRow.x,actorRow.y,actorRow.z end
                    if finiteNumber(x) and finiteNumber(y) and finiteNumber(z) then
                        local d=if hasCenter then math.sqrt((x-cx)^2+(y-cy)^2+(z-cz)^2) else 0
                        if d<=radius then
                            local person=M.person(uid)
                            if person then
                                seenUid[uid]=true
                                local trait=if traitKnown(M,identity.trait) then identity.trait else "Neutral"
                                local loyalty=1
                                if opts.attitude then
                                    local role=if actorRow.role=="head" or actorRow.role=="officer" then "Officer" else "Member"
                                    local ok,trust,raw=pcall(opts.attitude,identity,role)
                                    if ok and finiteNumber(raw) then loyalty=math.clamp(math.floor(raw/6)+1,0,5) end
                                end
                                local witness={person=person,trait=trait,loyalty=loyalty}
                                local owner=actorRow.owner
                                if opts.groups and type(owner)=="string" and owner~=opts.player and opts.groups[owner]
                                    and owner~="Vacant" and owner~="Civilian" then
                                    local family=M.family(owner)
                                    if family then witness.family=family end
                                end
                                if district then witness.district=district end
                                candidates[#candidates+1]={witness=witness,distance=d,uid=uid}
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.distance~=b.distance then return a.distance<b.distance end
        return a.uid<b.uid
    end)
    local witnesses={}
    for i=1,math.min(#candidates,limit) do witnesses[i]=candidates[i].witness end
    local event={type="defended",at=now,target=target,place=target,note=note}
    if actor then event.actor=actor end
    if district then event.district=district end
    if #witnesses>0 then event.witnesses=witnesses end
    return event
end

local factTopic={favor="Favor",grievance="Grievance",defended="Front defended",betrayal="Betrayal",
    humiliation="Humiliation",interrogation="Interrogation",recruitment="Recruitment",loss="Loss"}

-- Build one persistent News article for a remembered decision. ctx.records
-- (or ctx.causes) must carry the cause facts/decisions so the "Because ..."
-- clause can cite them; raw ids are never printed when names are unresolved.
function C.decisionArticle(decision, ctx, opts)
    if type(decision)~="table" then return nil end
    local normalized=if decision.kind=="decision" or decision.kind=="choice" then decision else C.fromMemory(decision)
    if type(normalized)~="table" or normalized.kind~="decision" then return nil end
    local base=normalizeContext(ctx)
    base.channel="chronicle"
    base.limits=limits.chronicle
    local line=C.decision(normalized,base)
    local lim=limits.news
    local headline=fit(line.title,lim.title,"Decision recorded")
    local articleBody=fit(line.body,lim.body,line.title)
    local articleReason=fit(line.reason,lim.reason,"Because the reason was not recorded.")
    local why=articleReason
    if why:sub(1,8)=="Because " then why=why:sub(9) end
    local causes=decisionCauses(normalized)
    local parents={}
    for _,cause in ipairs(causes) do
        local cid=if type(cause)=="table" then (idText(cause.id) or "?") else tostring(cause)
        parents[#parents+1]=cid
    end
    if #parents==0 and type(line.parents)=="table" then
        for _,p in ipairs(line.parents) do parents[#parents+1]=tostring(p) end
    end
    local time=if type(opts)=="table" and finiteNumber(opts.time) then math.floor(opts.time)
        elseif finiteNumber(normalized.at) then math.floor(normalized.at) else 0
    local world=if type(opts)=="table" and finiteNumber(opts.world) then math.floor(opts.world) else nil
    local article={
        who="Decision",
        headline=headline,
        text=articleBody,
        context="Why: "..why,
        place=lookupName(normalized.target,base),
        time=time,
        tone=line.tone,
        count=#parents,
        parents=parents,
        causes=table.clone(causes),
        eventId=normalized.id,
        dedup="news|decision|"..tostring(normalized.id),
        memoryTrace=true,
    }
    if line.basedOnRumour then article.basedOnRumour=true end
    if world then article.world=world end
    return article
end

-- Build one persistent News article for any built-in fact (defended, grievance,
-- favor, betrayal, ...) and its deliveries. A decision record dispatches to
-- C.decisionArticle. fact: real Memory fact/decision or normalized record;
-- report: optional real settle entries for this fact; ctx: presenter context
-- with names and (for decisions) records/causes; opts: {time?, world?}.
function C.newsArticle(fact, report, ctx, opts)
    if type(fact)~="table" then return nil end
    if recordKind(fact)=="decision" then return C.decisionArticle(fact,ctx,opts) end
    local normalized=if fact.kind~=nil then fact else C.fromMemory(fact)
    if type(normalized)~="table" then return nil end
    local kind=factKind(normalized)
    if not kind then return nil end
    local base=normalizeContext(ctx)
    base.channel="chronicle"
    base.limits=limits.chronicle
    local direct=C.fact(normalized,base)
    local entries={}
    if type(report)=="table" and #report>0 then
        for _,entry in ipairs(report) do
            if type(entry)=="table" and (entry.fact==fact.id or tostring(entry.fact)==tostring(fact.id)) then
                entries[#entries+1]=entry
            end
        end
    end
    if #entries==0 and type(fact.deliveries)=="table" then
        for _,d in ipairs(fact.deliveries) do
            if type(d)=="table" then
                local confirmed=d.channel=="target" or d.channel=="place"
                entries[#entries+1]={fact=fact.id,type=fact.type,at=fact.at,actor=fact.actor,target=fact.target,
                    place=fact.place,district=fact.district,value=fact.value,note=fact.note,cause=fact.cause,
                    settled=fact.settled,to=d.to,via=d.via,channel=d.channel,confirmed=confirmed,rumor=not confirmed}
            end
        end
    end
    local spread
    if #entries>0 then
        local lines=C.select(entries,base,{max=2})
        for _,line in ipairs(lines) do
            if line.tone=="rumour" then spread=line break end
        end
    end
    local body=direct.body
    local reason=direct.reason
    if spread then
        body=body.." "..spread.body
        reason=reason.." "..spread.reason
    end
    -- Real Memory defended facts carry the defended place in target. The older
    -- normalized shape carries the attacker in target and the front in place.
    local placeName
    if kind=="defended" and isPlaceRef(fact.target) then
        placeName=lookupName(fact.target,base) or lookupName(fact.place,base)
    else
        placeName=lookupName(fact.place,base)
    end
    local headlineRaw
    if kind=="defended" then
        headlineRaw=if placeName then direct.title.." at "..placeName else direct.title
    elseif kind=="grievance" then
        headlineRaw=if placeName then "Grievance at "..placeName else "Grievance recorded"
    else
        headlineRaw=if placeName then direct.title.." at "..placeName else direct.title
    end
    local lim=limits.news
    local headline=fit(headlineRaw,lim.title,"Incident recorded")
    local articleBody=fit(body,lim.body,direct.body)
    local articleReason=fit(reason,lim.reason,direct.reason)
    local factId=idText(fact.id) or ("fact:"..factKey(normalized))
    local parents={factId}
    local cause=idText(fact.cause)
    if cause and cause~=parents[1] then parents[#parents+1]=cause end
    local time=if type(opts)=="table" and finiteNumber(opts.time) then math.floor(opts.time)
        elseif finiteNumber(fact.at) then math.floor(fact.at) else 0
    local world=if type(opts)=="table" and finiteNumber(opts.world) then math.floor(opts.world) else nil
    local article={
        who=factTopic[kind] or "Memory",
        headline=headline,
        text=articleBody,
        context="Why: "..articleReason,
        place=placeName,
        time=time,
        tone=direct.tone,
        count=#entries,
        parents=parents,
        cause=fact.cause,
        eventId=if fact.id~=nil then fact.id else factId,
        dedup="news|"..tostring(kind).."|"..factId,
        memoryTrace=true,
    }
    if world then article.world=world end
    return article
end

-- Short bounded memory notes for the Person/Family menus. facts is a list of
-- real Memory facts (typically M.recent(mem,entity,limit)); newest fact id
-- first, duplicates removed, at most opts.limit (default 3, clamped 1..3)
-- reasons rendered in the menu channel. Unknown/non-fact records are skipped.
function C.memoryNotes(facts, ctx, opts)
    local out={}
    if type(facts)~="table" then return out end
    local limit=if type(opts)=="table" and finiteNumber(opts.limit) then math.floor(opts.limit) else 3
    limit=math.clamp(limit,1,3)
    local base=normalizeContext(ctx)
    base.channel="menu"
    base.limits=limits.menu
    local list,seen={},{}
    for _,fact in ipairs(facts) do
        if type(fact)=="table" then
            local id=if fact.id~=nil then tostring(fact.id) else nil
            if id==nil or not seen[id] then
                if id then seen[id]=true end
                list[#list+1]={fact=fact,order=#list+1,id=if finiteNumber(fact.id) then fact.id else 0}
            end
        end
    end
    table.sort(list,function(a,b)
        if a.id~=b.id then return a.id>b.id end
        return a.order<b.order
    end)
    for _,item in ipairs(list) do
        if #out>=limit then break end
        local fact=item.fact
        local normalized=if fact.kind~=nil then fact else C.fromMemory(fact)
        if type(normalized)=="table" and factKind(normalized) then
            local line=C.fact(normalized,base)
            if type(line.reason)=="string" and line.reason~="" then out[#out+1]=line.reason end
        end
    end
    return out
end

-- Test lab -----------------------------------------------------------------
-- Reserved test identities (uid range 990001..990099) must never collide
-- with real campaign people. Real names win when the same key exists.
C.testNames={
    ["p990001"]="Élodie (test)",
    ["p990002"]="François (test)",
    ["p990003"]="Sam (test)",
}
C.testActions={
    {id="favor",label="Favor",desc="Spare a person: a favor the target will remember."},
    {id="grievance",label="Grievance",desc="A rival gang loses a front and takes offence."},
    {id="defended",label="Front defended",desc="Hold a front with two test witnesses; watch the spreading line and News."},
    {id="betrayal",label="Betrayal",desc="François (test) breaks trust with a target."},
    {id="humiliation",label="Humiliation",desc="Publicly humiliate a target."},
    {id="interrogation",label="Interrogation",desc="Question a target and obtain a lead."},
    {id="recruitment",label="Recruitment",desc="Recruit a target into your crew."},
    {id="loss",label="Loss",desc="A target loses someone close."},
    {id="decision",label="Remembered decision",desc="Emit a defended fact, then a rival's attack decision caused by it."},
    {id="pricemode",label="Price test mode",desc="Toggle the purchase price test scale for fronts, homes and garages."},
    {id="reset",label="Reset memory",desc="Erase all campaign memory. Fronts and money are kept. Requires two presses."},
}

local function testPerson(M,opts,fallbackUid)
    local list=if type(opts)=="table" and type(opts.realPeople)=="table" then opts.realPeople else {}
    for _,p in ipairs(list) do
        local uid=if type(p)=="table" then tonumber(p.uid or p.id) elseif type(p)=="number" then p else nil
        if uid and uid>=1 and uid%1==0 then
            local key=M.person(uid)
            if key then return key,uid end
        end
    end
    local key=M.person(fallbackUid)
    return key,fallbackUid
end

local function testFront(opts)
    local catalog=if type(opts)=="table" and type(opts.catalog)=="table" then opts.catalog else {}
    local frontId=if type(opts)=="table" then opts.frontId else nil
    if not finiteNumber(frontId) or frontId%1~=0 or not catalog[frontId] then frontId=if #catalog>0 then 1 else nil end
    if not frontId then return nil,nil,"the front","" end
    local row=catalog[frontId]
    local name=if type(row)=="table" then clean(row[1]) else ""
    local area=if type(row)=="table" then clean(row[3]) else ""
    return frontId,name,(if name~="" then name else "the front"),area
end

-- Build one valid Memory.emit event for the test lab. opts: {M, now?,
-- player?, rivals?, catalog?, frontId?, realPeople?}. Returns nil when Memory
-- or a required entity is unavailable.
function C.testEvent(kind, opts)
    if type(opts)~="table" or type(opts.M)~="table" then return nil end
    local M=opts.M
    local now=if finiteNumber(opts.now) then math.clamp(math.floor(opts.now),0,1000000000) else 0
    local player=if opts.player~=nil then tostring(opts.player) else "Crew"
    local actorFamily=M.family(player)
    local rivals=if type(opts.rivals)=="table" then opts.rivals else {}
    local r1=if type(rivals[1])=="string" then rivals[1] else "Kolt"
    local r2=if type(rivals[2])=="string" then rivals[2] else r1
    local fam1=M.family(r1)
    local fam2=M.family(r2) or fam1
    local frontId,_,frontName,area=testFront(opts)
    local frontKey=if frontId then M.place(frontId) else nil
    local district=if area~="" then M.district(area) else nil
    local targetKey=testPerson(M,opts,990001)
    local favorKey=testPerson(M,opts,990003)
    if kind=="favor" then
        if not (actorFamily and favorKey) then return nil end
        local e={type="favor",at=now,actor=actorFamily,target=favorKey,note="Spared your life",value=2}
        if frontKey then e.place=frontKey end
        if district then e.district=district end
        return e
    elseif kind=="grievance" then
        if not (actorFamily and fam1 and frontKey) then return nil end
        local e={type="grievance",at=now,actor=actorFamily,target=fam1,place=frontKey,note="Lost the front",value=-1}
        if district then e.district=district end
        return e
    elseif kind=="defended" then
        if not (actorFamily and frontKey) then return nil end
        local e={type="defended",at=now,actor=actorFamily,target=frontKey,place=frontKey,note="Held the front",value=1}
        if district then e.district=district end
        local w1={person=M.person(990001),trait="Loyal",loyalty=3}
        local w2={person=M.person(990002),trait="Hotheaded",loyalty=2}
        if not (w1.person and w2.person) then return nil end
        if fam1 then w1.family=fam1 end
        if fam2 then w2.family=fam2 end
        if district then w1.district=district w2.district=district end
        e.witnesses={w1,w2}
        return e
    elseif kind=="betrayal" then
        local actor=M.person(990002)
        if not (actor and targetKey) then return nil end
        local e={type="betrayal",at=now,actor=actor,target=targetKey,note="Broke the truce",value=-2}
        if frontKey then e.place=frontKey end
        return e
    elseif kind=="humiliation" then
        if not (actorFamily and targetKey) then return nil end
        local e={type="humiliation",at=now,actor=actorFamily,target=targetKey,note="Public humiliation",value=-1}
        if frontKey then e.place=frontKey end
        return e
    elseif kind=="interrogation" then
        if not (actorFamily and targetKey) then return nil end
        local e={type="interrogation",at=now,actor=actorFamily,target=targetKey,note="Gave up a lead",value=-1}
        if frontKey then e.place=frontKey end
        return e
    elseif kind=="recruitment" then
        if not (actorFamily and targetKey) then return nil end
        return {type="recruitment",at=now,actor=actorFamily,target=targetKey,note="Joined your crew",value=1}
    elseif kind=="loss" then
        if not targetKey then return nil end
        return {type="loss",at=now,target=targetKey,note="Lost someone close",value=-2}
    end
    return nil
end

-- Build the M.recordDecision payload for the test lab, citing an existing
-- retained fact id. The decider is the first known rival family.
function C.testDecision(opts, causeId)
    if type(opts)~="table" or type(opts.M)~="table" then return nil end
    if not finiteNumber(causeId) or causeId<1 or causeId%1~=0 then return nil end
    local M=opts.M
    local rivals=if type(opts.rivals)=="table" then opts.rivals else {}
    local r1=if type(rivals[1])=="string" then rivals[1] else "Kolt"
    local decider=M.family(r1)
    local frontId,_,frontName=testFront(opts)
    local target=if frontId then M.place(frontId) else nil
    if not (decider and target) then return nil end
    local now=if finiteNumber(opts.now) then math.clamp(math.floor(opts.now),0,1000000000) else 0
    local limit=if type(M.limits)=="table" and finiteNumber(M.limits.decisionText) then M.limits.decisionText else 64
    local action="attacked your front "..frontName
    if #action>limit then action=clip(action,limit) end
    local effect="Attacking "..frontName.."."
    if #effect>limit then effect=clip(effect,limit) end
    return {at=now,decider=decider,action=action,target=target,effect=effect,causes={causeId},tone="negative"}
end

-- Fresh empty memory for the test lab reset, preserving seed and tick when
-- supplied. Returns mem or nil, err; never mutates the old memory.
function C.testReset(M, opts)
    if type(M)~="table" or type(M.new)~="function" then return nil,"memory unavailable" end
    local o=if type(opts)=="table" then opts else {}
    local seed=if finiteNumber(o.seed) then math.clamp(math.floor(o.seed),0,2147483647) else 1
    local tick=if finiteNumber(o.tick) then math.clamp(math.floor(o.tick),0,1000000000) else 0
    local ok,mem,err=pcall(M.new,{seed=seed,tick=tick})
    if not ok then return nil,tostring(mem) end
    if not mem then return nil,err or "memory refused" end
    if type(M.valid)=="function" then
        local valid,why=M.valid(mem)
        if not valid then return nil,why end
    end
    return mem
end

-- Live Tests-tab runner. All game state and side effects are injected through
-- env so the exact action flow is headless-testable:
-- env={M, w, cfg, Fronts, rt, lab, player, rivals, catalog, rows,
--      save?, log?, notify?, context?}. lab is the ephemeral ui.testlab table
-- ({choice,msg,good,confirmReset}); the function returns true when the action
-- ran and false on a refusal, after writing an English message to lab.msg.
local function testLabOptions(env)
    local w=env.w
    local people={}
    if type(w)=="table" and type(w.crew)=="table" and type(w.crew[1])=="table" then
        local p=w.crew[1]
        if type(p.uid)=="number" and p.uid>0 then people[#people+1]={uid=p.uid,name=p.name or "Crew member"} end
    end
    for _,row in ipairs(type(env.rows)=="table" and env.rows or {}) do
        if type(row)=="table" then
            local id=row.identity
            if type(id)=="table" and type(id.uid)=="number" and id.uid>0 then
                people[#people+1]={uid=id.uid,name=id.name or "Actor"}
            end
        end
    end
    if type(w)=="table" and type(w.bases)=="table" and type(w.bases[1])=="table"
        and type(w.bases[1].head)=="table" then
        local h=w.bases[1].head
        if type(h.uid)=="number" and h.uid>0 then people[#people+1]={uid=h.uid,name=h.name or "Officer"} end
    end
    local catalog=if type(env.catalog)=="table" then env.catalog else nil
    local frontId=1
    if type(w)=="table" and type(w.fronts)=="table" and type(w.fronts.owned)=="table" then
        local id=next(w.fronts.owned)
        if type(id)=="number" and catalog and catalog[id] then frontId=id end
    end
    return {M=env.M,now=if type(w)=="table" then w.t else nil,player=env.player,rivals=env.rivals,
        catalog=catalog,frontId=frontId,realPeople=people}
end

function C.testLabAction(actionId, env)
    if type(env)~="table" then return false end
    if type(env.lab)~="table" then env.lab={} end
    local lab=env.lab
    local w=env.w
    local M=env.M
    local function log(text) if type(env.log)=="function" then pcall(env.log,text) end end
    local function saveNow()
        if type(env.save)~="function" then return true end
        local ok,done=pcall(env.save)
        return ok and done~=false
    end
    if actionId~="reset" then lab.confirmReset=nil end
    if actionId=="pricemode" then
        local Fronts=env.Fronts
        if not (type(Fronts)=="table" and type(Fronts.setTestMode)=="function") then
            lab.msg="Price test mode is unavailable in this build." lab.good=false
            return false
        end
        local ok,state=pcall(Fronts.setTestMode,not (Fronts.testMode==true))
        if not ok then
            lab.msg="Could not toggle price test mode: "..tostring(state) lab.good=false
            return false
        end
        local on=if type(state)=="boolean" then state else Fronts.testMode==true
        if type(env.cfg)=="table" then env.cfg.testMode=on end
        if type(w)=="table" then
            if type(w.options)~="table" then w.options={} end
            w.options.testMode=on
        end
        saveNow()
        lab.msg=if on then "Price test mode ON - prices divided by 1000." else "Price test mode OFF - normal prices."
        lab.good=true
        log("Testlab price mode "..(if on then "ON" else "OFF"))
        return true
    end
    if not (type(M)=="table" and type(w)=="table") then
        lab.msg="Campaign memory is unavailable." lab.good=false
        return false
    end
    if actionId=="reset" then
        if type(M.new)~="function" then
            lab.msg="Campaign memory is unavailable." lab.good=false
            return false
        end
        local now=if finiteNumber(w.t) then w.t else 0
        if not finiteNumber(lab.confirmReset) or now>lab.confirmReset then
            lab.confirmReset=now+5
            lab.msg="Press again to erase ALL campaign memory. Fronts and money are kept."
            lab.good=false
            return true
        end
        lab.confirmReset=nil
        local seed,tick,hasSeed=1,0,false
        if type(w.memory)=="table" then
            if finiteNumber(w.memory.seed) then seed=w.memory.seed hasSeed=true end
            if finiteNumber(w.memory.tick) then tick=w.memory.tick end
        end
        if not hasSeed and finiteNumber(w.rng) then seed=w.rng end
        local ok,mem,err=pcall(C.testReset,M,{seed=seed,tick=tick})
        if not ok then err=mem mem=nil end
        if type(mem)~="table" then
            lab.msg="Memory reset failed: "..tostring(err or "memory refused") lab.good=false
            return false
        end
        w.memory=mem
        if type(env.rt)=="table" then env.rt.memorySeen={} env.rt.decisionSeen={} end
        saveNow()
        lab.msg="Campaign memory reset. Fronts and money were kept."
        lab.good=true
        log("Testlab memory reset")
        return true
    end
    if type(w.memory)~="table" then
        lab.msg="Campaign memory is unavailable." lab.good=false
        return false
    end
    local opts=testLabOptions(env)
    local function emitFact(kind)
        local okEmit,event=pcall(C.testEvent,kind,opts)
        if not okEmit then return nil,nil,tostring(event) end
        if type(event)~="table" then return nil,nil,"unavailable" end
        local ok,id,err=pcall(M.emit,w.memory,event)
        if not ok then return nil,nil,tostring(id) end
        if not id then return nil,nil,tostring(err or "emission refused") end
        return id,event
    end
    local function showDefended(factId,event)
        if type(env.notify)~="function" then return end
        local ok,line=pcall(function()
            local fact=if type(M.get)=="function" then M.get(w.memory,factId) else nil
            fact=fact or {id=factId,type="defended",at=event.at,actor=event.actor,target=event.target,
                place=event.place,district=event.district,value=0,witnesses=event.witnesses or {}}
            local ctx=if type(env.context)=="function" then env.context("toast") else {channel="toast",names={}}
            return C.fact(C.fromMemory(fact),ctx)
        end)
        if not ok or type(line)~="table" then return end
        local toast=C.toast(line)
        local shown=pcall(env.notify,toast.title,toast.body,8)
        if not shown then return end
        if type(env.rt)=="table" then
            env.rt.memorySeen=env.rt.memorySeen or {}
            -- The settle report's confirmed delivery repeats this direct toast.
            env.rt.memorySeen["report|"..tostring(factId).."|"..tostring(event.target).."|true"]=true
        end
    end
    if actionId=="decision" then
        local factId,event,err=emitFact("defended")
        if not factId then
            lab.msg="Could not emit the test fact: "..tostring(err) lab.good=false
            return false
        end
        showDefended(factId,event)
        local okDec,decision=pcall(C.testDecision,opts,factId)
        if not okDec or type(decision)~="table" then
            lab.msg="Test fact emitted, but the decision is unavailable."..(if okDec then "" else ": "..tostring(decision))
            lab.good=false
            return false
        end
        local okRec,id,recErr=pcall(M.recordDecision,w.memory,decision)
        if not okRec then
            lab.msg="Test fact emitted, decision error: "..tostring(id) lab.good=false
            return false
        end
        if not id then
            lab.msg="Test fact emitted, decision refused: "..tostring(recErr) lab.good=false
            return false
        end
        saveNow()
        lab.msg="Emitted: front defended (fact #"..tostring(factId)..") and decision "..tostring(id).."."
        lab.good=true
        log("Testlab emitted defended #"..tostring(factId).." and decision "..tostring(id))
        return true
    end
    local id,event,err=emitFact(actionId)
    if not id then
        lab.msg="Could not emit "..tostring(actionId)..": "..tostring(err) lab.good=false
        return false
    end
    if actionId=="defended" then showDefended(id,event) end
    saveNow()
    lab.msg="Emitted: "..tostring(actionId).." (fact #"..tostring(id)..")."
    lab.good=true
    log("Testlab emitted "..tostring(actionId).." #"..tostring(id))
    return true
end

return C
