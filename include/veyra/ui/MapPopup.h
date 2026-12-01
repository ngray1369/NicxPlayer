#pragma once
// GTA 6 Leonida map (Map Genie) in a popup window owned by the main Veyra window
// (user request 2026-11-30). M or Esc toggles it, inside Veyra and inside the map.
//
// The page runs in Microsoft Edge WebView2 when the build found the SDK
// (VEYRA_HAS_WEBVIEW2) and the runtime is installed; otherwise toggle() opens the
// same URL in the system browser. Nothing from the site is copied or cached by
// Veyra: the page is loaded live and WebView2 keeps its own profile under
// <data-dir>/webview2 so a Map Genie sign-in survives restarts.
//
// The popup is hidden, never destroyed, on close: pan, zoom and sign-in stay put
// and reopening is instant. It lives only on the GUI thread.
//
// nicx (2026-12-01): three modes, picked in the header.
//   Window  - centred over the app, closes when the app is clicked.
//   Overlay - a see-through panel (100/85/70 %) that stays up while you play.
//   Side    - docked in a strip on the right of the app window, below the top bar;
//             the app's pages and picture shrink to the rest (dockInset, read by
//             Main.qml). Only its left edge resizes; it follows the app window.
// Overlay and Side never take keyboard focus when they open, so the app's shortcuts
// keep working. Window and Overlay each remember their size and position; Side
// remembers its width. Saved in <data-dir>/map-popup.ini. The close key is the
// app's rebindable "map" shortcut (closeKey); Esc always closes.
#include <QObject>
#include <QPointer>
#include <QWindow>

#include <filesystem>
#include <memory>

namespace veyra::ui {

class MapPopup : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool open READ isOpen NOTIFY openChanged)
    Q_PROPERTY(bool overlay READ overlay WRITE setOverlay NOTIFY overlayChanged)
    Q_PROPERTY(int mode READ mode WRITE setMode NOTIFY overlayChanged)
    // Logical pixels the docked map covers on the right of the app (0 unless docked and open).
    Q_PROPERTY(int dockInset READ dockInset NOTIFY dockInsetChanged)
    // Logical pixels from the top of the app's client area where the docked map starts.
    Q_PROPERTY(int dockTop READ dockTop WRITE setDockTop NOTIFY dockTopChanged)
    // The app's map shortcut (QKeySequence portable text, "" = none).
    Q_PROPERTY(QString closeKey READ closeKey WRITE setCloseKey NOTIFY closeKeyChanged)
public:
    explicit MapPopup(std::filesystem::path dataDirectory, QObject* parent = nullptr);
    ~MapPopup() override;

    // The main window; the popup is owned by it (stays above it, minimizes with it).
    void setOwner(QWindow* owner);

    Q_INVOKABLE void toggle();
    Q_INVOKABLE void show();
    Q_INVOKABLE void hide();
    bool isOpen() const;
    enum Mode { Window = 0, Overlay = 1, Side = 2 };
    Q_ENUM(Mode)
    bool overlay() const;
    Q_INVOKABLE void setOverlay(bool on);
    int mode() const;
    Q_INVOKABLE void setMode(int mode);
    int dockInset() const;
    int dockTop() const { return dockTop_; }
    void setDockTop(int top);
    QString closeKey() const { return closeKey_; }
    void setCloseKey(const QString& key);
    void testPageKey();   // test only
    // Header button: next step of 100 / 85 / 70 % (overlay mode only).
    void cycleOpacity();

    static constexpr const char* kUrl = "https://mapgenie.io/grand-theft-auto-6/maps/leonida";

signals:
    void openChanged();
    void overlayChanged();
    void dockInsetChanged();
    void dockTopChanged();
    void closeKeyChanged();

private:
    struct Native;
    void openExternally();
    void fail(const char* step, long hr);
    void loadState();
    void saveState();
    void placeDocked();
    void dockResized(int physicalWidth);
    void updateDockInset();

    std::filesystem::path dataDirectory_;
    QPointer<QWindow> owner_;
    std::unique_ptr<Native> native_;
    bool failed_ = false;
    bool stateLoaded_ = false;
    int dockTop_ = 0;
    int dockInset_ = 0;
    int dockApplied_ = 0;   // logical width of the docked map as last placed
    QString closeKey_ = QStringLiteral("M");
};

}  // namespace veyra::ui
