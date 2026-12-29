using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;

public static class BpsNative {
 public static int Dword(long value){if(value<Int32.MinValue || value>UInt32.MaxValue)throw new ArgumentOutOfRangeException("value");return unchecked((int)value);}
 [StructLayout(LayoutKind.Sequential)] struct Luid {public uint Low;public int High;}
 [StructLayout(LayoutKind.Sequential)] struct TokenPrivileges {public uint Count;public Luid Id;public uint Attributes;}
 [DllImport("advapi32",SetLastError=true)] static extern bool OpenProcessToken(IntPtr h,uint access,out IntPtr token);
 [DllImport("advapi32",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool LookupPrivilegeValue(string system,string name,out Luid id);
 [DllImport("advapi32",SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr token,bool disable,ref TokenPrivileges state,uint length,IntPtr old,IntPtr returned);
 [DllImport("kernel32")] static extern IntPtr GetCurrentProcess();
 [DllImport("kernel32")] static extern bool CloseHandle(IntPtr h);
 public static void EnablePrivilege(string name) {IntPtr t;if(!OpenProcessToken(GetCurrentProcess(),40,out t))throw new Exception("Token: "+Marshal.GetLastWin32Error());try{Luid id;if(!LookupPrivilegeValue(null,name,out id))throw new Exception("Privilege lookup");var p=new TokenPrivileges{Count=1,Id=id,Attributes=2};if(!AdjustTokenPrivileges(t,false,ref p,0,IntPtr.Zero,IntPtr.Zero)||Marshal.GetLastWin32Error()!=0)throw new Exception("Privilege unavailable: "+name);}finally{CloseHandle(t);}}
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr BeginUpdateResource(string path,bool delete);
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool UpdateResource(IntPtr h,IntPtr type,IntPtr name,ushort lang,byte[] data,uint size);
 [DllImport("kernel32",SetLastError=true)] static extern bool EndUpdateResource(IntPtr h,bool discard);
 public static IntPtr ResourceId(object id) {int n;if(Int32.TryParse(Convert.ToString(id),out n)){if(n<0||n>65535)throw new ArgumentException("Resource ID");return new IntPtr(n);}return Marshal.StringToHGlobalUni(Convert.ToString(id));}
 public static void FreeResourceId(IntPtr p) {if(p.ToInt64()>65535)Marshal.FreeHGlobal(p);}
 public static void PatchResource(string path,object type,object name,ushort lang,byte[] data) {IntPtr t=ResourceId(type),n=ResourceId(name),h=BeginUpdateResource(path,false);try{if(h==IntPtr.Zero)throw new Exception("BeginUpdateResource: "+Marshal.GetLastWin32Error());if(!UpdateResource(h,t,n,lang,data,(uint)data.Length)){EndUpdateResource(h,true);h=IntPtr.Zero;throw new Exception("UpdateResource: "+Marshal.GetLastWin32Error());}if(!EndUpdateResource(h,false))throw new Exception("EndUpdateResource: "+Marshal.GetLastWin32Error());h=IntPtr.Zero;}finally{if(h!=IntPtr.Zero)EndUpdateResource(h,true);FreeResourceId(t);FreeResourceId(n);}}
 public sealed class ResourceBatch : IDisposable {
  IntPtr handle;
  public ResourceBatch(string path){handle=BeginUpdateResource(path,false);if(handle==IntPtr.Zero)throw new Exception("BeginUpdateResource: "+Marshal.GetLastWin32Error());}
  public void Add(object type,object name,ushort lang,byte[] data){var t=ResourceId(type);var n=ResourceId(name);try{if(!UpdateResource(handle,t,n,lang,data,(uint)data.Length))throw new Exception("UpdateResource: "+Marshal.GetLastWin32Error());}finally{FreeResourceId(t);FreeResourceId(n);}}
  public void Commit(){var h=handle;handle=IntPtr.Zero;if(!EndUpdateResource(h,false))throw new Exception("EndUpdateResource: "+Marshal.GetLastWin32Error());}
  public void Dispose(){if(handle!=IntPtr.Zero){EndUpdateResource(handle,true);handle=IntPtr.Zero;}}
 }
 [StructLayout(LayoutKind.Sequential)] struct Rect {public int Left,Top,Right,Bottom;}
 [StructLayout(LayoutKind.Sequential)] struct AppBarData {public uint Size;public IntPtr Hwnd;public uint CallbackMessage,Edge;public Rect Rect;public IntPtr Param;}
 [DllImport("shell32")] static extern UIntPtr SHAppBarMessage(uint message,ref AppBarData data);
 [DllImport("user32",CharSet=CharSet.Unicode)] static extern IntPtr FindWindow(string cls,string title);
 public static bool HasTaskbar(){return FindWindow("Shell_TrayWnd",null)!=IntPtr.Zero;}
 public static int GetAutoHide(){var d=new AppBarData();d.Size=(uint)Marshal.SizeOf(typeof(AppBarData));return (int)(SHAppBarMessage(4,ref d).ToUInt64()&1);}
 public static void SetAutoHide(bool enabled){var d=new AppBarData();d.Size=(uint)Marshal.SizeOf(typeof(AppBarData));d.Hwnd=FindWindow("Shell_TrayWnd",null);ulong state=SHAppBarMessage(4,ref d).ToUInt64();d.Param=new IntPtr((long)((state&~1UL)|(enabled?1UL:0UL)));SHAppBarMessage(10,ref d);}
 [DllImport("shell32")] public static extern void SHChangeNotify(uint ev,uint flags,IntPtr one,IntPtr two);
 [DllImport("user32",CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr w,uint m,IntPtr p,string s,uint flags,uint timeout,out IntPtr result);
 public static void Refresh(){SHChangeNotify(0x08000000,0,IntPtr.Zero,IntPtr.Zero);IntPtr result;SendMessageTimeout(new IntPtr(0xffff),0x1a,IntPtr.Zero,"ImmersiveColorSet",2,1500,out result);}
 [DllImport("uxtheme",CharSet=CharSet.Unicode)] static extern int GetCurrentThemeName(StringBuilder f,int count,IntPtr c,int ccount,IntPtr s,int scount);
 public static string CurrentStyle(){var s=new StringBuilder(2048);return GetCurrentThemeName(s,s.Capacity,IntPtr.Zero,0,IntPtr.Zero,0)>=0?s.ToString():"";}
 public static string CurrentSid(){return WindowsIdentity.GetCurrent().User.Value;}
 public static bool IsAdmin(){return new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator);}

 [StructLayout(LayoutKind.Sequential,Pack=4)] struct PropertyKey {public Guid Format;public uint Id;public PropertyKey(string g,uint id){Format=new Guid(g);Id=id;}}
 [StructLayout(LayoutKind.Explicit,Size=24)] struct PropVariant { [FieldOffset(0)]public ushort Type;[FieldOffset(8)]public IntPtr Pointer;}
 [ComImport,Guid("00021401-0000-0000-C000-000000000046")] class ShellLink {}
 [ComImport,InterfaceType(ComInterfaceType.InterfaceIsIUnknown),Guid("000214F9-0000-0000-C000-000000000046")]
 interface IShellLinkW {
  void GetPath([Out,MarshalAs(UnmanagedType.LPWStr)]StringBuilder file,int max,IntPtr data,uint flags);void GetIDList(out IntPtr p);void SetIDList(IntPtr p);void GetDescription([Out,MarshalAs(UnmanagedType.LPWStr)]StringBuilder s,int n);void SetDescription([MarshalAs(UnmanagedType.LPWStr)]string s);void GetWorkingDirectory([Out,MarshalAs(UnmanagedType.LPWStr)]StringBuilder s,int n);void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)]string s);void GetArguments([Out,MarshalAs(UnmanagedType.LPWStr)]StringBuilder s,int n);void SetArguments([MarshalAs(UnmanagedType.LPWStr)]string s);void GetHotkey(out short s);void SetHotkey(short s);void GetShowCmd(out int c);void SetShowCmd(int c);void GetIconLocation([Out,MarshalAs(UnmanagedType.LPWStr)]StringBuilder s,int n,out int i);void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)]string s,int i);void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)]string s,uint r);void Resolve(IntPtr w,uint flags);void SetPath([MarshalAs(UnmanagedType.LPWStr)]string s);
 }
 [ComImport,InterfaceType(ComInterfaceType.InterfaceIsIUnknown),Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
 interface IPropertyStore {void GetCount(out uint c);void GetAt(uint i,out PropertyKey k);void GetValue(ref PropertyKey k,out PropVariant v);void SetValue(ref PropertyKey k,ref PropVariant v);void Commit();}
 public static void CreateShortcut(string file,string target,string args,string icon,string appId){object obj=new ShellLink();try{var l=(IShellLinkW)obj;l.SetPath(target);l.SetArguments(args??"");l.SetIconLocation(icon,0);l.SetDescription("BlackPink Studio");l.SetShowCmd(1);if(!String.IsNullOrEmpty(appId)){var store=(IPropertyStore)obj;var key=new PropertyKey("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3",5);var value=new PropVariant{Type=31,Pointer=Marshal.StringToCoTaskMemUni(appId)};try{store.SetValue(ref key,ref value);store.Commit();}finally{Marshal.FreeCoTaskMem(value.Pointer);}}((System.Runtime.InteropServices.ComTypes.IPersistFile)obj).Save(file,true);}finally{Marshal.FinalReleaseComObject(obj);}}
 [DllImport("ole32")] static extern int PropVariantClear(ref PropVariant value);
 public static string ReadShortcutAppId(string file){object obj=new ShellLink();try{((System.Runtime.InteropServices.ComTypes.IPersistFile)obj).Load(file,0);var key=new PropertyKey("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3",5);PropVariant value;((IPropertyStore)obj).GetValue(ref key,out value);try{return value.Type==31?Marshal.PtrToStringUni(value.Pointer):"";}finally{PropVariantClear(ref value);}}finally{Marshal.FinalReleaseComObject(obj);}}
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr LoadLibraryEx(string path,IntPtr f,uint flags);
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr FindResourceEx(IntPtr m,IntPtr t,IntPtr n,ushort lang);
 [DllImport("kernel32")] static extern uint SizeofResource(IntPtr m,IntPtr r);
 [DllImport("kernel32")] static extern IntPtr LoadResource(IntPtr m,IntPtr r);
 [DllImport("kernel32")] static extern IntPtr LockResource(IntPtr r);
 [DllImport("kernel32")] static extern bool FreeLibrary(IntPtr m);
 public static byte[] ReadResource(string file,object type,object name,ushort lang){IntPtr m=LoadLibraryEx(file,IntPtr.Zero,34),t=ResourceId(type),n=ResourceId(name);try{if(m==IntPtr.Zero)throw new IOException("Resource module: "+Marshal.GetLastWin32Error());IntPtr r=FindResourceEx(m,t,n,lang);if(r==IntPtr.Zero)throw new IOException("Resource missing");byte[] b=new byte[SizeofResource(m,r)];Marshal.Copy(LockResource(LoadResource(m,r)),b,0,b.Length);return b;}finally{if(m!=IntPtr.Zero)FreeLibrary(m);FreeResourceId(t);FreeResourceId(n);}}
}
