using System;
using System.Windows.Forms;
using System.Diagnostics;
using System.Linq;
using System.IO;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
class PinkWindowChrome {
 delegate bool Visitor(IntPtr w,IntPtr p);
 [DllImport("user32.dll")]static extern bool EnumWindows(Visitor f,IntPtr p);
 [DllImport("user32.dll")]static extern bool IsWindowVisible(IntPtr w);
 [DllImport("user32.dll")]static extern bool IsIconic(IntPtr w);
 [DllImport("user32.dll")]static extern int GetWindowLongW(IntPtr w,int n);
 [DllImport("user32.dll")]static extern int GetWindowThreadProcessId(IntPtr w,out int pid);
 [DllImport("user32.dll")]static extern int GetClassNameW(IntPtr w,StringBuilder b,int n);
 [DllImport("user32.dll")]static extern bool SetPropW(IntPtr w,[MarshalAs(UnmanagedType.LPWStr)]string key,IntPtr v);
 [DllImport("user32.dll")]static extern IntPtr GetPropW(IntPtr w,[MarshalAs(UnmanagedType.LPWStr)]string key);
 [DllImport("user32.dll")]static extern IntPtr RemovePropW(IntPtr w,[MarshalAs(UnmanagedType.LPWStr)]string key);
 [DllImport("dwmapi.dll")]static extern int DwmGetWindowAttribute(IntPtr w,int attr,out int value,int size);
 [DllImport("dwmapi.dll")]static extern int DwmSetWindowAttribute(IntPtr w,int attr,ref int value,int size);
 [StructLayout(LayoutKind.Sequential)]struct Rect { public int Left,Top,Right,Bottom; }
 [StructLayout(LayoutKind.Sequential)]struct MonitorInfo { public int Size; public Rect Monitor,Work; public int Flags; }
 [DllImport("user32.dll")]static extern bool SetProcessDpiAwarenessContext(IntPtr context);
 [DllImport("user32.dll")]static extern bool IsZoomed(IntPtr w);
 [DllImport("user32.dll")]static extern bool GetWindowRect(IntPtr w,out Rect rect);
 [DllImport("user32.dll")]static extern IntPtr MonitorFromWindow(IntPtr w,int flags);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern bool GetMonitorInfo(IntPtr monitor,ref MonitorInfo info);
 const int Border=34, Caption=35, CaptionText=36, Pink=0x4600ff, NoBorder=-2, Unreadable=unchecked((int)0x80070057);
 const string borderKey="PinkWindowChrome.Border", key="PinkWindowChrome.Caption", textKey="PinkWindowChrome.Text";
 static readonly Dictionary<IntPtr,int> appliedBorders=new Dictionary<IntPtr,int>();
 static readonly HashSet<string> skippedApps=new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
  "dwm","sndvol","shellexperiencehost","shellhost","startmenuexperiencehost","searchhost","textinputhost","lockapp","dimoverlay"
 };
 static bool CanHavePinkBorder(IntPtr w){
  if(IsZoomed(w))return false;
  Rect rect;
  var info=new MonitorInfo{Size=Marshal.SizeOf(typeof(MonitorInfo))};
  if(!GetWindowRect(w,out rect)||!GetMonitorInfo(MonitorFromWindow(w,2),ref info))return false;
  var screen=info.Monitor;
  if(rect.Left<=screen.Left+2&&rect.Right>=screen.Right-2&&rect.Top<=screen.Top+2&&rect.Bottom>=screen.Bottom-2)return false;
  return rect.Top>info.Work.Top+2||rect.Bottom<info.Work.Bottom-2;
 }
 static string dir=AppDomain.CurrentDomain.BaseDirectory;
 static int session=Process.GetCurrentProcess().SessionId;
 static bool test;
 static string FileOf(string name){return Path.Combine(dir,(test?"test-":"")+name);}
 static int Service(string name){foreach(var p in Process.GetProcessesByName(name))using(p){try{if(p.SessionId==session)return p.Id;}catch{}}return 0;}
 static string Name(int pid){try{using(var p=Process.GetProcessById(pid))return p.ProcessName;}catch{return "";}}
 static void Log(string msg){File.AppendAllText(FileOf("status.log"),DateTime.Now.ToString("s")+" "+msg+Environment.NewLine);}
 static void Restore(IntPtr w){RestoreAttr(w,CaptionText,textKey,Pink);RestoreAttr(w,Caption,key,0);RestoreAttr(w,Border,borderKey,Pink);}
 static void RestoreAttr(IntPtr w,int attr,string key,int color){
  long v=GetPropW(w,key).ToInt64();if(v==0)return;
  int before=unchecked((int)(v-1)),current;
  int hr=DwmGetWindowAttribute(w,attr,out current,4);
  if(hr==Unreadable||hr==0 && (current==color||attr==Border&&current==NoBorder)){
   if(DwmSetWindowAttribute(w,attr,ref before,4)!=0)return;
  }
  RemovePropW(w,key);
 }
 static void Reset(){EnumWindows(delegate(IntPtr w,IntPtr unused){Restore(w);return true;},IntPtr.Zero);}
 static int count;
 static bool Paint(IntPtr w,IntPtr unused){
  if(!IsWindowVisible(w)||IsIconic(w))return true;
  if((GetWindowLongW(w,-16)&0xc00000)!=0xc00000||(GetWindowLongW(w,-20)&0x80800a8)!=0){
   if(GetPropW(w,borderKey)!=IntPtr.Zero)ApplyColor(w,Border,borderKey,NoBorder,"fullscreen");
   return true;
  }
  int pid,cloak;
  GetWindowThreadProcessId(w,out pid);
  if(DwmGetWindowAttribute(w,14,out cloak,4)!=0||cloak!=0)return true;
  var cls=new StringBuilder(128);
  GetClassNameW(w,cls,128);
  string className=cls.ToString();
  if(className=="Progman"||className=="WorkerW"||className.StartsWith("Shell_"))return true;
  string name=Name(pid);
  if(name==""||test&&!name.Equals("CheckCaption",StringComparison.OrdinalIgnoreCase)||skippedApps.Contains(name))return true;
  ApplyColor(w,Border,borderKey,CanHavePinkBorder(w)?Pink:NoBorder,name);
  ApplyColor(w,Caption,key,0,name);
  ApplyColor(w,CaptionText,textKey,Pink,name);
  return true;
 }
 static void ApplyColor(IntPtr w,int attr,string property,int color,string name){
  bool tracked=GetPropW(w,property)!=IntPtr.Zero;
  int old;
  int hr=DwmGetWindowAttribute(w,attr,out old,4);
  if(hr==0&&old==color)return;
  if(hr==Unreadable){
   int last;
   if(tracked&&(attr!=Border||appliedBorders.TryGetValue(w,out last)&&last==color))return;
   old=-1;
  }else if(hr!=0)return;
  if(!tracked&&!SetPropW(w,property,new IntPtr((long)(uint)old+1)))return;
  hr=DwmSetWindowAttribute(w,attr,ref color,4);
  if(hr!=0){
   if(!tracked)RemovePropW(w,property);
   return;
  }
  if(attr==Border)appliedBorders[w]=color;
  if(count++<40)Log(name+" attribute "+attr+" -> "+color.ToString("X8"));
 }
  static void Disable(string why){File.WriteAllText(FileOf("disabled"),why);Reset();Log(why);}
 static string GuardFailure(int initialDwm, int currentDwm, bool watchdogExited, bool disabled){
  if(disabled)return "disabled by request";
  if(watchdogExited)return "watchdog exited";
  if(initialDwm!=currentDwm)return "DWM process changed";
  return null;
 }
 static Process Launch(string args){return Process.Start(new ProcessStartInfo(Application.ExecutablePath,args+(test?" test":"")){UseShellExecute=false,CreateNoWindow=true});}
 [STAThread]static void Main(string[] args){
  if(args.Length==2&&args[0]=="autohide"){
   for(int attempts=0;attempts<90&&!BpsNative.HasTaskbar();attempts++)System.Threading.Thread.Sleep(500);
   if(BpsNative.HasTaskbar())BpsNative.SetAutoHide(args[1]=="on");
   return;
  }
  test=args.Contains("test");
  SetProcessDpiAwarenessContext(new IntPtr(-4));
  if(args.Contains("stop")){Disable("manual stop");return;}
  if(args.Contains("watch")){
   Process owner;
   try{owner=Process.GetProcessById(int.Parse(args[1]));}catch{Disable("owner missing");return;}
   while(!owner.WaitForExit(350)){
    if(File.Exists(FileOf("disabled")))break;
   }
   if(File.Exists(FileOf("running")))Disable("unexpected exit");
   Reset();return;
  }
  bool first;
  using(var guard=new System.Threading.Mutex(true,"Local\\PinkWindowChrome"+test,out first)){
   if(!first||File.Exists(FileOf("disabled")))return;
   if(File.Exists(FileOf("running"))){Disable("unclean shutdown");return;}
   int dwm=Service("dwm");if(dwm==0)return;
   File.WriteAllText(FileOf("running"),Process.GetCurrentProcess().Id.ToString());
   var watch=Launch("watch "+Process.GetCurrentProcess().Id);
   Log("started dwm="+dwm+" watch="+watch.Id);
   var timer=new Timer{Interval=300};int ticks=0;
   Action clean=delegate{timer.Stop();Reset();File.Delete(FileOf("running"));};
   Microsoft.Win32.SystemEvents.SessionEnding+=delegate{clean();Application.Exit();};
   timer.Tick+=delegate{
    try{
     // Explorer can restart independently. The next enumeration covers its new windows.
     int currentDwm=ticks++%4==0?Service("dwm"):dwm;
     string reason=GuardFailure(dwm,currentDwm,watch.HasExited,File.Exists(FileOf("disabled")));
     if(reason!=null){
      Disable(reason);Application.Exit();return;
     }
     foreach(var w in appliedBorders.Keys.ToArray())if(GetPropW(w,borderKey)==IntPtr.Zero)appliedBorders.Remove(w);
     EnumWindows(Paint,IntPtr.Zero);
    }catch{Disable("error");Application.Exit();}
   };
   timer.Start();Application.Run();clean();
  }
 }
}


