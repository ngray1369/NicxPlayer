// NicxPlayer Trophies page rules (include/veyra/ui/TrophyLogic.h). No Qt/Windows.
// Cases mirror the GTA VI Trophy Tracker's Rust tests (psn.rs, lib.rs).
#include "veyra/ui/TrophyLogic.h"
#include <cstdio>
#include <string>
using namespace veyra::ui::trophy;
static int fails = 0;
#define CHECK(x) do { if (!(x)) { std::printf("FAIL line %d: %s\n", __LINE__, #x); ++fails; } } while (0)
int main() {
    CHECK(isGta6("Grand Theft Auto VI"));
    CHECK(isGta6("Grand Theft Auto VI\xE2\x84\xA2"));   // "VI™"
    CHECK(isGta6("GTA 6"));
    CHECK(isGta6("gta vi"));
    CHECK(isGta6("Grand Theft Auto 6"));
    CHECK(!isGta6("Grand Theft Auto V"));
    CHECK(!isGta6("Grand Theft Auto VII"));
    CHECK(!isGta6("Grand Theft Auto: Vice City"));
    CHECK(!isGta6("GTA V"));
    CHECK(!isGta6(""));

    CHECK(validOnlineId("xelnia"));
    CHECK(validOnlineId("a_b-c"));
    CHECK(validOnlineId("abcdefghij123456"));
    CHECK(!validOnlineId("ab"));
    CHECK(!validOnlineId("abcdefghij1234567"));
    CHECK(!validOnlineId("has space"));
    CHECK(!validOnlineId("../etc"));
    CHECK(!validOnlineId("a/b?c"));

    const std::string raw(64, 'A');
    CHECK(cleanNpsso(raw).value_or("") == raw);
    CHECK(cleanNpsso("  \"" + raw + "\"\n").value_or("") == raw);
    CHECK(!cleanNpsso(raw.substr(1)));
    CHECK(!cleanNpsso(raw.substr(1) + "-"));
    CHECK(!cleanNpsso(""));

    CHECK(isPrivateError(403, 0, ""));
    CHECK(isPrivateError(200, 2240526, ""));
    CHECK(isPrivateError(400, 0, "Resource is Private"));
    CHECK(!isPrivateError(500, 0, "Internal error"));

    CHECK(typeRank("platinum") < typeRank("gold") && typeRank("gold") < typeRank("silver") && typeRank("silver") < typeRank("bronze"));
    std::printf(fails ? "%d failures\n" : "all passed\n", fails);
    return fails ? 1 : 0;
}
