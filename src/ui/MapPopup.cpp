#include "veyra/ui/MapPopup.h"

#include "veyra/Log.h"

#include <QDesktopServices>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeySequence>
#include <QMetaObject>
#include <QRect>
#include <QSettings>
#include <QUrl>

#include <cmath>
#include <cstdio>
#include <cwchar>
#include <string>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <windowsx.h>
#include <dwmapi.h>

#include <algorithm>
#include <format>

#ifdef VEYRA_HAS_WEBVIEW2
#include <wrl.h>
#include <WebView2.h>
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
#endif

namespace veyra::ui {
namespace {

constexpr wchar_t kWindowClass[] = L"VeyraMapPopup";
constexpr wchar_t kCloseMessage[] = L"veyra-map-close";
constexpr wchar_t kReadyMessage[] = L"veyra-map-ready";
// Background while the page loads; matches the app's dark shell.
constexpr COLORREF kBackground = RGB(10, 10, 11);
// nicx header strip (mockup artboard "Map popup"): title, close hint, buttons.
constexpr COLORREF kLine = RGB(31, 31, 35);
constexpr COLORREF kText = RGB(244, 244, 245);
constexpr COLORREF kMuted = RGB(138, 138, 147);
constexpr COLORREF kHover = RGB(35, 35, 39);
constexpr COLORREF kStroke = RGB(42, 42, 47);
constexpr int kHeaderDip = 44;
constexpr int kEdgeDip = 5;  // resize strip left free of the page on the sides and bottom
// Overlay opacity steps (percent); the header button cycles through them.
constexpr int kOpacity[] = {100, 85, 70};
constexpr int kOpacityCount = static_cast<int>(sizeof kOpacity / sizeof kOpacity[0]);
constexpr int kMinDockDip = 280;      // docked map width limits (logical px)
constexpr int kMinPictureDip = 360;   // what a docked map leaves the app at least

// The close key (the app's "map" shortcut) and Esc inside the page ask the host to
// hide the popup. The host sends the key after the page reports ready, and again
// when the user rebinds it. Keys typed into the site's search box or any other text
// field stay with the page; held keys are ignored. Capture phase so the map's own
// handlers never see it.
constexpr wchar_t kKeyScript[] = LR"JS((() => {
  if (window.top !== window || !window.chrome || !window.chrome.webview) return;
  let c = { key: 'M', code: '', ctrl: false, shift: false, alt: false };
  window.chrome.webview.addEventListener('message', e => {
    if (e.data && e.data.veyraMapKey) c = e.data.veyraMapKey;
  });
  window.addEventListener('keydown', e => {
    if (e.repeat || e.metaKey) return;
    const t = e.target;
    if (t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName || ''))) return;
    const esc = e.key === 'Escape' && !e.ctrlKey && !e.altKey && !e.shiftKey;
    const hit = !!c && !!(c.key || c.code) && e.ctrlKey === c.ctrl && e.shiftKey === c.shift && e.altKey === c.alt
      && ((c.key && (e.key || '').toUpperCase() === c.key) || (c.code && e.code === c.code));
    if (!esc && !hit) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    window.chrome.webview.postMessage('veyra-map-close');
  }, true);
  window.chrome.webview.postMessage('veyra-map-ready');
})();)JS";

HWND hwndOf(QWindow* window) { return window ? reinterpret_cast<HWND>(window->winId()) : nullptr; }

// The map shortcut as the window procedure (virtual key) and the page (KeyboardEvent
// key / code) see it. Keys outside this list still work in the app; inside the map
// only Esc closes then.
struct CloseKey {
    UINT vk = 0;
    bool ctrl = false, shift = false, alt = false;
    QString jsKey, jsCode;  // jsKey upper-case, compared with event.key.toUpperCase()
};

CloseKey parseCloseKey(const QString& text) {
    CloseKey k;
    const QKeySequence seq(text, QKeySequence::PortableText);
    if (seq.isEmpty()) return k;
    const QKeyCombination combo = seq[0];
    const Qt::KeyboardModifiers mods = combo.keyboardModifiers();
    k.ctrl = mods.testFlag(Qt::ControlModifier);
    k.shift = mods.testFlag(Qt::ShiftModifier);
    k.alt = mods.testFlag(Qt::AltModifier);
    const int key = combo.key();
    if (key >= Qt::Key_A && key <= Qt::Key_Z) {
        k.vk = 'A' + (key - Qt::Key_A);
        k.jsKey = QChar(QLatin1Char(static_cast<char>('A' + (key - Qt::Key_A))));
    } else if (key >= Qt::Key_0 && key <= Qt::Key_9) {
        k.vk = '0' + (key - Qt::Key_0);
        k.jsCode = QStringLiteral("Digit%1").arg(key - Qt::Key_0);
    } else if (key >= Qt::Key_F1 && key <= Qt::Key_F24) {
        k.vk = VK_F1 + (key - Qt::Key_F1);
        k.jsKey = QStringLiteral("F%1").arg(key - Qt::Key_F1 + 1);
    } else {
        static const struct { int qt; UINT vk; const char* js; } named[] = {
            {Qt::Key_Tab, VK_TAB, "TAB"}, {Qt::Key_Space, VK_SPACE, " "}, {Qt::Key_Insert, VK_INSERT, "INSERT"},
            {Qt::Key_Delete, VK_DELETE, "DELETE"}, {Qt::Key_PageUp, VK_PRIOR, "PAGEUP"},
            {Qt::Key_PageDown, VK_NEXT, "PAGEDOWN"}, {Qt::Key_End, VK_END, "END"},
            {Qt::Key_Pause, VK_PAUSE, "PAUSE"}, {Qt::Key_QuoteLeft, VK_OEM_3, ""}};
        for (const auto& n : named)
            if (n.qt == key) {
                k.vk = n.vk;
                k.jsKey = QString::fromLatin1(n.js);
                if (key == Qt::Key_QuoteLeft) k.jsCode = QStringLiteral("Backquote");
            }
    }
    return k;
}

