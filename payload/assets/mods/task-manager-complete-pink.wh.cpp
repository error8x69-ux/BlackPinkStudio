// ==WindhawkMod==
// @id              blackpinkstudio-task-manager-complete-pink
// @name Task Manager Complete Pink
// @description Black Task Manager panels, pink XAML text, and matching GDI chart colors.
// @version 1.9
// @author error
// @include Taskmgr.exe
// @architecture x86-64
// @compilerOptions -lcomctl32 -lgdi32 -luser32 -lole32 -loleaut32 -lruntimeobject
// ==/WindhawkMod==
#include <windhawk_utils.h>
#include <windows.h>
#include <commctrl.h>
#undef GetCurrentTime
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Xaml.h>
#include <winrt/Windows.UI.Xaml.Controls.h>
#include <winrt/Windows.UI.Xaml.Media.h>
#include <winrt/Windows.UI.Xaml.Shapes.h>
#include <vector>
#include <string>
#include <atomic>
#include <cwchar>

namespace x=winrt::Windows::UI::Xaml;
namespace f=winrt::Windows::Foundation;
static std::atomic<bool> unloading{false};
static ULONGLONG lastStyle=0;
static constexpr COLORREF pink=RGB(255,0,70);
static std::wstring treeDiagnostic;
struct SavedProperty {winrt::weak_ref<x::DependencyObject> object; x::DependencyProperty property{nullptr}; f::IInspectable value{nullptr};};
struct WatchedFrame {winrt::weak_ref<x::Controls::Frame> frame;winrt::event_token layout;};
[[clang::no_destroy]] static std::vector<SavedProperty> saved;
[[clang::no_destroy]] static std::vector<WatchedFrame> frames;
struct WatchedElement {winrt::weak_ref<x::FrameworkElement> element;winrt::event_token token;};
[[clang::no_destroy]] static std::vector<WatchedElement> elements;
[[clang::no_destroy]] static x::Media::SolidColorBrush pinkBrush{nullptr},blackBrush{nullptr};

