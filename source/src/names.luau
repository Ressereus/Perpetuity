-- A model can be shared by several people. Ask about this entity, never
-- assign a stage name from a model, and never mark it discovered in GTA.
return function(call,factionLabels)
    local out,kind=buffer.create(256),buffer.create(8)
    local faction
    local generic={
        stranger=true,unknown=true,unnamed=true,none=true,null=true,man=true,woman=true,
        civilian=true,["local"]=true,ped=true,person=true,pedestrian=true,cop=true,officer=true,
        ["police officer"]=true,["taxi driver"]=true,["cab driver"]=true,driver=true,
        stripper=true,dancer=true,["club dancer"]=true,bartender=true,customer=true,
        ["unknown person"]=true,["gang member"]=true
    }
    local function number(n)
        return type(n)=="number" and n>0 and n<4294967295
    end
    local function clean(s)
        if type(s)~="string" or #s>48 or s:find('[%c~|_<>\\"]') or not validLabel(s) then return end
        s=s:match("^%s*(.-)%s*$")
        local key=s:lower()
        if factionLabels[key] then faction=faction or factionLabels[key] return end
        if #s<2 or generic[key] or s:find("^0[xX]") or s:find("^%d+$") then return end
        return s
    end
    local function label(key)
        if not number(key) then return end
        local n=call("VISE::_GET_TEXT_LABEL","u32,buf,i32->i32",key,out,256)
        if type(n)=="number" and n>0 and n<=48 then return clean(buffer.readstring(out,0,n)) end
    end
    return function(h)
        faction=false
        local pc=call("PERSCHAR::_GET_PERSCHAR_INDEX_FROM_PED_INDEX","h->h",h)
        local info
        if type(pc)=="string" and #pc==16 and pc~=string.rep("\0",16) then
            local key=call("PERSCHAR::_GET_PERSCHAR_INFO_HASH","h->u32",pc)
            if number(key) then info=key end
        end
        local key=call("PLAYER::GET_DISCOVERABLE_NAME_HASH_AND_TYPE_FOR_ENTITY","h,buf->u32",h,kind)
        local name=info and label(call("PERSCHAR::_GET_PERSCHAR_NAME","u32->u32",info))
        if not name and number(key) then
            name=label(key) or label(call("PLAYER::_GET_DISCOVERABLE_LINKED_NAME_HASH","u32->u32",key))
        end
        name=name or clean(call("PLAYER::_GET_DISCOVERABLE_NAME_STRING_FOR_ENTITY","h,b->str",h,false))
        if not name and (info or number(key)) then
            name=label(call("ENTITY::_GET_ENTITY_LABEL_HASH","h->u32",h))
        end
        return name,info,info~=nil or number(key),faction
    end
end
