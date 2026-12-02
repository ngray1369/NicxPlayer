// NicxPlayer Trophies page: PSN sign-in and the GTA VI trophy lookup.
// Ported from the GTA VI Trophy Tracker (src-tauri/src/psn.rs); see TrophyModel.h.
#include "veyra/ui/TrophyModel.h"
#include "veyra/ui/TrophyLogic.h"
#include "veyra/Log.h"

#include <QDesktopServices>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QUrl>
#include <QUrlQuery>

#include <algorithm>
#include <format>
#include <vector>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <wincred.h>

namespace veyra::ui {
namespace {

const QString kAuthBase = QStringLiteral("https://ca.account.sony.com/api/authz/v3/oauth");
const QString kTrophyBase = QStringLiteral("https://m.np.playstation.com/api/trophy");
const QString kProfileBase = QStringLiteral("https://us-prof.np.community.playstation.net/userProfile/v1/users");
const QString kClientId = QStringLiteral("09515159-7237-4370-9b40-3806e67c0891");
const QByteArray kClientBasic = "Basic MDk1MTUxNTktNzIzNy00MzcwLTliNDAtMzgwNmU2N2MwODkxOnVjUGprYTV0bnRCMktxc1A=";
const QString kRedirectUri = QStringLiteral("com.scee.psxandroid.scecompcall://redirect");
const QString kScope = QStringLiteral("psn:mobile.v2.core psn:clientapp");

// The Trophy Tracker stores the token with the Rust keyring crate (service "GTA VI
// Trophy Tracker", user "psn-npsso"): a generic credential named "<user>.<service>"
// whose blob is the token in UTF-16. Reading and writing the same entry lets both
// apps share one sign-in.
constexpr wchar_t kCredTarget[] = L"psn-npsso.GTA VI Trophy Tracker";
constexpr wchar_t kCredUser[] = L"psn-npsso";

QString readStoredNpsso() {
    PCREDENTIALW cred = nullptr;
    if (!CredReadW(kCredTarget, CRED_TYPE_GENERIC, 0, &cred)) return {};
    QString text;
    if (cred->CredentialBlob && cred->CredentialBlobSize % sizeof(wchar_t) == 0)
        text = QString::fromWCharArray(reinterpret_cast<const wchar_t*>(cred->CredentialBlob), int(cred->CredentialBlobSize / sizeof(wchar_t)));
    CredFree(cred);
    const auto clean = trophy::cleanNpsso(text.toStdString());
    return clean ? QString::fromStdString(*clean) : QString{};
}
bool writeStoredNpsso(const QString& token) {
    std::wstring blob = token.toStdWString();
    CREDENTIALW cred{};
    cred.Type = CRED_TYPE_GENERIC;
    cred.TargetName = const_cast<wchar_t*>(kCredTarget);
    cred.UserName = const_cast<wchar_t*>(kCredUser);
    cred.CredentialBlobSize = DWORD(blob.size() * sizeof(wchar_t));
    cred.CredentialBlob = reinterpret_cast<LPBYTE>(blob.data());
    cred.Persist = CRED_PERSIST_ENTERPRISE;
    const bool ok = CredWriteW(&cred, 0) != FALSE;
    SecureZeroMemory(blob.data(), blob.size() * sizeof(wchar_t));
    return ok;
}
void deleteStoredNpsso() { CredDeleteW(kCredTarget, CRED_TYPE_GENERIC, 0); }

// x-www-form-urlencoded with every reserved character escaped (QUrlQuery leaves '+').
QByteArray formBody(const QList<QPair<QString, QString>>& form) {
    QByteArray body;
    for (const auto& [key, value] : form) {
        if (!body.isEmpty()) body += '&';
        body += QUrl::toPercentEncoding(key) + '=' + QUrl::toPercentEncoding(value);
    }
    return body;
}

// PSN sends some numbers as strings and some as numbers.
QString numStr(const QJsonValue& v) {
    if (v.isString()) return v.toString();
    if (v.isDouble()) return v.toVariant().toString();
    return {};
}

} // namespace

struct TrophyModel::Auth {
    QString npsso;
    QString accessToken;
    QString refreshToken;
    qint64 accessExpiresMs = 0;
    qint64 refreshExpiresMs = 0;
};

TrophyModel::TrophyModel(std::filesystem::path dataDirectory, QObject* parent)
    : QObject(parent), dataDirectory_(std::move(dataDirectory)), net_(new QNetworkAccessManager(this)) {
    loadState();
    npsso_ = readStoredNpsso();
    veyra::log::info("trophies", std::format("ready onlineIdSaved={} tokenSaved={}", !onlineId_.isEmpty(), !npsso_.isEmpty()));
}
TrophyModel::~TrophyModel() = default;

void TrophyModel::loadState() {
    const QSettings ini(QString::fromStdWString((dataDirectory_ / L"trophies.ini").wstring()), QSettings::IniFormat);
    const auto id = ini.value(QStringLiteral("onlineId")).toString().trimmed();
    onlineId_ = trophy::validOnlineId(id.toStdString()) ? id : QString{};
}
void TrophyModel::saveState() const {
    QSettings ini(QString::fromStdWString((dataDirectory_ / L"trophies.ini").wstring()), QSettings::IniFormat);
    ini.setValue(QStringLiteral("onlineId"), onlineId_);
}

bool TrophyModel::validOnlineId(const QString& id) const { return trophy::validOnlineId(id.trimmed().toStdString()); }

void TrophyModel::setOnlineId(const QString& value) {
    const auto id = value.trimmed();
    if (id == onlineId_ || !trophy::validOnlineId(id.toStdString())) return;
    onlineId_ = id;
    saveState();
    // Another player's list must not stay on screen under the new ID.
    ++generation_;
    busy_ = false; loaded_ = false; error_.clear(); errorCode_.clear();
    player_.clear(); game_.clear(); counts_.clear(); trophies_.clear(); updated_ = {};
    emit changed();
}

QNetworkRequest TrophyModel::request(const QUrl& url) const {
    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("Mozilla/5.0 (Windows NT 10.0; Win64; x64)"));
    req.setRawHeader("Accept-Language", "en-US");
    req.setTransferTimeout(30000);
    // No cookie jar: Sony's sign-in answers set cookies, and with the default
    // automatic handling Qt replaces the "Cookie: npsso=..." header of every later
    // request to that host with the stored ones, so a pasted token never reached
    // Sony after the first attempt. Cookies here are only ever the NPSSO we set.
    req.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    req.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    return req;
}

