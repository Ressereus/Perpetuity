-- Settings integration for the manual price test mode. Run after packaging.
local book=require("../release/Perpetuity/scripts/lib/inperpetuity_options")
local O,Features=book.options,book.features
local C=require("../src/catalog")
local baseConfig=require("../src/config")
assert(baseConfig.testMode==true,"the manual-test build enables test mode by default")
local function config() return table.clone(baseConfig) end
local padInput={bind=function(k) return k end,hotkeys={"F3","F2"},keyName=function(k) return k end}

local function freshWorld()
    local w={}
    O.load(w,padInput,C)
    return w
end
local function viewFor(w,cfg)
    local v={}
    local ui={option=17,updates={state="Not checked",hint=""}}
    local S={discovered=function() return false end,explored=function() return 0,0,38 end}
    local ops={}
    for i=1,38 do ops[i]=i end
    O.view(v,w,S,cfg,ui,"SARC0010",ops,padInput)
    return v
end

-- A new campaign keeps the build default until the toggle is used.
local cfg=config()
local w=freshWorld()
assert(w.options.testMode==nil,"a fresh load leaves the build default implicit")
local v=viewFor(w,cfg)
assert(#v.settings==20,"Options now has twenty rows")
assert(v.settings[17][1]=="Test mode" and v.settings[17][2]=="On","Test mode row must be visible and ON by default")
assert(v.settings[18][1]=="Check for updates" and v.settings[19][1]=="Restart mod" and v.settings[20][1]=="Reset campaign","system rows keep their order after Test mode")

-- Toggling in Options flips the runtime setting and persists it on the campaign.
local saves=0
local function save() saves+=1 return true end
O.apply({option=17},w,nil,cfg,nil,save,padInput,{})
assert(cfg.testMode==false and w.options.testMode==false and saves==1,"first activation turns test mode OFF")
assert(viewFor(w,cfg).settings[17][2]=="Off")
O.load(w,padInput,C)
assert(w.options.testMode==false,"reload keeps the saved OFF choice")
O.apply({option=17},w,nil,cfg,nil,save,padInput,{})
assert(cfg.testMode==true and w.options.testMode==true and saves==2,"second activation turns test mode back ON")
O.load(w,padInput,C)
assert(w.options.testMode==true,"reload keeps the saved ON choice")

-- Other options still toggle and never alter the test-mode choice.
O.apply({option=14},w,nil,cfg,nil,save,padInput,{})
assert(cfg.testMode==true and w.options.testMode==true and w.options.sounds==false,"sounds toggle leaves Test mode untouched")

-- The feature switches remain intact.
assert(Features.on(w,"sites")==true and Features.on(w,"contracts")==true,"existing Gameplay switches still work")

-- A campaign saved OFF keeps its own choice even before the runtime has
-- copied it into cfg: the Options screen and the toggle read the campaign.
local savedCfg=config()
local saved=freshWorld()
O.apply({option=17},saved,nil,savedCfg,nil,save,padInput,{})
assert(saved.options.testMode==false and savedCfg.testMode==false)
local reloaded=freshWorld()
reloaded.options=table.clone(saved.options)
O.load(reloaded,padInput,C)
local staleCfg=config()
assert(staleCfg.testMode==true,"the build default is still ON before runtime sync")
assert(viewFor(reloaded,staleCfg).settings[17][2]=="Off","the persisted OFF choice must be displayed")
O.apply({option=17},reloaded,nil,staleCfg,nil,save,padInput,{})
assert(staleCfg.testMode==true and reloaded.options.testMode==true,"toggling from persisted OFF turns test mode ON")
assert(viewFor(reloaded,staleCfg).settings[17][2]=="On")

-- Older saves without the field use the build default; non-boolean values
-- are discarded instead of leaking into the campaign options.
local legacy=freshWorld()
legacy.options.testMode="off"
O.load(legacy,padInput,C)
assert(legacy.options.testMode==nil)
assert(viewFor(legacy,config()).settings[17][2]=="On","an older save follows the build default")

-- Navigation reaches all twenty rows and stops on Reset campaign; the
-- system rows stay just below Test mode.
local nav={option=1,updates={state="Not checked",hint=""}}
local noop=function() end
for _=1,25 do O.input(nav,1,0,false,padInput,C,noop) end
assert(nav.option==20,"navigation must stop on Reset campaign")
O.input(nav,-1,0,false,padInput,C,noop)
assert(nav.option==19,"Restart mod is row 19")
O.input(nav,-1,0,false,padInput,C,noop)
assert(nav.option==18,"Check for updates is row 18")
O.input(nav,-1,0,false,padInput,C,noop)
assert(nav.option==17,"Test mode is row 17")
print("All test mode settings checks passed")
