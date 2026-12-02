#pragma once
// nicx Discord status (user request 2026-12-02): shows "Playing NicxPlayer" on the
// player's Discord profile, with their GTA VI trophy progress when the Trophies page
// has it ("Grand Theft Auto VI" / "41 / 57 trophies", the game's icon).
//
// Talks to the Discord desktop app over its local pipe (\\.\pipe\discord-ipc-0..9)
// with QLocalSocket; no Discord SDK. Nothing is sent anywhere else, and nothing
// happens when Discord is not running: the connection is retried every minute.
// The Discord application id comes from CMake NICX_DISCORD_CLIENT_ID; without one
// the feature is off. On by default; the switch is saved in <data-dir>/discord.ini.
#include <QJsonObject>
#include <QLocalSocket>
#include <QObject>
#include <QString>
#include <QTimer>
#include <filesystem>

namespace veyra::ui {

class DiscordPresence final : public QObject {
    Q_OBJECT
    // The build has a Discord application id.
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    // Discord answered the handshake (its desktop app is running).
    Q_PROPERTY(bool connected READ connected NOTIFY changed)
public:
    explicit DiscordPresence(std::filesystem::path dataDirectory, QObject* parent = nullptr);
    ~DiscordPresence() override;

    static bool available();
    bool enabled() const { return enabled_; }
    void setEnabled(bool on);
    bool connected() const { return ready_; }

    // What the Trophies page knows; an empty game or total 0 shows just the app.
    void setTrophies(const QString& game, const QString& iconUrl, int earned, int total);

signals:
    void changed();

private:
    void connectPipe();
    void onConnected();
    void onReadyRead();
    void onSocketGone();
    void handle(quint32 op, const QByteArray& payload);
    void write(quint32 op, const QJsonObject& body);
    void pushActivity();
    QJsonObject activity() const;
    void saveState() const;

    std::filesystem::path dataDirectory_;
    QLocalSocket socket_;
    QTimer retry_;      // reconnect while Discord is closed
    QTimer throttle_;   // at most one status update every 15 s
    QByteArray buffer_;
    int pipe_ = 0;
    bool enabled_ = true;
    bool ready_ = false;
    bool closing_ = false;
    bool noImage_ = false;   // Discord refused the game icon link: send text only
    quint64 nonce_ = 0;
    qint64 lastSentMs_ = 0;
    QByteArray lastSent_;
    QString game_, icon_;
    int earned_ = 0, total_ = 0;
};

} // namespace veyra::ui
