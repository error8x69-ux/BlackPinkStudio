// ==WindhawkMod==
// @id              blackpinkstudio-classic-menu-black-pink
// @name Classic Menu Black Pink
// @description Explorer classic menu surfaces: black backgrounds, dark pink selection, RGB 255,0,70 text. No theme or DWM modifications.
// @version 1.2
// @author Local customization
// @include explorer.exe
// @architecture x86-64
// @compilerOptions -luser32 -lgdi32 -luxtheme -lcomctl32 -lmsimg32
// ==/WindhawkMod==
#include <windows.h>
#include <commctrl.h>
#include <uxtheme.h>
#include <vsstyle.h>
#include <cwchar>
#include <atomic>
#include <windhawk_utils.h>
using ThemeClassFn=HRESULT(WINAPI*)(HTHEME,LPWSTR,int);
static ThemeClassFn themeClass;
static thread_local unsigned menuDepth=0;
static thread_local const DRAWITEMSTRUCT* drawingItem=nullptr;
static HBRUSH blackBrush, selectionBrush;
static std::atomic<bool> sawTheme{false},sawFill{false},sawTrack{false};
static decltype(&TrackPopupMenu) oldTrack;
static decltype(&TrackPopupMenuEx) oldTrackEx;
static decltype(&DrawThemeBackground) oldDraw;
static decltype(&DrawThemeBackgroundEx) oldDrawEx;
static decltype(&FillRect) oldFill;
static decltype(&DrawThemeText) oldText;
static decltype(&DrawThemeTextEx) oldTextEx;
static decltype(&DrawTextW) oldDrawText;
static thread_local bool renderingText=false;
static std::atomic<bool> sawText{false};

static bool PinkText(HDC dc,LPCWSTR text,int length,RECT* rect,UINT flags){
 if(renderingText || !text || !rect || (flags&(DT_CALCRECT|DT_MODIFYSTRING)))return false;
 int width=rect->right-rect->left,height=rect->bottom-rect->top;
 if(width<=0 || height<=0 || width>8192 || height>1024)return false;
 BITMAPINFO info{};info.bmiHeader={sizeof(BITMAPINFOHEADER),width,-height,1,32,BI_RGB};
 DWORD* bits=nullptr;
 HBITMAP bitmap=CreateDIBSection(dc,&info,DIB_RGB_COLORS,(void**)&bits,nullptr,0);
 HDC mask=CreateCompatibleDC(dc);
 if(!bitmap || !mask){if(mask)DeleteDC(mask);if(bitmap)DeleteObject(bitmap);return false;}
 HGDIOBJ previous=SelectObject(mask,bitmap);
 HGDIOBJ font=GetCurrentObject(dc,OBJ_FONT);if(font)SelectObject(mask,font);
 ZeroMemory(bits,(size_t)width*height*sizeof(DWORD));
 SetBkMode(mask,TRANSPARENT);SetBkColor(mask,RGB(0,0,0));SetTextColor(mask,RGB(255,255,255));
 RECT bounds{0,0,width,height};
 renderingText=true;
 oldDrawText(mask,text,length,&bounds,flags);
 renderingText=false;
 GdiFlush();
 unsigned maxAlpha=0;
 for(size_t i=0;i<(size_t)width*height;i++){
  unsigned alpha=(bits[i]>>16)&255;
  // Strengthen tiny antialiased menu glyphs while preserving smooth edges.
  alpha=(alpha*3+1)/2;if(alpha>255)alpha=255;
  if(alpha>maxAlpha)maxAlpha=alpha;
  bits[i]=(alpha<<24)|(alpha<<16)|((70*alpha+127)/255);
 }
 BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
 BOOL result=AlphaBlend(dc,rect->left,rect->top,width,height,mask,0,0,width,height,blend);
 SelectObject(mask,previous);DeleteDC(mask);DeleteObject(bitmap);
 if(result && !sawText.exchange(true)){
  Wh_SetIntValue(L"brightPinkTextRendered",1);
  Wh_SetIntValue(L"textMaxAlpha",maxAlpha);
  Wh_SetIntValue(L"textRGB",0xFF0046);
 }
 return result!=FALSE;
}
static bool MenuTheme(HTHEME h){wchar_t name[128]{};return SUCCEEDED(themeClass(h,name,128)) && _wcsicmp(name,L"Menu")==0;}
static HRESULT WINAPI Text(HTHEME h,HDC dc,int p,int s,LPCWSTR text,int len,DWORD flags,DWORD flags2,const RECT* r){
 if(menuDepth && !flags2 && r && (p==MENU_POPUPITEM || p==27) && MenuTheme(h)){
  RECT rect=*r;if(PinkText(dc,text,len,&rect,flags))return S_OK;
 }
 return oldText(h,dc,p,s,text,len,flags,flags2,r);
}
static HRESULT WINAPI TextEx(HTHEME h,HDC dc,int p,int s,LPCWSTR text,int len,DWORD flags,RECT* r,const DTTOPTS* options){
 if(menuDepth && (p==MENU_POPUPITEM || p==27) &&
    (!options || (options->dwSize==sizeof(*options) && !(options->dwFlags&DTT_CALCRECT))) &&
    MenuTheme(h) && PinkText(dc,text,len,r,flags))return S_OK;
 return oldTextEx(h,dc,p,s,text,len,flags,r,options);
}
static int WINAPI DrawTextHook(HDC dc,LPCWSTR text,int length,RECT* r,UINT flags){
 if(menuDepth && drawingItem && drawingItem->hDC==dc && PinkText(dc,text,length,r,flags))return r->bottom-r->top;
 return oldDrawText(dc,text,length,r,flags);
}