#ifdef VEYRA_HAS_WEBVIEW2
bool isMapGenie(const QUrl& url) {
    const QString host = url.host().toLower();
    return url.scheme() == QLatin1String("https")
        && (host == QLatin1String("mapgenie.io") || host.endsWith(QLatin1String(".mapgenie.io")));
}

// Map Genie's account pages (sign-in, sign-up, password reset, e-mail verification).
// After the user leaves them, the popup goes back to the map.
bool isAccountPage(const QUrl& url) {
    const QString path = url.path().toLower();
    return path.endsWith(QLatin1String("/login")) || path.endsWith(QLatin1String("/register"))
        || path.endsWith(QLatin1String("/logout")) || path.contains(QLatin1String("/password/"))
        || path.contains(QLatin1String("/email/"));
}

QUrl takeUrl(LPWSTR text) {
    if (!text) return {};
    QUrl url(QString::fromWCharArray(text));
    CoTaskMemFree(text);
    return url;
}
#endif

std::string hex(long hr) {
    char text[16]{};
    std::snprintf(text, sizeof text, "0x%08lX", static_cast<unsigned long>(hr));
    return text;
}

}  // namespace

struct MapPopup::Native {
    MapPopup* self = nullptr;
    HWND hwnd = nullptr;
    bool creating = false;
    bool returnToMap = false;  // set on a Map Genie account page, cleared back on the map
    int mode = MapPopup::Window;
    int opacityLevel = 1;      // index into kOpacity
    RECT saved[2]{};           // last rectangle of Window [0] and Overlay [1], screen pixels
    bool hasSaved[2]{};
    int dockWidth = 0;         // docked width the user chose (logical px; 0 = default)
    CloseKey key = parseCloseKey(QStringLiteral("M"));
    enum Part { None, Close, Opacity, SegWindow, SegOverlay, SegSide };
    Part hover = None;
    int segWidth[3]{};         // measured in paintHeader
    int opacityWidth = 0;
#ifdef VEYRA_HAS_WEBVIEW2
    ComPtr<ICoreWebView2Controller> controller;
    ComPtr<ICoreWebView2> view;
#endif

    bool overlay() const { return mode == MapPopup::Overlay; }
    bool docked() const { return mode == MapPopup::Side; }
    int slot() const { return overlay() ? 1 : 0; }