void TrophyModel::fail(int generation, const QString& code, const QString& message) {
    if (generation != generation_) return;
    busy_ = false;
    errorCode_ = code;
    error_ = message;
    veyra::log::warn("trophies", std::format("lookup failed code={}", code.toStdString()));
    emit changed();
}

void TrophyModel::failPsn(int generation, int status, const QByteArray& body) {
    if (status == 0) { fail(generation, QStringLiteral("NETWORK"), tr("无法连接 PlayStation Network，请检查网络")); return; }
    const auto err = QJsonDocument::fromJson(body).object().value(QStringLiteral("error")).toObject();
    const auto message = err.value(QStringLiteral("message")).toString();
    if (trophy::isPrivateError(status, err.value(QStringLiteral("code")).toVariant().toLongLong(), message.toStdString()))
        fail(generation, QStringLiteral("PRIVATE"), tr("该账号的奖杯为私密；请在 PlayStation 隐私设置中把奖杯设为“任何人”"));
    else
        fail(generation, QStringLiteral("PSN_ERROR"), tr("PlayStation Network 返回错误，请稍后再试"));
}

// GET -> (HTTP status, body); status 0 when PSN could not be reached. Sony sometimes
// returns {"error":{...}} with 200, so callers check the body as well.
void TrophyModel::getJson(const QString& url, const QList<QPair<QString, QString>>& query, const QString& bearer, JsonFn done) {
    QUrl target(url);
    if (!query.isEmpty()) {
        QUrlQuery q;
        for (const auto& [k, v] : query) q.addQueryItem(k, v);
        target.setQuery(q);
    }
    auto req = request(target);
    req.setRawHeader("Authorization", "Bearer " + bearer.toUtf8());
    auto* reply = net_->get(req);
    connect(reply, &QNetworkReply::finished, this, [reply, done = std::move(done)] {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        done(status, reply->readAll());
    });
}

static bool psnOk(int status, const QByteArray& body) {
    return status >= 200 && status < 300 && !QJsonDocument::fromJson(body).object().contains(QStringLiteral("error"));
}

