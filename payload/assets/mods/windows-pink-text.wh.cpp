// ==WindhawkMod==
// @id              blackpinkstudio-windows-pink-text
// @name Windows Pink Text
// @description Pink text for Explorer and Task Manager, with black Task Manager theme backgrounds.
// @version 1.2
// @author Local customization
// @include explorer.exe
// @include taskmgr.exe
// @architecture x86-64
// @compilerOptions -lgdi32 -luser32 -luxtheme -ldwmapi
// ==/WindhawkMod==

#include <windows.h>
#include <uxtheme.h>
#include <vssym32.h>
#include <dwmapi.h>
#include <cwchar>
#include <intrin.h>

static constexpr COLORREF kPink = RGB(255, 0, 70);
static bool g_taskManager = false;
static thread_local bool g_fileLabel = false;
static bool FileLabel(HDC dc,LPCWSTR text,int length,void* caller) {
    if(g_taskManager || !text)return false;
    if(length<0)length=(int)wcslen(text);
    bool matches=(length==5 && wcsncmp(text,L"Datei",5)==0) ||
           (length==6 && wcsncmp(text,L"&Datei",6)==0);
    if(matches)Wh_SetIntValue(L"fileLabelDrawn",1);
    return matches;
}
static decltype(&SetTextColor) SetTextColor_Original;
static decltype(&DrawTextW) DrawTextW_Original;
static decltype(&DrawTextExW) DrawTextExW_Original;
static decltype(&ExtTextOutW) ExtTextOutW_Original;
static decltype(&GetSysColor) GetSysColor_Original;
static decltype(&GetThemeColor) GetThemeColor_Original;
static decltype(&GetThemeSysColor) GetThemeSysColor_Original;
static decltype(&DrawThemeTextEx) DrawThemeTextEx_Original;
static decltype(&DwmSetWindowAttribute) DwmSetWindowAttribute_Original;

