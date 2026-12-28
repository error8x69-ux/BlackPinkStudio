// ==WindhawkMod==
// @id              blackpinkstudio-steam-tray-pink
// @name Steam Tray Pink
// @description Keep the existing Steam notification-area icon pink via Explorer.
// @version 1.0
// @author Local customization
// @include explorer.exe
// @architecture x86-64
// @compilerOptions -lshell32 -luser32
// ==/WindhawkMod==
// ==WindhawkModSettings==
/*
- iconPath: @@ICONS@@\steam-pink.ico
  $name: Pink Steam icon
*/
// ==/WindhawkModSettings==
#include <windows.h>
#include <shellapi.h>
#include <tlhelp32.h>
#include <cwchar>

static HICON g_icon=nullptr;
static HANDLE g_timer=nullptr;
static HWND g_owner=nullptr;
static DWORD g_steamPid=0;
static DWORD FindSteam(){
    HANDLE snapshot=CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS,0);
    if(snapshot==INVALID_HANDLE_VALUE)return 0;
    PROCESSENTRY32W entry{};entry.dwSize=sizeof(entry);
    DWORD pid=0;
    if(Process32FirstW(snapshot,&entry))do{
        if(_wcsicmp(entry.szExeFile,L"steam.exe")==0){pid=entry.th32ProcessID;break;}
    }while(Process32NextW(snapshot,&entry));
    CloseHandle(snapshot);return pid;
}
static bool Update(HWND owner){
    NOTIFYICONDATAW data{};data.cbSize=sizeof(data);data.hWnd=owner;
    // Steam's existing notification icon is registered with UID 1.
    data.uID=1;data.uFlags=NIF_ICON;data.hIcon=g_icon;
    return Shell_NotifyIconW(NIM_MODIFY,&data)!=FALSE;
}
static BOOL CALLBACK FindOwner(HWND window,LPARAM){
    DWORD pid=0;GetWindowThreadProcessId(window,&pid);
    if(pid==g_steamPid && Update(window)){g_owner=window;return FALSE;}
    return TRUE;
}
static VOID CALLBACK Refresh(PVOID,BOOLEAN){
    if(!g_icon)return;
    DWORD pid=0;
    if(g_owner && GetWindowThreadProcessId(g_owner,&pid) && pid==g_steamPid && Update(g_owner))return;
    g_owner=nullptr;g_steamPid=FindSteam();
    if(!g_steamPid)return;
    EnumWindows(FindOwner,0);
    if(!g_owner){
        HWND messageWindow=nullptr;
        while((messageWindow=FindWindowExW(HWND_MESSAGE,messageWindow,nullptr,nullptr))){
            GetWindowThreadProcessId(messageWindow,&pid);
            if(pid==g_steamPid && Update(messageWindow)){g_owner=messageWindow;break;}
        }
    }
    if(g_owner)Wh_SetIntValue(L"steamIconUpdated",1);
}
BOOL Wh_ModInit(){
    auto file=Wh_GetStringSetting(L"iconPath");
    g_icon=(HICON)LoadImageW(nullptr,file,IMAGE_ICON,32,32,LR_LOADFROMFILE);
    Wh_FreeStringSetting(file);
    return g_icon!=nullptr;
}
void Wh_ModAfterInit(){CreateTimerQueueTimer(&g_timer,nullptr,Refresh,nullptr,0,3000,WT_EXECUTEDEFAULT);}
void Wh_ModUninit(){
    if(g_timer)DeleteTimerQueueTimer(nullptr,g_timer,INVALID_HANDLE_VALUE);
    if(g_owner)SendNotifyMessageW(g_owner,RegisterWindowMessageW(L"TaskbarCreated"),0,0);
    if(g_icon)DestroyIcon(g_icon);
}
