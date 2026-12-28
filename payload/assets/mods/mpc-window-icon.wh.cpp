// ==WindhawkMod==
// @id              blackpinkstudio-mpc-window-icon
// @name            MPC-HC Pink Window Icon
// @description     Uses the pink MPC-HC icon for the running window and taskbar.
// @version         1.1
// @author          Local customization
// @include         mpc-hc64.exe
// @architecture    x86-64
// @compilerOptions -luser32 -lcomctl32
// ==/WindhawkMod==
// ==WindhawkModSettings==
/*
- iconPath: ''
  $name: Pink icon file
*/
// ==/WindhawkModSettings==

#include <windows.h>
#include <commctrl.h>
#include <windhawk_utils.h>
#include <atomic>
#include <string>

namespace {
constexpr wchar_t stateProperty[] = L"BlackPinkStudio.MpcWindowIcon";
HICON pinkSmall;
HICON pinkBig;
UINT refreshMessage;
std::atomic<bool> unloading;
decltype(&ShowWindow) showWindowOriginal;

struct IconState {
    HICON small;
    HICON big;
};

LRESULT CALLBACK WindowProcedure(HWND window, UINT message, WPARAM kind, LPARAM value, DWORD_PTR) {
    auto state = static_cast<IconState*>(GetPropW(window, stateProperty));
    if (message == refreshMessage) {
        if (kind == 1 && state) {
            RemovePropW(window, stateProperty);
            DefSubclassProc(window, WM_SETICON, ICON_SMALL, reinterpret_cast<LPARAM>(state->small));
            DefSubclassProc(window, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(state->big));
            delete state;
        } else if (kind == 0 && !state && !unloading) {
            state = new (std::nothrow) IconState{};
            if (state && SetPropW(window, stateProperty, state)) {
                state->small = reinterpret_cast<HICON>(DefSubclassProc(
                    window, WM_SETICON, ICON_SMALL, reinterpret_cast<LPARAM>(pinkSmall)));
                state->big = reinterpret_cast<HICON>(DefSubclassProc(
                    window, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(pinkBig)));
            } else {
                delete state;
            }
        }
        return 0;
    }
    if (state && message == WM_GETICON) {
        return reinterpret_cast<LRESULT>(kind == ICON_BIG ? pinkBig : pinkSmall);
    }
    if (state && message == WM_SETICON && (kind == ICON_SMALL || kind == ICON_BIG)) {
        HICON& original = kind == ICON_SMALL ? state->small : state->big;
        const HICON previous = original;
        original = reinterpret_cast<HICON>(value);
        return reinterpret_cast<LRESULT>(previous);
    }
    if (state && message == WM_NCDESTROY) {
        RemovePropW(window, stateProperty);
        delete state;
    }
    return DefSubclassProc(window, message, kind, value);
}

void Apply(HWND window) {
    if (unloading || GetPropW(window, stateProperty)) return;
    DWORD pid;
    GetWindowThreadProcessId(window, &pid);
    if (pid != GetCurrentProcessId()) return;
    wchar_t windowClass[128]{};
    GetClassNameW(window, windowClass, ARRAYSIZE(windowClass));
    if (lstrcmpiW(windowClass, L"MediaPlayerClassicW") != 0) return;
    if (WindhawkUtils::SetWindowSubclassFromAnyThread(window, WindowProcedure, 0)) {
        SendMessageW(window, refreshMessage, 0, 0);
    }
}

BOOL WINAPI ShowWindowHook(HWND window, int command) {
    if (command != SW_HIDE) Apply(window);
    return showWindowOriginal(window, command);
}
}

BOOL Wh_ModInit() {
    PCWSTR configured = Wh_GetStringSetting(L"iconPath");
    const std::wstring path = configured;
    Wh_FreeStringSetting(configured);
    pinkSmall = static_cast<HICON>(LoadImageW(nullptr, path.c_str(), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_LOADFROMFILE));
    pinkBig = static_cast<HICON>(LoadImageW(nullptr, path.c_str(), IMAGE_ICON,
        GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), LR_LOADFROMFILE));
    refreshMessage = RegisterWindowMessageW(L"BlackPinkStudio.MpcWindowIcon.Refresh");
    if (!pinkSmall || !pinkBig || !refreshMessage ||
        !WindhawkUtils::SetFunctionHook(ShowWindow, ShowWindowHook, &showWindowOriginal)) {
        if (pinkSmall) DestroyIcon(pinkSmall);
        if (pinkBig) DestroyIcon(pinkBig);
        return FALSE;
    }
    return TRUE;
}

void Wh_ModAfterInit() {
    EnumWindows([](HWND window, LPARAM) -> BOOL { Apply(window); return TRUE; }, 0);
}

void Wh_ModBeforeUninit() {
    unloading = true;
    EnumWindows([](HWND window, LPARAM) -> BOOL {
        if (GetPropW(window, stateProperty)) SendMessageW(window, refreshMessage, 1, 0);
        return TRUE;
    }, 0);
    WindhawkUtils::RemoveAllWindowSubclasses();
}

void Wh_ModUninit() {
    DestroyIcon(pinkSmall);
    DestroyIcon(pinkBig);
}
