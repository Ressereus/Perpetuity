-- Memory: compact deterministic memory bus for Perpetuity.
--
-- Pure data only. No global `vise`, no native call, no I/O, no userdata or
-- function handles and no random draw. The optional seed is stored as opaque
-- provenance; every rule is a pure function of the explicit inputs, so equal
-- actions always produce the same state.
--
-- Public surface (exported as {memory=M}):
--   M.new(opts?) -> mem | nil, err
--       opts: {seed?=1, tick?=0}; seed is stored only.
--   M.emit(mem, event) -> id | nil, err
--       event: {type, at, target, actor?, place?, district?, value?,
--               note?, cause?, witnesses?}
--       Validates, assigns a stable id and queues the fact. Never applies it.
--       `cause` must name an earlier fact still retained by `mem`.
--       witness: {person, trait?="Neutral", loyalty?=1, family?, district?,
--                 kin?={person,...}}
--   M.settle(mem, tick) -> applied, report | nil, err       (alias M.step)
--       Drains the queue once for a strictly newer tick. A repeated or older
--       tick is a no-op returning 0, {}. Each queued fact is applied exactly
--       once. `report` is an ordered list of applications, one per delivery:
--       {fact, type, at, actor?, target, place?, district?, value, note?,
--        cause?, settled, to, via, channel, confirmed, rumor}
--       `cause` is the causal parent id of the source fact (or nil); `fact`
--       is the source fact id. Direct deliveries to the target or place are
--       confirmed; witness deliveries (family, district, kin) are rumours.
--   M.recent(mem, entity, limit?) -> {fact,...}      newest first, read-only
--   M.get(mem, id) -> fact | nil
--   M.recordDecision(mem, decision) -> id | nil, err
--       decision: {kind?="decision", at, decider, action, target?, effect?,
--                  causes={factId | "d<id>",...}, tone?}
--       Validates and appends to a bounded ring (oldest evicted). `id` is
--       assigned by memory as "d1", "d2", ...; callers must not pass `id`.
--       `causes` has 1..4 unique ids of retained facts or earlier retained
--       decisions. `tone` is info, positive, negative or rumour.
--   M.recentDecisions(mem, entity?, limit?) -> {decision,...} newest first
--       When entity is given, keeps decisions whose decider or target is it.
--       A numeric second argument is treated as the limit.
--   M.getDecision(mem, id) -> decision | nil
--   M.stats(mem) -> {facts, pending, entities, entries, decisions, bytes}
--   M.explain(fact) -> {line,...}
--   M.valid(mem) -> true | false, err
--   M.pack(mem) -> string | nil, err
--   M.unpack(text) -> mem | nil, err
--   M.propagate(fact, witnesses) -> {delivery,...} | nil, err   (pure)
--   M.defineType(spec) -> descriptor | nil, err
--       spec: {name, code, valence, gravity, channels, place?, targets?}
--   M.type(nameOrCode) -> descriptor | nil
--   M.types[name] -> descriptor
--   M.entity(kind, id), M.person(uid), M.family(id), M.place(site),
--   M.district(name), M.kindOf(key)
--   M.carry, M.limits, M.traits
--
-- Entities are canonical short keys: "p"..uid, "f"..family, "l"..site,
-- "d"..district. Person and place ids are positive integers; family and
-- district ids are bounded printable tokens without packing delimiters.
--
-- A fact record: {id, type, at, actor?, target, place?, district?, value,
--   note?, cause?, settled, witnesses={...}, deliveries={{to, via, channel}}}
-- `settled` is 0 while queued and the settling tick afterwards. `deliveries`
-- records why each recipient got the fact: target, place, or a witness
-- carrying it to family, district or kin.
--
-- A decision record: {kind="decision", id="d<n>", at, decider, action,
--   target?, effect?, causes={factId | "d<n>",...}, tone?}
-- Decisions live in the optional `mem.decisions` ring (oldest first). The
-- field is only created when the first decision is recorded, so a memory
-- without decisions keeps its original state shape and packed M1 string.
-- Packed decisions are an optional eighth "D..." field appended only when
-- the ring is non-empty; old seven-field M1 strings unpack with no decisions.
local Memory={}
local MAX_TICK=1000000000
local MAX_SERIAL=2147483647
local MAX_ENTITY_ID=999999999
local LIMITS={ring=6,queue=32,facts=64,entities=128,witnesses=6,kin=4,deliveries=12,note=24,id=24,bytes=49152,decisions=16,decisionCauses=4,decisionText=64}
Memory.limits=LIMITS

local function intIn(n,lo,hi)
    return type(n)=="number" and n==n and n%1==0 and n>=lo and n<=hi
end
local function finite(n)
    return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge
end

-- Entity keys ---------------------------------------------------------------
local PREFIX_KIND={p="person",f="family",l="place",d="district"}
local KIND_PREFIX={person="p",family="f",place="l",district="d"}
local DELIMITED={["|"]=true,["~"]=true,[";"]=true,[","]=true,[":"]=true,["^"]=true,["="]=true,["+"]=true}
local function cleanToken(s,max)
    if type(s)~="string" or #s<1 or #s>max then return false end
    for i=1,#s do
        local b=string.byte(s,i)
        if b<32 or b>126 or DELIMITED[string.char(b)] then return false end
    end
    return true
end
local function kindOf(key)
    if type(key)~="string" then return nil end
    local kind=PREFIX_KIND[key:sub(1,1)]
    if not kind then return nil end
    local id=key:sub(2)
    if kind=="person" or kind=="place" then
        if #id>9 or not id:match("^[1-9]%d*$") then return nil end
        local n=tonumber(id)
        if not n or n<1 or n>MAX_ENTITY_ID or tostring(n)~=id then return nil end
        return kind
    end
    if not cleanToken(id,LIMITS.id) then return nil end
    return kind
end
function Memory.kindOf(key) return kindOf(key) end
function Memory.entity(kind,id)
    local prefix=KIND_PREFIX[kind]
    if not prefix then return nil,"unknown entity kind" end
    if kind=="person" or kind=="place" then
        if not intIn(id,1,MAX_ENTITY_ID) then return nil,"invalid entity id" end
        return prefix..tostring(id)
    end
    if not cleanToken(id,LIMITS.id) then return nil,"invalid entity id" end
    return prefix..id
end
function Memory.person(uid) return Memory.entity("person",uid) end
function Memory.family(id) return Memory.entity("family",id) end
function Memory.place(site) return Memory.entity("place",site) end
function Memory.district(name) return Memory.entity("district",name) end