    static LRESULT CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l) {
        if (m == WM_NCCREATE) {
            const auto* cs = reinterpret_cast<const CREATESTRUCTW*>(l);
            SetWindowLongPtrW(h, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
        }
        auto* n = reinterpret_cast<Native*>(GetWindowLongPtrW(h, GWLP_USERDATA));
        if (!n) return DefWindowProcW(h, m, w, l);
        switch (m) {
        case WM_NCCALCSIZE:
            // WS_THICKFRAME is only there for edge resizing: no visible frame, the
            // whole window is client area (DWM still draws the border and corners).
            if (w) return 0;
            break;
        case WM_SIZE:
            n->fit();
            InvalidateRect(h, nullptr, FALSE);
            return 0;
        case WM_PAINT:
            n->paintHeader();
            return 0;
        case WM_ERASEBKGND:
            return 1;
        case WM_NCHITTEST: {
            POINT p{GET_X_LPARAM(l), GET_Y_LPARAM(l)};
            ScreenToClient(h, &p);
            RECT rc{};
            GetClientRect(h, &rc);
            const int e = n->dip(kEdgeDip);
            const bool left = p.x < e, right = p.x >= rc.right - e, top = p.y < e, bottom = p.y >= rc.bottom - e;
            if (n->docked()) return left ? HTLEFT : HTCLIENT;  // docked: only the width changes
            if (top && left) return HTTOPLEFT;
            if (top && right) return HTTOPRIGHT;
            if (bottom && left) return HTBOTTOMLEFT;
            if (bottom && right) return HTBOTTOMRIGHT;
            if (left) return HTLEFT;
            if (right) return HTRIGHT;
            if (top) return HTTOP;
            if (bottom) return HTBOTTOM;
            // The header moves the window, except over its buttons.
            if (p.y < n->headerPx()) return n->partAt(p) == None ? HTCAPTION : HTCLIENT;
            return HTCLIENT;
        }
        case WM_GETMINMAXINFO: {
            auto* info = reinterpret_cast<MINMAXINFO*>(l);
            info->ptMinTrackSize = POINT{n->dip(n->docked() ? kMinDockDip : 360), n->dip(260)};
            return 0;
        }
        case WM_EXITSIZEMOVE:
            if (n->docked()) {
                RECT r{};
                GetWindowRect(h, &r);
                n->self->dockResized(r.right - r.left);
            } else {
                n->remember();
                n->self->saveState();
            }
            break;
        case WM_MOUSEMOVE: {
            POINT p{GET_X_LPARAM(l), GET_Y_LPARAM(l)};
            const Part over = n->partAt(p);
            if (over != n->hover) {
                n->hover = over;
                n->invalidateHeader();
                TRACKMOUSEEVENT t{sizeof t, TME_LEAVE, h, 0};
                TrackMouseEvent(&t);
            }
            break;
        }
        case WM_MOUSELEAVE:
            if (n->hover != None) { n->hover = None; n->invalidateHeader(); }
            break;
        case WM_LBUTTONUP: {
            POINT p{GET_X_LPARAM(l), GET_Y_LPARAM(l)};
            const Part part = n->partAt(p);
            if (part == Close) { n->requestHide(); return 0; }
            if (part == Opacity) { n->self->cycleOpacity(); return 0; }
            if (part == SegWindow || part == SegOverlay || part == SegSide) {
                const int next = part == SegWindow ? MapPopup::Window : part == SegOverlay ? MapPopup::Overlay : MapPopup::Side;
                QPointer<MapPopup> self = n->self;
                QMetaObject::invokeMethod(self, [self, next] { if (self) self->setMode(next); }, Qt::QueuedConnection);
                return 0;
            }
            break;
        }
        case WM_SETCURSOR:
            if (LOWORD(l) == HTCLIENT) {
                POINT p{};
                GetCursorPos(&p);
                ScreenToClient(h, &p);
                if (n->partAt(p) != None) { SetCursor(LoadCursorW(nullptr, IDC_HAND)); return TRUE; }
            }
            break;
        case WM_DPICHANGED: {
            if (n->docked()) {
                // Docked: Windows' suggested rectangle would undock it; dock again instead.
                QPointer<MapPopup> self = n->self;
                QMetaObject::invokeMethod(self, [self] { if (self) self->placeDocked(); }, Qt::QueuedConnection);
                return 0;
            }
            const auto* r = reinterpret_cast<const RECT*>(l);
            SetWindowPos(h, nullptr, r->left, r->top, r->right - r->left, r->bottom - r->top,
                         SWP_NOZORDER | SWP_NOACTIVATE);
            return 0;
        }
        case WM_SETFOCUS:
            n->focusPage();
            return 0;
        case WM_KEYDOWN:
        case WM_SYSKEYDOWN:
            // Before the page has focus (still loading) the host window gets the keys.
            if (!(l & (1 << 30)) && n->isCloseKey(w)) { n->requestHide(); return 0; }
            break;
        case WM_ACTIVATE:
            // Window mode: clicking back on the app dismisses the map; switching to
            // another app keeps it. Overlay and Side stay up while you play.
            if (LOWORD(w) == WA_INACTIVE && n->mode == MapPopup::Window) {
                const HWND next = reinterpret_cast<HWND>(l);
                const HWND owner = GetWindow(h, GW_OWNER);
                if (next && owner && GetAncestor(next, GA_ROOT) == owner) n->requestHide();
            }
            break;
        case WM_CLOSE:
            n->requestHide();
            return 0;
        case WM_DESTROY:
            // Also reached when the owner (main window) is destroyed first.
            n->release();
            n->hwnd = nullptr;
            break;
        default:
            break;
        }
        return DefWindowProcW(h, m, w, l);
    }

    bool isCloseKey(WPARAM vk) const {
        const bool ctrl = GetKeyState(VK_CONTROL) < 0, shift = GetKeyState(VK_SHIFT) < 0, alt = GetKeyState(VK_MENU) < 0;
        if (vk == VK_ESCAPE && !ctrl && !alt && !shift) return true;
        return key.vk != 0 && vk == key.vk && ctrl == key.ctrl && shift == key.shift && alt == key.alt;
    }

    static bool registerClass() {
        static const bool registered = [] {
            WNDCLASSEXW wc{sizeof wc};
            wc.style = CS_DROPSHADOW;
            wc.lpfnWndProc = &Native::proc;
            wc.hInstance = GetModuleHandleW(nullptr);
            wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
            wc.hbrBackground = CreateSolidBrush(kBackground);
            wc.lpszClassName = kWindowClass;
            return RegisterClassExW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS;
        }();
        return registered;
    }

    bool create(HWND owner) {
        if (hwnd) return true;
        if (!registerClass()) return false;
        hwnd = CreateWindowExW(0, kWindowClass, L"GTA 6 Map", WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN,
                               0, 0, 960, 600, owner, nullptr, GetModuleHandleW(nullptr), this);
        if (!hwnd) return false;
        const BOOL dark = TRUE;
        DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark, sizeof dark);
        const COLORREF border = RGB(58, 58, 66);
        DwmSetWindowAttribute(hwnd, DWMWA_BORDER_COLOR, &border, sizeof border);
        SetWindowPos(hwnd, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        applyStyle();
        return true;
    }

    int percent() const { return overlay() ? kOpacity[std::clamp(opacityLevel, 0, kOpacityCount - 1)] : 100; }

    // Overlay below 100 %: a layered window at that alpha; the other modes are opaque.
    // Docked sits square against the app's edge; the floating modes are rounded.
    void applyStyle() {
        if (!hwnd) return;
        const DWM_WINDOW_CORNER_PREFERENCE corner = docked() ? DWMWCP_DONOTROUND : DWMWCP_ROUND;
        DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, &corner, sizeof corner);
        const int pct = percent();
        const LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
        if (pct < 100) {
            if (!(ex & WS_EX_LAYERED)) SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex | WS_EX_LAYERED);
            SetLayeredWindowAttributes(hwnd, 0, static_cast<BYTE>(pct * 255 / 100), LWA_ALPHA);
        } else if (ex & WS_EX_LAYERED) {
            SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex & ~WS_EX_LAYERED);
            RedrawWindow(hwnd, nullptr, nullptr, RDW_ERASE | RDW_INVALIDATE | RDW_FRAME | RDW_ALLCHILDREN);
        }
    }

    void remember() {
        if (!hwnd || !IsWindowVisible(hwnd) || docked()) return;
        RECT r{};
        if (!GetWindowRect(hwnd, &r)) return;
        saved[slot()] = r;
        hasSaved[slot()] = true;
    }

    // Window / Overlay: the mode's saved rectangle when its monitor is still there
    // (clamped to that monitor's work area); otherwise the default: Window = 88 % of
    // the app, centred; Overlay = a third of the app's width on its right side.
    void place(HWND owner) {
        const int s = slot();
        if (hasSaved[s]) {
            RECT r = saved[s];
            if (HMONITOR mon = MonitorFromRect(&r, MONITOR_DEFAULTTONULL)) {
                MONITORINFO mi{sizeof mi};
                if (GetMonitorInfoW(mon, &mi)) {
                    const RECT& wa = mi.rcWork;
                    const int w = std::min<int>(r.right - r.left, wa.right - wa.left);
                    const int h = std::min<int>(r.bottom - r.top, wa.bottom - wa.top);
                    const int x = std::clamp<int>(r.left, wa.left, wa.right - w);
                    const int y = std::clamp<int>(r.top, wa.top, wa.bottom - h);
                    SetWindowPos(hwnd, nullptr, x, y, w, h, SWP_NOZORDER | SWP_NOACTIVATE);
                    return;
                }
            }
        }
        RECT r{};
        if (FAILED(DwmGetWindowAttribute(owner, DWMWA_EXTENDED_FRAME_BOUNDS, &r, sizeof r)) && !GetWindowRect(owner, &r))
            return;
        const int w = r.right - r.left, h = r.bottom - r.top;
        if (w <= 0 || h <= 0) return;
        if (overlay()) {
            const int pw = std::max(dip(380), w * 34 / 100), ph = h * 72 / 100, margin = dip(24);
            SetWindowPos(hwnd, nullptr, r.right - pw - margin, r.top + (h - ph) / 2, pw, ph, SWP_NOZORDER | SWP_NOACTIVATE);
        } else {
            const int pw = w * 88 / 100, ph = h * 88 / 100;
            SetWindowPos(hwnd, nullptr, r.left + (w - pw) / 2, r.top + (h - ph) / 2, pw, ph, SWP_NOZORDER | SWP_NOACTIVATE);
        }
    }

    int headerPx() const { return hwnd ? MulDiv(kHeaderDip, static_cast<int>(GetDpiForWindow(hwnd)), 96) : kHeaderDip; }
    int dip(int v) const { return hwnd ? MulDiv(v, static_cast<int>(GetDpiForWindow(hwnd)), 96) : v; }

    // Header controls, right to left: close, opacity (Overlay only), the mode switch
    // (Window | Overlay | Side).
    RECT partRect(Part part) const {
        RECT rc{};
        if (hwnd) GetClientRect(hwnd, &rc);
        const int size = dip(30), pad = (headerPx() - size) / 2, gap = dip(6);
        RECT r{rc.right - dip(10) - size, pad, rc.right - dip(10), pad + size};
        if (part == Close) return r;
        if (overlay()) {
            r = RECT{r.left - gap - (opacityWidth ? opacityWidth : dip(52)), pad, r.left - gap, pad + size};
            if (part == Opacity) return r;
        } else if (part == Opacity) {
            return RECT{};
        }
        int right = r.left - gap;
        for (int i = 2; i >= 0; --i) {
            const int w = segWidth[i] ? segWidth[i] : dip(64);
            const RECT seg{right - w, pad, right, pad + size};
            if (part == SegWindow + i) return seg;
            right -= w;
        }
        return RECT{};
    }

    RECT switchRect() const {
        const RECT a = partRect(SegWindow), b = partRect(SegSide);
        return RECT{a.left, a.top, b.right, b.bottom};
    }

    Part partAt(POINT p) const {
        for (Part part : {Close, Opacity, SegWindow, SegOverlay, SegSide}) {
            const RECT r = partRect(part);
            if (PtInRect(&r, p)) return part;
        }
        return None;
    }

    void invalidateHeader() {
        if (!hwnd) return;
        RECT rc{};
        GetClientRect(hwnd, &rc);
        rc.bottom = headerPx();
        InvalidateRect(hwnd, &rc, FALSE);
    }

    void roundFill(HDC dc, const RECT& r, COLORREF fill, COLORREF edge) {
        const int radius = dip(8);
        HBRUSH b = CreateSolidBrush(fill);
        HPEN p = CreatePen(PS_SOLID, 1, edge);
        HGDIOBJ oldBrush = SelectObject(dc, b), oldPen = SelectObject(dc, p);
        RoundRect(dc, r.left, r.top, r.right, r.bottom, radius, radius);
        SelectObject(dc, oldBrush);
        SelectObject(dc, oldPen);
        DeleteObject(b);
        DeleteObject(p);
    }

    void paintHeader() {
        PAINTSTRUCT ps{};
        HDC dc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        const int header = headerPx();
        HBRUSH ground = CreateSolidBrush(kBackground);
        FillRect(dc, &rc, ground);  // the page covers everything below the header
        DeleteObject(ground);
        RECT line{0, header - 1, rc.right, header};
        HBRUSH lineBrush = CreateSolidBrush(kLine);
        FillRect(dc, &line, lineBrush);
        DeleteObject(lineBrush);

        SetBkMode(dc, TRANSPARENT);
        HFONT title = CreateFontW(-dip(13), 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                                  CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH, L"Segoe UI");
        HFONT smallFont = CreateFontW(-dip(12), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                                  CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH, L"Segoe UI");
        HGDIOBJ old = SelectObject(dc, smallFont);

        // Control widths follow their (translated) labels.
        const std::wstring labels[3] = {MapPopup::tr("窗口").toStdWString(), MapPopup::tr("叠加显示").toStdWString(),
                                        MapPopup::tr("侧边").toStdWString()};
        SIZE extent{};
        for (int i = 0; i < 3; ++i) {
            GetTextExtentPoint32W(dc, labels[i].c_str(), static_cast<int>(labels[i].size()), &extent);
            segWidth[i] = extent.cx + dip(20);
        }
        GetTextExtentPoint32W(dc, L"100%", 4, &extent);
        opacityWidth = extent.cx + dip(20);
        const RECT sw = switchRect();

        // Title and subtitle, clipped before the mode switch.
        SelectObject(dc, title);
        RECT text{dip(16), 0, std::max<int>(dip(16), sw.left - dip(10)), header};
        SetTextColor(dc, kText);
        const wchar_t* name = L"Leonida";
        DrawTextW(dc, name, -1, &text, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX | DT_END_ELLIPSIS);
        RECT measured = text;
        DrawTextW(dc, name, -1, &measured, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX | DT_CALCRECT);
        SelectObject(dc, smallFont);
        SetTextColor(dc, kMuted);
        const wchar_t* subtitle = L"GTA 6 · Map Genie";
        RECT sub{measured.right + dip(10), 0, text.right, header};
        RECT subMeasured = sub;
        DrawTextW(dc, subtitle, -1, &subMeasured, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX | DT_CALCRECT);
        if (subMeasured.right <= text.right)
            DrawTextW(dc, subtitle, -1, &sub, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);

        // The close hint only when it fits whole between the title and the switch.
        const QString keyText = self->closeKey();
        const std::wstring hint = (keyText.isEmpty() ? MapPopup::tr("按 Esc 关闭")
                                                     : MapPopup::tr("按 %1 或 Esc 关闭").arg(keyText)).toStdWString();
        RECT hintRect{subMeasured.right + dip(16), 0, sw.left - dip(12), header};
        SIZE hintSize{};
        GetTextExtentPoint32W(dc, hint.c_str(), static_cast<int>(hint.size()), &hintSize);
        if (hintRect.right - hintRect.left >= hintSize.cx)
            DrawTextW(dc, hint.c_str(), -1, &hintRect, DT_RIGHT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);

        // Mode switch: one outlined group, the current mode filled.
        roundFill(dc, sw, kBackground, kStroke);
        for (int i = 0; i < 3; ++i) {
            const Part part = static_cast<Part>(SegWindow + i);
            RECT seg = partRect(part);
            const bool on = mode == i;
            if (on || hover == part) {
                RECT inner{seg.left + dip(2), seg.top + dip(2), seg.right - dip(2), seg.bottom - dip(2)};
                roundFill(dc, inner, on ? kText : kHover, on ? kText : kHover);
            }
            SetTextColor(dc, on ? kBackground : hover == part ? kText : kMuted);
            DrawTextW(dc, labels[i].c_str(), -1, &seg, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);
        }
        if (overlay()) {
            const RECT op = partRect(Opacity);
            roundFill(dc, op, hover == Opacity ? kHover : kBackground, kStroke);
            SetTextColor(dc, hover == Opacity ? kText : kMuted);
            const std::wstring pct = std::format(L"{}%", percent());
            RECT t = op;
            DrawTextW(dc, pct.c_str(), -1, &t, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);
        }
        SelectObject(dc, old);
        DeleteObject(title);
        DeleteObject(smallFont);

        const RECT close = partRect(Close);
        if (hover == Close) {
            HBRUSH hot = CreateSolidBrush(kHover);
            HRGN round = CreateRoundRectRgn(close.left, close.top, close.right + 1, close.bottom + 1, dip(8), dip(8));
            FillRgn(dc, round, hot);
            DeleteObject(round);
            DeleteObject(hot);
        }
        HPEN pen = CreatePen(PS_SOLID, std::max(1, dip(1)), hover == Close ? kText : kMuted);
        HGDIOBJ oldPen = SelectObject(dc, pen);
        const int cx = (close.left + close.right) / 2, cy = (close.top + close.bottom) / 2, arm = dip(5);
        MoveToEx(dc, cx - arm, cy - arm, nullptr); LineTo(dc, cx + arm + 1, cy + arm + 1);
        MoveToEx(dc, cx + arm, cy - arm, nullptr); LineTo(dc, cx - arm - 1, cy + arm + 1);
        SelectObject(dc, oldPen);
        DeleteObject(pen);
        EndPaint(hwnd, &ps);
    }

    void fit() {
#ifdef VEYRA_HAS_WEBVIEW2
        if (!controller || !hwnd) return;
        RECT rc{};
        GetClientRect(hwnd, &rc);
        const int e = dip(kEdgeDip);
        rc.top += headerPx();
        rc.left += e;                    // the left strip resizes in every mode
        if (!docked()) {
            rc.right -= e;
            rc.bottom -= e;
        }
        controller->put_Bounds(rc);
#endif
    }

    void focusPage() {
#ifdef VEYRA_HAS_WEBVIEW2
        if (controller) controller->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
#endif
    }

    void setPageVisible(bool visible) {
#ifdef VEYRA_HAS_WEBVIEW2
        if (controller) controller->put_IsVisible(visible ? TRUE : FALSE);  // hidden pages are throttled
#else
        (void)visible;
#endif
    }

    // The close key, as the page script reads it.
    void sendKeyToPage() {
#ifdef VEYRA_HAS_WEBVIEW2
        if (!view) return;
        QJsonObject k{{QStringLiteral("key"), key.jsKey}, {QStringLiteral("code"), key.jsCode},
                      {QStringLiteral("ctrl"), key.ctrl}, {QStringLiteral("shift"), key.shift}, {QStringLiteral("alt"), key.alt}};
        const QByteArray json = QJsonDocument(QJsonObject{{QStringLiteral("veyraMapKey"), k}}).toJson(QJsonDocument::Compact);
        view->PostWebMessageAsJson(QString::fromUtf8(json).toStdWString().c_str());
#endif
    }

    // Never hide from inside a WebView2 or window-procedure callback: queue it.
    void requestHide() { QMetaObject::invokeMethod(self, &MapPopup::hide, Qt::QueuedConnection); }

    void release() {
#ifdef VEYRA_HAS_WEBVIEW2
        if (controller) controller->Close();
        view.Reset();
        controller.Reset();
#endif
        creating = false;
    }

