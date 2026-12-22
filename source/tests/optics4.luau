local Optics=require("../src/optics")
local me,other=string.rep("A",16),string.rep("B",16)
local binoculars,variant,rifle=0x9B1C613C,0x11112222,0x33334444
local item,read,first,aim,render,gameplay=rifle,true,true,true,8,8
local reads,checks,cameras=0,0,0
local failed=false
local lastPed,lastBuffer
local function native(name,sig,h,out,slot,flag)
    if name=="WEAPON::GET_CURRENT_PED_WEAPON" then
        assert(sig=="h,buf,i32,b->b" and slot==0 and flag==false)
        assert((h==me or h==other) and buffer.readu32(out,0)==0)
        assert(not lastBuffer or lastBuffer==out)
        lastPed,lastBuffer=h,out
        reads+=1
        if item then buffer.writeu32(out,0,item) end
        return read
    elseif name=="WEAPON::_IS_WEAPON_BINOCULARS" then
        assert(sig=="u32->b" and h==item and h~=0 and h~=binoculars)
        checks+=1
        if failed then return end
        return if h==variant then 1 else 0
    end
    cameras+=1
    if name=="CAMERA::IS_FIRST_PERSON_AIM_CAM_ACTIVE" then assert(sig=="->b") return first end
    if name=="CAMERA::IS_AIM_CAM_ACTIVE" then assert(sig=="->b") return aim end
    if name=="CAMERA::GET_FINAL_RENDERED_CAM_FOV" then assert(sig=="->f32") return render end
    assert(name=="CAMERA::GET_GAMEPLAY_CAM_FOV" and sig=="->f32")
    return gameplay
end
local raised=Optics(native)
assert(not raised(nil,0) and not raised(string.rep("\0",16),0) and reads==0)
-- Even a zoomed rifle scope is never a binocular view.
for ms=0,749 do assert(raised(me,ms)==false) end
assert(reads==10 and checks==1 and cameras==0)
item,first,aim,render=binoculars,false,false,50
assert(not raised(me,750)) -- selected, still lowered. Ignore stale gameplay FOV.
first=1
assert(not raised(me,789) and raised(me,790))
assert(select(2,raised(me,790))==150)
first,aim=false,true
assert(raised(me,830))
aim,render=false,18
assert(raised(me,870))
assert(select(2,raised(me,870))==201)
render=0
assert(raised(me,910)) -- gameplay fallback
assert(select(2,raised(me,910))==300)
render,gameplay=0/0,0
assert(not raised(me,950))
render,gameplay=nil,nil
assert(not raised(me,990))
assert(checks==1)
item,first=variant,true
assert(raised(me,1030) and checks==2)
-- Bypass cache after player changes, invalidation, or a timer reset.
item=rifle
assert(not raised(other,1031) and lastPed==other)
item=binoculars
assert(raised(other,10))
assert(not raised(nil,11))
read=false
assert(not raised(other,12))
read=1
assert(raised(other,100))
item=nil
assert(not raised(other,150)) -- success without an output write
item,read=binoculars,nil
assert(not raised(other,230))
item,read,failed,render=variant,true,true,24
assert(not raised(other,330))
failed=false
local on,limit,angle=raised(other,430)
assert(on and limit==150 and angle==24)
render=12
assert(select(2,raised(other,450))==150,"cache should preserve the matching lens and range")
assert(select(2,raised(other,470))==300,"zoom with aim flags was ignored")
render=1
assert(select(2,raised(other,520))==300)
render=0/0
assert(select(2,raised(other,580))==150,"bad FOV should retain the baseline for a verified aim camera")
print("PASS optical range, FOV fallback, aim, equipment cache, switching, failed reads")
