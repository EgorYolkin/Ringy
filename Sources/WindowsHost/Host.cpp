#define NOMINMAX
#define UNICODE
#include <windows.h>
#include <ole2.h>
#include <shellapi.h>
#include <gdiplus.h>
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>
#include "WindowsHost.h"

namespace {
RingCallbacks model{};
HWND panel;
int count, selected = -1;
bool quick, busy, awake;
POINT origin;
const uint16_t *units(const wchar_t *text) { return reinterpret_cast<const uint16_t *>(text); }

void hover(POINTL point) {
  int next = model.sector(point.x - origin.x - 180, point.y - origin.y - 180);
  if (next != selected) {
    selected = next;
    InvalidateRect(panel, nullptr, FALSE);
  }
}

void show(POINT point, bool utilities) {
  quick = utilities;
  selected = -1;
  count = 0;
  if (quick) {
    model.reset();
    count = model.prepare();
  }
  MONITORINFO info{sizeof(info)};
  GetMonitorInfo(MonitorFromPoint(point, MONITOR_DEFAULTTONEAREST), &info);
  auto bounds = info.rcWork;
  origin = {std::max(bounds.left, std::min(point.x - 180, bounds.right - 360)),
            std::max(bounds.top, std::min(point.y - 180, bounds.bottom - 360))};
  SetWindowPos(panel, HWND_TOPMOST, origin.x, origin.y, 360, 360, SWP_SHOWWINDOW | SWP_NOACTIVATE);
  InvalidateRect(panel, nullptr, FALSE);
}

void finish(int index) {
  ShowWindow(panel, SW_HIDE);
  if (index >= 0) {
    busy = true;
    PostMessage(panel, WM_APP, index, 0);
  }
}

struct Target final : IDropTarget {
  ULONG refs = 1;
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void **out) override {
    if (!out) return E_POINTER;
    *out = nullptr;
    if (id != IID_IUnknown && id != IID_IDropTarget) return E_NOINTERFACE;
    *out = static_cast<IDropTarget *>(this);
    AddRef();
    return S_OK;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
  ULONG STDMETHODCALLTYPE Release() override { return --refs; }
  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject *data, DWORD keys, POINTL pt, DWORD *effect) override {
    FORMATETC format{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
    STGMEDIUM medium{};
    if (quick || busy || FAILED(data->GetData(&format, &medium))) {
      *effect = DROPEFFECT_NONE;
      return S_OK;
    }
    auto drop = reinterpret_cast<HDROP>(medium.hGlobal);
    UINT total = DragQueryFile(drop, 0xffffffff, nullptr, 0);
    model.reset();
    for (UINT i = 0; i < total; ++i) {
      std::vector<wchar_t> path(DragQueryFile(drop, i, nullptr, 0) + 1);
      if (!DragQueryFile(drop, i, path.data(), static_cast<UINT>(path.size()))) {
        total = 0;
        break;
      }
      model.add(units(path.data()));
    }
    ReleaseStgMedium(&medium);
    count = total ? model.prepare() : 0;
    InvalidateRect(panel, nullptr, FALSE);
    return DragOver(keys, pt, effect);
  }
  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL pt, DWORD *effect) override {
    if (count && !quick && !busy) hover(pt);
    *effect = count && !quick && !busy && selected >= 0 ? (*effect & DROPEFFECT_COPY) : 0;
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE DragLeave() override {
    selected = -1;
    InvalidateRect(panel, nullptr, FALSE);
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE Drop(IDataObject *, DWORD keys, POINTL pt, DWORD *effect) override {
    DragOver(keys, pt, effect);
    if (*effect) finish(selected);
    return S_OK;
  }
};

void paint(HDC dc) {
  using namespace Gdiplus;
  Graphics canvas(dc);
  canvas.SetSmoothingMode(SmoothingModeAntiAlias);
  canvas.Clear(Color(23, 24, 31));
  FontFamily family(L"Segoe UI");
  Gdiplus::Font font(&family, 13, FontStyleBold, UnitPixel);
  StringFormat style;
  style.SetAlignment(StringAlignmentCenter);
  style.SetLineAlignment(StringAlignmentCenter);
  SolidBrush white(Color(255,255,255)), black(Color(12,20,20));
  for (int i = 0; i < count; ++i) {
    float step = 360.f / count, angle = step * i - 90;
    Pen pen(i == selected ? Color(95,236,206) : Color(47,50,62), 108);
    canvas.DrawArc(&pen, RectF(61,61,238,238), angle - step/2 + 1, step - 2);
    wchar_t text[64]{};
    model.label(i, reinterpret_cast<uint16_t *>(text));
    float radians = angle * 0.017453293f;
    canvas.DrawString(text, -1, &font, PointF(180+119*std::cos(radians),180+119*std::sin(radians)),
                      &style, i == selected ? &black : &white);
  }
  wchar_t title[64] = L"Drag a file";
  if (count) model.label(selected, reinterpret_cast<uint16_t *>(title));
  canvas.DrawString(title, -1, &font, PointF(180,180), &style, &white);
}

bool held(int key) { return (GetAsyncKeyState(key) & 0x8000) != 0; }
void tick() {
  static bool chord, triggered;
  static POINT start;
  static ULONGLONG released;
  POINT pt;
  GetCursorPos(&pt);
  bool down = held(VK_LBUTTON), alt = held(VK_LMENU);
  bool keys = alt && held(VK_CONTROL) && !down;
  if (!down) { start = pt; triggered = false; }
  if (keys && !chord) show(pt, true);
  chord = keys;
  if (down && alt && !triggered && (abs(pt.x-start.x)+abs(pt.y-start.y) > 10)) {
    triggered = true;
    show(pt, false);
  }
  if (!IsWindowVisible(panel)) return;
  if (held(VK_ESCAPE)) { finish(-1); return; }
  if (quick) {
    hover({pt.x,pt.y});
    if (down && WindowFromPoint(pt) != panel) finish(-1);
  } else if (down) released = GetTickCount64();
  else if (GetTickCount64() - released > 180) finish(-1);
}

NOTIFYICONDATA tray{};
const UINT taskbarCreated = RegisterWindowMessage(L"TaskbarCreated");

void openTools() {
  POINT pt;
  GetCursorPos(&pt);
  show(pt, true);
}

LRESULT CALLBACK procedure(HWND window, UINT msg, WPARAM wp, LPARAM lp) {
  if (msg == taskbarCreated) Shell_NotifyIcon(NIM_ADD, &tray);
  switch (msg) {
    case WM_APP + 1:
      if (busy) return 0;
      if (lp == WM_LBUTTONUP) openTools();
      if (lp == WM_RBUTTONUP) {
        POINT pt;
        GetCursorPos(&pt);
        HMENU menu = CreatePopupMenu();
        AppendMenu(menu, MF_STRING, 1, L"Quick Tools\tCtrl+Alt");
        AppendMenu(menu, MF_STRING, 2, L"Quit Ringy");
        SetForegroundWindow(window);
        auto command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                      pt.x, pt.y, 0, window, nullptr);
        DestroyMenu(menu);
        if (command == 1) openTools();
        if (command == 2) PostQuitMessage(0);
      }
      return 0;
    case WM_APP + 2: if (!busy) openTools(); return 0;
    case WM_TIMER: if (!busy) tick(); return 0;
    case WM_APP: model.execute(static_cast<int>(wp)); busy = false; return 0;
    case WM_LBUTTONDOWN:
      if (quick && !busy) {
        POINT pt;
        GetCursorPos(&pt);
        hover({pt.x, pt.y});
        finish(selected);
      }
      return 0;
    case WM_PAINT: {
      PAINTSTRUCT ps;
      paint(BeginPaint(window, &ps));
      EndPaint(window, &ps);
      return 0;
    }
    case WM_CLOSE: PostQuitMessage(0); return 0;
  }
  return DefWindowProc(window, msg, wp, lp);
}
}