#ifdef VEYRA_HAS_WEBVIEW2
    void startWebView(const std::wstring& userDataFolder) {
        if (controller || creating) return;
        creating = true;
        QPointer<MapPopup> guard(self);
        const HRESULT hr = CreateCoreWebView2EnvironmentWithOptions(nullptr, userDataFolder.c_str(), nullptr,
            Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
                [this, guard](HRESULT result, ICoreWebView2Environment* env) -> HRESULT {
                    if (!guard || !hwnd) return S_OK;
                    if (FAILED(result) || !env) { self->fail("environment", result); return S_OK; }
                    const HRESULT made = env->CreateCoreWebView2Controller(hwnd,
                        Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                            [this, guard](HRESULT r, ICoreWebView2Controller* c) -> HRESULT {
                                if (!guard || !hwnd) return S_OK;
                                if (FAILED(r) || !c) { self->fail("controller", r); return S_OK; }
                                attach(c);
                                return S_OK;
                            }).Get());
                    if (FAILED(made)) self->fail("controller", made);
                    return S_OK;
                }).Get());
        if (FAILED(hr)) self->fail("environment", hr);
    }

    void attach(ICoreWebView2Controller* c) {
        creating = false;
        controller = c;
        if (FAILED(controller->get_CoreWebView2(&view)) || !view) { self->fail("webview", E_FAIL); return; }
        ComPtr<ICoreWebView2Controller2> c2;
        if (SUCCEEDED(controller.As(&c2))) c2->put_DefaultBackgroundColor({255, 12, 12, 14});
        ComPtr<ICoreWebView2Settings> settings;
        if (SUCCEEDED(view->get_Settings(&settings)) && settings) {
            settings->put_IsStatusBarEnabled(FALSE);
            settings->put_AreDevToolsEnabled(FALSE);
        }
        QPointer<MapPopup> guard(self);
        EventRegistrationToken token{};
        view->add_WebMessageReceived(
            Callback<ICoreWebView2WebMessageReceivedEventHandler>(
                [this, guard](ICoreWebView2*, ICoreWebView2WebMessageReceivedEventArgs* args) -> HRESULT {
                    LPWSTR message = nullptr;
                    if (guard && SUCCEEDED(args->TryGetWebMessageAsString(&message)) && message) {
                        if (wcscmp(message, kCloseMessage) == 0) requestHide();
                        else if (wcscmp(message, kReadyMessage) == 0) {
                            sendKeyToPage();
                            veyra::log::info("map", "page ready; close key " + (self->closeKey().isEmpty()
                                ? std::string("none") : self->closeKey().toStdString()) + " sent");
                        }
                        CoTaskMemFree(message);
                    }
                    return S_OK;
                }).Get(),
            &token);
        // Map Genie opens Login/Register with target="_blank". Keep those (and any
        // other mapgenie.io page) inside this popup instead of a bare WebView2 window,
        // so the sign-in cookie lands in this profile; other sites go to the browser.
        view->add_NewWindowRequested(
            Callback<ICoreWebView2NewWindowRequestedEventHandler>(
                [this, guard](ICoreWebView2*, ICoreWebView2NewWindowRequestedEventArgs* args) -> HRESULT {
                    LPWSTR uri = nullptr;
                    args->get_Uri(&uri);
                    const QUrl url = takeUrl(uri);
                    args->put_Handled(TRUE);
                    if (!guard || !view) return S_OK;
                    if (isMapGenie(url)) view->Navigate(url.toString().toStdWString().c_str());
                    else if (url.scheme() == QLatin1String("https") || url.scheme() == QLatin1String("http"))
                        QDesktopServices::openUrl(url);
                    return S_OK;
                }).Get(),
            &token);
        view->add_NavigationStarting(
            Callback<ICoreWebView2NavigationStartingEventHandler>(
                [this, guard](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) -> HRESULT {
                    LPWSTR uri = nullptr;
                    args->get_Uri(&uri);
                    const QUrl url = takeUrl(uri);
                    if (guard && isMapGenie(url) && isAccountPage(url)) returnToMap = true;
                    return S_OK;
                }).Get(),
            &token);
        // Once sign-in redirects off the account pages, go back to the Leonida map.
        view->add_NavigationCompleted(
            Callback<ICoreWebView2NavigationCompletedEventHandler>(
                [this, guard](ICoreWebView2* sender, ICoreWebView2NavigationCompletedEventArgs* args) -> HRESULT {
                    if (!guard || !returnToMap) return S_OK;
                    BOOL ok = FALSE;
                    args->get_IsSuccess(&ok);
                    LPWSTR source = nullptr;
                    sender->get_Source(&source);
                    const QUrl url = takeUrl(source);
                    if (!ok || !isMapGenie(url) || isAccountPage(url)) return S_OK;
                    returnToMap = false;
                    if (!url.path().contains(QLatin1String("/maps/")))
                        sender->Navigate(QString::fromLatin1(MapPopup::kUrl).toStdWString().c_str());
                    return S_OK;
                }).Get(),
            &token);
        fit();
        setPageVisible(IsWindowVisible(hwnd) != FALSE);
        if (IsWindowVisible(hwnd) && GetForegroundWindow() == hwnd) focusPage();
        // Navigate once the key script is registered, so the first page has it too.
        view->AddScriptToExecuteOnDocumentCreated(kKeyScript,
            Callback<ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler>(
                [this, guard](HRESULT, LPCWSTR) -> HRESULT {
                    if (guard && view) view->Navigate(QString::fromLatin1(MapPopup::kUrl).toStdWString().c_str());
                    return S_OK;
                }).Get());
        veyra::log::info("map", "WebView2 map popup ready");
    }
