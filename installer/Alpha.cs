using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using System.Threading.Tasks;
[assembly: AssemblyTitle("Perpetuity Setup")]
[assembly: AssemblyProduct("Perpetuity")]
[assembly: AssemblyVersion("0.5.11.0")]
[assembly: AssemblyFileVersion("0.5.11.0")]
namespace Perpetuity {
internal static class Runners {
    internal static readonly StringComparer IC = StringComparer.OrdinalIgnoreCase;
    static bool Match(string text,string pattern){return Regex.IsMatch(text,pattern, RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);}
    static string[] Subdirs(string path) {
        try { return Directory.GetDirectories(path); } catch {return new string[0];}
    }
    internal static bool IsRunner(string name) {
        return !Match(name,@"launcher|setup|installer|updater|helper|crash|unins|fixer|server")
          && Match(name,@"^((cnf-)?larp|vodka|victory|revictory|nvictory|vesper|jaxe|minixs|minivi|aura|scarlett|thanos|kittygasm|dilih|sousa|gimzzy|gimmzy|darner|oceandrive|pengvin|flint-vi|bandaid|clancy|ctavi|darlinglucia|fatality|justcity|kestrel-next|kovak|leila|leonida|palmline|port|ravana|revive-runtime|sixmoon|vivid|xcl|whiskey|vice-tay|foxhound|ditto|xmem|vice)([-_. ][a-z0-9_. +()-]+)?\.exe$");
    }
    internal static string[] Names(string path) {
        try { return Directory.GetFiles(path,"*.exe").Select(Path.GetFileName).Where(IsRunner).OrderBy(a=>a.Length).ToArray(); }
        catch { return new string[0]; }
    }
    internal static bool Link(string path){
        try{return (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0;}
        catch(FileNotFoundException){return false;}catch(DirectoryNotFoundException){return false;}
    }
    static void Check(string folder,HashSet<string> found){
        try{
            if(Directory.Exists(folder)&&!Link(folder)&&Names(folder).Length>0)found.Add(Path.GetFullPath(folder));
        } catch {}
    }
    static void Probe(string p,HashSet<string> results){
        if(!Directory.Exists(p)) return;
        Check(p,results);
        foreach(string sub in new[]{"bin","app","game","engine","runtime","release","diag","fast","dist"})Check(Path.Combine(p,sub),results);
        foreach(string sub in new[]{"target",@"target\x86_64-pc-windows-msvc",@"runtime\target"})
            foreach(string flavor in new[]{"release","diag","dist","fast"}) Check(Path.Combine(p,sub,flavor),results);
    }
    static string Setting(string dir,string file,string key) {
        try{
            string path=Path.Combine(dir,file);
            if(new FileInfo(path).Length>2000000)return null;
            var conf=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(File.ReadAllText(path));
            string value=(conf[key] as string).Trim();
            if(Match(value,@"^[A-Z]:[\\/]"))return value;
        }catch{}
        return null;
    }
    static void Collection(string root,HashSet<string> found) {
        if(String.IsNullOrEmpty(root)||!Directory.Exists(root))return;
        Probe(root,found);
        foreach(string pkg in Subdirs(root).Take(125))Probe(pkg,found);
    }
    static void FindIn(string root,HashSet<string> found){
        if(String.IsNullOrEmpty(root)||!Directory.Exists(root))return;
        foreach(string p in Subdirs(root)) {
            string name=Path.GetFileName(p);
            if(Match(name,@"^(larp|cnf|vodka|app\.skuza\.vodka|victory|smoothlarp|cgbj|sandbar|vesper|minixs|jaxe|darlinglucia|whiplash|project.*(kovak|revive))")) Probe(p,found);
            if(name.Equals("AmericasLauncher",StringComparison.OrdinalIgnoreCase)){
                Collection(Path.Combine(p,"sources"),found);
                var custom=Setting(p,"config.json","CustomRunnersDir");
                if(custom!=null)Collection(Path.Combine(custom,"sources"),found);
            }
            if(Match(name,"^(larp-?launcher|ignition)$"))Collection(p,found);
            if(Match(name,"^(xsemu|vilauncher|vicelauncher|minixslauncher|victorybogdy)$"))
                foreach(string s in new[]{"runners","target","ports","builds",@"launcher\versions"})Collection(Path.Combine(p,s),found);
        }
    }
    internal static List<string> Detect(string local,string roaming,string nearby) {
        var found=new HashSet<string>(IC);
        foreach(var p in new[]{local,roaming})if(!String.IsNullOrEmpty(p)){
            FindIn(p,found);FindIn(Path.Combine(p,"Programs"),found);
        }
        if(!String.IsNullOrEmpty(nearby)){
            Probe(nearby,found);var parent=Directory.GetParent(nearby);
            if(parent!=null)Probe(parent.FullName,found);
        }
        return found.OrderByDescending(a=>a.ToLowerInvariant().Contains("larp-more-better")).ThenBy(a=>a).ToList();
    }
    internal static void Closed(string root){
        foreach(string s in Names(root))foreach(Process p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(s)))using(p){
            bool same=true;
            try {same=IC.Equals(Path.GetDirectoryName(p.MainModule.FileName),root);}catch{}
            if(same)throw new IOException("Close "+s+" and the game, then try again.");
        }
    }
}

internal static class Config {
    // Update only the required keys in their own sections. Preserve comments, unrelated keys, BOM and line endings.
    static void Set(List<string> lines,string section,string key,string wanted,bool freshOnly=false){
        int pos=-1,end=lines.Count;
        for(int i=0;i<lines.Count;i++){
            Match head=Regex.Match(lines[i],@"^\s*\[([^\]]+)\]");
            if(!head.Success)continue;
            if(pos>=0&&end==lines.Count)end=i;
            if(!Runners.IC.Equals(head.Groups[1].Value.Trim(),section))continue;
            if(pos>=0)throw new IOException("Duplicate ["+section+"] in vise.ini. Please merge those sections first.");
            pos=i;
        }
        if(pos<0){
            if(lines.Count>0&&lines.Last().Trim()!="")lines.Add("");
            pos=lines.Count;lines.Add("["+section+"]");end=lines.Count;
        }
        bool seen=false;
        for(int i=pos+1;i<end;i++){
            Match m=Regex.Match(lines[i],@"^(\s*"+key+@"\s*=\s*)([^;#\s]*)(\s*(?:[;#].*)?)$",RegexOptions.IgnoreCase);
            if(!m.Success)continue;
            if(seen)throw new IOException("The "+key+" setting appears twice in vise.ini. Keep one entry.");
            seen=true;
            string old=m.Groups[2].Value;
            long bytes;
            if(freshOnly||Runners.IC.Equals(wanted,old))continue;
            if(key=="max_storage_bytes"&&long.TryParse(old,out bytes)&&bytes>=1048576L)continue;
            if(key=="log_level"&&(old=="trace"||old=="debug"))continue;
            lines[i]=m.Groups[1].Value+wanted+m.Groups[3].Value;
        }
        if(!seen){
            while(end>pos+1&&lines[end-1].Trim()=="")end--;
            lines.Insert(end,key+" = "+wanted);
        }
    }
    internal static byte[] Apply(byte[] old){
        var raw=old??new byte[0];
        Encoding enc=new UTF8Encoding(false,true);
        foreach(Encoding e in new Encoding[]{Encoding.UTF8,Encoding.Unicode,Encoding.BigEndianUnicode}){
            var p=e.GetPreamble();
            if(raw.Take(p.Length).SequenceEqual(p)){enc=e;break;}
        }
        int skip=enc.GetPreamble().Length;
        string s=enc.GetString(raw,skip,raw.Length-skip);
        if(s.IndexOf('\0')>=0||!enc.GetBytes(s).SequenceEqual(raw.Skip(skip)))throw new IOException("Unsupported vise.ini encoding. Save it as UTF-8 first.");
        string nl=s.Contains("\r\n")||s==""?"\r\n":"\n";
        var lines=s.Length==0?new List<string>():s.Replace("\r\n","\n").Split('\n').ToList();
        if(lines.Count>0&&lines.Last()=="")lines.RemoveAt(lines.Count-1);
        Set(lines,"vise","enable_overlay","true");
        Set(lines,"vise","game_tick","frame");
        Set(lines,"vise","log_level","info");
        Set(lines,"vise","frame_gen_compat","off",true);
        if(old==null){Set(lines,"vise","tick_hz","60");Set(lines,"vise","enable_luau_watch","true");}
        Set(lines,"luau","max_storage_bytes","1048576");
        var normal=s.Replace("\r\n","\n");
        if(normal.EndsWith("\n"))normal=normal.Substring(0,normal.Length-1);
        if(String.Join("\n",lines)==normal)return raw;
        string next=String.Join(nl,lines)+(s.Length==0||s.EndsWith("\n")?nl:"");
        return enc.GetPreamble().Concat(enc.GetBytes(next)).ToArray();
    }
}

internal sealed class Setup {
    internal sealed class Item {
        public string Rel;
        public byte[] Before, After;
    }
    internal List<Item> Changes=new List<Item>();
    internal string Root;
    internal int Runtime;
    internal bool AnyOld,Ini,UpgradeVise;
    internal string Backup;
    // Upgrade only exact path and hash pairs from the 0.5.9 Alpha bundle.
    static readonly Dictionary<string,string> Vise091=new Dictionary<string,string>{
        { @"plugins\vise-luau.asi","bcb3dcb57a54f5482bcc460ef8c9fdde5d35cfd7d7b3ff72f8e04e97e4b5805d" },
        { @"vise_core.dll","b461c2d9bac32926d1c7d84f6119f20c34b70f283b6fb844102ea81044ece710" },
        { @"xinput1_4.dll","d7c99836d98ddc784b886c10105c8ab752dec76d12a0f8d34f92ee90670cac50" }
    };
    static readonly Dictionary<string,string> Legacy=new Dictionary<string,string>{
        { @"plugins\InPerpetuityBank.asi","ded3d84048a1d59b936eada5056ee6da0531a0367e0261dda45a069a34a0005b" },
        { @"plugins\InPerpetuitySlots.asi","317dc257c3864363816bbac6ddb815e4bd8dfc67c45098203208cf056db01a0b" }
    };
    internal static string Hash(byte[] data){
        if(data==null)return null;
        using(var h=SHA256.Create())return BitConverter.ToString(h.ComputeHash(data)).Replace("-","").ToLowerInvariant();
    }
    static byte[] Read(string f){
        if(Directory.Exists(f))throw new IOException("A folder is in the way at "+f);
        if(!File.Exists(f))return null;
        if(new FileInfo(f).Length>32000000)throw new IOException("Unexpected file size at "+f);
        return File.ReadAllBytes(f);
    }
    static string Target(string root,string rel){
        if(Runners.Link(root))throw new IOException("Select the actual runner folder instead of a link.");
        string path=root;
        foreach(string part in rel.Split('\\')){
            if(part==".."||part==""||part.Contains(":"))throw new IOException("Invalid package path.");
            path=Path.Combine(path,part);
            if(Runners.Link(path))throw new IOException("A linked file or folder needs manual setup. See INSTALL.txt.\r\n"+path);
        }
        return path;
    }
    void Add(string rel,byte[] before,byte[] after){
        if(Hash(before)==Hash(after))return;
        Changes.Add(new Item{Rel=rel,Before=before,After=after});
    }
    internal static readonly Version Bundled=new Version("0.5.11");
    internal readonly Version VersionNumber;
    internal static Version ScriptVersion(byte[] script){
        if(script==null)return null;
        string line=Encoding.UTF8.GetString(script,0,Math.Min(100,script.Length)).TrimStart('\uFEFF');
        var match=Regex.Match(line,@"\A-- Perpetuity ([0-9]+\.[0-9]+\.[0-9]+) \|");
        Version version;
        return match.Success&&Version.TryParse(match.Groups[1].Value,out version)?version:null;
    }
    internal static Version Installed(string root){
        if(root.StartsWith(@"\\")||root.Length<=3)throw new IOException("Choose a local runner folder.");
        return ScriptVersion(Read(Target(root,@"scripts\InPerpetuity.luau")));
    }
    internal Setup(string root,string source,Dictionary<string,byte[]> update=null){
        Root=Path.GetFullPath(root).TrimEnd('\\');
        if(!Environment.Is64BitOperatingSystem||Root.Length<=3||Runners.Names(Root).Length==0)
            throw new IOException("Select a supported 64-bit runner, such as larp.exe or vodka.exe.");
        if(Root.StartsWith(@"\\")||(update==null&&Runners.IC.Equals(Root,Path.GetFullPath(source).TrimEnd('\\'))))
            throw new IOException("Extract this package to a separate local folder and select a local runner.");
        VersionNumber=update==null?Bundled:ScriptVersion(update[@"Files\Perpetuity\scripts\InPerpetuity.luau"]);
        if(VersionNumber==null||Installed(Root)>VersionNumber)throw new IOException("Setup will not downgrade this installation.");
        foreach(string part in new[]{"scripts","plugins","profiles"}) {
            string folder=Target(Root,part);
            if(File.Exists(folder))throw new IOException("Expected a folder at "+folder);
        }
        foreach(var old in Legacy){
            byte[] data=Read(Target(Root,old.Key));
            if(data==null)continue;
            if(Hash(data)!=old.Value)throw new IOException("Move the old helper out of plugins first. Its version is unknown.\r\n"+old.Key);
            Add(old.Key,data,null); AnyOld=true;
        }
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            string rel=name.Split(new[]{'\\'},3)[2];
            bool runtime=name.StartsWith(@"Files\VISE\");
            byte[] data=update==null?Read(Target(source,name)):update[name];
            string wanted=Hash(data);
            if(wanted==null||(update==null&&wanted!=Payload.Files[i,1]))throw new IOException("Missing or changed file. Extract the entire ZIP again.\r\n"+name);
            byte[] before=Read(Target(Root,rel));
            string current=Hash(before);
            if(current==wanted)continue;
            if(runtime&&before!=null){
                string previous;
                if(current!=Payload.Files[i,1]&&(!Vise091.TryGetValue(rel,out previous)||current!=previous))
                    throw new IOException("Another loader or VISE version uses "+rel+". Setup will leave it alone. See the release notes for the required VISE version.");
                UpgradeVise=true;
            }
            if(runtime)Runtime++;
            Add(rel,before,data);
        }
        byte[] ini=Read(Target(Root,"vise.ini"));
        byte[] edited=Config.Apply(ini);
        Ini=Hash(ini)!=Hash(edited);Add("vise.ini",ini,edited);
        Changes=Changes.OrderBy(x=>x.Rel=="xinput1_4.dll"?3:x.Rel==@"scripts\InPerpetuity.luau"?2:x.Rel=="vise.ini"?1:0).ToList();
    }
    internal string Summary(){
        if(Changes.Count==0)return "Perpetuity "+VersionNumber+" is already installed. All required files match.";
        string s=UpgradeVise?"Upgrades shared VISE 0.9.1 files to 0.9.7 and updates Perpetuity.":Runtime>0?"Adds VISE 0.9.7 and Perpetuity.":"Uses your installed VISE 0.9.7 runtime.";
        if(Ini)s+=" Updates vise.ini.";
        if(AnyOld)s+=" Replaces legacy helpers.";
        return s;
    }
    static void Exchange(string path,byte[] data,string expected){
        string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
        try{
            if(data!=null)File.WriteAllBytes(temp,data);
            if(Hash(Read(path))!=expected)throw new IOException("File changed while installing. Close the runner and retry.\r\n"+path);
            if(data==null)File.Delete(path);
            else if(expected==null)File.Move(temp,path);
            else File.Replace(temp,path,null);
        }finally{ if(File.Exists(temp))File.Delete(temp); }
    }
    internal void Install(string backupRoot){
        if(Changes.Count==0)return;
        Runners.Closed(Root);
        if(Changes.Any(x=>x.Before!=null)){
            Backup=Path.Combine(backupRoot,DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Guid.NewGuid().ToString("N").Substring(0,6));
            foreach(var item in Changes.Where(x=>x.Before!=null)){
                string b=Path.Combine(Backup,item.Rel);
                Directory.CreateDirectory(Path.GetDirectoryName(b));File.WriteAllBytes(b,item.Before);
                if(Hash(Read(b))!=Hash(item.Before))throw new IOException("Could not verify the backup.");
            }
            File.WriteAllLines(Path.Combine(Backup,"restore.txt"),new[]{Root}.Concat(Changes.Select(i=>(i.Before==null?"Added   ":"Saved   ")+i.Rel)));
        }
        var done=new Stack<Item>();
        var created=new Stack<string>();
        try{
            foreach(var item in Changes){
                var dest=Target(Root,item.Rel);
                if((File.Exists(dest)&&(File.GetAttributes(dest)&FileAttributes.ReadOnly)!=0))throw new IOException("Read-only file at "+dest);
                if(Hash(Read(dest))!=Hash(item.Before))throw new IOException("Runner files changed. Please reopen Setup.");
            }
            foreach(var item in Changes){
                string dest=Target(Root,item.Rel);
                string parent=Path.GetDirectoryName(dest);
                if(!Directory.Exists(parent)){
                    string upper=Path.GetDirectoryName(parent);
                    if(!Directory.Exists(upper)){Directory.CreateDirectory(upper);created.Push(upper);}
                    Directory.CreateDirectory(parent);created.Push(parent);
                }
                Exchange(dest,item.After,Hash(item.Before));done.Push(item);
            }
            foreach(var item in Changes)if(Hash(Read(Target(Root,item.Rel)))!=Hash(item.After))throw new IOException("Could not verify "+item.Rel);
        } catch(Exception err){
            var failed=new List<string>();
            foreach(Item item in done)try{Exchange(Target(Root,item.Rel),item.Before,Hash(item.After));}catch{failed.Add(item.Rel);}
            foreach(string createdDir in created)try{Directory.Delete(createdDir,false);}catch{}
            if(failed.Count!=0)throw new IOException(err.Message+"\r\nCould not restore "+String.Join(", ",failed)+"\r\n"+Backup);
            throw new IOException(err.Message+"\r\nNo installation changes were kept.");
        }
    }
}

internal sealed class Choice {
    public string Folder;
    public Choice(string p){Folder=p;}
    public override string ToString(){
        var names=Runners.Names(Folder);
        string label=Folder.ToLowerInvariant().Contains("larp-more-better")?"Larp More Better":Path.GetFileNameWithoutExtension(names.FirstOrDefault()??"Runner");
        var m=Regex.Match(Folder,@"\\sources\\([^\\]+)\\target\\",RegexOptions.IgnoreCase);
        if(m.Success)label="AmericasLauncher   /   "+m.Groups[1].Value+"   /   "+Path.GetFileName(Folder);
        return label+"     \u00b7     "+String.Join(", ",names);
    }
}
internal sealed class Window : Form {
    readonly bool local;
    readonly Button check,notes;
    readonly Label status;
    Update latest;
    enum Mode { None, Check, Online, Offline, Done }
    Mode mode;
    bool busy;
    static readonly Color Ink=Color.FromArgb(16,18,24),Text1=Color.FromArgb(246,247,251),Quiet=Color.FromArgb(184,193,207),
        Muted=Color.FromArgb(42,46,57),Blue=Color.FromArgb(24,110,222),Mint=Color.FromArgb(83,226,183);
    readonly string source;
    readonly Button choices;
    readonly List<Choice> options=new List<Choice>();
    int selected=-1;
    readonly Label path,summary,action;
    readonly Button install,browse;
    readonly ToolTip tips=new ToolTip();
    readonly List<string> paths;
    bool finished;
    static Font Face(int size,bool bold){return new Font(bold?"Segoe UI Semibold":"Segoe UI",size,FontStyle.Regular,GraphicsUnit.Pixel);}
    Label Copy(string message,int x,int y,int w,int h,int size, Color col, bool bold=false){
        var l=new Label{Text=message,Left=x,Top=y,Width=w,Height=h,ForeColor=col,BackColor=Ink,Font=Face(size,bold),UseMnemonic=false,AutoEllipsis=true};
        Controls.Add(l);
        return l;
    }
    Button Btn(string s,int x,int y,int w,int h,Color col){
        var b=new Button{FlatStyle=FlatStyle.Flat,BackColor=col,ForeColor=Text1,Text=s,Left=x,Top=y,Width=w,Height=h,Font=Face(16,true),Cursor=Cursors.Hand,UseVisualStyleBackColor=false};
        b.FlatAppearance.BorderSize=0;
        Controls.Add(b);return b;
    }
    internal Window(string package,List<string> detected){
        source=package;paths=detected;
        local=File.Exists(Path.Combine(source,@"Files\Perpetuity\scripts\InPerpetuity.luau"));
        AutoScaleMode=AutoScaleMode.None;BackColor=Ink;ForeColor=Text1;Font=Face(16,false);
        Icon=Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location);
        Text="Perpetuity   \u00b7   Alpha Setup";StartPosition=FormStartPosition.CenterScreen;
        FormBorderStyle=FormBorderStyle.FixedDialog;MaximizeBox=false;ClientSize=new Size(736,588);
        using(var s=Assembly.GetExecutingAssembly().GetManifestResourceStream("Title.png"))
        using(var img=Image.FromStream(s)){
            Controls.Add(new PictureBox{Image=new Bitmap(img),SizeMode=PictureBoxSizeMode.Zoom,Left=32,Top=17,Width=210,Height=92});
        }
        Copy("SETUP    /    "+Setup.Bundled+"    /    ALPHA",375,44,326,38,18,Mint,true).TextAlign=ContentAlignment.MiddleRight;
        Controls.Add(new Panel{Left=34,Top=126,Width=668,Height=1,BackColor=Muted});
        Copy("Choose your runner",31,146,672,36,25,Text1,true);
        Copy("Close the game and runner first. Select the copy you use to play.",33,188,678,27,16,Quiet);
        choices=Btn("Select a runner",35,227,529,37,Muted);
        choices.TextAlign=ContentAlignment.MiddleLeft;choices.Padding=new Padding(10,0,32,0);
        choices.AutoEllipsis=true;choices.UseMnemonic=false; choices.AccessibleName="Detected runners";
        choices.Paint+=delegate(object sender,PaintEventArgs e){
            if(finished)return;
            int x=choices.Width-26;
            e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
            using(var pen=new Pen(Quiet,2))e.Graphics.DrawLines(pen,new[]{new Point(x,16),new Point(x+6,22),new Point(x+12,16)});
        };
        choices.Click+=delegate{
            if(options.Count==0){Browse(choices,EventArgs.Empty);return;}
            var menu=new ContextMenuStrip{Font=Face(16,false),ShowImageMargin=false,ShowCheckMargin=true};
            for(int i=0;i<options.Count;i++){
                int index=i;
                var item=new ToolStripMenuItem(options[i].ToString().Replace("&","&&"));
                item.ToolTipText=options[i].Folder;item.Checked=(index==selected);item.Padding=new Padding(7,6,14,6);
                item.Click+=delegate{selected=index;Preview();};menu.Items.Add(item);
            }
            menu.Closed+=delegate{BeginInvoke((Action)(()=>menu.Dispose()));};
            menu.Show(choices,new Point(0,choices.Height));
        };
        browse=Btn("Browse\u2026",578,227,123,37,Muted);browse.Click+=Browse;
        path=Copy("",33,272,666,49,14,Quiet);
        Controls.Add(new Panel{Left=34,Top=323,Width=668,Height=1,BackColor=Muted});
        status=Copy(local?"Offline package   /   "+Setup.Bundled:"GitHub   /   Windows releases",33,346,344,34,16,Quiet,true);
        check=Btn("Check for updates",518,341,183,40,Muted);check.Click+=Check;
        notes=Btn("Release notes",374,341,132,40,Muted);notes.Visible=false;
        notes.Click+=delegate{
            try{Process.Start(new ProcessStartInfo(latest.Notes){UseShellExecute=true});}
            catch{MessageBox.Show(this,latest.Notes,"Release notes");}
        };
        summary=Copy("",33,404,669,74,17,Mint,true);
        Controls.Add(new Panel{Left=34,Top=488,Width=668,Height=1,BackColor=Muted});
        action=Copy("Your saves and campaign stay in place.",33,512,444,52,15,Quiet);
        install=Btn("Install Perpetuity",484,510,217,54,Blue);
        install.Enabled=false;install.Click+=Confirm;
        foreach(string root in paths)options.Add(new Choice(root));
        if(options.Count==1)selected=0;
        else{
            var installed=paths.Where(dir=>File.Exists(Path.Combine(dir,@"scripts\InPerpetuity.luau"))).ToArray();
            if(installed.Length==1)selected=paths.IndexOf(installed[0]);
        }
        Preview();
    }
    void Browse(object sender,EventArgs e){
        using(var pick=new OpenFileDialog{Title="Select your runner executable, such as larp.exe or vodka.exe",Filter="Runner executable (*.exe)|*.exe",CheckFileExists=true,RestoreDirectory=true}){
            if(pick.ShowDialog(this)!=DialogResult.OK)return;
            string dir=Path.GetDirectoryName(pick.FileName);
            if(!Runners.IsRunner(Path.GetFileName(pick.FileName))){
                string bin=Path.Combine(dir,"bin");
                if(Path.GetFileName(pick.FileName).StartsWith("larp-launcher",StringComparison.OrdinalIgnoreCase)&&Runners.Names(bin).Length!=0)dir=bin;
                else{MessageBox.Show(this,"Choose the game runner itself, such as bin\\larp.exe or target\\release\\vodka.exe. See INSTALL.txt for manual setup.","Choose a supported runner");return;}
            }
            if(!paths.Contains(dir,Runners.IC)){paths.Add(dir);options.Add(new Choice(dir));}
            selected=paths.FindIndex(p=>Runners.IC.Equals(p,dir));Preview();
        }
    }
    void Busy(bool on){
        busy=on;
        choices.Enabled=browse.Enabled=check.Enabled=install.Enabled=!on;
        UseWaitCursor=on;
    }
    async void Check(object sender,EventArgs e){
        if(busy||finished)return;
        Busy(true);
        latest=null; notes.Visible=false;tips.SetToolTip(status,null);
        status.ForeColor=Quiet;status.Text="Checking GitHub for Windows releases\u2026";
        try{
            latest=await Task.Run<Update>(()=>Perpetuity.Update.Check());
            if(IsDisposed)return;
            status.ForeColor=Mint;
            status.Text="GitHub   /   "+latest.Tag+"     \u00b7     "+(latest.Size/1048576.0).ToString("0.0")+" MB";
            notes.Visible=true;
            check.Text="Check again";
        }catch(Exception ex){
            if(IsDisposed)return;
            status.ForeColor=Color.Salmon;status.Text="GitHub check failed. Try again later.";
            tips.SetToolTip(status,ex.Message);
        }finally{
            if(!IsDisposed){Busy(false);Preview();}
        }
    }
    void Finish(){
        finished=true;install.Enabled=true;install.Text="Done";choices.Visible=browse.Visible=check.Visible=false;
        Copy(options[selected].ToString(),33,232,661,33,18,Text1,true);
        notes.Visible=false;status.ForeColor=Quiet;status.Text="Keep this installer for future updates. The EXE works on its own.";
        status.Width=666;
    }
    void Preview(){
        if(finished||busy)return;
        install.Enabled=false;install.Text="Install Perpetuity";mode=Mode.None;
        check.Visible=local||latest!=null||selected<0;
        path.Text="";tips.SetToolTip(summary,null);summary.ForeColor=Mint;action.Text="Your saves and campaign stay in place.";
        choices.Text=selected<0?(options.Count==0?"Browse for a runner\u2026":"Select a runner\u2026"):options[selected].ToString();
        if(selected<0){
            summary.Text=options.Count==0?"No runner found. Browse to larp.exe, vodka.exe or another supported runner.":"Choose one of the "+options.Count+" detected folders or browse to your runner.";
            return;
        }
        path.Text=paths[selected];tips.SetToolTip(path,path.Text);
        try{
            Version current=Setup.Installed(path.Text);
            string installed=current==null?"No version detected.":"Installed   /   "+current;
            if(latest!=null&&(current==null||latest.Number>current)&&(!local||latest.Number>Setup.Bundled)){
                mode=Mode.Online;
                summary.Text=installed+"    Setup will download and verify the update.";
                install.Text=(current==null?"Install ":"Update to ")+latest.Number;
                action.Text="Changed files are backed up first. Check compatibility if other mods share VISE.";
                install.Enabled=true;return;
            }
            if(!local||current>Setup.Bundled){
                if(latest!=null){
                    summary.Text=installed+"    "+(current==latest.Number?"You're up to date.":"Your copy is newer than the GitHub release.");
                    install.Text="Done";mode=Mode.Done;install.Enabled=true;
                }else{
                    summary.Text=installed+"    You choose whether to install after checking GitHub.";
                    check.Visible=false;install.Text="Check for updates";mode=Mode.Check;install.Enabled=true;
                }
                return;
            }
            var plan=new Setup(path.Text,source);
            summary.Text=plan.Summary();mode=Mode.Offline;install.Enabled=true;
            if(plan.Changes.Count==0){
                install.Text="Done";mode=Mode.Done;
                if(latest!=null)summary.Text="Perpetuity "+current+" is up to date. All required files match.";
                action.Text="In free roam, press F3 or hold R3 and tap D-pad Down.";
            }else{
                if(current!=null)install.Text=current==Setup.Bundled?"Repair installation":"Update to "+Setup.Bundled;
                if(plan.Changes.Any(i=>i.Before!=null))action.Text="Changed files will be backed up first. Saves and campaign data stay in place.";
            }
        }catch(Exception e){summary.ForeColor=Color.Salmon;summary.Text=e.Message;tips.SetToolTip(summary,e.Message);}
    }
    async void Confirm(object o,EventArgs e){
        if(busy)return;
        if(finished||mode==Mode.Done){Close();return;}
        if(mode==Mode.None)return;
        if(mode==Mode.Check){Check(o,e);return;}
        string folder=paths[selected];
        var release=mode==Mode.Online?latest:null;
        Busy(true);
        try{
            Runners.Closed(folder);
            Dictionary<string,byte[]> files=null;
            if(release!=null){
                summary.Text="Downloading and verifying "+release.Tag+" from GitHub\u2026";
                files=await Task.Run<Dictionary<string,byte[]>>(()=>release.Download());
                if(IsDisposed)return;
            }
            var plan=new Setup(folder,source,files);
            if(files==null&&plan.Summary()!=summary.Text)return;
            if(files!=null&&plan.Runtime>0&&MessageBox.Show(this,
                "This update also changes the shared VISE runtime. Other mods in this runner may depend on it. Continue?",
                "Update shared files?",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            plan.Install(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Perpetuity","Backups"));
            var verify=new Setup(folder,source,files);
            if(verify.Changes.Count!=0)throw new IOException("Setup could not confirm every file. Close the game and run setup again.");
            summary.Text="Perpetuity "+plan.VersionNumber+" is installed. Start Story Mode and wait for free roam.\r\nPress F3 or hold R3 and tap D-pad Down.";
            action.Text=plan.Backup==null?"Files verified. Launch the game as usual.":"Backup saved in %LOCALAPPDATA%\\Perpetuity\\Backups";
            if(plan.Backup!=null)tips.SetToolTip(action,plan.Backup);
            Finish();
        }catch(Exception ex){
            if(!IsDisposed)MessageBox.Show(this,ex.Message,"Could not complete setup",MessageBoxButtons.OK,MessageBoxIcon.Warning);
        }finally{if(!IsDisposed){Busy(false);Preview();}}
    }
}
internal static class App {
    [STAThread] static void Main(){
        Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
        try {
            string root=AppDomain.CurrentDomain.BaseDirectory;
            var list=Runners.Detect(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),root);
            Application.Run(new Window(root,list));
        } catch(Exception ex){MessageBox.Show(ex.Message,"Perpetuity Setup",MessageBoxButtons.OK,MessageBoxIcon.Warning);}
    }
}
}