int runRing(RingCallbacks callbacks) {
  model = callbacks;
  if (HWND previous = FindWindow(L"RingyDial", L"Ringy")) {
    PostMessage(previous, WM_APP + 2, 0, 0);
    return 0;
  }
  if (FAILED(OleInitialize(nullptr))) return 1;
  ULONG_PTR token;
  Gdiplus::GdiplusStartupInput input;
  if (Gdiplus::GdiplusStartup(&token, &input, nullptr) != Gdiplus::Ok) return 2;
  WNDCLASS cls{};
  cls.hInstance = GetModuleHandle(nullptr);
  cls.lpfnWndProc = procedure;
  cls.lpszClassName = L"RingyDial";
  cls.hCursor = LoadCursor(nullptr, IDC_ARROW);
  if (!RegisterClass(&cls)) return 3;
  panel = CreateWindowEx(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, cls.lpszClassName, L"Ringy",
      WS_POPUP, 0,0,360,360,nullptr,nullptr,cls.hInstance,nullptr);
  Target target;
  if (!panel || FAILED(RegisterDragDrop(panel, &target))) return 4;
  SetWindowRgn(panel, CreateEllipticRgn(4,4,356,356), FALSE);
  if (!SetTimer(panel, 1, 35, nullptr)) return 5;
  tray.cbSize = sizeof(tray);
  tray.hWnd = panel;
  tray.uID = 1;
  tray.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray.uCallbackMessage = WM_APP + 1;
  tray.hIcon = LoadIcon(nullptr, IDI_APPLICATION);
  wcscpy_s(tray.szTip, L"Ringy - Quick Tools (Ctrl+Alt)");
  if (!Shell_NotifyIcon(NIM_ADD, &tray)) return 6;
  if (GetConsoleWindow() && GetWindowThreadProcessId(GetConsoleWindow(), nullptr)) {
    DWORD processes[2];
    if (GetConsoleProcessList(processes, 2) == 1) ShowWindow(GetConsoleWindow(), SW_HIDE);
  }
  MSG msg;
  while (GetMessage(&msg, nullptr, 0, 0) > 0) {
    TranslateMessage(&msg);
    DispatchMessage(&msg);
  }
  Shell_NotifyIcon(NIM_DELETE, &tray);
  RevokeDragDrop(panel);
  DestroyWindow(panel);
  Gdiplus::GdiplusShutdown(token);
  OleUninitialize();
  return 0;
}