#endif
};

MapPopup::MapPopup(std::filesystem::path dataDirectory, QObject* parent)
    : QObject(parent), dataDirectory_(std::move(dataDirectory)), native_(std::make_unique<Native>()) {
    native_->self = this;
}

MapPopup::~MapPopup() {
    if (!native_) return;
    native_->release();
    if (native_->hwnd && IsWindow(native_->hwnd)) {
        SetWindowLongPtrW(native_->hwnd, GWLP_USERDATA, 0);
        DestroyWindow(native_->hwnd);
    }
    native_->hwnd = nullptr;
}

void MapPopup::setOwner(QWindow* owner) {
    if (owner_) owner_->disconnect(this);
    owner_ = owner;
    if (!owner) return;
    // A docked map follows the app window: moved, resized, maximized, fullscreen.
    const auto follow = [this] { if (isOpen() && native_->docked()) placeDocked(); };
    connect(owner, &QWindow::xChanged, this, follow);
    connect(owner, &QWindow::yChanged, this, follow);
    connect(owner, &QWindow::widthChanged, this, follow);
    connect(owner, &QWindow::heightChanged, this, follow);
    connect(owner, &QWindow::visibilityChanged, this, follow);
}

bool MapPopup::isOpen() const { return native_ && native_->hwnd && IsWindowVisible(native_->hwnd); }

