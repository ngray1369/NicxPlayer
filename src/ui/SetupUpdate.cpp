#include "veyra/ui/SetupUpdate.h"
#include "veyra/base/PortableUpdateManifest.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QLocale>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>

namespace veyra::ui {
namespace {
// Written by scripts/installer/package-nicxplayer.ps1 into every Setup installation.
constexpr auto installMarker = "nicxplayer-installation.txt";
constexpr auto installMarkerText = "NicxPlayer.Win64";

QString setupName(const QString& version) {
    return QStringLiteral("NicxPlayer-%1-win64-setup.exe").arg(version);
}
} // namespace

std::optional<SetupAsset> pickSetupAsset(const QJsonObject& release, const QString& version,
                                         const QString& repository) {
    if (version.isEmpty() || repository.isEmpty()) return {};
    const QString name = setupName(version);
    static const QRegularExpression digest(QStringLiteral("\\Asha256:([0-9a-f]{64})\\z"));
    for (const auto& value : release.value(QStringLiteral("assets")).toArray()) {
        const auto asset = value.toObject();
        if (asset.value(QStringLiteral("name")).toString() != name) continue;
        const QUrl url(asset.value(QStringLiteral("browser_download_url")).toString());
        const auto match = digest.match(asset.value(QStringLiteral("digest")).toString());
        const qint64 size = asset.value(QStringLiteral("size")).toInteger();
        const QString path = u'/' + repository + QStringLiteral("/releases/download/v") + version + u'/' + name;
        if (!match.hasMatch() || size <= 0 || size > portable::maxArchiveBytes
            || url.scheme() != QStringLiteral("https") || url.host() != QStringLiteral("github.com")
            || url.port(-1) != -1 || !url.userInfo().isEmpty() || url.hasQuery() || url.hasFragment()
            || url.path().compare(path, Qt::CaseInsensitive) != 0)
            return {};
        return SetupAsset{version, name, url, QByteArray::fromHex(match.captured(1).toLatin1()), size};
    }
    return {};
}

SetupUpdate::SetupUpdate(QObject* parent) : QObject(parent) {}

SetupUpdate::~SetupUpdate() {
    if (reply_) {
        reply_->disconnect(this);
        reply_->abort();
    }
    if (file_) file_->cancelWriting();
}

bool SetupUpdate::installedBySetup() {
    QFile marker(QDir(QCoreApplication::applicationDirPath()).filePath(QString::fromLatin1(installMarker)));
    return marker.open(QIODevice::ReadOnly)
        && marker.read(64).trimmed() == QByteArray(installMarkerText);
}

int SetupUpdate::progress() const {
    return asset_ && asset_->size > 0 ? int(received_ * 100 / asset_->size) : 0;
}

QString SetupUpdate::sizeText() const {
    return asset_ ? QLocale().formattedDataSize(asset_->size) : QString{};
}

void SetupUpdate::setRelease(std::optional<SetupAsset> asset) {
    if (reply_ || installing_) return;
    if (asset && !installedBySetup()) asset.reset();
    const bool had = asset_.has_value();
    asset_ = std::move(asset);
    if (asset_) qInfo().noquote() << "[setup-update] offered" << asset_->version << asset_->size;
    if (had || asset_) emit changed();
}

void SetupUpdate::start() {
    if (!available()) return;
    const QString folder = QDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation))
                               .filePath(QStringLiteral("NicxPlayer-update"));
    QDir(folder).removeRecursively();   // an earlier, finished or abandoned download
    if (!QDir().mkpath(folder)) { fail(tr("无法开始下载更新"), "temp-folder"); return; }
    file_ = std::make_unique<QSaveFile>(QDir(folder).filePath(asset_->name));
    if (!file_->open(QIODevice::WriteOnly)) { file_.reset(); fail(tr("无法开始下载更新"), "temp-file"); return; }
    hash_.reset();
    received_ = 0;
    shownProgress_ = -1;
    failure_ = nullptr;
    canceled_ = false;

    QNetworkRequest request(asset_->url);
    request.setRawHeader("User-Agent", "NicxPlayer-Update");
    // github.com answers with a redirect to its asset host; allow only that.
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::UserVerifiedRedirectPolicy);
    request.setMaximumRedirectsAllowed(5);
    request.setTransferTimeout(60000);   // 60 s without any data
    reply_ = network_.get(request);
    auto* reply = reply_.data();
    connect(reply, &QNetworkReply::redirected, this, [this, reply](const QUrl& url) {
        if (portable::allowedRedirect(url)) {
            emit reply->redirectAllowed();
        } else {
            failure_ = "redirect";
            reply->abort();
        }
    });
    connect(reply, &QIODevice::readyRead, this, &SetupUpdate::consume);
    connect(reply, &QNetworkReply::finished, this, &SetupUpdate::finish);
    qInfo().noquote() << "[setup-update] download" << asset_->version;
    emit changed();
}

