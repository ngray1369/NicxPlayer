#include "veyra/ui/DiscordPresence.h"
#include "veyra/ui/DiscordIpc.h"
#include "veyra/Log.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QJsonDocument>
#include <QSettings>
#include <QUrl>
#include <format>

#ifndef NICX_DISCORD_CLIENT_ID
#define NICX_DISCORD_CLIENT_ID ""
#endif

namespace veyra::ui {
namespace {
constexpr int retryMs = 60 * 1000;
constexpr int minGapMs = 15 * 1000;   // Discord allows 5 updates per 20 s; stay well under
constexpr int lastPipe = 9;

QString clientId() { return QStringLiteral(NICX_DISCORD_CLIENT_ID); }
QString field(const QString& text) {
    return QString::fromStdString(discord::field(text.toStdString()));
}
QString iniPath(const std::filesystem::path& dir) {
    return QString::fromStdWString((dir / L"discord.ini").wstring());
}
} // namespace

DiscordPresence::DiscordPresence(std::filesystem::path dataDirectory, QObject* parent)
    : QObject(parent), dataDirectory_(std::move(dataDirectory)) {
    enabled_ = QSettings(iniPath(dataDirectory_), QSettings::IniFormat).value(QStringLiteral("enabled"), true).toBool();
    retry_.setSingleShot(true);
    retry_.setInterval(retryMs);
    connect(&retry_, &QTimer::timeout, this, [this] { pipe_ = 0; connectPipe(); });
    throttle_.setSingleShot(true);
    connect(&throttle_, &QTimer::timeout, this, &DiscordPresence::pushActivity);
    connect(&socket_, &QLocalSocket::connected, this, &DiscordPresence::onConnected);
    connect(&socket_, &QLocalSocket::readyRead, this, &DiscordPresence::onReadyRead);
    connect(&socket_, &QLocalSocket::disconnected, this, &DiscordPresence::onSocketGone);
    connect(&socket_, &QLocalSocket::errorOccurred, this, [this](QLocalSocket::LocalSocketError) {
        // Not this pipe number: Discord (or its PTB/Canary build) may use the next one.
        if (!ready_ && !closing_ && pipe_ < lastPipe && socket_.state() != QLocalSocket::ConnectedState) {
            ++pipe_;
            QTimer::singleShot(0, this, &DiscordPresence::connectPipe);
            return;
        }
        onSocketGone();
    });
    veyra::log::info("discord", std::format("ready available={} enabled={}", available(), enabled_));
    if (available() && enabled_) QTimer::singleShot(3000, this, [this] { pipe_ = 0; connectPipe(); });
}

DiscordPresence::~DiscordPresence() {
    closing_ = true;
    retry_.stop();
    throttle_.stop();
    socket_.disconnect(this);
    socket_.abort();
}

bool DiscordPresence::available() { return !clientId().isEmpty(); }

void DiscordPresence::setEnabled(bool on) {
    if (on == enabled_) return;
    enabled_ = on;
    saveState();
    veyra::log::info("discord", std::format("status {}", on ? "on" : "off"));
    if (on) {
        pipe_ = 0;
        connectPipe();
    } else {
        retry_.stop();
        throttle_.stop();
        // Leaving the pipe clears the status in Discord.
        closing_ = true;
        socket_.abort();
        closing_ = false;
        ready_ = false;
        buffer_.clear();
        lastSent_.clear();
    }
    emit changed();
}

void DiscordPresence::saveState() const {
    QSettings(iniPath(dataDirectory_), QSettings::IniFormat).setValue(QStringLiteral("enabled"), enabled_);
}

void DiscordPresence::setTrophies(const QString& game, const QString& iconUrl, int earned, int total) {
    if (game == game_ && iconUrl == icon_ && earned == earned_ && total == total_) return;
    game_ = game;
    icon_ = iconUrl;
    earned_ = earned;
    total_ = total;
    pushActivity();
}

void DiscordPresence::connectPipe() {
    if (!available() || !enabled_ || closing_ || socket_.state() != QLocalSocket::UnconnectedState) return;
    buffer_.clear();
    socket_.connectToServer(QStringLiteral("discord-ipc-%1").arg(pipe_));
}

void DiscordPresence::onConnected() {
    write(quint32(discord::Op::Handshake), QJsonObject{{"v", 1}, {"client_id", clientId()}});
}

void DiscordPresence::onSocketGone() {
    const bool was = ready_;
    ready_ = false;
    buffer_.clear();
    lastSent_.clear();
    if (socket_.state() != QLocalSocket::UnconnectedState) socket_.abort();
    if (was) {
        veyra::log::info("discord", "disconnected");
        emit changed();
    }
    if (available() && enabled_ && !closing_ && !retry_.isActive()) retry_.start();
}

void DiscordPresence::onReadyRead() {
    buffer_ += socket_.readAll();
    while (true) {
        const auto header = discord::readHeader(std::string_view(buffer_.constData(), size_t(buffer_.size())));
        if (!header) return;
        if (header->length > discord::maxPayload) {
            veyra::log::warn("discord", "oversized message; reconnecting");
            onSocketGone();
            return;
        }
        if (buffer_.size() < 8 + qsizetype(header->length)) return;
        const QByteArray payload = buffer_.mid(8, header->length);
        buffer_.remove(0, 8 + header->length);
        handle(header->op, payload);
        if (socket_.state() != QLocalSocket::ConnectedState) return;
    }
}

void DiscordPresence::handle(quint32 op, const QByteArray& payload) {
    switch (discord::Op(op)) {
    case discord::Op::Ping:
        socket_.write(QByteArray::fromStdString(discord::frame(discord::Op::Pong, payload.toStdString())));
        return;
    case discord::Op::Close:
        veyra::log::warn("discord", std::format("closed by Discord: {}", payload.left(200).toStdString()));
        onSocketGone();
        return;
    case discord::Op::Frame: {
        const auto message = QJsonDocument::fromJson(payload).object();
        const auto event = message.value(QStringLiteral("evt")).toString();
        if (event == QStringLiteral("READY")) {
            ready_ = true;
            veyra::log::info("discord", std::format("connected pipe={}", pipe_));
            emit changed();
            lastSent_.clear();
            pushActivity();
        } else if (event == QStringLiteral("ERROR")) {
            veyra::log::warn("discord", std::format("error: {}",
                QJsonDocument(message.value(QStringLiteral("data")).toObject()).toJson(QJsonDocument::Compact).left(200).toStdString()));
            // The likeliest refusal is the game icon link; try once more without it.
            if (!noImage_ && message.value(QStringLiteral("cmd")).toString() == QStringLiteral("SET_ACTIVITY")) {
                noImage_ = true;
                lastSent_.clear();
                lastSentMs_ = 0;
                pushActivity();
            }
        }
        return;
    }
    default:
        return;
    }
}

void DiscordPresence::write(quint32 op, const QJsonObject& body) {
    const QByteArray json = QJsonDocument(body).toJson(QJsonDocument::Compact);
    socket_.write(QByteArray::fromStdString(discord::frame(discord::Op(op), json.toStdString())));
}

QJsonObject DiscordPresence::activity() const {
    // Always "Playing NicxPlayer" (the Discord application's name); the trophy lines
    // are added when the Trophies page has loaded the player's progress.
    QJsonObject result{{"instance", false}};
    const QString details = field(game_);
    const QString state = QString::fromStdString(discord::trophyLine(earned_, total_));
    if (!details.isEmpty() && !state.isEmpty()) {
        result.insert(QStringLiteral("details"), details);
        result.insert(QStringLiteral("state"), state);
        const QUrl icon(icon_);
        if (!noImage_ && icon.scheme() == QStringLiteral("https") && icon_.size() <= 256)
            result.insert(QStringLiteral("assets"), QJsonObject{{"large_image", icon_}, {"large_text", details}});
    }
    return result;
}

void DiscordPresence::pushActivity() {
    if (!ready_ || !enabled_) return;
    const QJsonObject args{{"pid", qint64(QCoreApplication::applicationPid())}, {"activity", activity()}};
    const QByteArray key = QJsonDocument(args).toJson(QJsonDocument::Compact);
    if (key == lastSent_) return;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (lastSentMs_ && now - lastSentMs_ < minGapMs) {
        if (!throttle_.isActive()) throttle_.start(int(minGapMs - (now - lastSentMs_)));
        return;
    }
    write(quint32(discord::Op::Frame), QJsonObject{{"cmd", "SET_ACTIVITY"}, {"args", args},
                                                     {"nonce", QString::number(++nonce_)}});
    lastSent_ = key;
    lastSentMs_ = now;
    veyra::log::info("discord", std::format("status sent trophies={}", total_ > 0 ? "yes" : "no"));
}

} // namespace veyra::ui
