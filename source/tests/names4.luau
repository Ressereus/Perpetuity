-- A UID advances both draws deterministically. A poorly sized pool can
-- repeat a surname every few hires even with no duplicate *full* names.
local C=require("../src/catalog")
local init=require("../src/neighborhoods")(C,require("../src/givennames"))
local function size(t)
    local n=0
    for _ in pairs(t) do n+=1 end
    return n
end
local inactive={bases={},crew={{uid=23,name="Rene Abbott"},{uid=37,name="Noah Park"}}}
local old=init(inactive,{},{})
assert(old(23,"Crew",true)=="Rene Abbott" and old(37,"Kolt",true)=="Noah Park")
for _,id in ipairs({"Crew","Independent","Kingfishers","FinalChapter","Kolt"}) do
    for _,male in ipairs({false,true}) do
        for _,offset in ipairs({0,480,7500}) do
            local assign=init({bases={}},{},{})
            local names,given,surnames,history={},{},{},{}
            local same=0
            for i=1,500 do
                local uid=offset+i
                local full=assign(uid,id,male)
                local a,b=full:match("^(%S+) (%S+)$")
                assert(a and b and not names[full] and assign(uid,id,not male)==full,full)
                names[full]=true
                given[a]=true surnames[b]=true
                for k=1,3 do
                    local prev=history[i-k]
                    if prev and (prev[1]==a or prev[2]==b) then same+=1 end
                end
                history[i]={a,b}
            end
            assert(size(given)>=(if male then 112 else 90) and size(surnames)>=145,id.." pool skew")
            assert(same<=20,id.." repeats names at neighboring IDs "..same)
        end
    end
end
print("PASS 15,000 deterministic name draws, local variety and preserved identities")
