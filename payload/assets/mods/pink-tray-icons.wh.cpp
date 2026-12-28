// ==WindhawkMod==
// @id              blackpinkstudio-pink-tray-icons
// @name Pink Tray Icons
// @description Tint selected notification-area app icons RGB 255,0,70 while preserving changing icon shapes.
// @version 1.0
// @author Local customization
// @include Discord.exe
// @include ChatGPT.exe
// @include JDownloader2.exe
// @include Peace.exe
// @include steam.exe
// @include WOMicClient.exe
// @compilerOptions -lshell32 -lgdi32 -luser32
// ==/WindhawkMod==
#include <windows.h>
#include <shellapi.h>
#include <algorithm>
#include <atomic>
#include <cstddef>
#include <vector>

static std::atomic<bool> enabled{true};
static decltype(&Shell_NotifyIconW) NotifyW_Original;
static decltype(&Shell_NotifyIconA) NotifyA_Original;

static HICON PinkIcon(HICON source) {
    ICONINFO original{};
    if(!GetIconInfo(source,&original))return nullptr;
    BITMAP dimensions{};
    GetObjectW(original.hbmColor?original.hbmColor:original.hbmMask,sizeof(dimensions),&dimensions);
    int width=dimensions.bmWidth,height=original.hbmColor?dimensions.bmHeight:dimensions.bmHeight/2;
    if(original.hbmColor)DeleteObject(original.hbmColor);
    if(original.hbmMask)DeleteObject(original.hbmMask);
    if(width<=0||height<=0||width>1024||height>1024)return nullptr;
    BITMAPINFO info{};
    info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth=width;info.bmiHeader.biHeight=-height;
    info.bmiHeader.biPlanes=1;info.bmiHeader.biBitCount=32;
    void* memory=nullptr;
    HBITMAP bitmap=CreateDIBSection(nullptr,&info,DIB_RGB_COLORS,&memory,nullptr,0);
    if(!bitmap)return nullptr;
    ZeroMemory(memory,width*height*4);
    HDC dc=CreateCompatibleDC(nullptr);
    auto old=SelectObject(dc,bitmap);
    DrawIconEx(dc,0,0,source,width,height,0,nullptr,DI_NORMAL);
    auto bytes=static_cast<unsigned char*>(memory);
    for(int i=0;i<width*height;i++) {
        auto p=bytes+i*4;
        unsigned char alpha=std::max({p[0],p[1],p[2]});
        p[0]=static_cast<unsigned char>((alpha*70+127)/255);p[1]=0;p[2]=alpha;p[3]=alpha;
    }
    SelectObject(dc,old);DeleteDC(dc);
    std::vector<unsigned char> maskBits(((width+15)/16)*2*height,0);
    HBITMAP mask=CreateBitmap(width,height,1,1,maskBits.data());
    ICONINFO output{};output.fIcon=TRUE;output.hbmColor=bitmap;output.hbmMask=mask;
    HICON result=CreateIconIndirect(&output);
    DeleteObject(bitmap);DeleteObject(mask);
    return result;
}
template<class T,class Fn> static BOOL Notify(DWORD operation,T* data,Fn original) {
    if(!enabled || !data || data->cbSize<offsetof(T,hIcon)+sizeof(HICON) || !(data->uFlags&NIF_ICON) || !data->hIcon)
        return original(operation,data);
    HICON source=data->hIcon;
    HICON pink=PinkIcon(source);
    if(pink)data->hIcon=pink;
    BOOL result=original(operation,data);
    data->hIcon=source;
    if(pink)DestroyIcon(pink);
    return result;
}
static BOOL WINAPI NotifyW_Hook(DWORD operation,PNOTIFYICONDATAW data){return Notify(operation,data,NotifyW_Original);}
static BOOL WINAPI NotifyA_Hook(DWORD operation,PNOTIFYICONDATAA data){return Notify(operation,data,NotifyA_Original);}
static BOOL CALLBACK RefreshWindow(HWND window,LPARAM message){
    DWORD process=0;GetWindowThreadProcessId(window,&process);
    if(process==GetCurrentProcessId())SendNotifyMessageW(window,static_cast<UINT>(message),0,0);
    return TRUE;
}
static void RefreshOwnIcons(){
    UINT message=RegisterWindowMessageW(L"TaskbarCreated");
    EnumWindows(RefreshWindow,message);
}
BOOL Wh_ModInit(){
    return Wh_SetFunctionHook((void*)Shell_NotifyIconW,(void*)NotifyW_Hook,(void**)&NotifyW_Original) &&
           Wh_SetFunctionHook((void*)Shell_NotifyIconA,(void*)NotifyA_Hook,(void**)&NotifyA_Original);
}
void Wh_ModAfterInit(){RefreshOwnIcons();}
void Wh_ModUninit(){enabled=false;RefreshOwnIcons();}