static void SetProperty(x::DependencyObject object,x::DependencyProperty property,f::IInspectable value){
    if(object.GetValue(property)==value)return;
    bool found=false;
    for(auto& entry:saved)if(entry.object.get()==object && entry.property==property){found=true;break;}
    if(!found)saved.push_back({winrt::make_weak(object),property,object.ReadLocalValue(property)});
    object.SetValue(property,value);
}
static void StyleTree(x::DependencyObject object,int depth){
    if(!object || depth>70)return;
    if(treeDiagnostic.size()<24000)try{
        treeDiagnostic+=std::wstring(depth,L' ')+winrt::get_class_name(object).c_str();
        if(auto element=object.try_as<x::FrameworkElement>())treeDiagnostic+=L" #"+std::wstring(element.Name());
        treeDiagnostic+=L"\n";
    }catch(...){ }
    try{
        if(auto text=object.try_as<x::Controls::TextBlock>())
            SetProperty(object,x::Controls::TextBlock::ForegroundProperty(),pinkBrush);
        else if(auto text=object.try_as<x::Controls::RichTextBlock>())
            SetProperty(object,x::Controls::RichTextBlock::ForegroundProperty(),pinkBrush);
        else if(object.try_as<x::Controls::Control>())
            SetProperty(object,x::Controls::Control::ForegroundProperty(),pinkBrush);
        else if(object.try_as<x::Controls::ContentPresenter>())
            SetProperty(object,x::Controls::ContentPresenter::ForegroundProperty(),pinkBrush);
        x::DependencyProperty background{nullptr};
        if(object.try_as<x::Controls::Panel>())background=x::Controls::Panel::BackgroundProperty();
        else if(object.try_as<x::Controls::Border>())background=x::Controls::Border::BackgroundProperty();
        else if(object.try_as<x::Controls::Control>())background=x::Controls::Control::BackgroundProperty();
        if(background){
            auto value=object.GetValue(background);
            auto brush=value.try_as<x::Media::SolidColorBrush>();
            if(brush){
                auto color=brush.Color();
                // Preserve transparent hit-test layers and colored selection indicators.
                if(color.A>0 && abs((int)color.R-color.G)<12 && abs((int)color.G-color.B)<12)
                    SetProperty(object,background,blackBrush);
            }
        }
        if(auto shape=object.try_as<x::Shapes::Shape>()){
            bool scroll=false,thumb=false;
            for(x::DependencyObject parent=object;parent;parent=x::Media::VisualTreeHelper::GetParent(parent)){
                if(parent.try_as<x::Controls::Primitives::Thumb>())thumb=true;
                if(parent.try_as<x::Controls::Primitives::ScrollBar>()){scroll=true;break;}
            }
            if(scroll)SetProperty(object,x::Shapes::Shape::FillProperty(),thumb?pinkBrush:blackBrush);
        }
    }catch(...){ }
    // An unsupported property on a custom container must not skip its children.
    try{
        int count=x::Media::VisualTreeHelper::GetChildrenCount(object);
        for(int i=0;i<count;i++)StyleTree(x::Media::VisualTreeHelper::GetChild(object,i),depth+1);
    }catch(...){ }
}
static void ApplyFrame(x::Controls::Frame frame){
    Wh_SetIntValue(L"frameReached",1);
    if(unloading)return;
    ULONGLONG now=GetTickCount64();if(now-lastStyle<350)return;lastStyle=now;
    try{
        if(!pinkBrush){
            pinkBrush=x::Media::SolidColorBrush(winrt::Windows::UI::Color{255,255,0,70});
            blackBrush=x::Media::SolidColorBrush(winrt::Windows::UI::Color{255,0,0,0});
        }
        x::DependencyObject root=frame;
        // XAML islands can stop the visual parent chain at the content Frame.
        // XamlRoot.Content includes the surrounding navigation and command bar.
        if(auto xamlRoot=frame.XamlRoot())if(auto content=xamlRoot.Content())root=content;
        for(int i=0;i<70;i++){auto parent=x::Media::VisualTreeHelper::GetParent(root);if(!parent)break;root=parent;}
        treeDiagnostic.clear();StyleTree(root,0);Wh_SetStringValue(L"treeDiagnostic",treeDiagnostic.c_str());
    }catch(...){ }
}
using ContentFrame_t=void**(WINAPI*)(void*,void**);
using LoadedFn=void(WINAPI*)(void*,const f::IInspectable*,const void*);
static LoadedFn loadedOriginal[5];
static void StyleElement(x::FrameworkElement element){
    if(unloading)return;
    try{
        if(!pinkBrush){pinkBrush=x::Media::SolidColorBrush(winrt::Windows::UI::Color{255,255,0,70});blackBrush=x::Media::SolidColorBrush(winrt::Windows::UI::Color{255,0,0,0});}
        x::DependencyObject root=element;
        if(auto xr=element.XamlRoot())if(auto content=xr.Content())root=content;
        for(int i=0;i<70;i++){auto parent=x::Media::VisualTreeHelper::GetParent(root);if(!parent)break;root=parent;}
        StyleTree(root,0);Wh_SetIntValue(L"surroundingRootReached",1);
    }catch(...){ }
}
template<int index>static void WINAPI LoadedHook(void* self,const f::IInspectable* sender,const void* args){
    loadedOriginal[index](self,sender,args);
    if(unloading || !sender)return;
    try{if(auto element=sender->try_as<x::FrameworkElement>()){
        StyleElement(element);
    }}catch(...){ }
}
using MeasureFn=int32_t(WINAPI*)(void*,f::Size,void*);
static MeasureFn measureOriginal,performanceMeasureOriginal;
static void MeasureStyle(void* self){
    if(unloading)return;
    try{
        f::IInspectable page{nullptr};winrt::copy_from_abi(page,self);
        auto element=page.try_as<x::DependencyObject>();
        for(;element;element=x::Media::VisualTreeHelper::GetParent(element))if(auto frame=element.try_as<x::Controls::Frame>()){
            bool known=false;for(auto& entry:frames)if(entry.frame.get()==frame){known=true;break;}
            if(!known){auto weak=winrt::make_weak(frame);auto token=frame.LayoutUpdated([weak](auto const&,auto const&){if(!unloading)if(auto current=weak.get())ApplyFrame(current);});frames.push_back({weak,token});}
            ApplyFrame(frame);break;
        }
    }catch(...){ }
}
static int32_t WINAPI MeasureHook(void* self,f::Size size,void* result){auto hr=measureOriginal(self,size,result);MeasureStyle(self);return hr;}
static int32_t WINAPI PerformanceMeasureHook(void* self,f::Size size,void* result){auto hr=performanceMeasureOriginal(self,size,result);MeasureStyle(self);return hr;}
static ContentFrame_t ContentFrame_Original;
static void** WINAPI ContentFrame_Hook(void* self,void** result){
    void** returned=ContentFrame_Original(self,result);
    if(unloading)return returned;
    try{
        x::Controls::Frame frame{nullptr};winrt::copy_from_abi(frame,*returned);
        if(frame){
            bool known=false;for(auto& entry:frames)if(entry.frame.get()==frame){known=true;break;}
            if(!known){
                auto weak=winrt::make_weak(frame);
                auto token=frame.LayoutUpdated([weak](auto const&,auto const&){if(!unloading)if(auto current=weak.get())ApplyFrame(current);});
                frames.push_back({weak,token});
            }
            ApplyFrame(frame);
        }
    }catch(...){ }
    return returned;
}

