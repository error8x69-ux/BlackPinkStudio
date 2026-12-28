using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Collections.Generic;
using System.Security.Cryptography;

// Rebuilds only the resource section of pure .mun resource libraries. Other
// sections and every resource not explicitly replaced are preserved verbatim.
// Win32 UpdateResource rejects several MUI resource updates with ERROR_NOT_SUPPORTED.
public static class BpsPe {
 public sealed class Change {public object Type,Name;public ushort Lang;public byte[] Data;public bool AddIfMissing;}
 sealed class Section {public int Header,Position,Size,Rva,VirtualSize;public string Name;}
 sealed class Leaf {public object Type,Name,Lang;public int Codepage;public byte[] Data;}
 sealed class Entry {public object Id;public Node Child;public Leaf Leaf;public int StringOffset,DataOffset,PayloadOffset;}
 sealed class Node {public int Offset;public List<Entry> Entries=new List<Entry>();}
 sealed class Image {
  public byte[] Bytes;public int Pe,Opt,Dirs,FileAlign,SectionAlign,Root;public Section Resources;public List<Section> Sections=new List<Section>();public List<Leaf> Leaves=new List<Leaf>();
  public Image(byte[] data){Bytes=data;if(data.Length<256||U16(data,0)!=0x5A4D)throw new IOException("Ungültige PE-Datei.");Pe=I32(data,60);if(Pe<64||Pe+24>data.Length||I32(data,Pe)!=0x4550)throw new IOException("Ungültiger PE-Header.");Opt=Pe+24;int magic=U16(data,Opt);if(magic!=0x10b&&magic!=0x20b)throw new IOException("Unbekanntes PE-Format.");Dirs=Opt+(magic==0x20b?112:96);FileAlign=I32(data,Opt+36);SectionAlign=I32(data,Opt+32);if(FileAlign<1||SectionAlign<1)throw new IOException("Ungültige PE-Ausrichtung.");int table=Opt+U16(data,Pe+20),count=U16(data,Pe+6);for(int i=0;i<count;i++){int o=table+i*40;Bounds(data,o,40);var s=new Section{Header=o,Name=Encoding.ASCII.GetString(data,o,8).TrimEnd('\0'),VirtualSize=I32(data,o+8),Rva=I32(data,o+12),Size=I32(data,o+16),Position=I32(data,o+20)};Sections.Add(s);}int rva=I32(data,Dirs+16);Resources=Sections.FirstOrDefault(s=>rva>=s.Rva&&rva<s.Rva+Math.Max(s.Size,s.VirtualSize));if(Resources==null)throw new IOException("Keine Ressourcen gefunden.");Root=Map(rva,1);Walk(0,new List<object>(),0);}
  public int Map(int rva,int size){var s=Sections.FirstOrDefault(v=>rva>=v.Rva&&rva<v.Rva+v.Size);if(s==null)throw new IOException("Ungültige Ressourcenadresse.");int p=checked(s.Position+rva-s.Rva);Bounds(Bytes,p,size);return p;}
  object Id(uint value){if((value&0x80000000)==0)return (int)value;int p=checked(Root+(int)(value&0x7fffffff));int len=U16(Bytes,p);Bounds(Bytes,p+2,len*2);return Encoding.Unicode.GetString(Bytes,p+2,len*2);}
  void Walk(int offset,List<object> keys,int depth){if(depth>2)throw new IOException("Ungültige Ressourcenstruktur.");int p=checked(Root+offset),count=U16(Bytes,p+12)+U16(Bytes,p+14);Bounds(Bytes,p+16,checked(count*8));for(int i=0;i<count;i++){int e=p+16+i*8;object id=Id(U32(Bytes,e));uint value=U32(Bytes,e+4);var next=new List<object>(keys);next.Add(id);if((value&0x80000000)!=0){Walk((int)(value&0x7fffffff),next,depth+1);}else{if(depth!=2)throw new IOException("Unvollständige Ressource.");int d=checked(Root+(int)value),rva=I32(Bytes,d),size=I32(Bytes,d+4);int source=Map(rva,size);var bytes=new byte[size];Buffer.BlockCopy(Bytes,source,bytes,0,size);Leaves.Add(new Leaf{Type=keys[0],Name=keys[1],Lang=id,Codepage=I32(Bytes,d+8),Data=bytes});}}}
 }
 static void Bounds(byte[] b,int p,int count){if(p<0||count<0||(long)p+count>b.Length)throw new IOException("Ressource liegt außerhalb der Datei.");}
 static int I32(byte[] b,int p){Bounds(b,p,4);return BitConverter.ToInt32(b,p);}
 static uint U32(byte[] b,int p){Bounds(b,p,4);return BitConverter.ToUInt32(b,p);}
 static int U16(byte[] b,int p){Bounds(b,p,2);return BitConverter.ToUInt16(b,p);}
 static void W32(byte[] b,int p,int v){Buffer.BlockCopy(BitConverter.GetBytes(v),0,b,p,4);}
 static void W32(byte[] b,int p,uint v){Buffer.BlockCopy(BitConverter.GetBytes(v),0,b,p,4);}
 static void W16(byte[] b,int p,int v){Buffer.BlockCopy(BitConverter.GetBytes((ushort)v),0,b,p,2);}
 static int Align(int value,int a){return checked((int)(((long)value+a-1)/a*a));}
 static string Key(object type,object name,object lang){return IdKey(type)+"|"+IdKey(name)+"|"+IdKey(lang);}
 static string IdKey(object id){return (id is string?"s:":"n:")+Convert.ToString(id,System.Globalization.CultureInfo.InvariantCulture);}
 static int Compare(object a,object b){bool sa=a is string,sb=b is string;if(sa!=sb)return sa?-1:1;return sa?StringComparer.Ordinal.Compare((string)a,(string)b):Convert.ToInt32(a).CompareTo(Convert.ToInt32(b));}
 static Node Tree(IEnumerable<Leaf> leaves,int depth){var node=new Node();foreach(var g in leaves.GroupBy(l=>IdKey(depth==0?l.Type:depth==1?l.Name:l.Lang))){var l=g.First();object id=depth==0?l.Type:depth==1?l.Name:l.Lang;var entry=new Entry{Id=id};if(depth<2)entry.Child=Tree(g,depth+1);else{if(g.Count()!=1)throw new IOException("Doppelte Ressource.");entry.Leaf=l;}node.Entries.Add(entry);}node.Entries.Sort((a,b)=>Compare(a.Id,b.Id));return node;}
 static void Allocate(Node node,List<Node> nodes,List<Entry> data,ref int cursor){node.Offset=cursor;cursor=checked(cursor+16+node.Entries.Count*8);nodes.Add(node);foreach(var e in node.Entries){if(e.Child!=null)Allocate(e.Child,nodes,data,ref cursor);else data.Add(e);}}
 static byte[] Build(List<Leaf> leaves,int rva){var tree=Tree(leaves,0);var nodes=new List<Node>();var data=new List<Entry>();int cursor=0;Allocate(tree,nodes,data,ref cursor);foreach(var node in nodes)foreach(var e in node.Entries)if(e.Id is string){e.StringOffset=cursor;cursor=checked(cursor+2+Encoding.Unicode.GetByteCount((string)e.Id));}cursor=Align(cursor,4);foreach(var e in data){e.DataOffset=cursor;cursor=checked(cursor+16);}cursor=Align(cursor,8);foreach(var e in data){e.PayloadOffset=cursor;cursor=Align(checked(cursor+e.Leaf.Data.Length),8);}var bytes=new byte[cursor];foreach(var node in nodes){W16(bytes,node.Offset+12,node.Entries.Count(e=>e.Id is string));W16(bytes,node.Offset+14,node.Entries.Count(e=>!(e.Id is string)));for(int i=0;i<node.Entries.Count;i++){var e=node.Entries[i];int p=node.Offset+16+i*8;W32(bytes,p,e.Id is string?0x80000000u+(uint)e.StringOffset:Convert.ToUInt32(e.Id));W32(bytes,p+4,e.Child!=null?0x80000000u+(uint)e.Child.Offset:(uint)e.DataOffset);if(e.Id is string){string text=(string)e.Id;W16(bytes,e.StringOffset,text.Length);var textBytes=Encoding.Unicode.GetBytes(text);Buffer.BlockCopy(textBytes,0,bytes,e.StringOffset+2,textBytes.Length);}}}foreach(var e in data){W32(bytes,e.DataOffset,rva+e.PayloadOffset);W32(bytes,e.DataOffset+4,e.Leaf.Data.Length);W32(bytes,e.DataOffset+8,e.Leaf.Codepage);Buffer.BlockCopy(e.Leaf.Data,0,bytes,e.PayloadOffset,e.Leaf.Data.Length);}return bytes;}
 public static void ApplyFile(string file,Change[] changes){
  var image=new Image(File.ReadAllBytes(file));var section=image.Resources;
  if(I32(image.Bytes,image.Opt+16)!=0||I32(image.Bytes,image.Opt+4)!=0)throw new IOException("Nur reine Ressourcenbibliotheken werden unterstützt.");
  if(image.Sections.Any(s=>s!=section&&s.Size>0&&(s.Position>=section.Position||s.Rva>=section.Rva)))throw new IOException("Die Ressourcensektion liegt nicht am Ende. Datei wird nicht verändert.");
  if(I32(image.Bytes,image.Dirs+32)!=0||I32(image.Bytes,image.Dirs+36)!=0)throw new IOException("Unerwartete eingebettete Signatur; Datei wird nicht verändert.");
  var replacements=new Dictionary<string,Change>();foreach(var c in changes){string key=Key(c.Type,c.Name,c.Lang);if(replacements.ContainsKey(key))throw new IOException("Doppelter Ressourcenpatch.");replacements[key]=c;}
  foreach(var leaf in image.Leaves){string key=Key(leaf.Type,leaf.Name,leaf.Lang);Change c;if(replacements.TryGetValue(key,out c)){leaf.Data=c.Data;replacements.Remove(key);}}
  foreach (var addition in replacements.Values) {
   if (!addition.AddIfMissing || IdKey(addition.Type)!="n:3" || addition.Name is string ||
       !changes.Any(group=>GroupReferencesIcon(group,addition)))
    throw new IOException("Ein Ressourcenbezeichner passt nicht zur Zieldatei: "+Key(addition.Type,addition.Name,addition.Lang));
   image.Leaves.Add(new Leaf{Type=addition.Type,Name=addition.Name,Lang=addition.Lang,Data=addition.Data});
  }
  byte[] resource=Build(image.Leaves,section.Rva);int raw=Align(resource.Length,image.FileAlign);var output=new byte[checked(section.Position+raw)];Buffer.BlockCopy(image.Bytes,0,output,0,section.Position);Buffer.BlockCopy(resource,0,output,section.Position,resource.Length);
  W32(output,section.Header+8,resource.Length);W32(output,section.Header+16,raw);W32(output,image.Dirs+16,section.Rva);W32(output,image.Dirs+20,resource.Length);W32(output,image.Opt+56,Align(section.Rva+resource.Length,image.SectionAlign));W32(output,image.Opt+8,image.Sections.Where(s=>s!=section).Sum(s=>s.Size)+raw);W32(output,image.Opt+64,0);
  ulong sum=0;for(int i=0;i<output.Length;i+=2){sum+=BitConverter.ToUInt16(output,i);sum=(sum&65535)+(sum>>16);}sum=(sum&65535)+(sum>>16);W32(output,image.Opt+64,(uint)(sum+(ulong)output.Length));
  var verify=new Image(output);if(verify.Leaves.Count!=image.Leaves.Count)throw new IOException("Ressourcenanzahl stimmt nicht.");var expected=image.Leaves.ToDictionary(l=>Key(l.Type,l.Name,l.Lang));foreach(var leaf in verify.Leaves){Leaf old;if(!expected.TryGetValue(Key(leaf.Type,leaf.Name,leaf.Lang),out old)||!old.Data.SequenceEqual(leaf.Data)||old.Codepage!=leaf.Codepage)throw new IOException("Ressourcenprüfung fehlgeschlagen.");}
  File.WriteAllBytes(file,output);
 }
 static bool GroupReferencesIcon(Change group,Change icon) {
  if(IdKey(group.Type)!="n:14" || group.Lang!=icon.Lang || group.Data.Length<6 || U16(group.Data,2)!=1)return false;
  int count=U16(group.Data,4);
  if(group.Data.Length!=6+14*count)return false;
  for(int i=0;i<count;i++){
   int entry=6+14*i;
   if(U16(group.Data,entry+12)==Convert.ToInt32(icon.Name) && I32(group.Data,entry+8)==icon.Data.Length)return true;
  }
  return false;
 }
 public static string NonImageDigest(string file){var image=new Image(File.ReadAllBytes(file));using(var sha=SHA256.Create())using(var stream=new MemoryStream()){foreach(var l in image.Leaves.Where(v=>!new[]{"n:2","n:3","n:14","s:IMAGE","s:PNG"}.Contains(IdKey(v.Type))).OrderBy(v=>Key(v.Type,v.Name,v.Lang),StringComparer.Ordinal)){var key=Encoding.UTF8.GetBytes(Key(l.Type,l.Name,l.Lang));stream.Write(key,0,key.Length);stream.Write(l.Data,0,l.Data.Length);}return BitConverter.ToString(sha.ComputeHash(stream.ToArray())).Replace("-","");}}
}