bool MapPopup::overlay() const { return mode() == Overlay; }

int MapPopup::mode() const {
    const_cast<MapPopup*>(this)->loadState();
    return native_->mode;
}

int MapPopup::dockInset() const { return dockInset_; }

void MapPopup::setDockTop(int top) {
    if (top == dockTop_) return;
    dockTop_ = top;
    emit dockTopChanged();
    if (isOpen() && native_->docked()) placeDocked();
}

void MapPopup::setCloseKey(const QString& key) {
    if (key == closeKey_) return;
    closeKey_ = key;
    native_->key = parseCloseKey(key);
    native_->sendKeyToPage();
    native_->invalidateHeader();
    veyra::log::info("map", "close key " + (key.isEmpty() ? std::string("none") : key.toStdString()));
    emit closeKeyChanged();
}

// Test only (--map-test pagekey): the close key pressed inside the page, as the page
// script sees a real key press (letter keys only).
void MapPopup::testPageKey() {
#ifdef VEYRA_HAS_WEBVIEW2
    if (!native_->view || native_->key.jsKey.size() != 1) return;
    const QString letter = native_->key.jsKey;
    const QString script = QStringLiteral("document.dispatchEvent(new KeyboardEvent('keydown',{key:'%1',code:'Key%2',"
                                          "ctrlKey:%3,shiftKey:%4,altKey:%5,bubbles:true}))")
        .arg(native_->key.shift ? letter : letter.toLower(), letter,
             native_->key.ctrl ? QStringLiteral("true") : QStringLiteral("false"),
             native_->key.shift ? QStringLiteral("true") : QStringLiteral("false"),
             native_->key.alt ? QStringLiteral("true") : QStringLiteral("false"));
    veyra::log::info("map", "test: page key " + closeKey_.toStdString());
    native_->view->ExecuteScript(script.toStdWString().c_str(), nullptr);
#endif
}

