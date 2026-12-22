using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Perpetuity {
// Fetch public release metadata on demand. No credentials or local paths are sent.
internal sealed class Update {
    const string Repo="wShimp/Perpetuity";
    const int MaxZip=32*1024*1024;
    internal readonly Version Number;
    internal readonly string Tag,Name,Hash;
    internal readonly int Size;
    internal string Notes { get { return "https://github.com/"+Repo+"/releases/tag/"+Tag; } }
    Update(Version number,string tag,string name,string hash,int size){
        Number=number; Tag=tag; Name=name; Hash=hash; Size=size;
    }

    sealed class Asset {
        public string name {get;set;}
        public string state {get;set;}
        public string digest {get;set;}
        public long size {get;set;}
    }
    sealed class Release {
        public string tag_name {get;set;}
        public bool draft {get;set;}
        public Asset[] assets {get;set;}
    }

    internal static Update Latest(string json){
        var releases=new JavaScriptSerializer{MaxJsonLength=4194304}.Deserialize<Release[]>(json);
        Release best=null;
        Version number=null;
        foreach(var row in releases??new Release[0]){
            if(row==null||row.draft)continue;
            Match match=Regex.Match(row.tag_name??"", @"\Av([0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5})(-alpha)?\z");
            Version candidate;
            if(!match.Success||!Version.TryParse(match.Groups[1].Value,out candidate)||candidate.ToString()!=match.Groups[1].Value)continue;
            if(best==null||candidate>number||(candidate==number&&match.Groups[2].Value=="")){
                best=row; number=candidate;
            }
        }
        if(best==null)throw new IOException("No compatible release found on GitHub.");
        string name="Perpetuity-"+number+(best.tag_name.EndsWith("-alpha")?"-Alpha":"")+"-Windows.zip";
        var files=(best.assets??new Asset[0]).Where(a=>a!=null&&a.name==name).ToArray();
        if(files.Length!=1||files[0].state!="uploaded"||files[0].size<1||files[0].size>MaxZip||
                !Regex.IsMatch(files[0].digest??"",@"\Asha256:[a-f0-9]{64}\z"))
            throw new IOException("The latest Windows package or its checksum is unavailable. Try again later.");
        return new Update(number,best.tag_name,name,files[0].digest.Substring(7),(int)files[0].size);
    }

    static byte[] ReadLimited(Stream input,int max){
        byte[] buf=new byte[65536];
        using(var output=new MemoryStream()){
            int n;
            while((n=input.Read(buf,0,buf.Length))>0){
                if(output.Length+n>max)throw new IOException("The download exceeded its size limit.");
                output.Write(buf,0,n);
            }
            return output.ToArray();
        }
    }
    static byte[] Get(string url,int max){
        // The Framework compiler can otherwise default to legacy TLS on Windows.
        ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
        Uri uri=new Uri(url);
        for(int i=0;i<4;i++){
            if(uri.Scheme!="https"||!uri.IsDefaultPort||uri.UserInfo.Length!=0||
                !new[]{"api.github.com","github.com","raw.githubusercontent.com","release-assets.githubusercontent.com","objects.githubusercontent.com"}.Contains(uri.Host))
                throw new IOException("Unexpected download location. Update cancelled.");
            var request=(HttpWebRequest)WebRequest.Create(uri);
            request.UserAgent="Perpetuity-Setup/"+Setup.Bundled;
            request.AllowAutoRedirect=false;
            request.Timeout=20000;
            request.ReadWriteTimeout=30000;
            using(var response=(HttpWebResponse)request.GetResponse()){
                int status=(int)response.StatusCode;
                if(status>=300&&status<=399&&response.Headers["Location"]!=null){
                    uri=new Uri(uri,response.Headers["Location"]);continue;
                }
                if(status!=200||response.ContentLength>max)throw new IOException("Unexpected response from GitHub.");
                using(var stream=response.GetResponseStream())return ReadLimited(stream,max);
            }
        }
        throw new IOException("Too many redirects from GitHub.");
    }
    internal static Update Check(){
        // GitHub's /latest endpoint omits the public alpha releases.
        return Latest(Encoding.UTF8.GetString(Get("https://api.github.com/repos/"+Repo+"/releases?per_page=30",4194304)));
    }
    internal Dictionary<string,byte[]> Download(){
        string sums=Encoding.UTF8.GetString(Get("https://raw.githubusercontent.com/"+Repo+"/"+Tag+"/SHA256SUMS.txt",16384));
        if(!sums.TrimStart('\uFEFF').Split('\n').Any(line=>line.TrimEnd('\r')==Hash+"  "+Name))
            throw new IOException("The release and tagged checksums disagree. No files were installed.");
        return Verify(Get("https://github.com/"+Repo+"/releases/download/"+Tag+"/"+Name,Size));
    }
    internal Dictionary<string,byte[]> Verify(byte[] zip){
        if(zip.Length!=Size||Setup.Hash(zip)!=Hash)throw new IOException("ZIP verification failed. No files were installed.");
        // Read only the exact payload paths known to this installer. No extraction,
        // downloaded installer execution, or use of archive names as disk paths.
        var files=new Dictionary<string,byte[]>(StringComparer.Ordinal);
        var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var allowed=new Dictionary<string,string>(StringComparer.Ordinal);
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string path=Payload.Files[i,0];
            allowed.Add(path.Replace('\\','/'),path);
        }
        using(var archive=new ZipArchive(new MemoryStream(zip,false),ZipArchiveMode.Read)){
            long remaining=64*1024*1024;
            foreach(var entry in archive.Entries){
                string key=entry.FullName,local;
                if(!names.Add(key)||key.Contains("\\")||key.StartsWith("/")||key.Contains(":")||key.Split('/').Contains(".."))
                    throw new IOException("Ambiguous or invalid ZIP path.");
                if(!allowed.TryGetValue(key,out local)){
                    if(key.StartsWith("Files/",StringComparison.OrdinalIgnoreCase))
                        throw new IOException("This release needs a newer installer. See the GitHub release notes.");
                    continue;
                }
                if(entry.Length<1||entry.Length>32000000||(remaining-=entry.Length)<0)
                    throw new IOException("Invalid update size.");
                using(var stream=entry.Open()){
                    var data=ReadLimited(stream,(int)entry.Length);
                    if(data.Length!=entry.Length)throw new IOException("Incomplete update file.");
                    files.Add(local,data);
                }
            }
        }
        if(files.Count!=allowed.Count||Setup.ScriptVersion(files[@"Files\Perpetuity\scripts\InPerpetuity.luau"])!=Number)
            throw new IOException("Wrong version or missing files. Get the full installer from GitHub.");
        return files;
    }
}
}
