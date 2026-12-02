#pragma once
// NicxPlayer Trophies page (user request 2026-12-01): the player's own GTA VI
// trophies from PlayStation Network, ported from the GTA VI Trophy Tracker.
//
// Unofficial: Sony has no public trophy API. This uses the endpoints the
// PlayStation app uses (as the community psn-api library does) and can break when
// Sony changes them. The NPSSO sign-in token lives in Windows Credential Manager
// under the same entry the Trophy Tracker app uses, so either app can save it and
// both read it. The token is never logged or written anywhere else. The Online ID
// is kept in <data-dir>/trophies.ini.
//
// All network work is asynchronous on the UI thread (QNetworkAccessManager).
#include <QDateTime>
#include <QList>
#include <QPair>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <filesystem>
#include <functional>
#include <memory>

class QNetworkAccessManager;
class QNetworkReply;
class QNetworkRequest;
class QUrl;

namespace veyra::ui {

class TrophyModel final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString onlineId READ onlineId WRITE setOnlineId NOTIFY changed)
    Q_PROPERTY(bool hasToken READ hasToken NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool savingToken READ savingToken NOTIFY changed)
    // Last lookup's problem, empty when the last lookup worked.
    // errorCode: NO_ID, NO_TOKEN, NETWORK, BAD_TOKEN, USER_NOT_FOUND, NOT_PLAYED, PRIVATE, PSN_ERROR.
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QString errorCode READ errorCode NOTIFY changed)
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
    // {onlineId, avatar}
    Q_PROPERTY(QVariantMap player READ player NOTIFY changed)
    // {name, icon, platform, progress}
    Q_PROPERTY(QVariantMap game READ game NOTIFY changed)
    // [{id, name, detail, type, hidden, icon, group, earned, earnedAt, earnedRate,
    //   progress, progressTarget, progressRate}] - earned newest first, then still to do
    //   in grade order (platinum, gold, silver, bronze).
    Q_PROPERTY(QVariantList trophies READ trophies NOTIFY changed)
    // {earned, total, platinum:{earned,total}, gold:{...}, silver:{...}, bronze:{...}}
    Q_PROPERTY(QVariantMap counts READ counts NOTIFY changed)
    Q_PROPERTY(QDateTime updated READ updated NOTIFY changed)

public:
    explicit TrophyModel(std::filesystem::path dataDirectory, QObject* parent = nullptr);
    ~TrophyModel() override;

    QString onlineId() const { return onlineId_; }
    void setOnlineId(const QString& id);
    bool hasToken() const { return !npsso_.isEmpty(); }
    bool busy() const { return busy_; }
    bool savingToken() const { return savingToken_; }
    QString error() const { return error_; }
    QString errorCode() const { return errorCode_; }
    bool loaded() const { return loaded_; }
    QVariantMap player() const { return player_; }
    QVariantMap game() const { return game_; }
    QVariantList trophies() const { return trophies_; }
    QVariantMap counts() const { return counts_; }
    QDateTime updated() const { return updated_; }

    // Looks up the saved Online ID's GTA VI trophies.
    Q_INVOKABLE void refresh();
    // Accepts the 64-character NPSSO or the whole {"npsso":"..."} line; checks it with
    // PlayStation before saving it. Reports through notice().
    Q_INVOKABLE void saveToken(const QString& text);
    Q_INVOKABLE void clearToken();
    // Opens the two pages needed to get an NPSSO in the default browser.
    Q_INVOKABLE void openTokenHelp();
    Q_INVOKABLE bool validOnlineId(const QString& id) const;

signals:
    void changed();
    void notice(const QString& message, bool error);

private:
    using TokenFn = std::function<void(const QString& accessToken)>;
    using JsonFn = std::function<void(int status, const QByteArray& body)>;
    struct Auth;

    QNetworkRequest request(const QUrl& url) const;
    void getJson(const QString& url, const QList<QPair<QString, QString>>& query, const QString& bearer, JsonFn done);
    void accessCode(const QString& npsso, int generation, std::function<void(const QString& code)> done,
                    std::function<void(const QString& code, const QString& message)> fail);
    void tokenRequest(const QList<QPair<QString, QString>>& form, int generation, TokenFn done);
    void withAccessToken(int generation, TokenFn done);
    void findGta6(int generation, const QString& token, const QString& accountId, int offset,
                  std::function<void(const QVariantMap& title)> done);
    void fail(int generation, const QString& code, const QString& message);
    void failPsn(int generation, int status, const QByteArray& body);
    void finish(int generation, const QVariantMap& player, const QVariantMap& game, const QByteArray& defs, const QByteArray& earned);
    void loadState();
    void saveState() const;

    std::filesystem::path dataDirectory_;
    QNetworkAccessManager* net_ = nullptr;
    std::unique_ptr<Auth> auth_;
    QString npsso_;
    QString onlineId_;
    int generation_ = 0;
    int tokenGeneration_ = 0;
    bool busy_ = false;
    bool savingToken_ = false;
    bool loaded_ = false;
    QString error_, errorCode_;
    QVariantMap player_, game_, counts_;
    QVariantList trophies_;
    QDateTime updated_;
};

} // namespace veyra::ui
