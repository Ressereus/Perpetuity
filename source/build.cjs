// Edit correspondence directly in src/dispatches.luau.
const fs=require("node:fs"),path=require("node:path");
const contracts=require("./contracts.cjs");
const buildVersion="0.5.16";
const base=path.resolve(__dirname,'release/Perpetuity');
const read=file=>fs.readFileSync(path.join(__dirname,'src',file+'.luau'),'utf8').replace(/^\uFEFF/,'').trim();
const portrait=fs.readFileSync(path.join(__dirname,'art','JohnDog.spans'),'ascii');
// Reuse the display strings of the local VISE menu (MIT, see NOTICES.txt).
// No trainer or trainer state is needed for this lookup at runtime.
const captions=require("./art/captions.json");
if(captions.length!==106) throw Error('Incomplete VISE display strings');
// Adjacent species entries share a model-hash annotation in the bundle.
// Keep the per-model references in the source for catalog maintenance.
// Keep the editable resident list in decimeters. Two printable bytes per
// signed offset leave room for raid logic under VISE's per-module limit.
function residentSource() {
  const encoded=read('residents').replace(/\{([0-9,-]+)\}/g,(_,list)=>{
    const xyz=list.split(',').map(Number);
    if (xyz.length%3 || xyz.some(n=>!Number.isInteger(n)||n< -800||n>=800)) throw Error("Invalid resident offsets");
    return 'offsets("'+xyz.map(n=>String.fromCharCode(40+Math.floor((n+800)/40),40+(n+800)%40)).join('')+'")';
  });
  return `local function offsets(text)
local xyz=table.create(#text/2)
for i=1,#text,2 do
local a,b=string.byte(text,i,i+1)
xyz[(i+1)/2]=(a-40)*40+b-840
end
return xyz
end
`+encoded;
}
const source=file=>file==='residents'?residentSource():file==='species'?read(file).replace(/, +-- [^\n]+-- vise-validate: model-hash\r?\n *(?=\[")/g,','):read(file);
const section=(name,file)=>'\nlocal '+name+' = (function()\n'+source(file).replace('"__CONTACT_SPANS__"',()=>portrait)
  .replace('__PERPETUITY_VERSION__',buildVersion)
  // The VISE menu's first 50 entries are firearms, ending with the two MGs.
  .replace('-- PERPETUITY_FIREARMS',()=>captions.slice(0,50).map(row=>row.split('=')[0]+'=true').join(','))
  .replace('-- VISE_ITEM_CAPTIONS',()=>captions.join(',')+'\n')+'\nend)()\n';
// The display layer and the per-save options live in their own libraries.
// This keeps the main runtime, people and content packages below VISE's limit.
let s='-- Perpetuity '+buildVersion+' | GTA VI story mode | R3 + D-pad Down or F3 (default)\n' +
 section('Settings','config')+'\nlocal cliModule=require\nlocal personnel=if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./lib/inperpetuity_crew")\nlocal components=if type(vise)=="table" then require("inperpetuity_people") else cliModule("./lib/inperpetuity_people")\nlocal content=if type(vise)=="table" then require("inperpetuity_content") else cliModule("./lib/inperpetuity_content")\nlocal Interface=if type(vise)=="table" then require("inperpetuity_ui") else cliModule("./lib/inperpetuity_ui")\nlocal Markers=if type(vise)=="table" then require("inperpetuity_markers") else cliModule("./lib/inperpetuity_markers")\nlocal MemoryBook=if type(vise)=="table" then require("inperpetuity_memory") else cliModule("./lib/inperpetuity_memory")\nlocal CausalityBook=if type(vise)=="table" then require("inperpetuity_causality") else cliModule("./lib/inperpetuity_causality")\nlocal World,Notices=personnel.world,personnel.notices\nlocal Controller,Mail,ControlPass=content.controller,content.mail,content.control\n'+'local Neighborhoods=components.neighborhoods\n'+section('Systems','sim')+'\nlocal MapMarkers=Markers.mapMarkers\nlocal Figure,People=components.figure,components.people\n'+'\nlocal Team=content.team\n'+'\nlocal Journal,Ambient=personnel.journal,components.ambient\n' +section('Start','runtime')+
'\nif type(vise)~="table" then return {Systems,World,Settings,Start,Interface,Mail} end -- Luau CLI tests\nStart(vise, World, Settings, Systems(World, Settings), Interface, require("world_nav"), require("npc_director"), require("ui_kit_input"), require("ui_kit_game"))\n';
fs.mkdirSync(path.join(base,'scripts/lib'),{recursive:true});
for(const kind of ['gangicons','roletiles']){
  const srcDir=path.join(__dirname,'assets',kind),outDir=path.join(base,'scripts/perpetuity',kind);
  fs.mkdirSync(outDir,{recursive:true});
  for(const name of fs.readdirSync(srcDir)) if(name.endsWith('.png')) fs.copyFileSync(path.join(srcDir,name),path.join(outDir,name));
}
const stolenSrc=path.join(__dirname,'assets/gangicons/stolen'),stolenOut=path.join(base,'scripts/perpetuity/gangicons/stolen');
fs.mkdirSync(stolenOut,{recursive:true});
for(const name of fs.readdirSync(stolenSrc)) if(name.endsWith('.png')) fs.copyFileSync(path.join(stolenSrc,name),path.join(stolenOut,name));
const librarySource='local cliModule=require\nlocal OptionsBook=if type(vise)=="table" then require("inperpetuity_options") else cliModule("./inperpetuity_options")\nlocal Figure=(if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./inperpetuity_crew")).figure\nlocal Fronts=(if type(vise)=="table" then require("inperpetuity_fronts_ui") else cliModule("./inperpetuity_fronts_ui")).fronts\nlocal MemoryBook=if type(vise)=="table" then require("inperpetuity_memory") else cliModule("./inperpetuity_memory")\n'+section("SiteView","siteview")+section("Funds","funds")+section("Brand","brand")+section("MapKey","mapkey")+section("Atlas","atlas")+section("Orders","orders")+section("Species","species")+section("Reports","reports")+section("Anatomy","anatomy")+section("Injuries","injuries")+section("Connections","connections")+section("Replies","replies")+section("Voices","voices")+section("Reactions","reactions")+section("validLabel","labeltext")+section("Names","names")+section("Armor","armor")+section("Rivals","rivals")+section("Ambient","ambient")+section("People","people")+section('Anchors','anchors')+section('Residents','residents')+section('Workers','workers')+section('Kennels','kennels')+section('LocalSpawns','localspawns')+section('Neighborhoods','neighborhoods')+'\nreturn {features=OptionsBook.features,options=OptionsBook.options,neighborhoods=Neighborhoods,siteView=SiteView,funds=Funds,brand=Brand,mapKey=MapKey,atlas=Atlas,fronts=Fronts,orders=Orders,injuries=Injuries,figure=Figure,people=People,ambient=Ambient,localSpawns=LocalSpawns}\n';
// Keep descriptive model and site notes in work/src. Retain the VISE
// validation annotations and only strip known catalog comment forms.
// VISE limits each source file to 256 KiB. Keep the source, literals, validation comments and line
// numbers intact. Only remove spaces adjoining delimiters in executable code.
function compact(text) {
  return text.replace(/--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\[\[[\s\S]*?\]\]| +(?=[(){}\[\],=+*\/<>#~%:])|(?<=[(){}\[\],=+*\/<>#~%:]) +/g,token=>token.trim()?token:'');
}
// Keep both generations of John Dog's correspondence together. Only main
// imports this module, so loading the People library never loads a second copy.
const letters=section("Cases","cases")+'local cliModule=require\nlocal LocationBook=if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./inperpetuity_crew")\nlocal Districts,Tips,Venues=LocationBook.districts,LocationBook.tips,LocationBook.venues\nlocal components=if type(vise)=="table" then require("inperpetuity_people") else cliModule("./inperpetuity_people")\nlocal Fronts=(if type(vise)=="table" then require("inperpetuity_fronts") else cliModule("./inperpetuity_fronts")).fronts\nlocal MemoryBook=if type(vise)=="table" then require("inperpetuity_memory") else cliModule("./inperpetuity_memory")\n'+section("Hunts","hunts")+section("HuntParty","huntparty")+section("Search","search")+section("Assault","assault")+section("Optics","optics")+section("Sight","sight")+section("Inbox","inbox")+section("Navigation","navigation")+section("CrewPanel","crewpanel")+section("Raid","raid")+section("Team","team")+section('validLabel','labeltext')+section('LocalNews','localnews')+section('Chronicle','chronicle')+section('Activity','activity')+section('Contracts','contracts')+section('Dispatches','dispatches')+section('Legacy','legacy')+section('Mail','mail')+section('Controller','controller')+section('ControlPass','controlpass')+section('Emblems','emblems')+section('Services','services')+'\nreturn {localNews=LocalNews,chronicle=Chronicle,activity=Activity,contracts=Contracts,mail=Mail,controller=Controller,control=ControlPass,hunts=Hunts,huntParty=HuntParty,search=Search,assault=Assault,optics=Optics,sight=Sight,inbox=Inbox,navigation=Navigation,brand=components.brand,crewPanel=CrewPanel,raid=Raid,team=Team,emblems=Emblems,mapKey=function(...) return components.mapKey(Emblems,...) end,services=Services}\n';
const content=compact(letters.replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(content)>262144) throw Error("VISE correspondence module size limit exceeded");
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_content.luau'),content);
// Load independent team systems separately so capture and mesh data can grow
// without exceeding the host's per-module size limit.
const personnel=compact((section("Economy","economy")+section("FamilyView","familyview")+section("World","catalog")+section("Districts","districts")+section("Tips","tips")+section("Venues","venues")+section("ScenePlay","sceneplay")+section("DriveBy","driveby")+section("Memorials","memorials")+section("Encounters","encounters")+section("Ownership","ownership")+section("Notices","notices")+section("Figure","figure")+section("Journal","history")+section("GivenNames","givennames")+section("Armor","armor")+section("Bodyguard","bodyguard")+section('CrewName','crewname')+section('Crew','crew')+
  '\nreturn {economy=Economy,familyView=FamilyView,world=World,venues=Venues,districts=Districts,tips=Tips,encounters=Encounters,ownership=Ownership,notices=Notices,figure=Figure,journal=Journal,given=GivenNames,bodyguard=Bodyguard,crewName=CrewName,crew=Crew}\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(personnel)>262144) throw Error("VISE crew module size limit exceeded");
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_crew.luau'),personnel);
const library=compact(librarySource.replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(library)>262144) throw Error("VISE module size limit exceeded: "+Buffer.byteLength(library));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_people.luau'),library);
fs.mkdirSync(path.join(__dirname,'lib'),{recursive:true});
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_people.luau'),library);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_crew.luau'),personnel);
const options=compact(('local cliModule=require\n'+section("Features","features")+section("Options","options")+'\nreturn {features=Features,options=Options}\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(options)>262144) throw Error("VISE options module size limit exceeded: "+Buffer.byteLength(options));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_options.luau'),options);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_options.luau'),options);
const uiSource='local cliModule=require\nlocal personnel=if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./inperpetuity_crew")\nlocal components=if type(vise)=="table" then require("inperpetuity_people") else cliModule("./inperpetuity_people")\nlocal content=if type(vise)=="table" then require("inperpetuity_content") else cliModule("./inperpetuity_content")\nlocal World,Notices=personnel.world,personnel.notices\nlocal Figure,Team=components.figure,content.team\n'+section("BasesView","basesview")+section("Display","display")+'\nDisplay.bases=BasesView\nreturn Display\n';
const ui=compact(uiSource.replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(ui)>262144) throw Error("VISE interface module size limit exceeded: "+Buffer.byteLength(ui));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_ui.luau'),ui);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_ui.luau'),ui);
const fronts=compact((section("FrontsData","frontscatalog")+section("HomeData","homecatalog")+section("GarageData","garagecatalog")+section("Fronts","fronts").replace('cliModule("./memory")','cliModule("./inperpetuity_memory")')+'\nreturn {fronts=Fronts}\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(fronts)>262144) throw Error("VISE fronts module size limit exceeded: "+Buffer.byteLength(fronts));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_fronts.luau'),fronts);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_fronts.luau'),fronts);
// Pins, menus, bank bridge and native door leases consume only the public
// simulation table. Keep them in their own module so the rules stay headless.
// The source module is also required directly by standalone tests ("../src/frontsui");
// its packaged fallback resolves the generated library beside it.
const frontsuiSource=section("FrontsUI","frontsui").replace('cliModule("./fronts")','cliModule("./inperpetuity_fronts")').replace('cliModule("./memory")','cliModule("./inperpetuity_memory")');
const frontsui=compact((frontsuiSource+'\nreturn FrontsUI\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(frontsui)>contracts.maxBytes) throw Error("VISE fronts interface module size limit exceeded: "+Buffer.byteLength(frontsui));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_fronts_ui.luau'),frontsui);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_fronts_ui.luau'),frontsui);
// Map markers only talk to the host through their explicit arguments. Keep
// them out of the correspondence library so both can grow independently.
const markers=compact((section("Emblems","emblems")+section("MapMarkers","markers")+'\nreturn {mapMarkers=MapMarkers}\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(markers)>contracts.maxBytes) throw Error("VISE markers module size limit exceeded: "+Buffer.byteLength(markers));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_markers.luau'),markers);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_markers.luau'),markers);
// Memory is pure and headless: it depends on no runtime library and no VISE
// callback. Keep it in its own module so decision systems can load it alone.
const memory=compact((section("Memory","memory")+'\nreturn Memory\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(memory)>contracts.maxBytes) throw Error("VISE memory module size limit exceeded: "+Buffer.byteLength(memory));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_memory.luau'),memory);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_memory.luau'),memory);
// Causal feedback is pure too: memory facts and decisions enter as plain
// records, bounded player-readable lines leave. No UI or VISE dependency.
const causality=compact((section("Causality","causality")+'\nreturn Causality\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(causality)>contracts.maxBytes) throw Error("VISE causality module size limit exceeded: "+Buffer.byteLength(causality));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_causality.luau'),causality);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_causality.luau'),causality);
// Keep all sources below VISE's 256 KiB per-file limit.
fs.cpSync(path.join(__dirname,"art/InPerpetuityAudio"),path.join(base,"scripts/InPerpetuityAudio"),{recursive:true});
const packaged=compact(s.replace(/^[ \t]*--(?! Perpetuity)[^\n]*\n/gm,'').replace(/^[ \t]+/gm,'')
  .replace(/, +-- [\w-]+ +-- vise-validate: model-hash/g,', -- vise-validate: model-hash')
  .replace(/, -- vise-validate: model-hash\r?\n(?="0x[0-9A-F]{16}")/g,',')
  .replace(/}, -- \/place\/[^\n]*/g,'},')
  .replace(/(\["0x[0-9A-F]+"\]="\w+",) -- \w+$/gm,'$1'));
if(Buffer.byteLength(packaged)>262144) throw Error('VISE script size limit exceeded: '+Buffer.byteLength(packaged));
fs.writeFileSync(path.join(base,'scripts/InPerpetuity.luau'),packaged);
// Packaging contract: every declared artifact exists, fits VISE's per-module
// limit and no module was silently dropped from the release. Checked after
// the last write so a clean checkout (without a previous release directory)
// enforces the same contract as an incremental build.
for(const [name,spec] of Object.entries(contracts.modules)){
  for(const dep of spec.requires||[]) if(!contracts.modules[dep]) throw Error(`Module contract ${name} requires unknown module ${dep}`);
  const artifact=path.join(base,"scripts",spec.file);
  if(!fs.existsSync(artifact)) throw Error(`Module contract ${name} is missing its artifact: ${spec.file}`);
  const bytes=fs.statSync(artifact).size;
  const limit=spec.maxBytes||contracts.maxBytes;
  if(bytes>limit) throw Error(`Module contract ${name} exceeds ${limit} bytes: ${bytes}`);
}
let tests=fs.readFileSync(path.join(__dirname,'tests/campaign.luau'),'utf8')
.replace('require("../src/sim")','Systems').replace('require("../src/catalog")','World').replace('require("../src/config")','Settings');
let full='local Systems,World,Settings,Start,Interface,Mail=table.unpack(require("../scripts/InPerpetuity"))\n'+tests;
console.log('Luau bytes / main, people, content, crew, fronts, options, ui, markers, memory, causality, frontsui:',...[packaged,library,content,personnel,fronts,options,ui,markers,memory,causality,frontsui].map(x=>Buffer.byteLength(x)));
const bridge=path.join(__dirname,'tests/bridge.luau');
if(!process.argv.includes('--release') && fs.existsSync(bridge)){
  let smoke=fs.readFileSync(bridge,'utf8');
  const dir=path.join(__dirname,'../vise-bundle/VISE-Runner-Bundle-0.9.7-windows-x64/scripts/lib');
  const lib=name=>fs.readFileSync(path.join(dir,name+'.luau'),'utf8').replace(/^\uFEFF/,'');
  const libs='local function getLibs(vise)\nlocal nav=(function()\n'+lib("world_nav")+'\nend)()\nlocal npc=(function()\n'+lib("npc_director").replace('require("world_nav")','nav')+'\nend)()\n'+
    'local input=(function()\n'+lib("ui_kit_input")+'\nend)()\nlocal gameKit=(function()\n'+lib("ui_kit_game").replace('require("ui_kit_input")','input').replace('require("ui_kit_draw").native_call','vise.native.call')+'\nend)()\nreturn nav,npc,input,gameKit end\n';
  fs.writeFileSync(path.join(__dirname,'tests/native-mock.luau'),full.split('\n')[0]+'\n'+libs+smoke);
  const testcode = fs.readFileSync(path.join(__dirname,'tests/native-mock.luau'),'utf8').replace('../scripts/InPerpetuity','../release/Perpetuity/scripts/InPerpetuity');
  fs.writeFileSync(path.join(__dirname,'tests/native-mock.luau'),testcode);
  const field=fs.readFileSync(path.join(__dirname,'tests/field.luau'),'utf8');
  const prefix=testcode.slice(0,testcode.indexOf('-- Primary menu acceptance'));
  fs.writeFileSync(path.join(__dirname,"tests/startup-mock.luau"),prefix.slice(0,prefix.indexOf("advance(4)\nlocal function civilians")).replace("cfg.startupSeconds=0","cfg.startupSeconds=Settings.startupSeconds")+fs.readFileSync(path.join(__dirname,"tests/startup.luau"),"utf8"));
  for(const scenario of ['station','variety57','map55','opcrew55','visits54','navigation51','hunt5','question5','lens4','recruit4','hits4','loyalty4','crewvisit','nemeses','people3','integration3','dogs','loyalty','raid','farmfix','staffing','garage','warehouse','defense','turfs','objectives','questionpad','writes','escorts','reactions','names','nemesis','city','leonida','bodyguard','finale','reconcile','restart','proximity','fight','returnlook','boathouse']) {
    const input=path.join(__dirname,'tests',scenario+'.luau');
    if(fs.existsSync(input)) fs.writeFileSync(path.join(__dirname,'tests',scenario+'-mock.luau'),((scenario==='hunt5'||scenario==='navigation51')?prefix.replace('cfg.hunts=false','cfg.hunts=Settings.hunts'):prefix)+fs.readFileSync(input,'utf8'));
  }
  const huntTest=fs.readFileSync(path.join(__dirname,'tests/hunt5.luau'),'utf8');
  fs.writeFileSync(path.join(__dirname,'tests/recovery52-mock.luau'),'local recovery=true\n'+prefix.replace('cfg.hunts=false','cfg.hunts=Settings.hunts')+huntTest);
  fs.writeFileSync(path.join(__dirname,'tests/lethal5-mock.luau'),'local lethal=true\n'+prefix.replace('cfg.hunts=false','cfg.hunts=Settings.hunts')+huntTest);
  fs.writeFileSync(path.join(__dirname,'tests/yard-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/yard.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/instant-mock.luau'),'for _,mode in ipairs({"approach","accept","timeout"}) do\n'+prefix+fs.readFileSync(path.join(__dirname,'tests/instant.luau'),'utf8')+'\nend\n');
  fs.writeFileSync(path.join(__dirname,'tests/slots-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/slots.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/controller-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'controller-tests.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/cross-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/cross.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/markers-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/markers.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/pad023-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/pad023.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/shacks-mock.luau'),'for _,mode in ipairs({"auto","footpath","civilian","terrain","edge"}) do\nfor i=1,39 do\n'+prefix+fs.readFileSync(path.join(__dirname,'tests/shacks.luau'),'utf8')+'\nend\nprint("PASS all 38 contract sites, terrain and contact checks / "..mode)\nend\n');
  fs.writeFileSync(path.join(__dirname,'tests/returns-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/returns.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/find-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/find.luau'),'utf8'));
  const placements=JSON.parse(fs.readFileSync(path.join(__dirname,'read-only/anchors.json'),'utf8'));
  const coords=placements.map(a=>'{'+[a.site,a.x,a.y,a.z,'"0x'+a.model+'"'].join(',')+'}');
  fs.writeFileSync(path.join(__dirname,'tests/outside-mock.luau'),prefix+'\nlocal coords={'+coords.join(',\n')+'}\n'+fs.readFileSync(path.join(__dirname,'tests/outside.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/report-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/report.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/public-mock.luau'), 'for _,letGo in ipairs({true,false}) do\n'+testcode.slice(0,testcode.indexOf('-- Primary menu acceptance'))+field+'\nend\n');
}
fs.mkdirSync(path.join(base,'tests'),{recursive:true});
fs.writeFileSync(path.join(base,'tests/Run.luau'),full);