// Sign-in step 1: NPSSO cookie -> one-time code, read from the redirect to the app scheme.
void TrophyModel::accessCode(const QString& npsso, int generation, std::function<void(const QString&)> done,
                             std::function<void(const QString&, const QString&)> failed) {
    QUrl url(kAuthBase + QStringLiteral("/authorize"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("access_type"), QStringLiteral("offline"));
    q.addQueryItem(QStringLiteral("client_id"), kClientId);
    q.addQueryItem(QStringLiteral("redirect_uri"), kRedirectUri);
    q.addQueryItem(QStringLiteral("response_type"), QStringLiteral("code"));
    q.addQueryItem(QStringLiteral("scope"), kScope);
    url.setQuery(q);
    auto req = request(url);
    // The redirect goes to an app:// scheme; read it instead of following it.
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    req.setRawHeader("Cookie", "npsso=" + npsso.toUtf8());
    auto* reply = net_->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, generation, done = std::move(done), failed = std::move(failed)] {
        reply->deleteLater();
        Q_UNUSED(generation);
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const auto location = QString::fromUtf8(reply->rawHeader("Location"));
        // Diagnostics without secrets: status, transport error and where Sony redirected
        // (scheme/host/path only; the query carries the one-time code).
        const QUrl where(location);
        veyra::log::info("trophies", std::format("authorize status={} netError={} redirect={}{}{} hasCode={}",
            status, int(reply->error()), where.scheme().toStdString(), where.isEmpty() ? "" : "://",
            (where.host() + where.path()).toStdString(), location.contains(QStringLiteral("?code="))));
        if (status == 0) { failed(QStringLiteral("NETWORK"), tr("无法连接 PlayStation Network，请检查网络")); return; }
        const auto code = location.contains(QStringLiteral("?code="))
            ? QUrlQuery(QUrl(location).query()).queryItemValue(QStringLiteral("code"), QUrl::FullyDecoded) : QString{};
        if (code.isEmpty()) { failed(QStringLiteral("BAD_TOKEN"), tr("PlayStation 令牌无效或已过期，请重新获取并保存")); return; }
        done(code);
    });
}

// Sign-in step 2: a code or refresh token -> access tokens.
void TrophyModel::tokenRequest(const QList<QPair<QString, QString>>& form, int generation, TokenFn done) {
    auto req = request(QUrl(kAuthBase + QStringLiteral("/token")));
    req.setRawHeader("Authorization", kClientBasic);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
    auto* reply = net_->post(req, formBody(form));
    const QString npsso = npsso_;
    connect(reply, &QNetworkReply::finished, this, [this, reply, generation, npsso, done = std::move(done)] {
        reply->deleteLater();
        if (generation != generation_) return;
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 0) { fail(generation, QStringLiteral("NETWORK"), tr("无法连接 PlayStation Network，请检查网络")); return; }
        const auto body = QJsonDocument::fromJson(reply->readAll()).object();
        const auto access = body.value(QStringLiteral("access_token")).toString();
        if (access.isEmpty()) {
            veyra::log::warn("trophies", std::format("token request refused status={} error={}", status,
                body.value(QStringLiteral("error")).toString().toStdString()));
            auth_.reset();
            fail(generation, QStringLiteral("BAD_TOKEN"), tr("PlayStation 令牌无效或已过期，请重新获取并保存"));
            return;
        }
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        auto auth = std::make_unique<Auth>();
        auth->npsso = npsso;
        auth->accessToken = access;
        auth->refreshToken = body.value(QStringLiteral("refresh_token")).toString();
        auth->accessExpiresMs = now + qint64(body.value(QStringLiteral("expires_in")).toDouble(3600)) * 1000;
        auth->refreshExpiresMs = now + qint64(body.value(QStringLiteral("refresh_token_expires_in")).toDouble(0)) * 1000;
        auth_ = std::move(auth);
        done(access);
    });
}

