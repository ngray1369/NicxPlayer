#pragma once
// NicxPlayer Trophies page: the pure rules behind the PSN lookup, ported from the
// GTA VI Trophy Tracker (src-tauri/src/psn.rs, lib.rs). No Qt/Windows types, so the
// rules are unit-testable anywhere (tests/unit/TrophyLogicTests.cpp).
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace veyra::ui::trophy {

// "Grand Theft Auto VI", "Grand Theft Auto VI™", "GTA 6" - but not "Grand Theft
// Auto V", "VII" or "Vice City". Bytes outside ASCII letters/digits split words.
inline bool isGta6(std::string_view name) {
    std::vector<std::string> words;
    std::string word;
    for (const char raw : name) {
        const unsigned char c = static_cast<unsigned char>(raw);
        const bool alnum = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
        if (alnum) word.push_back(char(c >= 'A' && c <= 'Z' ? c - 'A' + 'a' : c));
        else if (!word.empty()) { words.push_back(word); word.clear(); }
    }
    if (!word.empty()) words.push_back(word);
    const auto six = [](const std::string& w) { return w == "vi" || w == "6"; };
    for (size_t i = 0; i + 3 < words.size(); ++i)
        if (words[i] == "grand" && words[i + 1] == "theft" && words[i + 2] == "auto" && six(words[i + 3])) return true;
    for (size_t i = 0; i + 1 < words.size(); ++i)
        if (words[i] == "gta" && six(words[i + 1])) return true;
    return false;
}

// PSN Online IDs: 3-16 characters, ASCII letters, digits, '-' and '_'. Also keeps
// the ID safe to place in a URL path.
inline bool validOnlineId(std::string_view id) {
    if (id.size() < 3 || id.size() > 16) return false;
    for (const char c : id)
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_')) return false;
    return true;
}

// The NPSSO itself: 64 ASCII letters/digits, after surrounding quotes are trimmed.
// (Extracting it from a pasted {"npsso":"..."} line is done by the caller's JSON parser.)
inline std::optional<std::string> cleanNpsso(std::string_view text) {
    auto isTrim = [](char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '"' || c == '\''; };
    while (!text.empty() && isTrim(text.front())) text.remove_prefix(1);
    while (!text.empty() && isTrim(text.back())) text.remove_suffix(1);
    if (text.size() != 64) return std::nullopt;
    for (const char c : text)
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'))) return std::nullopt;
    return std::string(text);
}

// Sony's "trophies are private" answers: HTTP 403, an error code, or the message.
inline bool isPrivateError(int httpStatus, long long errorCode, std::string_view message) {
    std::string m;
    for (const char c : message) m.push_back(char(c >= 'A' && c <= 'Z' ? c - 'A' + 'a' : c));
    return httpStatus == 403 || errorCode == 2240526 || m.find("private") != std::string::npos ||
           m.find("forbidden") != std::string::npos || m.find("not permitted") != std::string::npos;
}

// Sort rank for trophy grades, platinum first.
inline int typeRank(std::string_view type) {
    if (type == "platinum") return 0;
    if (type == "gold") return 1;
    if (type == "silver") return 2;
    return 3;
}

} // namespace veyra::ui::trophy