void ringMessage(const uint16_t *text) {
  MessageBox(panel, reinterpret_cast<const wchar_t *>(text), L"Ringy", MB_OK | MB_TOPMOST);
}
void showFolder(const uint16_t *path) {
  ShellExecute(panel, L"open", reinterpret_cast<const wchar_t *>(path), nullptr, nullptr, SW_SHOW);
}
void toggleAwake() {
  if (!SetThreadExecutionState(awake ? ES_CONTINUOUS : ES_CONTINUOUS | ES_SYSTEM_REQUIRED)) {
    ringMessage(units(L"Keep Awake failed"));
    return;
  }
  awake = !awake;
  ringMessage(units(awake ? L"Keep Awake on" : L"Keep Awake off"));
}
void showClipboard() {
  std::wstring text = L"No text";
  if (OpenClipboard(panel)) {
    HANDLE data = GetClipboardData(CF_UNICODETEXT);
    if (data) {
      auto value = static_cast<const wchar_t *>(GlobalLock(data));
      if (value) { text = value; GlobalUnlock(data); }
    }
    CloseClipboard();
  }
  ringMessage(units(text.c_str()));
}
void copyText(const uint16_t *text) {
  auto size = (wcslen(reinterpret_cast<const wchar_t *>(text)) + 1) * sizeof(wchar_t);
  HGLOBAL data = GlobalAlloc(GMEM_MOVEABLE, size);
  void *dest = data ? GlobalLock(data) : nullptr;
  if (dest) {
    memcpy(dest, text, size);
    GlobalUnlock(data);
    if (OpenClipboard(panel)) {
      if (EmptyClipboard() && SetClipboardData(CF_UNICODETEXT, data)) data = nullptr;
      CloseClipboard();
    }
  }
  if (data) GlobalFree(data);
  if (!dest || data) ringMessage(units(L"Clipboard unavailable"));
}