void TrophyModel::withAccessToken(int generation, TokenFn done) {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    constexpr qint64 margin = 60 * 1000;
    if (auth_ && auth_->npsso != npsso_) auth_.reset();   // token changed
    if (auth_ && now + margin < auth_->accessExpiresMs) { done(auth_->accessToken); return; }
    if (auth_ && !auth_->refreshToken.isEmpty() && now + margin < auth_->refreshExpiresMs) {
        tokenRequest({{QStringLiteral("refresh_token"), auth_->refreshToken}, {QStringLiteral("grant_type"), QStringLiteral("refresh_token")},
                      {QStringLiteral("token_format"), QStringLiteral("jwt")}, {QStringLiteral("scope"), kScope}},
                     generation, std::move(done));
        return;
    }
    accessCode(npsso_, generation,
        [this, generation, done = std::move(done)](const QString& code) mutable {
            if (generation != generation_) return;
            tokenRequest({{QStringLiteral("code"), code}, {QStringLiteral("redirect_uri"), kRedirectUri},
                          {QStringLiteral("grant_type"), QStringLiteral("authorization_code")}, {QStringLiteral("token_format"), QStringLiteral("jwt")}},
                         generation, std::move(done));
        },
        [this, generation](const QString& code, const QString& message) { fail(generation, code, message); });
}

void TrophyModel::refresh() {
    if (onlineId_.isEmpty()) { fail(++generation_, QStringLiteral("NO_ID"), tr("请先填写你的 PlayStation 在线 ID")); return; }
    if (npsso_.isEmpty()) { fail(++generation_, QStringLiteral("NO_TOKEN"), tr("还没有连接 PlayStation 账号，请先保存 NPSSO 令牌")); return; }
    const int generation = ++generation_;
    busy_ = true;
    error_.clear(); errorCode_.clear();
    emit changed();
    const QString onlineId = onlineId_;
    withAccessToken(generation, [this, generation, onlineId](const QString& token) {
        // 1. Online ID -> account.
        getJson(kProfileBase + QLatin1Char('/') + onlineId + QStringLiteral("/profile2"),
                {{QStringLiteral("fields"), QStringLiteral("npId,onlineId,accountId,avatarUrls")}}, token,
                [this, generation, onlineId, token](int status, const QByteArray& body) {
            if (generation != generation_) return;
            if (status == 0) { failPsn(generation, status, body); return; }
            const auto profile = QJsonDocument::fromJson(body).object().value(QStringLiteral("profile")).toObject();
            const auto accountId = profile.value(QStringLiteral("accountId")).toString();
            if (!psnOk(status, body) || accountId.isEmpty()) {
                fail(generation, QStringLiteral("USER_NOT_FOUND"), tr("找不到在线 ID 为“%1”的 PlayStation 账号").arg(onlineId));
                return;
            }
            QVariantMap player{{QStringLiteral("onlineId"), profile.value(QStringLiteral("onlineId")).toString(onlineId)}};
            const auto avatars = profile.value(QStringLiteral("avatarUrls")).toArray();
            if (!avatars.isEmpty()) player[QStringLiteral("avatar")] = avatars.last().toObject().value(QStringLiteral("avatarUrl")).toString();
            // 2. GTA VI in the played list.
            findGta6(generation, token, accountId, 0, [this, generation, token, accountId, player](const QVariantMap& title) {
                if (title.isEmpty()) {
                    fail(generation, QStringLiteral("NOT_PLAYED"),
                         tr("%1 还没有玩过 GTA VI（或奖杯尚未同步）；启动一次游戏后就会出现").arg(player.value(QStringLiteral("onlineId")).toString()));
                    return;
                }
                const auto npId = title.value(QStringLiteral("npCommunicationId")).toString();
                const auto serviceOverride = qEnvironmentVariable("GTA6_NP_SERVICE_NAME").trimmed();
                const auto service = !serviceOverride.isEmpty() ? serviceOverride
                    : title.value(QStringLiteral("npServiceName")).toString().isEmpty() ? QStringLiteral("trophy2")
                    : title.value(QStringLiteral("npServiceName")).toString();
                const QVariantMap game{
                    {QStringLiteral("name"), title.value(QStringLiteral("trophyTitleName"), QStringLiteral("Grand Theft Auto VI"))},
                    {QStringLiteral("icon"), title.value(QStringLiteral("trophyTitleIconUrl"))},
                    {QStringLiteral("platform"), title.value(QStringLiteral("trophyTitlePlatform"))},
                    {QStringLiteral("progress"), title.value(QStringLiteral("progress"))}};
                const QList<QPair<QString, QString>> svc{{QStringLiteral("npServiceName"), service}};
                // 3. Trophy definitions, then what this player earned.
                getJson(kTrophyBase + QStringLiteral("/v1/npCommunicationIds/") + npId + QStringLiteral("/trophyGroups/all/trophies"), svc, token,
                        [this, generation, token, accountId, npId, svc, player, game](int status, const QByteArray& defs) {
                    if (generation != generation_) return;
                    if (!psnOk(status, defs)) { failPsn(generation, status, defs); return; }
                    getJson(kTrophyBase + QStringLiteral("/v1/users/") + accountId + QStringLiteral("/npCommunicationIds/") + npId +
                                QStringLiteral("/trophyGroups/all/trophies"), svc, token,
                            [this, generation, player, game, defs](int status, const QByteArray& earned) {
                        if (generation != generation_) return;
                        if (!psnOk(status, earned)) { failPsn(generation, status, earned); return; }
                        finish(generation, player, game, defs, earned);
                    });
                });
            });
        });
    });
}

