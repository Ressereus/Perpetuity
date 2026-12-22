local Systems,World,Settings=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Connections=require("../src/connections")
local function session(seed)
    local S=Systems(World,table.clone(Settings))
    local w=S.new(seed)
    w.t=1010 w.news={} w.offerAt=w.t+900
    w.job=nil
    local m=Connections(World,S,w)
    S.stillHere=function() return false end
    return S,w,m,w.bases[1].head
end
local function check(kind)
    local S,w,m,p=session(476)
    if kind=="broken" then m.peace(p) m.hurt(p,1)
    elseif kind=="asked" then m.hurt(p,1) m.question(p,1)
    elseif kind=="fight" then m.fight(p,1) m.hurt(p,1)
    elseif kind=="loss" then
        local q=w.bases[3].head
        m.pair(p,q) m.death(q,true,3)
    end
    assert(not p.tier)
    S.remember(w,1,p.uid,nil,nil,true)
    assert(p.tier==1 and p.escaped==1 and p.motive==kind and p.nickname,kind)
    assert(m.view(p.uid).rival and not m.view(p.uid).earned:find("twice"))
    assert(not S.context(p):find("survived 2") and not w.news[1].text:find("second"))
    local name=p.nickname
    local again=Connections(World,S,w)
    assert(again.view(p.uid).rival and again.view(p.uid).earned)
    S.remember(w,1,p.uid,nil,nil,true)
    assert(p.escaped==2 and p.tier==2 and p.nickname==name)
end
for _,kind in ipairs({"broken","asked","fight","loss"}) do check(kind) end
local S,w,m,p=session(721)
m.hurt(p,1)
S.remember(w,1,p.uid,nil,nil,true)
assert(p.escaped==1 and not p.tier,"single ordinary injury awarded a rank")
S.remember(w,1,p.uid,nil,nil,true)
assert(p.tier==1 and p.escaped==2 and not p.motive)
local q=w.bases[2].head
m.fight(q,2) m.hurt(q,2)
S.remember(w,2,q.uid,nil,nil,false)
assert(not q.tier and not q.escaped,"unconfirmed casualty earned an escape")
local rare,other=0,0
for seed=1,120 do
    local s,state,links,officer=session(253*seed)
    officer.grudge=3
    local commit=s.event(state,550,300,2,nil,nil,false,true,false,true,true)
    assert(commit)
    local e=state.event
    commit({})
    assert(not officer.tier and not officer.metAt and e.pendingDiscovery,"promoted without meeting")
    if e.kind=="Reprisal" and e.person==officer.uid then
        rare+=1
        e.approached=true
        s.arrive(state,e)
        assert(officer.tier==1 and officer.motive=="turf" and officer.metAt==state.t)
        assert(not officer.escaped and not officer.beat and not officer.hurtAt)
        assert(links.view(officer.uid).rival and not s.context(officer):find("survived"))
        assert(s.rivalRead(officer.uid).tag=="Territorial")
        links.peace(officer)
        assert(not s.rivalCause(officer,true) and s.peaceful(officer.uid))
    else other+=1 end
end
assert(rare>10 and other>45,rare)
print("PASS first survivor motives, crossfire and previous rivalry rules, territory reprisals",rare,other)
