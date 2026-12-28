// ==WindhawkMod==
// @id              blackpinkstudio-mixer-pink
// @name BlackPink Classic Volume Mixer
// @description Black panels and RGB 255,0,70 controls in SndVol only
// @version 1.4
// @author Local customization
// @include SndVol.exe
// @architecture x86-64
// @compilerOptions -luser32 -lgdi32 -lcomctl32
// ==/WindhawkMod==
#include <windows.h>
#include <commctrl.h>
#include <windhawk_utils.h>
#include <atomic>
static std::atomic<bool> closing;
constexpr COLORREF pink=RGB(255,0,70);
static void tint(HWND w){
 RECT r;GetClientRect(w,&r);int x=r.right,y=r.bottom;
 if(x<=0||y<=0||x>4096||y>2048)return;
 HDC dc=GetDC(w);if(!dc)return;
 HDC mem=CreateCompatibleDC(dc);
 BITMAPINFO b{};b.bmiHeader={sizeof(BITMAPINFOHEADER),x,-y,1,32,BI_RGB};
 DWORD* p=nullptr;HBITMAP bm=CreateDIBSection(dc,&b,DIB_RGB_COLORS,(void**)&p,nullptr,0);
 if(bm&&mem){
 auto old=SelectObject(mem,bm);
 if(BitBlt(mem,0,0,x,y,dc,0,0,SRCCOPY)){
 GdiFlush();
 for(int i=0;i<x*y;i++){
 DWORD v=p[i];int a=std::max(int(v&255),std::max(int(v>>8&255),int(v>>16&255)));
 if((v&0xff00)==0 && (v&255)==((v>>16&255)*70/255))continue;
 p[i]=a<36?0:(a>=155?0xff0046:((a<<16)|(a*70/255)));
 }
 BitBlt(dc,0,0,x,y,mem,0,0,SRCCOPY);
 }
 SelectObject(mem,old);
 }
 if(bm)DeleteObject(bm);if(mem)DeleteDC(mem);ReleaseDC(w,dc);
}
static void caption(HWND w){
 if(IsIconic(w)||!GetPropW(w,L"BP_title"))return;
 RECT r;GetWindowRect(w,&r);POINT p{};ClientToScreen(w,&p);
 int x=p.x-r.left,y=p.y-r.top;
 if(y<12||x<0||y>120)return;
 HDC dc=GetWindowDC(w);if(!dc)return;
 RECT bar={x,2,r.right-r.left-x,y};FillRect(dc,&bar,(HBRUSH)GetStockObject(BLACK_BRUSH));
 SetBkMode(dc,TRANSPARENT);SetTextColor(dc,pink);
 HFONT old=(HFONT)SelectObject(dc,GetStockObject(DEFAULT_GUI_FONT));
 wchar_t title[512];GetWindowTextW(w,title,512);
 bar.left+=7;bar.right-=36;
 DrawTextW(dc,title,-1,&bar,DT_LEFT|DT_VCENTER|DT_SINGLELINE|DT_END_ELLIPSIS|DT_NOPREFIX);
 bar.left=bar.right;bar.right+=36;DrawTextW(dc,L"\x00d7",1,&bar,DT_CENTER|DT_VCENTER|DT_SINGLELINE);
 SelectObject(dc,old);ReleaseDC(w,dc);
}
static BOOL CALLBACK attach(HWND,LPARAM);
static BOOL CALLBACK repaint(HWND w,LPARAM){
 attach(w,0);InvalidateRect(w,nullptr,TRUE);return TRUE;
}
static LRESULT CALLBACK proc(HWND w,UINT m,WPARAM a,LPARAM b,DWORD_PTR kind){
  if(m==WM_TIMER&&a==(UINT_PTR)proc){
  KillTimer(w,a);
 LONG style=GetWindowLongW(w,GWL_STYLE);
 if(kind==2 && (style&WS_CAPTION)==WS_CAPTION && GetDlgItem(w,410) && !GetPropW(w,L"BP_title")){
 RECT r;GetWindowRect(w,&r);POINT pt{};ClientToScreen(w,&pt);
 int h=pt.y-r.top;
 if(h>12 && h<120 && SetPropW(w,L"BP_title",(HANDLE)(INT_PTR)h)){
 SetWindowLongW(w,GWL_STYLE,style&~WS_CAPTION);
 SetWindowPos(w,nullptr,0,0,0,0,SWP_FRAMECHANGED|SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE);
 }
 }
 EnumChildWindows(w,repaint,0);InvalidateRect(w,nullptr,TRUE);return 0;
 }
 if(m==WM_CTLCOLORSTATIC||m==WM_CTLCOLORBTN||m==WM_CTLCOLORDLG){
 SetTextColor((HDC)a,pink);SetBkColor((HDC)a,0);return (LRESULT)GetStockObject(BLACK_BRUSH);
 }
  int h=kind==2?(int)(INT_PTR)GetPropW(w,L"BP_title"):0;
 if(h && m==WM_NCCALCSIZE){
 RECT* r=(RECT*)b;int top=r->top;auto res=DefSubclassProc(w,m,a,b);r->top=top+h;return res;
 }
 if(h && m==WM_NCHITTEST){
 RECT r;GetWindowRect(w,&r);int x=(short)LOWORD(b),y=(short)HIWORD(b);
 if(y>=r.top+3 && y<r.top+h && x>=r.left && x<r.right)return x>=r.right-39?HTCLOSE:HTCAPTION;
 }
 if(h && m==WM_NCLBUTTONDOWN && a==HTCLOSE){PostMessage(w,WM_CLOSE,0,0);return 0;}
 LRESULT result=DefSubclassProc(w,m,a,b);
  if(kind==2 && (m==WM_NCPAINT||m==WM_NCACTIVATE||m==WM_SETTEXT||m==WM_PAINT))caption(w);
 if(m==WM_PAINT&&kind&&IsWindow(w))tint(w);
 if(m==WM_NCDESTROY)RemovePropW(w,L"BP_mixer_attached");
 return result;
}
static BOOL CALLBACK attach(HWND w,LPARAM){
 DWORD id=0;GetWindowThreadProcessId(w,&id);
 if(id!=GetCurrentProcessId()||closing||GetPropW(w,L"BP_mixer_attached"))return TRUE;
 wchar_t name[128]={};GetClassNameW(w,name,128);
 bool paint=!lstrcmpiW(name,TRACKBAR_CLASSW)||!lstrcmpiW(name,TOOLBARCLASSNAMEW)||!lstrcmpiW(name,L"Static")||!lstrcmpiW(name,L"Button");
 if(!paint && !(GetWindowLongW(w,GWL_STYLE)&WS_CHILD) && !(GetWindowLongW(w,GWL_STYLE)&WS_CAPTION))return TRUE;
 if(WindhawkUtils::SetWindowSubclassFromAnyThread(w,proc,!(GetWindowLongW(w,GWL_STYLE)&WS_CHILD)?2:paint)){
 SetPropW(w,L"BP_mixer_attached",(HANDLE)1);if(!(GetWindowLongW(w,GWL_STYLE)&WS_CHILD))SetTimer(w,(UINT_PTR)proc,300,nullptr);
 InvalidateRect(w,nullptr,TRUE);
 }
 return TRUE;
}
static BOOL CALLBACK visit(HWND w,LPARAM remove){
 DWORD id=0;GetWindowThreadProcessId(w,&id);if(id!=GetCurrentProcessId())return TRUE;
 if(remove){if(RemovePropW(w,L"BP_title")){SetWindowLongW(w,GWL_STYLE,GetWindowLongW(w,GWL_STYLE)|WS_CAPTION);SetWindowPos(w,nullptr,0,0,0,0,SWP_FRAMECHANGED|SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE);}KillTimer(w,(UINT_PTR)proc);RemovePropW(w,L"BP_mixer_attached");InvalidateRect(w,nullptr,TRUE);}
 else attach(w,0);
 if(!(GetWindowLongW(w,GWL_STYLE)&WS_CHILD))EnumChildWindows(w,visit,remove);
 return TRUE;
}
static decltype(&BeginPaint) beginOrig;
static HDC WINAPI begin(HWND w,LPPAINTSTRUCT ps){
 if(!closing && !GetPropW(w,L"BP_mixer_attached")){
 attach(w,0);
 attach(GetAncestor(w,GA_ROOT),0); HWND parent=GetParent(w);
 if(parent)attach(parent,0);
 }
 return beginOrig(w,ps);
}
static decltype(&EndPaint) endOrig;
static BOOL WINAPI endPaint(HWND w,const PAINTSTRUCT* ps){
 BOOL result=endOrig(w,ps);
 if(!closing && IsWindow(w)){
 if(GetAncestor(w,GA_ROOT)==w){tint(w);caption(w);}
 else if(GetDlgCtrlID(w)==410||GetDlgCtrlID(w)==411)tint(w);
 }
 return result;
}
BOOL Wh_ModInit(){return WindhawkUtils::SetFunctionHook(BeginPaint,begin,&beginOrig)&&WindhawkUtils::SetFunctionHook(EndPaint,endPaint,&endOrig);}
void Wh_ModAfterInit(){EnumWindows(visit,0);}
void Wh_ModBeforeUninit(){closing=true;WindhawkUtils::RemoveAllWindowSubclasses();EnumWindows(visit,1);}