void TrophyModel::findGta6(int generation, const QString& token, const QString& accountId, int offset,
                           std::function<void(const QVariantMap&)> done) {
    getJson(kTrophyBase + QStringLiteral("/v1/users/") + accountId + QStringLiteral("/trophyTitles"),
            {{QStringLiteral("limit"), QStringLiteral("200")}, {QStringLiteral("offset"), QString::number(offset)}}, token,
            [this, generation, token, accountId, offset, done = std::move(done)](int status, const QByteArray& body) mutable {
        if (generation != generation_) return;
        if (!psnOk(status, body)) { failPsn(generation, status, body); return; }
        const auto page = QJsonDocument::fromJson(body).object();
        const auto idOverride = qEnvironmentVariable("GTA6_NP_COMMUNICATION_ID").trimmed();
        for (const auto& value : page.value(QStringLiteral("trophyTitles")).toArray()) {
            const auto title = value.toObject();
            const bool hit = !idOverride.isEmpty()
                ? title.value(QStringLiteral("npCommunicationId")).toString() == idOverride
                : trophy::isGta6(title.value(QStringLiteral("trophyTitleName")).toString().toStdString());
            if (hit) { done(title.toVariantMap()); return; }
        }
        const int next = page.value(QStringLiteral("nextOffset")).toInt(-1);
        if (next > offset) findGta6(generation, token, accountId, next, std::move(done));
        else done({});
    });
}