static LRESULT CALLBACK OwnerProc(HWND w,UINT m,WPARAM wp,LPARAM lp,UINT_PTR,DWORD_PTR){
 const DRAWITEMSTRUCT* previous=drawingItem;
 if(menuDepth && m==WM_DRAWITEM && lp){auto item=(const DRAWITEMSTRUCT*)lp;if(item->CtlType==ODT_MENU)drawingItem=item;}
 LRESULT result=DefSubclassProc(w,m,wp,lp);
 drawingItem=previous;return result;
}
struct MenuScope {
 HWND owner;bool subclassed;
 MenuScope(HWND w):owner(w),subclassed(false){
  if(menuDepth++==0 && owner)subclassed=SetWindowSubclass(owner,OwnerProc,(UINT_PTR)OwnerProc,0)!=FALSE;
  if(!sawTrack.exchange(true))Wh_SetIntValue(L"popupIntercepted",1);
 }
 ~MenuScope(){if(subclassed)RemoveWindowSubclass(owner,OwnerProc,(UINT_PTR)OwnerProc);--menuDepth;}
};
static BOOL WINAPI Track(HMENU m,UINT f,int x,int y,int r,HWND w,const RECT* rect){MenuScope scope(w);return oldTrack(m,f,x,y,r,w,rect);}
static BOOL WINAPI TrackEx(HMENU m,UINT f,int x,int y,HWND w,LPTPMPARAMS p){MenuScope scope(w);return oldTrackEx(m,f,x,y,w,p);}
static void PaintOpaque(HDC dc,const RECT* r,DWORD color){
 if(!r || r->right<=r->left || r->bottom<=r->top)return;
 BITMAPINFO info{};info.bmiHeader={sizeof(BITMAPINFOHEADER),1,-1,1,32,BI_RGB};
 void* bits=nullptr;HBITMAP bitmap=CreateDIBSection(dc,&info,DIB_RGB_COLORS,&bits,nullptr,0);
 HDC source=CreateCompatibleDC(dc);
 if(bitmap && source){
  *(DWORD*)bits=color;HGDIOBJ previous=SelectObject(source,bitmap);
  BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
  AlphaBlend(dc,r->left,r->top,r->right-r->left,r->bottom-r->top,source,0,0,1,1,blend);
  SelectObject(source,previous);
 }
 if(source)DeleteDC(source);if(bitmap)DeleteObject(bitmap);
}
static bool Paint(HTHEME h,HDC dc,int p,int s,const RECT* r,const RECT* clip){
 if(!menuDepth || !r)return false;
 wchar_t name[128]{};
 if(FAILED(themeClass(h,name,128)) || _wcsicmp(name,L"Menu")!=0)return false;
 DWORD color=0xFF000000;
 switch(p){
 case MENU_POPUPBACKGROUND:case MENU_POPUPBORDERS:case MENU_POPUPGUTTER:case MENU_POPUPCHECKBACKGROUND:break;
 case MENU_POPUPITEM:case 27:if(s==MPI_HOT || s==MPI_DISABLEDHOT)color=0xFF30000D;break;
 case 26:color=0xFF30000D;break;
 case MENU_POPUPSEPARATOR:break;
 default:return false;
 }
 if(!sawTheme.exchange(true))Wh_SetIntValue(L"menuSurfaceIntercepted",1);
 int saved=SaveDC(dc);
 if(clip)IntersectClipRect(dc,clip->left,clip->top,clip->right,clip->bottom);
 PaintOpaque(dc,r,color);
 if(p==MENU_POPUPSEPARATOR){RECT line=*r;line.top=(r->top+r->bottom)/2;line.bottom=line.top+1;PaintOpaque(dc,&line,0xFF500016);}
 if(saved)RestoreDC(dc,saved);return true;
}
static HRESULT WINAPI Draw(HTHEME h,HDC dc,int p,int s,const RECT* r,const RECT* c){return Paint(h,dc,p,s,r,c)?S_OK:oldDraw(h,dc,p,s,r,c);}
static HRESULT WINAPI DrawEx(HTHEME h,HDC dc,int p,int s,const RECT* r,const DTBGOPTS* o){
 if(o && (o->dwSize!=sizeof(*o) || (o->dwFlags&~DTBG_CLIPRECT)))return oldDrawEx(h,dc,p,s,r,o);
 const RECT* c=o && (o->dwFlags&DTBG_CLIPRECT)?&o->rcClip:nullptr;
 return Paint(h,dc,p,s,r,c)?S_OK:oldDrawEx(h,dc,p,s,r,o);
}
static int WINAPI Fill(HDC dc,const RECT* r,HBRUSH b){
 const auto* item=drawingItem;
 if(menuDepth && item && item->hDC==dc && r &&
    r->right-r->left>=item->rcItem.right-item->rcItem.left-4 &&
    r->bottom-r->top>=item->rcItem.bottom-item->rcItem.top-2){
  if(!sawFill.exchange(true))Wh_SetIntValue(L"ownerDrawFillIntercepted",1);
  PaintOpaque(dc,r,(item->itemState&ODS_SELECTED)?0xFF30000D:0xFF000000);
  return 1;
 }
 return oldFill(dc,r,b);
}
BOOL Wh_ModInit(){
 HMODULE ux=LoadLibraryW(L"uxtheme.dll");
 themeClass=(ThemeClassFn)GetProcAddress(ux,MAKEINTRESOURCEA(74));
 if(!themeClass)return FALSE;
 HTHEME probe=OpenThemeData(nullptr,L"Menu");wchar_t name[128]{};
 bool valid=probe && SUCCEEDED(themeClass(probe,name,128)) && _wcsicmp(name,L"Menu")==0;
 if(probe)CloseThemeData(probe);if(!valid)return FALSE;
 bool ok=WindhawkUtils::SetFunctionHook(TrackPopupMenu,Track,&oldTrack) &&
  WindhawkUtils::SetFunctionHook(TrackPopupMenuEx,TrackEx,&oldTrackEx) &&
  WindhawkUtils::SetFunctionHook(DrawThemeBackground,Draw,&oldDraw) &&
  WindhawkUtils::SetFunctionHook(DrawThemeBackgroundEx,DrawEx,&oldDrawEx) &&
  WindhawkUtils::SetFunctionHook(FillRect,Fill,&oldFill) &&
  WindhawkUtils::SetFunctionHook(DrawThemeText,Text,&oldText) &&
  WindhawkUtils::SetFunctionHook(DrawThemeTextEx,TextEx,&oldTextEx) &&
  WindhawkUtils::SetFunctionHook(DrawTextW,DrawTextHook,&oldDrawText);
 Wh_SetIntValue(L"initialized",ok);return ok;
}