-- Fact type catalogue -------------------------------------------------------
local CHANNEL_ORDER={"family","district","kin"}
local TARGET_ORDER={"person","family","place","district"}
local TYPES,BY_CODE,CHANNEL_MAP,TARGET_MAP={},{},{},{}
local SPEC_KEYS={name=true,code=true,valence=true,gravity=true,channels=true,place=true,targets=true}
local function defineType(spec)
    if type(spec)~="table" then return nil,"type spec must be a table" end
    for k in pairs(spec) do if not SPEC_KEYS[k] then return nil,"unknown type field "..tostring(k) end end
    local name=spec.name
    if type(name)~="string" or #name<1 or #name>16 or not name:match("^[A-Za-z][A-Za-z0-9_]*$") then return nil,"invalid type name" end
    local code=spec.code
    if type(code)~="string" or #code<1 or #code>3 or not code:match("^[A-Z][A-Z0-9]*$") then return nil,"invalid type code" end
    if TYPES[name] then return nil,"type already defined" end
    if BY_CODE[code] then return nil,"type code already defined" end
    if not intIn(spec.valence,-2,2) then return nil,"valence must be an integer from -2 to 2" end
    if not intIn(spec.gravity,1,3) then return nil,"gravity must be an integer from 1 to 3" end
    if type(spec.channels)~="table" then return nil,"channels must be a list" end
    local wanted={}
    local ccount=0
    for k,v in pairs(spec.channels) do
        if type(k)~="number" or k%1~=0 or k<1 then return nil,"channels must be a list" end
        ccount+=1
    end
    if ccount~=#spec.channels then return nil,"channels must be a list" end
    for _,channel in ipairs(spec.channels) do
        if channel~="family" and channel~="district" and channel~="kin" then return nil,"unknown channel" end
        if wanted[channel] then return nil,"duplicate channel" end
        wanted[channel]=true
    end
    local channels={}
    for _,channel in ipairs(CHANNEL_ORDER) do if wanted[channel] then channels[#channels+1]=channel end end
    if spec.place~=nil and type(spec.place)~="boolean" then return nil,"place must be a boolean" end
    local targetsSpec=spec.targets
    if targetsSpec==nil then targetsSpec={"person"} end
    if type(targetsSpec)~="table" then return nil,"targets must be a list" end
    local targetWanted={}
    local tcount=0
    for k,v in pairs(targetsSpec) do
        if type(k)~="number" or k%1~=0 or k<1 then return nil,"targets must be a list" end
        tcount+=1
    end
    if tcount~=#targetsSpec or tcount==0 then return nil,"targets must be a non-empty list" end
    for _,target in ipairs(targetsSpec) do
        if not KIND_PREFIX[target] then return nil,"unknown target kind" end
        if targetWanted[target] then return nil,"duplicate target kind" end
        targetWanted[target]=true
    end
    local targets={}
    for _,target in ipairs(TARGET_ORDER) do if targetWanted[target] then targets[#targets+1]=target end end
    local d={name=name,code=code,valence=spec.valence,gravity=spec.gravity,channels=channels,place=spec.place==true,targets=targets}
    TYPES[name]=d
    BY_CODE[code]=d
    local cmap,tmap={},{}
    for _,channel in ipairs(channels) do cmap[channel]=true end
    for _,target in ipairs(targets) do tmap[target]=true end
    CHANNEL_MAP[name]=cmap
    TARGET_MAP[name]=tmap
    return d
end
function Memory.defineType(spec) return defineType(spec) end
function Memory.type(nameOrCode)
    if type(nameOrCode)~="string" then return nil end
    return TYPES[nameOrCode] or BY_CODE[nameOrCode]
end
Memory.types=TYPES
local function builtin(name,code,valence,gravity,channels,place,targets)
    local d,err=defineType({name=name,code=code,valence=valence,gravity=gravity,channels=channels,place=place,targets=targets})
    assert(d,err)
end
-- Favor stays personal. Grievance keeps the same channels but may target a
-- person or a family: actor is the offender, target is who keeps the grudge.
-- Public acts reach crew and district; betrayal and loss travel widely.
builtin("favor","F",2,1,{"kin","family"},false,{"person"})
builtin("grievance","G",-1,1,{"kin","family"},false,{"person","family"})
builtin("defended","D",1,2,{"family","district"},true,{"place"})
builtin("betrayal","B",-2,3,{"kin","family","district"},false,{"person"})
builtin("humiliation","H",-1,2,{"family","district"},false,{"person"})
builtin("interrogation","Q",-1,1,{"kin","family"},false,{"person"})
builtin("recruitment","R",1,1,{"family","district"},false,{"person"})
builtin("loss","L",-2,3,{"kin","family","district"},false,{"person"})

-- Temperament and loyalty ---------------------------------------------------
-- A witness carries a fact to a channel when effective loyalty reaches the
-- threshold below. effective = min(5, loyalty + gravity - 1). Gravity 1 never
-- boosts; gravity 3 boosts by two. Threshold 0 always carries, threshold 5
-- requires maximum effective loyalty. No other input changes the decision.
local CARRY={
    Cautious={family=4,district=5,kin=1},
    Hotheaded={family=1,district=0,kin=1},
    Resourceful={family=2,district=3,kin=2},
    Loyal={family=1,district=4,kin=0},
    Bold={family=1,district=1,kin=1},
    Neutral={family=3,district=5,kin=1},
}
local TRAITS={"Cautious","Hotheaded","Resourceful","Loyal","Bold","Neutral"}
local TRAIT_CODE={Cautious="C",Hotheaded="H",Resourceful="R",Loyal="L",Bold="B",Neutral="N"}
local CODE_TRAIT={C="Cautious",H="Hotheaded",R="Resourceful",L="Loyal",B="Bold",N="Neutral"}
Memory.carry=CARRY
Memory.traits=TRAITS

local WITNESS_KEYS={person=true,trait=true,loyalty=true,family=true,district=true,kin=true}
local function normalizeWitness(w)
    if type(w)~="table" then return nil,"witness must be a table" end
    for k in pairs(w) do if not WITNESS_KEYS[k] then return nil,"unknown witness field "..tostring(k) end end
    local person=w.person
    if type(person)~="string" or kindOf(person)~="person" then return nil,"witness person must be a person entity" end
    local trait=if w.trait==nil then "Neutral" else w.trait
    if type(trait)~="string" or CARRY[trait]==nil then return nil,"unknown witness trait" end
    local loyalty=if w.loyalty==nil then 1 else w.loyalty
    if not intIn(loyalty,0,5) then return nil,"witness loyalty must be an integer from 0 to 5" end
    local family=w.family
    if family~=nil and (type(family)~="string" or kindOf(family)~="family") then return nil,"witness family must be a family entity" end
    local district=w.district
    if district~=nil and (type(district)~="string" or kindOf(district)~="district") then return nil,"witness district must be a district entity" end
    local kin=nil
    if w.kin~=nil then
        if type(w.kin)~="table" then return nil,"witness kin must be a list" end
        local count=0
        for k,v in pairs(w.kin) do
            if type(k)~="number" or k%1~=0 or k<1 then return nil,"witness kin must be a list" end
            count+=1
        end
        if count~=#w.kin or #w.kin>LIMITS.kin then return nil,"witness kin must be a list of at most "..LIMITS.kin.." people" end
        local out,seen={},{}
        for i=1,#w.kin do
            local key=w.kin[i]
            if type(key)~="string" or kindOf(key)~="person" then return nil,"witness kin must contain person entities" end
            if not seen[key] then seen[key]=true out[#out+1]=key end
        end
        if #out>0 then kin=out end
    end
    return {person=person,trait=trait,loyalty=loyalty,family=family,district=district,kin=kin}
end
local function normalizeWitnesses(list)
    if list==nil then return {} end
    if type(list)~="table" then return nil,"witnesses must be a list" end
    local count=0
    for k,v in pairs(list) do
        if type(k)~="number" or k%1~=0 or k<1 then return nil,"witnesses must be a list" end
        count+=1
    end
    if count~=#list then return nil,"witnesses must be a list" end
    if #list>LIMITS.witnesses then return nil,"too many witnesses (max "..LIMITS.witnesses..")" end
    local out,seen={},{}
    for i=1,#list do
        local w,err=normalizeWitness(list[i])
        if not w then return nil,err end
        if seen[w.person] then return nil,"duplicate witness" end
        seen[w.person]=true
        out[i]=w
    end
    return out
end

-- Pure propagation ----------------------------------------------------------
-- Recipients are unique, target first, then optional place, then witnesses in
-- list order and channels in family/district/kin order. The list stops at
-- LIMITS.deliveries. The input fact and witnesses are never modified.
local function propagate(fact,witnesses)
    if type(fact)~="table" then return nil,"fact must be a table" end
    local d=TYPES[fact.type] or BY_CODE[fact.type]
    if not d then return nil,"unknown fact type" end
    local target=fact.target
    if type(target)~="string" or kindOf(target)==nil then return nil,"fact target must be an entity" end
    if not TARGET_MAP[d.name][kindOf(target)] then return nil,"fact target kind is not allowed for its type" end
    local place=fact.place
    if place~=nil and (type(place)~="string" or kindOf(place)~="place") then return nil,"fact place must be a place entity" end
    local ws,err=normalizeWitnesses(witnesses)
    if not ws then return nil,err end
    local out,seen={},{}
    local function add(to,via,channel)
        if #out>=LIMITS.deliveries or seen[to] then return end
        seen[to]=true
        out[#out+1]={to=to,via=via,channel=channel}
    end
    add(target,"","target")
    if d.place and place and place~=target then add(place,"","place") end
    local allowed=CHANNEL_MAP[d.name]
    for _,w in ipairs(ws) do
        local effective=math.min(5,w.loyalty+(d.gravity-1))
        for _,channel in ipairs(CHANNEL_ORDER) do
            if allowed[channel] and effective>=CARRY[w.trait][channel] then
                if channel=="family" then
                    if w.family then add(w.family,w.person,"family") end
                elseif channel=="district" then
                    if w.district then add(w.district,w.person,"district") end
                elseif w.kin then
                    for _,key in ipairs(w.kin) do add(key,w.person,"kin") end
                end
            end
        end
    end
    return out
end
function Memory.propagate(fact,witnesses) return propagate(fact,witnesses) end

-- Packing helpers -----------------------------------------------------------
local CHANNEL_CODE={target="t",place="l",family="f",district="d",kin="k"}
local CODE_CHANNEL={t="target",l="place",f="family",d="district",k="kin"}
local function sortedKeys(t)
    local keys={}
    for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys,function(a,b) return a<b end)
    return keys
end
local function encodeFact(f)
    local ws={}
    for i,w in ipairs(f.witnesses) do
        ws[i]=table.concat({w.person,TRAIT_CODE[w.trait],tostring(w.loyalty),w.family or "",w.district or "",w.kin and table.concat(w.kin,"+") or ""},":")
    end
    local ds={}
    for i,d in ipairs(f.deliveries) do
        ds[i]=d.to..":"..d.via..":"..CHANNEL_CODE[d.channel]
    end
    return table.concat({
        tostring(f.id),TYPES[f.type].code,tostring(f.at),f.actor or "",f.target,f.place or "",f.district or "",
        tostring(f.value),f.note or "",f.cause and tostring(f.cause) or "",tostring(f.settled),
        table.concat(ws,","),table.concat(ds,","),
    },"~")
end
local encodeDecisionText,encodeDecision
local function encode(mem)
    local ringParts={}
    for _,entity in ipairs(sortedKeys(mem.rings)) do
        local ids=mem.rings[entity]
        local parts={}
        for i=1,#ids do parts[i]=tostring(ids[i]) end
        ringParts[#ringParts+1]=entity.."="..table.concat(parts,",")
    end
    local qparts={}
    for i=1,#mem.queue do qparts[i]=tostring(mem.queue[i]) end
    local facts={}
    for _,id in ipairs(sortedKeys(mem.facts)) do facts[#facts+1]=encodeFact(mem.facts[id]) end
    local parts={"M1",tostring(mem.seed),tostring(mem.tick),tostring(mem.serial),
        table.concat(ringParts,";"),table.concat(qparts,","),table.concat(facts,";")}
    if mem.decisions and #mem.decisions>0 then
        local rows={}
        for i=1,#mem.decisions do rows[i]=encodeDecision(mem.decisions[i]) end
        parts[#parts+1]="D"..table.concat(rows,";")
    end
    return table.concat(parts,"|")
end
local function split(text,sep)
    local out={}
    local start=1
    while true do
        local at=text:find(sep,start,true)
        if not at then out[#out+1]=text:sub(start) break end
        out[#out+1]=text:sub(start,at-1)
        start=at+1
    end
    return out
end
local function parseUInt(s,lo,hi)
    if type(s)~="string" or #s==0 or #s>12 or not s:match("^%d+$") then return nil end
    if #s>1 and s:sub(1,1)=="0" then return nil end
    local n=tonumber(s)
    if not n or n<lo or n>hi or tostring(n)~=s then return nil end
    return n
end
local function parseInt(s,lo,hi)
    if type(s)~="string" or #s==0 or #s>12 then return nil end
    local neg=s:sub(1,1)=="-"
    local digits=if neg then s:sub(2) else s
    local n=parseUInt(digits,0,MAX_TICK)
    if not n or (neg and n==0) then return nil end
    if neg then n=-n end
    if n<lo or n>hi then return nil end
    return n
end

-- Decisions ----------------------------------------------------------------
local DECISION_KEYS={kind=true,id=true,at=true,decider=true,action=true,target=true,effect=true,causes=true,tone=true}
local TONES={info=true,positive=true,negative=true,rumour=true}
local function decisionNumber(id)
    if type(id)~="string" or #id>11 then return nil end
    local raw=id:match("^d([1-9]%d*)$")
    if not raw then return nil end
    local n=tonumber(raw)
    if not n or n<1 or n>MAX_SERIAL or "d"..tostring(n)~=id then return nil end
    return n
end
local function cleanDecisionText(s)
    if type(s)~="string" or #s<1 or #s>LIMITS.decisionText then return false end
    for i=1,#s do
        local b=string.byte(s,i)
        if b<32 or b==127 then return false end
    end
    return true
end
function encodeDecisionText(s)
    local out={}
    for i=1,#s do
        local b=s:byte(i)
        local c=string.char(b)
        if (b>=48 and b<=57) or (b>=65 and b<=90) or (b>=97 and b<=122) or b==32 or c=="." or c=="-" or c=="_" or c=="'" or c=="!" or c=="?" or c=="(" or c==")" or c=="/" or c=="&" then
            out[#out+1]=c
        else
            out[#out+1]=string.format("%%%02X",b)
        end
    end
    return table.concat(out)
end
local function decodeDecisionText(s)
    local out={}
    local i=1
    while i<=#s do
        local c=s:sub(i,i)
        if c=="%" then
            local hex=s:sub(i+1,i+2)
            if #hex~=2 or not hex:match("^%x%x$") then return nil end
            out[#out+1]=string.char(tonumber(hex,16))
            i+=3
        else
            out[#out+1]=c
            i+=1
        end
    end
    return table.concat(out)
end
local function validateDecision(d,previousIdNum,factSerial)
    if type(d)~="table" then return false,"decision must be a table" end
    for k in pairs(d) do if not DECISION_KEYS[k] then return false,"unknown decision field "..tostring(k) end end
    if d.kind~="decision" then return false,"decision kind must be decision" end
    local num=decisionNumber(d.id)
    if not num then return false,"invalid decision id" end
    if num<=previousIdNum then return false,"decision ids must increase" end
    if not intIn(d.at,0,MAX_TICK) then return false,"invalid decision date" end
    if type(d.decider)~="string" then return false,"invalid decision decider" end
    local deciderKind=kindOf(d.decider)
    if deciderKind~="person" and deciderKind~="family" then return false,"decision decider must be a person or family" end
    if not cleanDecisionText(d.action) then return false,"decision action must be 1 to "..LIMITS.decisionText.." printable bytes" end
    if d.target~=nil and (type(d.target)~="string" or kindOf(d.target)==nil) then return false,"invalid decision target" end
    if d.effect~=nil and not cleanDecisionText(d.effect) then return false,"decision effect must be 1 to "..LIMITS.decisionText.." printable bytes" end
    if type(d.causes)~="table" then return false,"decision causes must be a list" end
    local count=0
    for _ in pairs(d.causes) do count+=1 end
    if count~=#d.causes or #d.causes<1 or #d.causes>LIMITS.decisionCauses then
        return false,"decision causes must contain 1 to "..LIMITS.decisionCauses.." ids"
    end
    local seen={}
    for i=1,#d.causes do
        local cause=d.causes[i]
        if type(cause)=="number" then
            if not intIn(cause,1,factSerial) then return false,"invalid fact cause" end
            if seen[cause] then return false,"duplicate decision cause" end
            seen[cause]=true
        elseif type(cause)=="string" then
            local parent=decisionNumber(cause)
            if not parent then return false,"invalid decision cause" end
            if parent>=num then return false,"decision cause must be an earlier decision" end
            if seen[cause] then return false,"duplicate decision cause" end
            seen[cause]=true
        else
            return false,"decision cause must be a fact or decision id"
        end
    end
    if d.tone~=nil and not TONES[d.tone] then return false,"invalid decision tone" end
    return true
end
function encodeDecision(d)
    local causes={}
    for i,c in ipairs(d.causes) do causes[i]=tostring(c) end
    return table.concat({
        d.id,tostring(d.at),d.decider,encodeDecisionText(d.action),d.target or "",
        d.effect and encodeDecisionText(d.effect) or "",table.concat(causes,","),d.tone or "",
    },"~")
end

-- State validation ----------------------------------------------------------
local MEM_KEYS={version=true,seed=true,tick=true,serial=true,queue=true,rings=true,facts=true,decisions=true}
local FACT_KEYS={id=true,type=true,at=true,actor=true,target=true,place=true,district=true,value=true,note=true,cause=true,settled=true,witnesses=true,deliveries=true}
local function scanData(value,seen,depth)
    local kind=type(value)
    if kind=="nil" or kind=="boolean" then return true end
    if kind=="string" then
        if #value>64 then return false,"state string is too long" end
        return true
    end
    if kind=="number" then
        if not finite(value) then return false,"non-finite number in state" end
        return true
    end
    if kind~="table" then return false,"non-data value in state: "..kind end
    if depth>8 then return false,"state nesting is too deep" end
    if seen[value] then return false,"cycle in state" end
    if getmetatable(value)~=nil then return false,"state table has a metatable" end
    seen[value]=true
    for k,v in pairs(value) do
        local kt=type(k)
        if kt~="string" and kt~="number" then return false,"invalid state key" end
        local ok,err=scanData(v,seen,depth+1)
        if not ok then return false,err end
    end
    seen[value]=nil
    return true
end
local function sameKin(a,b)
    if a==nil or b==nil then return a==nil and b==nil end
    if #a~=#b then return false end
    for i=1,#a do if a[i]~=b[i] then return false end end
    return true
end
local function validateFact(id,f,tick)
    if type(f)~="table" then return false,"fact must be a table" end
    for k in pairs(f) do if not FACT_KEYS[k] then return false,"unknown fact field "..tostring(k) end end
    if f.id~=id then return false,"fact id mismatch" end
    local d=type(f.type)=="string" and TYPES[f.type] or nil
    if not d then return false,"unknown fact type" end
    if not intIn(f.at,0,MAX_TICK) then return false,"invalid fact date" end
    if f.actor~=nil then
        if type(f.actor)~="string" then return false,"invalid fact actor" end
        local ak=kindOf(f.actor)
        if ak~="person" and ak~="family" then return false,"invalid fact actor" end
    end
    if type(f.target)~="string" then return false,"invalid fact target" end
    local tk=kindOf(f.target)
    if not tk or not TARGET_MAP[d.name][tk] then return false,"fact target kind is not allowed for its type" end
    if f.place~=nil and (type(f.place)~="string" or kindOf(f.place)~="place") then return false,"invalid fact place" end
    if f.district~=nil and (type(f.district)~="string" or kindOf(f.district)~="district") then return false,"invalid fact district" end
    if not intIn(f.value,-3,3) then return false,"invalid fact value" end
    if f.note~=nil and not cleanToken(f.note,LIMITS.note) then return false,"invalid fact note" end
    if f.cause~=nil and not intIn(f.cause,1,id-1) then return false,"fact cause must be an earlier fact id" end
    if not intIn(f.settled,0,MAX_TICK) then return false,"invalid fact settled tick" end
    if f.settled>tick then return false,"fact settled after memory tick" end
    if type(f.witnesses)~="table" then return false,"fact witnesses must be a table" end
    local wcount=0 for _ in pairs(f.witnesses) do wcount+=1 end
    if wcount~=#f.witnesses or #f.witnesses>LIMITS.witnesses then return false,"invalid fact witnesses" end
    local wmap={}
    for i=1,#f.witnesses do
        local w=f.witnesses[i]
        local nw,err=normalizeWitness(w)
        if not nw then return false,err end
        if wmap[nw.person] then return false,"duplicate witness" end
        wmap[nw.person]=nw
        if w.trait~=nw.trait or w.loyalty~=nw.loyalty or w.family~=nw.family or w.district~=nw.district or not sameKin(w.kin,nw.kin) then
            return false,"non-normalized witness"
        end
    end
    if type(f.deliveries)~="table" then return false,"fact deliveries must be a table" end
    local dcount=0 for _ in pairs(f.deliveries) do dcount+=1 end
    if dcount~=#f.deliveries or #f.deliveries>LIMITS.deliveries then return false,"invalid fact deliveries" end
    if f.settled==0 then
        if #f.deliveries~=0 then return false,"pending fact cannot have deliveries" end
        return true
    end
    if #f.deliveries==0 then return false,"settled fact must have deliveries" end
    local seenTo={}
    for i=1,#f.deliveries do
        local del=f.deliveries[i]
        if type(del)~="table" then return false,"delivery must be a table" end
        for k in pairs(del) do if k~="to" and k~="via" and k~="channel" then return false,"unknown delivery field" end end
        if type(del.to)~="string" or kindOf(del.to)==nil then return false,"invalid delivery recipient" end
        if seenTo[del.to] then return false,"duplicate delivery recipient" end
        seenTo[del.to]=true
        local channel=del.channel
        if channel=="target" then
            if i~=1 or del.to~=f.target or del.via~="" then return false,"invalid target delivery" end
        elseif channel=="place" then
            if not d.place or not f.place or del.to~=f.place or del.via~="" then return false,"invalid place delivery" end
        elseif channel=="family" or channel=="district" or channel=="kin" then
            local w=if type(del.via)=="string" then wmap[del.via] else nil
            if not w then return false,"delivery witness is missing" end
            if not CHANNEL_MAP[d.name][channel] then return false,"delivery channel is not allowed by the fact type" end
            if channel=="family" and del.to~=w.family then return false,"delivery does not match witness family" end
            if channel=="district" and del.to~=w.district then return false,"delivery does not match witness district" end
            if channel=="kin" then
                local found=false
                for _,key in ipairs(w.kin or {}) do if key==del.to then found=true break end end
                if not found then return false,"delivery does not match witness kin" end
            end
        else
            return false,"unknown delivery channel"
        end
    end
    if f.deliveries[1].channel~="target" or f.deliveries[1].to~=f.target then return false,"first delivery must be the target" end
    return true
end
local function validate(mem)
    if type(mem)~="table" then return false,"memory must be a table" end
    local ok,err=scanData(mem,{},0)
    if not ok then return false,err end
    for k in pairs(mem) do if not MEM_KEYS[k] then return false,"unknown memory field "..tostring(k) end end
    if mem.version~=1 then return false,"unsupported memory version" end
    if not intIn(mem.seed,0,MAX_SERIAL) then return false,"invalid seed" end
    if not intIn(mem.tick,0,MAX_TICK) then return false,"invalid tick" end
    if not intIn(mem.serial,0,MAX_SERIAL) then return false,"invalid serial" end
    if type(mem.queue)~="table" or type(mem.rings)~="table" or type(mem.facts)~="table" then return false,"invalid memory tables" end
    local qcount=#mem.queue
    if qcount>LIMITS.queue then return false,"queue exceeds limit" end
    local qset={}
    local last=0
    for i=1,qcount do
        local id=mem.queue[i]
        if not intIn(id,1,MAX_SERIAL) or id<=last then return false,"invalid queue entry" end
        last=id
        qset[id]=true
    end
    local qkeys=0 for _ in pairs(mem.queue) do qkeys+=1 end
    if qkeys~=qcount then return false,"queue must be an array" end
    local fcount=0
    for id,f in pairs(mem.facts) do
        fcount+=1
        if fcount>LIMITS.facts then return false,"too many facts" end
        if not intIn(id,1,MAX_SERIAL) then return false,"invalid fact id" end
        if id>mem.serial then return false,"fact id exceeds serial" end
        local fok,ferr=validateFact(id,f,mem.tick)
        if not fok then return false,ferr end
        if f.settled==0 then
            if not qset[id] then return false,"pending fact is missing from queue" end
            qset[id]=nil
        elseif qset[id] then
            return false,"settled fact is still queued"
        end
    end
    if next(qset)~=nil then return false,"queue references an unknown or settled fact" end
    local ecount=0
    local referenced={}
    for entity,ring in pairs(mem.rings) do
        ecount+=1
        if ecount>LIMITS.entities then return false,"too many memory entities" end
        if kindOf(entity)==nil then return false,"invalid memory entity" end
        if type(ring)~="table" then return false,"memory ring must be a table" end
        local n=#ring
        if n<1 or n>LIMITS.ring then return false,"memory ring size out of bounds" end
        local keys=0 for _ in pairs(ring) do keys+=1 end
        if keys~=n then return false,"memory ring must be an array" end
        local prev=0
        for i=1,n do
            local fid=ring[i]
            if not intIn(fid,1,MAX_SERIAL) or fid<=prev then return false,"invalid memory ring entry" end
            prev=fid
            local f=mem.facts[fid]
            if not f then return false,"memory ring references an evicted fact" end
            if f.settled==0 then return false,"pending fact cannot be in a ring" end
            referenced[fid]=true
        end
    end
    for id,f in pairs(mem.facts) do
        if f.settled>0 and not referenced[id] then return false,"settled fact is not referenced by any ring" end
    end
    if mem.decisions~=nil then
        if type(mem.decisions)~="table" then return false,"memory decisions must be a table" end
        local dcount=#mem.decisions
        local dkeys=0
        for _ in pairs(mem.decisions) do dkeys+=1 end
        if dkeys~=dcount then return false,"memory decisions must be an array" end
        if dcount>LIMITS.decisions then return false,"too many memory decisions" end
        local prev=0
        for i=1,dcount do
            local d=mem.decisions[i]
            local dok,derr=validateDecision(d,prev,mem.serial)
            if not dok then return false,derr end
            prev=decisionNumber(d.id)
        end
    end
    local text=encode(mem)
    if #text>LIMITS.bytes then return false,"packed memory exceeds byte budget" end
    return true,nil,text
end
function Memory.valid(mem)
    local ok,err=validate(mem)
    if ok then return true end
    return false,err
end

-- Decision ring -------------------------------------------------------------
local function findDecision(mem,id)
    if type(mem)~="table" or type(mem.decisions)~="table" then return nil end
    for i=1,#mem.decisions do
        local d=mem.decisions[i]
        if type(d)=="table" and d.id==id then return d,i end
    end
    return nil
end
function Memory.recordDecision(mem,decision)
    if type(mem)~="table" or mem.version~=1 then return nil,"invalid memory" end
    local memOk,memErr=validate(mem)
    if not memOk then return nil,memErr end
    if type(decision)~="table" then return nil,"decision must be a table" end
    for k in pairs(decision) do
        if not DECISION_KEYS[k] then return nil,"unknown decision field "..tostring(k) end
    end
    if decision.id~=nil then return nil,"decision id is assigned by memory" end
    if decision.kind~=nil and decision.kind~="decision" then return nil,"decision kind must be decision" end
    local last=0
    local existing=mem.decisions
    if existing and #existing>0 then last=decisionNumber(existing[#existing].id) end
    if last>=MAX_SERIAL then return nil,"decision serial is exhausted" end
    local id="d"..tostring(last+1)
    if type(decision.causes)~="table" then return nil,"decision causes must be a list" end
    local causeCount=0
    for _ in pairs(decision.causes) do causeCount+=1 end
    if causeCount~=#decision.causes then return nil,"decision causes must be a list" end
    local causes={}
    for i=1,#decision.causes do
        local cause=decision.causes[i]
        if type(cause)=="number" then
            if mem.facts[cause]==nil then return nil,"decision cause must name a retained fact" end
        elseif type(cause)=="string" then
            if decisionNumber(cause)==nil or findDecision(mem,cause)==nil then return nil,"decision cause must name a retained decision" end
        end
        causes[i]=cause
    end
    local record={kind="decision",id=id,at=decision.at,decider=decision.decider,action=decision.action,
        target=decision.target,effect=decision.effect,causes=causes,tone=decision.tone}
    local ok,err=validateDecision(record,last,mem.serial)
    if not ok then return nil,err end
    local previous=if mem.decisions then table.clone(mem.decisions) else nil
    if not mem.decisions then mem.decisions={} end
    mem.decisions[#mem.decisions+1]=record
    while #mem.decisions>LIMITS.decisions do table.remove(mem.decisions,1) end
    while #mem.decisions>1 and #encode(mem)>LIMITS.bytes do table.remove(mem.decisions,1) end
    if #mem.decisions<1 or mem.decisions[#mem.decisions].id~=id or #encode(mem)>LIMITS.bytes then
        mem.decisions=previous
        return nil,"memory byte budget exceeded"
    end
    return id
end

-- Ring storage --------------------------------------------------------------
local function referenced(mem,id)
    for _,ring in pairs(mem.rings) do
        if table.find(ring,id) then return true end
    end
    return false
end
local function dropFact(mem,id)
    mem.facts[id]=nil
    for entity,ring in pairs(mem.rings) do
        local at=table.find(ring,id)
        if at then table.remove(ring,at) end
        if #ring==0 then mem.rings[entity]=nil end
    end
end
local function removeEntity(mem,entity)
    local ring=mem.rings[entity]
    mem.rings[entity]=nil
    if ring then
        for _,fid in ipairs(ring) do
            if not referenced(mem,fid) then mem.facts[fid]=nil end
        end
    end
end
local function evictEntity(mem)
    local victim,oldest=nil,math.huge
    for entity,ring in pairs(mem.rings) do
        local newest=ring[#ring]
        if newest<oldest or (newest==oldest and (victim==nil or entity<victim)) then oldest=newest victim=entity end
    end
    if victim then removeEntity(mem,victim) end
end
local function attach(mem,entity,id)
    local ring=mem.rings[entity]
    if not ring then
        local count=0 for _ in pairs(mem.rings) do count+=1 end
        if count>=LIMITS.entities then evictEntity(mem) end
        ring={}
        mem.rings[entity]=ring
    elseif table.find(ring,id) then
        return false
    end
    ring[#ring+1]=id
    if #ring>LIMITS.ring then
        local old=table.remove(ring,1)
        if old~=id and not referenced(mem,old) then mem.facts[old]=nil end
    end
    return true
end
local function factCount(mem)
    local n=0
    for _ in pairs(mem.facts) do n+=1 end
    return n
end
local function withinLimits(mem)
    return factCount(mem)<=LIMITS.facts and #encode(mem)<=LIMITS.bytes
end
local function enforceLimits(mem)
    local ok=withinLimits(mem)
    while not ok do
        local oldest=nil
        for fid,f in pairs(mem.facts) do
            if f.settled>0 and (oldest==nil or fid<oldest) then oldest=fid end
        end
        if not oldest then break end
        dropFact(mem,oldest)
        ok=withinLimits(mem)
    end
    return ok
end

-- Lifecycle -----------------------------------------------------------------
function Memory.new(opts)
    local seed,tick=1,0
    if opts~=nil then
        if type(opts)~="table" then return nil,"options must be a table" end
        for k in pairs(opts) do if k~="seed" and k~="tick" then return nil,"unknown option "..tostring(k) end end
        if opts.seed~=nil then seed=opts.seed end
        if opts.tick~=nil then tick=opts.tick end
    end
    if not intIn(seed,0,MAX_SERIAL) then return nil,"seed must be an integer from 0 to "..MAX_SERIAL end
    if not intIn(tick,0,MAX_TICK) then return nil,"tick must be an integer from 0 to "..MAX_TICK end
    return {version=1,seed=seed,tick=tick,serial=0,queue={},rings={},facts={}}
end
local EVENT_KEYS={type=true,at=true,target=true,actor=true,place=true,district=true,value=true,note=true,cause=true,witnesses=true}
function Memory.emit(mem,event)
    if type(mem)~="table" or mem.version~=1 or not intIn(mem.tick,0,MAX_TICK) then return nil,"invalid memory" end
    if type(mem.queue)~="table" or type(mem.facts)~="table" or type(mem.rings)~="table"
        or (mem.decisions~=nil and type(mem.decisions)~="table") then return nil,"invalid memory" end
    if #mem.queue>=LIMITS.queue then return nil,"queue is full" end
    for i=1,#mem.queue do
        if type(mem.facts[mem.queue[i]])~="table" then return nil,"invalid memory" end
    end
    if not intIn(mem.serial,0,MAX_SERIAL-1) then return nil,"serial is exhausted" end
    if type(event)~="table" then return nil,"event must be a table" end
    for k in pairs(event) do if not EVENT_KEYS[k] then return nil,"unknown event field "..tostring(k) end end
    local d=type(event.type)=="string" and (TYPES[event.type] or BY_CODE[event.type]) or nil
    if not d then return nil,"unknown fact type" end
    if not intIn(event.at,0,MAX_TICK) then return nil,"at must be an integer game date from 0 to "..MAX_TICK end
    if type(event.target)~="string" then return nil,"target must be an entity" end
    local targetKind=kindOf(event.target)
    if not targetKind or not TARGET_MAP[d.name][targetKind] then return nil,"target kind is not allowed for "..d.name end
    local actor=event.actor
    if actor~=nil then
        if type(actor)~="string" then return nil,"actor must be a person or family entity" end
        local ak=kindOf(actor)
        if ak~="person" and ak~="family" then return nil,"actor must be a person or family entity" end
    end
    local place=event.place
    if place~=nil and (type(place)~="string" or kindOf(place)~="place") then return nil,"place must be a place entity" end
    local district=event.district
    if district~=nil and (type(district)~="string" or kindOf(district)~="district") then return nil,"district must be a district entity" end
    local value=if event.value==nil then d.valence else event.value
    if not intIn(value,-3,3) then return nil,"value must be an integer from -3 to 3" end
    local note=event.note
    if note~=nil and not cleanToken(note,LIMITS.note) then return nil,"note must be 1 to "..LIMITS.note.." printable characters without delimiters" end
    local id=mem.serial+1
    local cause=event.cause
    if cause~=nil then
        if not intIn(cause,1,id-1) then return nil,"cause must be an earlier fact id" end
        if mem.facts[cause]==nil then return nil,"cause must name a retained fact" end
    end
    local witnesses,werr=normalizeWitnesses(event.witnesses)
    if not witnesses then return nil,werr end
    local fact={id=id,type=d.name,at=event.at,actor=actor,target=event.target,place=place,district=district,
        value=value,note=note,cause=cause,settled=0,witnesses=witnesses,deliveries={}}
    mem.serial=id
    mem.facts[id]=fact
    mem.queue[#mem.queue+1]=id
    if not enforceLimits(mem) then
        mem.facts[id]=nil
        table.remove(mem.queue)
        mem.serial=id-1
        return nil,"memory byte budget exceeded"
    end
    return id
end
function Memory.settle(mem,tick)
    if type(mem)~="table" or mem.version~=1 then return nil,"invalid memory" end
    if not intIn(mem.tick,0,MAX_TICK) then return nil,"invalid memory" end
    if type(mem.queue)~="table" or type(mem.facts)~="table" or type(mem.rings)~="table"
        or (mem.decisions~=nil and type(mem.decisions)~="table") then return nil,"invalid memory" end
    if not intIn(tick,0,MAX_TICK) then return nil,"tick must be an integer from 0 to "..MAX_TICK end
    if tick<=mem.tick then return 0,{} end
    -- Refuse a malformed queue before advancing the clock or dropping entries.
    for i=1,#mem.queue do
        local fact=mem.facts[mem.queue[i]]
        if type(fact)~="table" or fact.settled~=0 then return nil,"invalid memory" end
    end
    mem.tick=tick
    local queue=mem.queue
    mem.queue={}
    local applied,report=0,{}
    for i=1,#queue do
        local id=queue[i]
        local fact=mem.facts[id]
        if fact and fact.settled==0 then
            local deliveries,err=propagate(fact,fact.witnesses)
            if not deliveries then return nil,err end
            fact.deliveries=deliveries
            fact.settled=tick
            local wmap={}
            for _,w in ipairs(fact.witnesses) do wmap[w.person]=w end
            for _,delivery in ipairs(deliveries) do
                attach(mem,delivery.to,id)
                local confirmed=delivery.channel=="target" or delivery.channel=="place"
                local witness=if delivery.via~="" then wmap[delivery.via] else nil
                report[#report+1]={fact=id,type=fact.type,at=fact.at,actor=fact.actor,target=fact.target,
                    place=fact.place,district=fact.district,value=fact.value,note=fact.note,cause=fact.cause,
                    settled=tick,to=delivery.to,via=delivery.via,channel=delivery.channel,
                    trait=witness and witness.trait or nil,loyalty=witness and witness.loyalty or nil,
                    confirmed=confirmed,rumor=not confirmed}
            end
            applied+=1
        end
    end
    -- Nothing was attached or delivered: the state was already within bounds,
    -- so an idle tick must not re-encode the whole memory.
    if applied>0 then enforceLimits(mem) end
    return applied,report
end
Memory.step=Memory.settle

-- Readers -------------------------------------------------------------------
function Memory.recent(mem,entity,limit)
    if type(mem)~="table" or type(mem.rings)~="table" or type(mem.facts)~="table" then return {} end
    if type(entity)~="string" or kindOf(entity)==nil then return {} end
    local ring=mem.rings[entity]
    if type(ring)~="table" then return {} end
    if limit==nil then limit=LIMITS.ring end
    if not intIn(limit,1,LIMITS.ring) then limit=math.clamp(if type(limit)=="number" and finite(limit) then math.floor(limit) else LIMITS.ring,1,LIMITS.ring) end
    local out={}
    local n=#ring
    local take=math.min(limit,n)
    for i=0,take-1 do
        local fact=mem.facts[ring[n-i]]
        if fact then out[#out+1]=fact end
    end
    return out
end
function Memory.get(mem,id)
    if type(mem)~="table" or type(mem.facts)~="table" or not intIn(id,1,MAX_SERIAL) then return nil end
    return mem.facts[id]
end
function Memory.getDecision(mem,id)
    if type(id)~="string" or decisionNumber(id)==nil then return nil end
    local d=findDecision(mem,id)
    return d
end
function Memory.recentDecisions(mem,entity,limit)
    if type(mem)~="table" or type(mem.decisions)~="table" then return {} end
    if type(entity)=="number" then
        if limit==nil then limit=entity end
        entity=nil
    end
    if entity~=nil and (type(entity)~="string" or kindOf(entity)==nil) then return {} end
    if limit==nil then limit=LIMITS.decisions end
    if not intIn(limit,1,LIMITS.decisions) then limit=math.clamp(if type(limit)=="number" and finite(limit) then math.floor(limit) else LIMITS.decisions,1,LIMITS.decisions) end
    local out={}
    local i=#mem.decisions
    while i>=1 and #out<limit do
        local d=mem.decisions[i]
        if type(d)=="table" and (entity==nil or d.decider==entity or d.target==entity) then out[#out+1]=d end
        i-=1
    end
    return out
end
function Memory.stats(mem)
    local entities,entries,facts,pending,decisions=0,0,0,0,0
    if type(mem)~="table" then return {facts=0,pending=0,entities=0,entries=0,decisions=0,bytes=0} end
    if type(mem.rings)=="table" then
        for _,ring in pairs(mem.rings) do if type(ring)=="table" then entities+=1 entries+=#ring end end
    end
    if type(mem.facts)=="table" then
        for _,f in pairs(mem.facts) do if type(f)=="table" then facts+=1 if f.settled==0 then pending+=1 end end end
    end
    if type(mem.decisions)=="table" then decisions=#mem.decisions end
    local bytes=0
    if type(mem.version)=="number" and mem.version==1 and type(mem.queue)=="table" and type(mem.rings)=="table"
        and type(mem.facts)=="table" and (mem.decisions==nil or type(mem.decisions)=="table") then
        local ok,text=pcall(encode,mem)
        if ok and type(text)=="string" then bytes=#text end
    end
    return {facts=facts,pending=pending,entities=entities,entries=entries,decisions=decisions,bytes=bytes}
end
function Memory.explain(fact)
    local lines={}
    if type(fact)~="table" then return lines end
    local d=type(fact.type)=="string" and TYPES[fact.type] or nil
    local head="fact #"..tostring(fact.id).." "..tostring(fact.type or "?")
    if d then head=head.." ("..d.code..")" end
    if fact.at~=nil then head=head.." at "..tostring(fact.at) end
    if fact.cause~=nil then head=head.." caused by #"..tostring(fact.cause) end
    if fact.settled~=nil and fact.settled>0 then head=head.." settled at tick "..tostring(fact.settled) end
    if fact.note~=nil then head=head..": "..fact.note end
    lines[1]=head
    local wmap={}
    for _,w in ipairs(fact.witnesses or {}) do wmap[w.person]=w end
    for _,del in ipairs(fact.deliveries or {}) do
        local line
        if del.channel=="target" then
            line=del.to.." <- target"
        elseif del.channel=="place" then
            line=del.to.." <- place"
        else
            local w=wmap[del.via]
            line=del.to.." <- "..del.via.." via "..del.channel
            if w then line=line.." ("..w.trait..", loyalty "..w.loyalty..")" end
        end
        lines[#lines+1]=line
    end
    return lines
end

-- Pack / unpack -------------------------------------------------------------
function Memory.pack(mem)
    local ok,err,text=validate(mem)
    if not ok then return nil,err end
    return text
end
function Memory.unpack(text)
    if type(text)~="string" then return nil,"packed memory must be a string" end
    if #text<1 or #text>LIMITS.bytes then return nil,"packed memory exceeds byte budget" end
    local top=split(text,"|")
    if top[1]~="M1" or (#top~=7 and #top~=8) then return nil,"unknown packed memory format" end
    if #top==8 and (top[8]=="" or top[8]:sub(1,1)~="D") then return nil,"unknown packed memory format" end
    local seed=parseUInt(top[2],0,MAX_SERIAL)
    local tick=parseUInt(top[3],0,MAX_TICK)
    local serial=parseUInt(top[4],0,MAX_SERIAL)
    if not seed or not tick or not serial then return nil,"invalid memory header" end
    local mem={version=1,seed=seed,tick=tick,serial=serial,queue={},rings={},facts={}}
    if top[5]~="" then
        local entries=split(top[5],";")
        if #entries>LIMITS.entities then return nil,"too many memory entities" end
        for _,entry in ipairs(entries) do
            local eq=entry:find("=",1,true)
            if not eq then return nil,"malformed memory ring" end
            local entity=entry:sub(1,eq-1)
            if kindOf(entity)==nil or mem.rings[entity] then return nil,"invalid or duplicate memory entity" end
            local idsText=entry:sub(eq+1)
            if idsText=="" then return nil,"empty memory ring" end
            local parts=split(idsText,",")
            if #parts>LIMITS.ring then return nil,"memory ring is too long" end
            local ring,prev={},0
            for i,part in ipairs(parts) do
                local id=parseUInt(part,1,MAX_SERIAL)
                if not id or id<=prev then return nil,"invalid memory ring entry" end
                prev=id
                ring[i]=id
            end
            mem.rings[entity]=ring
        end
    end
    if top[6]~="" then
        local parts=split(top[6],",")
        if #parts>LIMITS.queue then return nil,"memory queue is too long" end
        local prev=0
        for i,part in ipairs(parts) do
            local id=parseUInt(part,1,MAX_SERIAL)
            if not id or id<=prev then return nil,"invalid memory queue entry" end
            prev=id
            mem.queue[i]=id
        end
    end
    if top[7]~="" then
        local records=split(top[7],";")
        if #records>LIMITS.facts then return nil,"too many memory facts" end
        for _,record in ipairs(records) do
            local fields=split(record,"~")
            if #fields~=13 then return nil,"malformed memory fact" end
            local id=parseUInt(fields[1],1,MAX_SERIAL)
            local d=BY_CODE[fields[2]]
            local at=parseUInt(fields[3],0,MAX_TICK)
            local value=parseInt(fields[8],-3,3)
            local settled=parseUInt(fields[11],0,MAX_TICK)
            local cause=nil
            if fields[10]~="" then
                cause=parseUInt(fields[10],1,MAX_SERIAL)
                if not cause then return nil,"malformed memory cause" end
            end
            if not id or not d or not at or not value or not settled then return nil,"malformed memory fact" end
            if fields[5]=="" then return nil,"missing memory target" end
            local witnesses={}
            if fields[12]~="" then
                local ws=split(fields[12],",")
                if #ws>LIMITS.witnesses then return nil,"too many witnesses" end
                for i,wsText in ipairs(ws) do
                    local wf=split(wsText,":")
                    if #wf~=6 then return nil,"malformed memory witness" end
                    local trait=CODE_TRAIT[wf[2]]
                    local loyalty=parseUInt(wf[3],0,5)
                    if not trait or not loyalty then return nil,"malformed memory witness" end
                    local kin=nil
                    if wf[6]~="" then
                        local ks=split(wf[6],"+")
                        if #ks>LIMITS.kin then return nil,"too many witness kin" end
                        kin={}
                        for k,key in ipairs(ks) do kin[k]=key end
                    end
                    witnesses[i]={person=wf[1],trait=trait,loyalty=loyalty,
                        family=if wf[4]=="" then nil else wf[4],
                        district=if wf[5]=="" then nil else wf[5],kin=kin}
                end
            end
            local deliveries={}
            if fields[13]~="" then
                local ds=split(fields[13],",")
                if #ds>LIMITS.deliveries then return nil,"too many deliveries" end
                for i,dsText in ipairs(ds) do
                    local df=split(dsText,":")
                    if #df~=3 then return nil,"malformed memory delivery" end
                    local channel=CODE_CHANNEL[df[3]]
                    if not channel then return nil,"malformed memory delivery" end
                    deliveries[i]={to=df[1],via=df[2],channel=channel}
                end
            end
            if mem.facts[id] then return nil,"duplicate memory fact" end
            mem.facts[id]={id=id,type=d.name,at=at,actor=if fields[4]=="" then nil else fields[4],
                target=fields[5],place=if fields[6]=="" then nil else fields[6],
                district=if fields[7]=="" then nil else fields[7],value=value,
                note=if fields[9]=="" then nil else fields[9],cause=cause,settled=settled,
                witnesses=witnesses,deliveries=deliveries}
        end
    end
    if #top==8 then
        local records=split(top[8]:sub(2),";")
        if #records>LIMITS.decisions then return nil,"too many memory decisions" end
        local decisions={}
        for _,record in ipairs(records) do
            local fields=split(record,"~")
            if #fields~=8 then return nil,"malformed memory decision" end
            local id=fields[1]
            if decisionNumber(id)==nil then return nil,"malformed memory decision id" end
            local at=parseUInt(fields[2],0,MAX_TICK)
            local action=decodeDecisionText(fields[4])
            local effect=if fields[6]=="" then nil else decodeDecisionText(fields[6])
            if not at or not action or (fields[6]~="" and not effect) then return nil,"malformed memory decision" end
            -- Packing is canonical: an accepted decision must re-encode to
            -- the exact bytes it was read from.
            if encodeDecisionText(action)~=fields[4] or (effect and encodeDecisionText(effect)~=fields[6]) then
                return nil,"non-canonical memory decision text"
            end
            if fields[7]=="" then return nil,"malformed memory decision causes" end
            local causeParts=split(fields[7],",")
            if #causeParts<1 or #causeParts>LIMITS.decisionCauses then return nil,"malformed memory decision causes" end
            local causes={}
            for i,causeText in ipairs(causeParts) do
                if causeText:match("^d[1-9]%d*$") then
                    causes[i]=causeText
                else
                    local factId=parseUInt(causeText,1,MAX_SERIAL)
                    if not factId then return nil,"malformed memory decision cause" end
                    causes[i]=factId
                end
            end
            decisions[#decisions+1]={kind="decision",id=id,at=at,decider=fields[3],action=action,
                target=if fields[5]=="" then nil else fields[5],effect=effect,causes=causes,
                tone=if fields[8]=="" then nil else fields[8]}
        end
        if #decisions>0 then mem.decisions=decisions end
    end
    local ok,err=validate(mem)
    if not ok then return nil,err end
    return mem
end

return {memory=Memory}
