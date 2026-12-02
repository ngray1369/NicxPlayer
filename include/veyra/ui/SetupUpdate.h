#pragma once
// nicx in-app updates (2026-12-02): in a Setup installation, "Update now" downloads
// the release's NicxPlayer-<version>-win64-setup.exe, checks its size and SHA-256
// against what GitHub reports for that asset, runs it silently and closes the app.
// The installer replaces the files and reopens NicxPlayer (/RELAUNCH=1, see
// scripts/installer/NicxPlayer.iss).
//
// Offered only when the program folder holds the installer's marker file, and only
// for release data read directly from api.github.com (never through a mirror), so
// the digest comes from the same place as the release itself. Development builds
// keep the "view update" link instead.
#include <QByteArray>
#include <QCryptographicHash>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QSaveFile>
#include <QString>
#include <QUrl>
#include <memory>
#include <optional>

class QNetworkReply;

namespace veyra::ui {

struct SetupAsset {
    QString version;
    QString name;
    QUrl url;
    QByteArray sha256;   // 32 raw bytes
    qint64 size = 0;
};

// The "NicxPlayer-<version>-win64-setup.exe" asset of a GitHub release object (the
// releases/latest API answer) for `repository` ("owner/name"). Empty when the asset
// is missing, has no "sha256:" digest, has an unusable size, or its download URL is
// not https://github.com/<repository>/releases/download/v<version>/<name>.
std::optional<SetupAsset> pickSetupAsset(const QJsonObject& release, const QString& version,
                                         const QString& repository);

class SetupUpdate final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool downloading READ downloading NOTIFY changed)
    Q_PROPERTY(bool installing READ installing NOTIFY changed)
    Q_PROPERTY(int progress READ progress NOTIFY changed)
    Q_PROPERTY(QString version READ version NOTIFY changed)
    Q_PROPERTY(QString sizeText READ sizeText NOTIFY changed)
public:
    explicit SetupUpdate(QObject* parent = nullptr);
    ~SetupUpdate() override;

    // True when this program was installed by the NicxPlayer Setup.
    static bool installedBySetup();

    bool available() const { return asset_.has_value() && !reply_ && !installing_; }
    bool downloading() const { return reply_ != nullptr; }
    bool installing() const { return installing_; }
    int progress() const;
    QString version() const { return asset_ ? asset_->version : QString{}; }
    QString sizeText() const;

    // The newer release's Setup, or nullopt when there is none to offer. Ignored
    // outside a Setup installation and while a download or install is under way.
    void setRelease(std::optional<SetupAsset> asset);

    // Download, verify, then run the installer and emit installLaunched().
    Q_INVOKABLE void start();
    Q_INVOKABLE void cancel();

signals:
    void changed();
    void notice(const QString& message, bool isError);
    // The installer is running: close the app so it can replace the files.
    void installLaunched();

private:
    void consume();
    void finish();
    void fail(const QString& message, const char* reason);

    QNetworkAccessManager network_;
    QPointer<QNetworkReply> reply_;
    std::optional<SetupAsset> asset_;
    std::unique_ptr<QSaveFile> file_;
    QCryptographicHash hash_{QCryptographicHash::Sha256};
    qint64 received_ = 0;
    int shownProgress_ = -1;
    const char* failure_ = nullptr;
    bool installing_ = false;
    bool canceled_ = false;
};

} // namespace veyra::ui