void TrophyModel::finish(int generation, const QVariantMap& player, const QVariantMap& game, const QByteArray& defsBody, const QByteArray& earnedBody) {
    if (generation != generation_) return;
    QHash<qint64, QJsonObject> earnedById;
    for (const auto& value : QJsonDocument::fromJson(earnedBody).object().value(QStringLiteral("trophies")).toArray()) {
        const auto e = value.toObject();
        earnedById.insert(e.value(QStringLiteral("trophyId")).toVariant().toLongLong(), e);
    }
    struct Row { QVariantMap map; bool earned; QString earnedAt; int rank; qint64 id; };
    std::vector<Row> rows;
    QVariantMap counts;
    int earnedTotal = 0, total = 0;
    QHash<QString, QPair<int, int>> byType;
    for (const auto& value : QJsonDocument::fromJson(defsBody).object().value(QStringLiteral("trophies")).toArray()) {
        const auto d = value.toObject();
        const qint64 id = d.value(QStringLiteral("trophyId")).toVariant().toLongLong();
        const auto e = earnedById.value(id);
        const bool earned = e.value(QStringLiteral("earned")).toBool(false);
        const auto type = d.value(QStringLiteral("trophyType")).toString(QStringLiteral("bronze"));
        QVariantMap t{
            {QStringLiteral("id"), id},
            {QStringLiteral("name"), d.value(QStringLiteral("trophyName")).toString()},
            {QStringLiteral("detail"), d.value(QStringLiteral("trophyDetail")).toString()},
            {QStringLiteral("type"), type},
            {QStringLiteral("hidden"), d.value(QStringLiteral("trophyHidden")).toBool(false)},
            {QStringLiteral("icon"), d.value(QStringLiteral("trophyIconUrl")).toString()},
            {QStringLiteral("group"), d.value(QStringLiteral("trophyGroupId")).toString(QStringLiteral("default"))},
            {QStringLiteral("earned"), earned},
            {QStringLiteral("earnedAt"), e.value(QStringLiteral("earnedDateTime")).toString()},
            {QStringLiteral("earnedRate"), e.value(QStringLiteral("trophyEarnedRate")).toString()},
            {QStringLiteral("progress"), numStr(e.value(QStringLiteral("progress")))},
            {QStringLiteral("progressTarget"), numStr(d.value(QStringLiteral("trophyProgressTargetValue")))},
            {QStringLiteral("progressRate"), numStr(e.value(QStringLiteral("progressRate"))).toInt()}};
        rows.push_back({t, earned, t.value(QStringLiteral("earnedAt")).toString(), trophy::typeRank(type.toStdString()), id});
        ++total; if (earned) ++earnedTotal;
        auto& slot = byType[type];
        ++slot.second; if (earned) ++slot.first;
    }
    // Earned newest first, then still to do by grade and game order.
    std::stable_sort(rows.begin(), rows.end(), [](const Row& a, const Row& b) {
        if (a.earned != b.earned) return a.earned;
        if (a.earned) return a.earnedAt > b.earnedAt;
        if (a.rank != b.rank) return a.rank < b.rank;
        return a.id < b.id;
    });
    QVariantList list;
    for (auto& row : rows) list << row.map;
    counts[QStringLiteral("earned")] = earnedTotal;
    counts[QStringLiteral("total")] = total;
    for (const char* type : {"platinum", "gold", "silver", "bronze"}) {
        const auto slot = byType.value(QString::fromLatin1(type));
        counts[QString::fromLatin1(type)] = QVariantMap{{QStringLiteral("earned"), slot.first}, {QStringLiteral("total"), slot.second}};
    }
    busy_ = false; loaded_ = true;
    error_.clear(); errorCode_.clear();
    player_ = player; game_ = game; trophies_ = list; counts_ = counts;
    updated_ = QDateTime::currentDateTime();
    veyra::log::info("trophies", std::format("lookup ok earned={}/{}", earnedTotal, total));
    emit changed();
}

void TrophyModel::saveToken(const QString& text) {
    QString candidate = text.trimmed();
    // The whole {"npsso":"...","expires_in":N} line Sony shows is fine too.
    const auto json = QJsonDocument::fromJson(candidate.toUtf8()).object();
    if (json.contains(QStringLiteral("npsso"))) candidate = json.value(QStringLiteral("npsso")).toString();
    const auto clean = trophy::cleanNpsso(candidate.toStdString());
    if (!clean) { emit notice(tr("这不像 NPSSO 令牌：应为 64 位字母和数字"), true); return; }
    const auto token = QString::fromStdString(*clean);
    const int generation = ++tokenGeneration_;
    savingToken_ = true;
    emit changed();
    accessCode(token, generation,
        [this, generation, token](const QString&) {
            if (generation != tokenGeneration_) return;
            savingToken_ = false;
            if (!writeStoredNpsso(token)) { emit changed(); emit notice(tr("无法把令牌保存到 Windows 凭据管理器"), true); return; }
            npsso_ = token;
            auth_.reset();
            veyra::log::info("trophies", "token verified and saved to Credential Manager");
            emit changed();
            emit notice(tr("令牌已保存，已连接 PlayStation"), false);
            if (!onlineId_.isEmpty()) refresh();
        },
        [this, generation](const QString& code, const QString& message) {
            if (generation != tokenGeneration_) return;
            savingToken_ = false;
            emit changed();
            emit notice(code == QStringLiteral("NETWORK") ? message : tr("PlayStation 未接受此令牌，请重新登录后复制新的令牌"), true);
        });
}

void TrophyModel::clearToken() {
    deleteStoredNpsso();
    npsso_.clear();
    auth_.reset();
    ++generation_; ++tokenGeneration_;
    busy_ = false; savingToken_ = false;
    veyra::log::info("trophies", "token removed");
    emit changed();
    emit notice(tr("已断开 PlayStation 账号"), false);
}

void TrophyModel::openTokenHelp() {
    QDesktopServices::openUrl(QUrl(QStringLiteral("https://www.playstation.com")));
    QDesktopServices::openUrl(QUrl(QStringLiteral("https://ca.account.sony.com/api/v1/ssocookie")));
}

} // namespace veyra::ui
