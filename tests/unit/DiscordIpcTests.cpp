// nicx Discord status: pipe framing and text rules (include/veyra/ui/DiscordIpc.h). No Qt/Windows.
#include "veyra/ui/DiscordIpc.h"
#include <cstdio>
#include <string>
using namespace veyra::ui::discord;
static int fails = 0;
#define CHECK(x) do { if (!(x)) { std::printf("FAIL line %d: %s\n", __LINE__, #x); ++fails; } } while (0)
int main() {
    const auto f = frame(Op::Frame, "{}");
    CHECK(f.size() == 10);
    CHECK(f.substr(0, 8) == std::string("\x01\x00\x00\x00\x02\x00\x00\x00", 8));
    CHECK(f.substr(8) == "{}");
    const auto h = readHeader(f);
    CHECK(h && h->op == 1 && h->length == 2);
    CHECK(!readHeader(std::string("\x01\x00\x00", 3)));
    const std::string big = frame(Op::Handshake, std::string(300, 'x'));
    CHECK(readHeader(big)->length == 300);      // 300 = 0x12C: needs the second byte
    CHECK(readHeader(big)->op == 0);
    CHECK(readHeader(frame(Op::Pong, ""))->op == 4);

    CHECK(field("Grand Theft Auto VI") == "Grand Theft Auto VI");
    CHECK(field("  padded  ") == "padded");
    CHECK(field("x").empty());
    CHECK(field("").empty());
    CHECK(field(std::string(200, 'a')).size() == 128);
    // 127 ASCII bytes then a 2-byte character: cutting at 128 would split it.
    CHECK(field(std::string(127, 'a') + "\xC3\xA9" + "zz").size() == 127);

    CHECK(trophyLine(41, 57) == "41 / 57 trophies");
    CHECK(trophyLine(0, 57) == "0 / 57 trophies");
    CHECK(trophyLine(0, 0).empty());
    CHECK(trophyLine(58, 57).empty());
    std::printf(fails ? "%d failures\n" : "all passed\n", fails);
    return fails ? 1 : 0;
}
