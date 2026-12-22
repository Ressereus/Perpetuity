using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Web.Script.Serialization;

namespace Perpetuity {
internal static class UpdateTests {
    static int count;
    static void Assert(bool ok,string label){
        if(!ok)throw new Exception(label);
        count++;
    }
    static void Reject(Action action,string label){
        try{action();}catch(IOException){count++;return;}
        throw new Exception(label);
    }
    static string Release(string number,byte[] data,bool draft=false){
        return new JavaScriptSerializer().Serialize(new{
            tag_name="v"+number+"-alpha",draft=draft,prerelease=true,
            assets=new[]{new{name="Perpetuity-"+number+"-Alpha-Windows.zip",
                state="uploaded",size=data.Length,digest="sha256:"+Setup.Hash(data)}}
        });
    }
    static byte[] Archive(string version,string extra=null,bool omit=false){
        using(var buffer=new MemoryStream()){
            using(var zip=new ZipArchive(buffer,ZipArchiveMode.Create,true)){
                for(int i=0;i<Payload.Files.GetLength(0);i++){
                    string name=Payload.Files[i,0].Replace('\\','/');
                    if(omit&&i==0)continue;
                    using(var writer=new StreamWriter(zip.CreateEntry(name).Open()))
                        writer.Write(name.EndsWith("/InPerpetuity.luau")?"-- Perpetuity "+version+" | test":"fixture");
                }
                if(extra!=null)zip.CreateEntry(extra);
            }
            return buffer.ToArray();
        }
    }
    static void InvalidZip(byte[] zip){
        var release=Update.Latest("["+Release("0.5.11",zip)+"]");
        Reject(()=>release.Verify(zip),"Accepted an invalid ZIP");
    }
    static void Main(){
        byte[] zip=Archive("0.5.11","Install Perpetuity.exe");
        string current=Release("0.5.11",zip);
        var best=Update.Latest("["+Release("0.5.9",zip)+","+Release("0.5.12",zip,true)+","+current+"]");
        Assert(best.Number==new Version(0,5,11),"alpha selection and numeric version ordering");
        Assert(best.Verify(zip).Count==Payload.Files.GetLength(0),"only allowlisted payload files");
        Assert(Setup.ScriptVersion(Encoding.UTF8.GetBytes("-- Perpetuity 0.5.10 | test"))==new Version(0,5,10),"legacy version");
        Assert(Setup.ScriptVersion(null)==null,"clean runner");
        Reject(()=>Update.Latest("[]"),"empty release list");
        Reject(()=>Update.Latest("["+current.Replace("sha256:","unknown:")+"]"),"unsupported digest");
        Reject(()=>Update.Latest("["+current.Replace("Windows.zip","Other.zip")+"]"),"missing Windows asset");
        Reject(()=>Update.Latest("["+current.Replace("v0.5.11-alpha","v0.5.11-alpha/other")+"]"),"invalid tag");
        zip[0]^=1;
        Reject(()=>best.Verify(zip),"corrupt ZIP");
        InvalidZip(Archive("0.5.10"));
        InvalidZip(Archive("0.5.11",null,true));
        InvalidZip(Archive("0.5.11","../escape"));
        InvalidZip(Archive("0.5.11","Files/Perpetuity/plugins/Other.asi"));
        InvalidZip(Archive("0.5.11","Files/Perpetuity/scripts/inperpetuity.luau"));
        Console.WriteLine("Installer update checks passed: "+count);
    }
}
}