void MapPopup::toggle() {
    if (isOpen()) hide();
    else show();
}

void MapPopup::show() {
#ifdef VEYRA_HAS_WEBVIEW2
    loadState();
    const HWND owner = hwndOf(owner_);
    if (failed_ || !owner) { openExternally(); return; }
    if (!native_->create(owner)) {
        fail("window", static_cast<long>(HRESULT_FROM_WIN32(GetLastError())));
        openExternally();
        return;
    }
    if (isOpen()) return;
    native_->applyStyle();
    if (native_->docked()) placeDocked();
    else native_->place(owner);
    if (native_->mode == Window) {
        ShowWindow(native_->hwnd, SW_SHOW);
        SetForegroundWindow(native_->hwnd);
        native_->focusPage();
    } else {
        // Overlay / Side: on top of the app without taking the keyboard, so the app's
        // shortcuts (map, record, screenshot) keep working while it is up.
        ShowWindow(native_->hwnd, SW_SHOWNOACTIVATE);
    }
    native_->setPageVisible(true);
    native_->startWebView((dataDirectory_ / L"webview2").wstring());
    updateDockInset();
    RECT r{};
    GetWindowRect(native_->hwnd, &r);
    static constexpr const char* names[] = {"window", "overlay", "side"};
    veyra::log::info("map", std::format("shown {} at {},{} {}x{} opacity {}%", names[std::clamp(native_->mode, 0, 2)],
                                        r.left, r.top, r.right - r.left, r.bottom - r.top, native_->percent()));
    emit openChanged();
#else
    openExternally();
#endif
}

void MapPopup::hide() {
    if (!isOpen()) return;
    native_->remember();
    saveState();
    const bool hadFocus = GetForegroundWindow() == native_->hwnd;
    native_->setPageVisible(false);
    ShowWindow(native_->hwnd, SW_HIDE);
    if (const HWND owner = hwndOf(owner_); owner && hadFocus) SetForegroundWindow(owner);
    updateDockInset();
    emit openChanged();
}

void MapPopup::setOverlay(bool on) { setMode(on ? Overlay : Window); }

