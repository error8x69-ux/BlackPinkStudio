using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Collections.Generic;
public static class WindowsSearchScope {
 [ComImport,Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF69"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface Manager {
  void M0();void M1();void M2();void M3();void M4();void M5();void M6();
  void GetCatalog([MarshalAs(UnmanagedType.LPWStr)]string name,out Catalog catalog);
 }
 [ComImport,Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF50"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface Catalog {
  void M0();void M1();void M2();void M3();void M4();void M5();
  void ReindexMatchingURLs([MarshalAs(UnmanagedType.LPWStr)]string pattern);
  void M7();void M8();void M9();void M10();void M11();void M12();void M13();void M14();void M15();void M16();void M17();void M18();void M19();void M20();void M21();void M22();void M23();void M24();
  void GetCrawlScopeManager(out Scope scope);
 }
 [ComImport,Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF55"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface Scope {
  void M0();void M1();void M2();void M3();void M4();
  void AddUserScopeRule([MarshalAs(UnmanagedType.LPWStr)]string url,[MarshalAs(UnmanagedType.Bool)]bool include,[MarshalAs(UnmanagedType.Bool)]bool overrideChildren,uint followFlags);
  void RemoveScopeRule([MarshalAs(UnmanagedType.LPWStr)]string url);
  void EnumerateScopeRules(out Rules rules);void M8();void M9();
  void IncludedInCrawlScope([MarshalAs(UnmanagedType.LPWStr)]string url,[MarshalAs(UnmanagedType.Bool)]out bool included);
  void M11();void M12();void SaveAll();
 }
 [ComImport,Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF53"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface Rule {
  void GetPattern([MarshalAs(UnmanagedType.LPWStr)]out string pattern);
  void GetIncluded([MarshalAs(UnmanagedType.Bool)]out bool value);
  void GetDefault([MarshalAs(UnmanagedType.Bool)]out bool value);
  void GetFlags(out uint value);
 }
 [ComImport,Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF54"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface Rules {
  [PreserveSig]int Next(uint count,out Rule value,out uint fetched);
 }
 public sealed class RuleBackup {public string Pattern;public bool Included;public uint Flags;}
 static string Normalize(string url){if(url.StartsWith("file:",StringComparison.OrdinalIgnoreCase))url=url.Substring(5);return url.Replace('\\','/').TrimStart('/');}
 public static RuleBackup[] Snapshot(string folder){
  var manager=(Manager)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("7D096C5F-AC08-4F1F-BEB7-5C22C517CE39")));Catalog catalog=null;Scope scope=null;Rules rules=null;var saved=new List<RuleBackup>();
  try{manager.GetCatalog("SystemIndex",out catalog);catalog.GetCrawlScopeManager(out scope);scope.EnumerateScopeRules(out rules);Rule rule;uint fetched;string root=Normalize(Url(folder));while(rules.Next(1,out rule,out fetched)==0&&fetched==1){try{string pattern;bool included,isDefault;uint flags;rule.GetPattern(out pattern);rule.GetIncluded(out included);rule.GetDefault(out isDefault);rule.GetFlags(out flags);if(!isDefault&&Normalize(pattern).StartsWith(root,StringComparison.OrdinalIgnoreCase))saved.Add(new RuleBackup{Pattern=pattern,Included=included,Flags=flags});}finally{Marshal.ReleaseComObject(rule);}}return saved.ToArray();}finally{if(rules!=null)Marshal.ReleaseComObject(rules);if(scope!=null)Marshal.ReleaseComObject(scope);if(catalog!=null)Marshal.ReleaseComObject(catalog);Marshal.ReleaseComObject(manager);}
 }
 public static void Restore(string folder,RuleBackup[] saved){
  var manager=(Manager)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("7D096C5F-AC08-4F1F-BEB7-5C22C517CE39")));Catalog catalog=null;Scope scope=null;
  try{manager.GetCatalog("SystemIndex",out catalog);catalog.GetCrawlScopeManager(out scope);scope.RemoveScopeRule(Url(folder)+"*");foreach(var r in saved)scope.AddUserScopeRule(r.Pattern,r.Included,false,r.Flags);scope.SaveAll();catalog.ReindexMatchingURLs(Url(folder)+"*");}finally{if(scope!=null)Marshal.ReleaseComObject(scope);if(catalog!=null)Marshal.ReleaseComObject(catalog);Marshal.ReleaseComObject(manager);}
 }
 static string Url(string path){return "file:///"+Path.GetFullPath(path).TrimEnd('\\')+"\\";}
 public static string Configure(string folder,bool exclude,bool apply){
  var manager=(Manager)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("7D096C5F-AC08-4F1F-BEB7-5C22C517CE39")));
  Catalog catalog=null;Scope scope=null;
  try{manager.GetCatalog("SystemIndex",out catalog);catalog.GetCrawlScopeManager(out scope);string url=Url(folder);bool before;scope.IncludedInCrawlScope(url,out before);
   if(apply){if(exclude)scope.AddUserScopeRule(url+"*",false,true,0);else scope.RemoveScopeRule(url+"*");scope.SaveAll();catalog.ReindexMatchingURLs(url+"*");}
   bool after;scope.IncludedInCrawlScope(url+"scope-check.tmp",out after);
   return "{\"includedBefore\":"+before.ToString().ToLowerInvariant()+",\"includedAfter\":"+after.ToString().ToLowerInvariant()+",\"changed\":"+apply.ToString().ToLowerInvariant()+"}";
  }finally{if(scope!=null)Marshal.ReleaseComObject(scope);if(catalog!=null)Marshal.ReleaseComObject(catalog);Marshal.ReleaseComObject(manager);}
 }
}
