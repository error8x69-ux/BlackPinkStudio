// ==WindhawkMod==
// @id              blackpinkstudio-explorer-pink-scrollbars
// @name Explorer Pink Scrollbars
// @description Pink native scrollbar thumbs on black tracks in Explorer.
// @version 1.2
// @author Local customization
// @include explorer.exe
// @include Taskmgr.exe
// @architecture x86-64
// @compilerOptions -lgdi32 -luser32 -luxtheme -lmsimg32
// ==/WindhawkMod==
#include <windows.h>
#include <uxtheme.h>
#include <vssym32.h>
#include <cwchar>
#include <algorithm>
static HBRUSH pinkBrush;
using ThemeClassFn=HRESULT(WINAPI*)(HTHEME,LPWSTR,int);
static ThemeClassFn themeClass;
static decltype(&DrawThemeBackground) originalDraw;
static decltype(&DrawThemeBackgroundEx) originalDrawEx;
static void OpaqueRect(HDC dc,const RECT* rect,DWORD color){
    if(rect->right<=rect->left || rect->bottom<=rect->top)return;
    BITMAPINFO info{};info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth=1;info.bmiHeader.biHeight=-1;info.bmiHeader.biPlanes=1;
    info.bmiHeader.biBitCount=32;info.bmiHeader.biCompression=BI_RGB;
    void* bits=nullptr;HBITMAP bitmap=CreateDIBSection(dc,&info,DIB_RGB_COLORS,&bits,nullptr,0);
    HDC source=CreateCompatibleDC(dc);
    if(bitmap && source){
        *(DWORD*)bits=color;HGDIOBJ old=SelectObject(source,bitmap);
        BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
        AlphaBlend(dc,rect->left,rect->top,rect->right-rect->left,rect->bottom-rect->top,source,0,0,1,1,blend);
        SelectObject(source,old);
    }
    if(source)DeleteDC(source);if(bitmap)DeleteObject(bitmap);
}
static bool Paint(HTHEME theme,HDC dc,int part,int state,const RECT* rect,const RECT* clip){
    wchar_t name[256]{};
    if(!themeClass || FAILED(themeClass(theme,name,256)) || !wcsstr(name,L"ScrollBar") || !rect)return false;
    // Grippers are painted on top of the thumb. Do not erase the pink thumb
    // with the black track background during this second drawing pass.
    if(part==SBP_GRIPPERHORZ || part==SBP_GRIPPERVERT)return true;
    if(part!=SBP_THUMBBTNHORZ && part!=SBP_THUMBBTNVERT && part!=SBP_ARROWBTN &&
       part!=SBP_LOWERTRACKHORZ && part!=SBP_UPPERTRACKHORZ &&
       part!=SBP_LOWERTRACKVERT && part!=SBP_UPPERTRACKVERT && part!=SBP_SIZEBOX)return false;
    int saved=SaveDC(dc);
    if(clip)IntersectClipRect(dc,clip->left,clip->top,clip->right,clip->bottom);
    OpaqueRect(dc,rect,0xFF000000);
    if(part==SBP_THUMBBTNHORZ || part==SBP_THUMBBTNVERT){
        RECT thumb=*rect;
        if(part==SBP_THUMBBTNVERT){thumb.left+=2;thumb.right-=2;}
        else {thumb.top+=2;thumb.bottom-=2;}
        OpaqueRect(dc,&thumb,0xFFFF0046);
    }else if(part==SBP_ARROWBTN){
        int cx=(rect->left+rect->right)/2,cy=(rect->top+rect->bottom)/2;
        int radius=std::max(2L,std::min(rect->right-rect->left,rect->bottom-rect->top)/5);
        POINT points[3];
        int direction=(state-1)/4;
        if(direction==0){points[0]={cx,cy-radius};points[1]={cx-radius,cy+radius};points[2]={cx+radius,cy+radius};}
        else if(direction==1){points[0]={cx,cy+radius};points[1]={cx-radius,cy-radius};points[2]={cx+radius,cy-radius};}
        else if(direction==2){points[0]={cx-radius,cy};points[1]={cx+radius,cy-radius};points[2]={cx+radius,cy+radius};}
        else {points[0]={cx+radius,cy};points[1]={cx-radius,cy-radius};points[2]={cx-radius,cy+radius};}
        SelectObject(dc,pinkBrush);SelectObject(dc,GetStockObject(NULL_PEN));Polygon(dc,points,3);
    }
    RestoreDC(dc,saved);return true;
}
static HRESULT WINAPI Draw(HTHEME theme,HDC dc,int part,int state,const RECT* rect,const RECT* clip){
    return Paint(theme,dc,part,state,rect,clip)?S_OK:originalDraw(theme,dc,part,state,rect,clip);
}
static HRESULT WINAPI DrawEx(HTHEME theme,HDC dc,int part,int state,const RECT* rect,const DTBGOPTS* options){
    const RECT* clip=options && (options->dwFlags&DTBG_CLIPRECT)?&options->rcClip:nullptr;
    return Paint(theme,dc,part,state,rect,clip)?S_OK:originalDrawEx(theme,dc,part,state,rect,options);
}
BOOL Wh_ModInit(){
    HMODULE theme=LoadLibraryW(L"uxtheme.dll");
    themeClass=(ThemeClassFn)GetProcAddress(theme,MAKEINTRESOURCEA(74));
    if(!themeClass)return FALSE;
    pinkBrush=CreateSolidBrush(RGB(255,0,70));
    Wh_SetFunctionHook((void*)GetProcAddress(theme,"DrawThemeBackground"),(void*)Draw,(void**)&originalDraw);
    Wh_SetFunctionHook((void*)GetProcAddress(theme,"DrawThemeBackgroundEx"),(void*)DrawEx,(void**)&originalDrawEx);
    return TRUE;
}
void Wh_ModUninit(){if(pinkBrush)DeleteObject(pinkBrush);}