void MapPopup::setMode(int next) {
    loadState();
    next = std::clamp(next, 0, 2);
    if (native_->mode == next) return;
    const bool open = isOpen();
    if (open) native_->remember();
    native_->mode = next;
    if (open) {
        native_->applyStyle();
        if (native_->docked()) placeDocked();
        else if (const HWND owner = hwndOf(owner_)) native_->place(owner);
        native_->fit();
        native_->invalidateHeader();
        if (next == Window) { SetForegroundWindow(native_->hwnd); native_->focusPage(); }
    }
    updateDockInset();
    saveState();
    static constexpr const char* names[] = {"window", "overlay", "side"};
    veyra::log::info("map", std::string("mode ") + names[next]);
    emit overlayChanged();
}

void MapPopup::cycleOpacity() {
    if (!native_->overlay()) return;
    native_->opacityLevel = (native_->opacityLevel + 1) % kOpacityCount;
    native_->applyStyle();
    native_->invalidateHeader();
    saveState();
}

// Side mode: a strip on the right of the app's client area, from dockTop down. The
// width is the user's (or 30 % of the app), kept between kMinDockDip and what leaves
// the app kMinPictureDip.
void MapPopup::placeDocked() {
    const HWND owner = hwndOf(owner_);
    if (!owner || !native_->hwnd) return;
    RECT client{};
    GetClientRect(owner, &client);
    POINT origin{0, 0};
    ClientToScreen(owner, &origin);
    const double dpr = owner_->devicePixelRatio() > 0 ? owner_->devicePixelRatio() : 1.0;
    const int appWidth = owner_->width();
    int width = native_->dockWidth > 0 ? native_->dockWidth : std::max(360, appWidth * 30 / 100);
    width = std::clamp(width, kMinDockDip, std::max(kMinDockDip, appWidth - kMinPictureDip));
    const int px = static_cast<int>(std::lround(width * dpr));
    const int top = static_cast<int>(std::lround(dockTop_ * dpr));
    SetWindowPos(native_->hwnd, nullptr, origin.x + client.right - px, origin.y + top, px,
                 std::max(1, static_cast<int>(client.bottom) - top), SWP_NOZORDER | SWP_NOACTIVATE);
    dockApplied_ = width;
    updateDockInset();
}

// The user dragged the docked map's left edge: keep that width (logical px).
void MapPopup::dockResized(int physicalWidth) {
    const double dpr = owner_ && owner_->devicePixelRatio() > 0 ? owner_->devicePixelRatio() : 1.0;
    native_->dockWidth = static_cast<int>(std::lround(physicalWidth / dpr));
    placeDocked();
    saveState();
}

void MapPopup::updateDockInset() {
    const int inset = isOpen() && native_->docked() ? dockApplied_ : 0;
    if (inset == dockInset_) return;
    dockInset_ = inset;
    emit dockInsetChanged();
}

// <data-dir>/map-popup.ini: mode, opacity step, docked width, one rectangle per floating mode.
void MapPopup::loadState() {
    if (stateLoaded_) return;
    stateLoaded_ = true;
    QSettings s(QString::fromStdWString((dataDirectory_ / L"map-popup.ini").wstring()), QSettings::IniFormat);
    // "overlay" (bool) came first; "mode" replaces it.
    const int legacy = s.value(QStringLiteral("overlay"), false).toBool() ? Overlay : Window;
    native_->mode = std::clamp(s.value(QStringLiteral("mode"), legacy).toInt(), 0, 2);
    native_->opacityLevel = std::clamp(s.value(QStringLiteral("opacityLevel"), 1).toInt(), 0, kOpacityCount - 1);
    native_->dockWidth = std::max(0, s.value(QStringLiteral("dockWidth"), 0).toInt());
    const char* keys[2] = {"normalRect", "overlayRect"};
    for (int i = 0; i < 2; ++i) {
        const QRect r = s.value(QLatin1String(keys[i])).toRect();
        if (r.width() < 200 || r.height() < 150) continue;
        native_->saved[i] = RECT{r.left(), r.top(), r.left() + r.width(), r.top() + r.height()};
        native_->hasSaved[i] = true;
    }
}

void MapPopup::saveState() {
    if (!stateLoaded_) return;
    QSettings s(QString::fromStdWString((dataDirectory_ / L"map-popup.ini").wstring()), QSettings::IniFormat);
    s.remove(QStringLiteral("overlay"));
    s.setValue(QStringLiteral("mode"), native_->mode);
    s.setValue(QStringLiteral("opacityLevel"), native_->opacityLevel);
    if (native_->dockWidth > 0) s.setValue(QStringLiteral("dockWidth"), native_->dockWidth);
    const char* keys[2] = {"normalRect", "overlayRect"};
    for (int i = 0; i < 2; ++i) {
        if (!native_->hasSaved[i]) continue;
        const RECT& r = native_->saved[i];
        s.setValue(QLatin1String(keys[i]), QRect(r.left, r.top, r.right - r.left, r.bottom - r.top));
    }
}

void MapPopup::openExternally() {
    if (!QDesktopServices::openUrl(QUrl(QString::fromLatin1(kUrl))))
        veyra::log::warn("map", "could not open the map URL in the system browser");
}

// WebView2 unavailable (no runtime, blocked profile folder, ...): log once, close the
// empty popup, and fall back to the system browser for this and later presses.
void MapPopup::fail(const char* step, long hr) {
    veyra::log::warn("map", std::string("WebView2 ") + step + " failed " + hex(hr) + "; using the system browser");
    const bool wasOpen = isOpen();
    failed_ = true;
    if (native_) native_->release();
    if (wasOpen) {
        ShowWindow(native_->hwnd, SW_HIDE);
        if (const HWND owner = hwndOf(owner_)) SetForegroundWindow(owner);
        updateDockInset();
        emit openChanged();
        openExternally();
    }
}

}  // namespace veyra::ui