void SetupUpdate::cancel() {
    if (!reply_) return;
    canceled_ = true;
    reply_->abort();
}

void SetupUpdate::consume() {
    if (!reply_ || !file_ || failure_) return;
    const QByteArray chunk = reply_->readAll();
    if (chunk.isEmpty()) return;
    received_ += chunk.size();
    if (received_ > asset_->size) {
        failure_ = "too-large";
        reply_->abort();
        return;
    }
    hash_.addData(chunk);
    if (file_->write(chunk) != chunk.size()) {
        failure_ = "write";
        reply_->abort();
        return;
    }
    if (const int shown = progress(); shown != shownProgress_) {
        shownProgress_ = shown;
        emit changed();
    }
}

void SetupUpdate::finish() {
    QNetworkReply* reply = reply_.data();
    if (!reply) return;
    if (!failure_ && reply->error() == QNetworkReply::NoError) consume();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const bool transferred = !failure_ && reply->error() == QNetworkReply::NoError && status == 200;
    reply_ = nullptr;
    reply->deleteLater();

    if (canceled_) {
        file_->cancelWriting();
        file_.reset();
        qInfo().noquote() << "[setup-update] canceled";
        emit changed();
        return;
    }
    if (!transferred) {
        file_->cancelWriting();
        file_.reset();
        if (!failure_) failure_ = "network";
        fail(tr("更新下载失败，请检查网络后重试"), failure_);
        return;
    }
    if (received_ != asset_->size || hash_.result() != asset_->sha256) {
        file_->cancelWriting();
        file_.reset();
        fail(tr("更新文件校验失败，已删除"), "digest");
        return;
    }
    if (!file_->commit()) {
        file_.reset();
        fail(tr("更新下载失败，请检查网络后重试"), "commit");
        return;
    }
    const QString setup = file_->fileName();
    file_.reset();

    // The installer closes anything still holding the files, installs over this
    // copy, and reopens NicxPlayer because of /RELAUNCH=1.
    installing_ = true;
    emit changed();
    const QStringList arguments{QStringLiteral("/VERYSILENT"), QStringLiteral("/SUPPRESSMSGBOXES"),
                                QStringLiteral("/NORESTART"), QStringLiteral("/RELAUNCH=1")};
    if (!QProcess::startDetached(setup, arguments)) {
        installing_ = false;
        fail(tr("无法启动更新安装程序"), "start");
        return;
    }
    qInfo().noquote() << "[setup-update] installer started" << asset_->version;
    emit notice(tr("正在安装更新，NicxPlayer 将自动重新打开…"), false);
    emit installLaunched();
}

void SetupUpdate::fail(const QString& message, const char* reason) {
    qInfo().noquote() << "[setup-update] failed" << reason;
    failure_ = nullptr;
    emit notice(message, true);
    emit changed();
}

} // namespace veyra::ui