static bool Blue(COLORREF c){return GetBValue(c)>GetRValue(c)+12 && GetGValue(c)>GetRValue(c)+8;}
static bool Neutral(COLORREF c){return abs((int)GetRValue(c)-GetGValue(c))<8 && abs((int)GetGValue(c)-GetBValue(c))<8;}
static COLORREF FillColor(COLORREF c){
    if(Neutral(c))return RGB(0,0,0);
    // Heat-map cells use accent-tinted brushes. Keep their background black
    // so the fixed pink text stays legible at every utilization level.
    if(GetRValue(c)>GetGValue(c)+8 && GetBValue(c)>GetGValue(c)+4)return RGB(0,0,0);
    if(Blue(c))return RGB(0,0,0);
    return c;
}
static COLORREF PenColor(COLORREF c){
    if(Blue(c))return GetRValue(c)>180?RGB(65,0,18):pink;
    if(Neutral(c))return GetRValue(c)<12?pink:RGB(65,0,18);
    return c;
}
using GdipColorFn=int(WINAPI*)(DWORD,void**);
using GdipSetFn=int(WINAPI*)(void*,DWORD);
using GdipPenFn=int(WINAPI*)(DWORD,float,int,void**);
static GdipColorFn solidOriginal;
static GdipSetFn setSolidOriginal,setPenOriginal;
static GdipPenFn penOriginal;
static DWORD ArgbColor(DWORD c,bool pen){
    COLORREF rgb=RGB((c>>16)&255,(c>>8)&255,c&255);
    COLORREF mapped=pen?PenColor(rgb):FillColor(rgb);
    if(!pen && Blue(rgb) && GetRValue(rgb)<180)mapped=RGB(90,0,25);
    return (c&0xFF000000)|(GetRValue(mapped)<<16)|(GetGValue(mapped)<<8)|GetBValue(mapped);
}
static int WINAPI SolidHook(DWORD c,void** brush){return solidOriginal(unloading?c:ArgbColor(c,false),brush);}
static int WINAPI SetSolidHook(void* brush,DWORD c){return setSolidOriginal(brush,unloading?c:ArgbColor(c,false));}
static int WINAPI PenHook(DWORD c,float width,int unit,void** pen){return penOriginal(unloading?c:ArgbColor(c,true),width,unit,pen);}
static int WINAPI SetPenHook(void* pen,DWORD c){return setPenOriginal(pen,unloading?c:ArgbColor(c,true));}
static decltype(&CreateBrushIndirect) brushIndirectOriginal;
static HBRUSH WINAPI BrushIndirectHook(const LOGBRUSH* brush){
    if(unloading || !brush || brush->lbStyle!=BS_SOLID)return brushIndirectOriginal(brush);
    LOGBRUSH custom=*brush;custom.lbColor=FillColor(custom.lbColor);return brushIndirectOriginal(&custom);
}
static decltype(&CreateSolidBrush) CreateSolidBrush_Original;
static decltype(&CreatePen) CreatePen_Original;
static decltype(&SetDCBrushColor) SetDCBrushColor_Original;
static decltype(&SetDCPenColor) SetDCPenColor_Original;
static decltype(&FillRect) FillRect_Original;
static HBRUSH blackGdiBrush=nullptr;
static HBRUSH WINAPI CreateSolidBrush_Hook(COLORREF c){return CreateSolidBrush_Original(unloading?c:FillColor(c));}
static HPEN WINAPI CreatePen_Hook(int style,int width,COLORREF c){return CreatePen_Original(style,width,unloading?c:PenColor(c));}
static COLORREF WINAPI SetDCBrushColor_Hook(HDC dc,COLORREF c){return SetDCBrushColor_Original(dc,unloading?c:FillColor(c));}
static COLORREF WINAPI SetDCPenColor_Hook(HDC dc,COLORREF c){return SetDCPenColor_Original(dc,unloading?c:PenColor(c));}
static int WINAPI FillRect_Hook(HDC dc,const RECT* rect,HBRUSH brush){
    if(!unloading && (ULONG_PTR)brush>32){
        LOGBRUSH info{};
        if(GetObjectW(brush,sizeof(info),&info) && info.lbStyle==BS_SOLID && FillColor(info.lbColor)==RGB(0,0,0))
            return FillRect_Original(dc,rect,blackGdiBrush);
    }
    return FillRect_Original(dc,rect,brush);
}
static void Hook(HMODULE module,const char* name,void* replacement,void** original){
    if(auto p=(void*)GetProcAddress(module,name))Wh_SetFunctionHook(p,replacement,original);
}
static HWND FindMain(){
    HWND window=nullptr;
    EnumWindows([](HWND candidate,LPARAM pointer)->BOOL{
        DWORD pid=0;GetWindowThreadProcessId(candidate,&pid);
        wchar_t name[64]{};GetClassNameW(candidate,name,64);
        if(pid==GetCurrentProcessId() && _wcsicmp(name,L"TaskManagerWindow")==0){*(HWND*)pointer=candidate;return FALSE;}
        return TRUE;
    },(LPARAM)&window);
    return window;
}
struct ThreadAction {void(*run)();};
static UINT threadMessage=0;
static LRESULT CALLBACK ThreadHook(int code,WPARAM wp,LPARAM lp){
    if(code>=0){auto message=(CWPSTRUCT*)lp;if(message->message==threadMessage)((ThreadAction*)message->lParam)->run();}
    return CallNextHookEx(nullptr,code,wp,lp);
}
static void RestoreXaml(){
    for(auto& entry:elements)try{if(auto element=entry.element.get())element.LayoutUpdated(entry.token);}catch(...){ }
    elements.clear();
    for(auto& entry:frames)try{if(auto frame=entry.frame.get())frame.LayoutUpdated(entry.layout);}catch(...){ }
    frames.clear();
    for(auto it=saved.rbegin();it!=saved.rend();++it)try{if(auto object=it->object.get()){
        if(it->value==x::DependencyProperty::UnsetValue())object.ClearValue(it->property);else object.SetValue(it->property,it->value);
    }}catch(...){ }
    saved.clear();pinkBrush=nullptr;blackBrush=nullptr;
}
static void Bootstrap(){
    try{
        if(auto window=x::Window::Current())if(auto content=window.Content()){
            if(!pinkBrush){pinkBrush=x::Media::SolidColorBrush(winrt::Windows::UI::Color{255,255,0,70});blackBrush=x::Media::SolidColorBrush(winrt::Windows::UI::Color{255,0,0,0});}
            StyleTree(content,0);Wh_SetIntValue(L"rootReached",1);
            content.InvalidateMeasure();
        }
    }catch(...){ }
}
void Wh_ModAfterInit(){
    Wh_SetIntValue(L"loaded",1);
    HWND main=FindMain();if(!main)return;
    threadMessage=RegisterWindowMessageW(L"TaskManagerCompletePinkRestore");
    DWORD thread=GetWindowThreadProcessId(main,nullptr);
    HHOOK hook=SetWindowsHookExW(WH_CALLWNDPROC,ThreadHook,nullptr,thread);
    if(hook){ThreadAction action{Bootstrap};SendMessageW(main,threadMessage,0,(LPARAM)&action);UnhookWindowsHookEx(hook);}
    RECT rect{};GetClientRect(main,&rect);
    SendMessageW(main,WM_SIZE,IsZoomed(main)?SIZE_MAXIMIZED:SIZE_RESTORED,MAKELPARAM(rect.right,rect.bottom));
}
BOOL Wh_ModInit(){
    blackGdiBrush=CreateSolidBrush(RGB(0,0,0));
    HMODULE gdi=LoadLibraryW(L"gdi32.dll"),user=LoadLibraryW(L"user32.dll");
    HMODULE gdiplus=LoadLibraryW(L"gdiplus.dll");
    Hook(gdiplus,"GdipCreateSolidFill",(void*)SolidHook,(void**)&solidOriginal);
    Hook(gdiplus,"GdipSetSolidFillColor",(void*)SetSolidHook,(void**)&setSolidOriginal);
    Hook(gdiplus,"GdipCreatePen1",(void*)PenHook,(void**)&penOriginal);
    Hook(gdiplus,"GdipSetPenColor",(void*)SetPenHook,(void**)&setPenOriginal);
    Hook(gdi,"CreateBrushIndirect",(void*)BrushIndirectHook,(void**)&brushIndirectOriginal);
    Hook(gdi,"CreateSolidBrush",(void*)CreateSolidBrush_Hook,(void**)&CreateSolidBrush_Original);
    Hook(gdi,"CreatePen",(void*)CreatePen_Hook,(void**)&CreatePen_Original);
    Hook(gdi,"SetDCBrushColor",(void*)SetDCBrushColor_Hook,(void**)&SetDCBrushColor_Original);
    Hook(gdi,"SetDCPenColor",(void*)SetDCPenColor_Hook,(void**)&SetDCPenColor_Original);
    Hook(user,"FillRect",(void*)FillRect_Hook,(void**)&FillRect_Original);
    WindhawkUtils::SYMBOL_HOOK hooks[]={
        {{LR"(public: struct winrt::Windows::UI::Xaml::Controls::Frame __cdecl winrt::TaskManagerApp::implementation::NavigationControl::ContentFrame(void))"},&ContentFrame_Original,ContentFrame_Hook},
        {{LR"(public: virtual int __cdecl winrt::impl::produce<struct winrt::TaskManagerApp::implementation::ProcessesPage,struct winrt::Windows::UI::Xaml::IFrameworkElementOverrides>::MeasureOverride(struct winrt::Windows::Foundation::Size,struct winrt::Windows::Foundation::Size *))"},&measureOriginal,MeasureHook,true},
        {{LR"(public: virtual int __cdecl winrt::impl::produce<struct winrt::TaskManagerApp::implementation::PerformancePage,struct winrt::Windows::UI::Xaml::IFrameworkElementOverrides>::MeasureOverride(struct winrt::Windows::Foundation::Size,struct winrt::Windows::Foundation::Size *))"},&performanceMeasureOriginal,PerformanceMeasureHook,true}
    };
    return WindhawkUtils::HookSymbols(GetModuleHandleW(nullptr),hooks,ARRAYSIZE(hooks));
}
void Wh_ModUninit(){
    unloading=true;
    HWND main=FindMain();
    if(main){
        DWORD thread=GetWindowThreadProcessId(main,nullptr);
        if(thread==GetCurrentThreadId())RestoreXaml();
        else{
            threadMessage=RegisterWindowMessageW(L"TaskManagerCompletePinkRestore");
            HHOOK hook=SetWindowsHookExW(WH_CALLWNDPROC,ThreadHook,nullptr,thread);
            if(hook){ThreadAction action{RestoreXaml};SendMessageW(main,threadMessage,0,(LPARAM)&action);UnhookWindowsHookEx(hook);}
        }
    }
    if(blackGdiBrush)DeleteObject(blackGdiBrush);
}