static COLORREF TextFor(HDC dc) {
    if(g_fileLabel)return RGB(0,0,0);
    COLORREF bg = GetBkColor(dc);
    // Keep dark lettering where a pink selection is actually painted behind it.
    if (GetBkMode(dc) == OPAQUE && GetRValue(bg) > 160 &&
        GetGValue(bg) < 70 && GetBValue(bg) > 30 && GetBValue(bg) < 190)
        return RGB(0, 0, 0);
    return kPink;
}
static COLORREF WINAPI SetTextColor_Hook(HDC dc, COLORREF) {
    return SetTextColor_Original(dc, TextFor(dc));
}
static int WINAPI DrawTextW_Hook(HDC dc, LPCWSTR text, int length, LPRECT rect, UINT format) {
    bool previousFileLabel=g_fileLabel;
    g_fileLabel=g_fileLabel || FileLabel(dc,text,length,__builtin_return_address(0));
    COLORREF previous = SetTextColor_Original(dc, TextFor(dc));
    int result = DrawTextW_Original(dc, text, length, rect, format);
    SetTextColor_Original(dc, previous);
    g_fileLabel=previousFileLabel;
    return result;
}
static int WINAPI DrawTextExW_Hook(HDC dc, LPWSTR text, int length, LPRECT rect, UINT format, LPDRAWTEXTPARAMS params) {
    bool previousFileLabel=g_fileLabel;
    g_fileLabel=g_fileLabel || FileLabel(dc,text,length,__builtin_return_address(0));
    COLORREF previous=SetTextColor_Original(dc,TextFor(dc));
    int result=DrawTextExW_Original(dc,text,length,rect,format,params);
    SetTextColor_Original(dc,previous);g_fileLabel=previousFileLabel;return result;
}
static BOOL WINAPI ExtTextOutW_Hook(HDC dc, int x, int y, UINT options,
                                    const RECT* rect, LPCWSTR text, UINT length,
                                    const INT* spacing) {
    bool previousFileLabel=g_fileLabel;
    if(!(options&ETO_GLYPH_INDEX))g_fileLabel=g_fileLabel || FileLabel(dc,text,(int)length,__builtin_return_address(0));
    COLORREF previous = SetTextColor_Original(dc, TextFor(dc));
    BOOL result = ExtTextOutW_Original(dc, x, y, options, rect, text, length, spacing);
    SetTextColor_Original(dc, previous);
    g_fileLabel=previousFileLabel;
    return result;
}
static bool TextColorIndex(int index) {
    return index == COLOR_WINDOWTEXT || index == COLOR_MENUTEXT ||
           index == COLOR_BTNTEXT || index == COLOR_CAPTIONTEXT ||
           index == COLOR_INACTIVECAPTIONTEXT || index == COLOR_INFOTEXT;
}
static bool BackgroundIndex(int index) {
    return index == COLOR_WINDOW || index == COLOR_BTNFACE ||
           index == COLOR_MENU || index == COLOR_MENUBAR || index == COLOR_INFOBK;
}
static DWORD WINAPI GetSysColor_Hook(int index) {
    if (TextColorIndex(index)) return kPink;
    if (g_taskManager && BackgroundIndex(index)) return RGB(0, 0, 0);
    return GetSysColor_Original(index);
}
static HRESULT WINAPI GetThemeColor_Hook(HTHEME theme, int part, int state,
                                         int property, COLORREF* color) {
    HRESULT result = GetThemeColor_Original(theme, part, state, property, color);
    if (SUCCEEDED(result) && color) {
        if (property == TMT_TEXTCOLOR) *color = kPink;
        else if (g_taskManager && property == TMT_FILLCOLOR) *color = RGB(0, 0, 0);
    }
    return result;
}
static COLORREF WINAPI GetThemeSysColor_Hook(HTHEME theme, int index) {
    if (TextColorIndex(index)) return kPink;
    if (g_taskManager && BackgroundIndex(index)) return RGB(0, 0, 0);
    return GetThemeSysColor_Original(theme, index);
}
static HRESULT WINAPI DrawThemeTextEx_Hook(HTHEME theme, HDC dc, int part,
    int state, LPCWSTR text, int length, DWORD flags, LPRECT rect,
    const DTTOPTS* options) {
    bool previousFileLabel=g_fileLabel;
    g_fileLabel=g_fileLabel || FileLabel(dc,text,length,__builtin_return_address(0));
    DTTOPTS custom{};
    if (options && options->dwSize == sizeof(custom)) custom = *options;
    custom.dwSize = sizeof(custom);
    custom.dwFlags |= DTT_TEXTCOLOR;
    custom.crText = TextFor(dc);
    HRESULT result=DrawThemeTextEx_Original(theme, dc, part, state, text, length, flags, rect, &custom);
    g_fileLabel=previousFileLabel;
    return result;
}
static HRESULT WINAPI DwmSetWindowAttribute_Hook(HWND window, DWORD attribute,
                                                LPCVOID value, DWORD size) {
    if (g_taskManager && attribute == 38) {
        int none = 1;
        return DwmSetWindowAttribute_Original(window, attribute, &none, sizeof(none));
    }
    if (attribute == 36) return DwmSetWindowAttribute_Original(window, attribute, &kPink, sizeof(kPink));
    if (g_taskManager && attribute == 35) {
        COLORREF black = RGB(0, 0, 0);
        return DwmSetWindowAttribute_Original(window, attribute, &black, sizeof(black));
    }
    return DwmSetWindowAttribute_Original(window, attribute, value, size);
}
static void Hook(HMODULE module, const char* name, void* hook, void** original) {
    if (module) {
        void* address = reinterpret_cast<void*>(GetProcAddress(module, name));
        if (address) Wh_SetFunctionHook(address, hook, original);
    }
}
BOOL Wh_ModInit() {
    wchar_t file[MAX_PATH]{};
    GetModuleFileNameW(nullptr, file, MAX_PATH);
    const wchar_t* name = wcsrchr(file, L'\\');
    g_taskManager = _wcsicmp(name ? name + 1 : file, L"taskmgr.exe") == 0;
    HMODULE gdi = LoadLibraryW(L"gdi32.dll");
    HMODULE user = LoadLibraryW(L"user32.dll");
    HMODULE theme = LoadLibraryW(L"uxtheme.dll");
    HMODULE dwm = LoadLibraryW(L"dwmapi.dll");
    Hook(gdi,"SetTextColor",(void*)SetTextColor_Hook,(void**)&SetTextColor_Original);
    Hook(user,"DrawTextW",(void*)DrawTextW_Hook,(void**)&DrawTextW_Original);
    Hook(user,"DrawTextExW",(void*)DrawTextExW_Hook,(void**)&DrawTextExW_Original);
    Hook(gdi,"ExtTextOutW",(void*)ExtTextOutW_Hook,(void**)&ExtTextOutW_Original);
    Hook(user,"GetSysColor",(void*)GetSysColor_Hook,(void**)&GetSysColor_Original);
    Hook(theme,"GetThemeColor",(void*)GetThemeColor_Hook,(void**)&GetThemeColor_Original);
    Hook(theme,"GetThemeSysColor",(void*)GetThemeSysColor_Hook,(void**)&GetThemeSysColor_Original);
    Hook(theme,"DrawThemeTextEx",(void*)DrawThemeTextEx_Hook,(void**)&DrawThemeTextEx_Original);
    Hook(dwm,"DwmSetWindowAttribute",(void*)DwmSetWindowAttribute_Hook,(void**)&DwmSetWindowAttribute_Original);
    return TRUE;
}
void Wh_ModAfterInit(){
    if(!g_taskManager)EnumWindows([](HWND window,LPARAM)->BOOL{
        DWORD pid=0;GetWindowThreadProcessId(window,&pid);
        wchar_t name[64]{};GetClassNameW(window,name,64);
        if(pid==GetCurrentProcessId() && _wcsicmp(name,L"CabinetWClass")==0)
            RedrawWindow(window,nullptr,nullptr,RDW_INVALIDATE|RDW_FRAME|RDW_ALLCHILDREN);
        return TRUE;
    },0);
}
