#pragma once
// nicx Discord status (2026-12-02): the pure rules of Discord's local RPC pipe,
// used by DiscordPresence. No Qt/Windows types, so they are unit-testable anywhere
// (tests/unit/DiscordIpcTests.cpp).
//
// A message on \\.\pipe\discord-ipc-N is an 8-byte header (opcode, then payload
// length, both little-endian uint32) followed by that many bytes of UTF-8 JSON.
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>

namespace veyra::ui::discord {

enum class Op : std::uint32_t { Handshake = 0, Frame = 1, Close = 2, Ping = 3, Pong = 4 };

// Larger frames are treated as a broken connection.
inline constexpr std::uint32_t maxPayload = 64 * 1024;

inline std::string frame(Op op, std::string_view json) {
    std::string out(8, '\0');
    const auto put = [&out](size_t at, std::uint32_t value) {
        for (int i = 0; i < 4; ++i) out[at + i] = char((value >> (8 * i)) & 0xFF);
    };
    put(0, static_cast<std::uint32_t>(op));
    put(4, static_cast<std::uint32_t>(json.size()));
    out.append(json);
    return out;
}

struct Header {
    std::uint32_t op = 0;
    std::uint32_t length = 0;
};

// The header at the start of `bytes`, or nullopt while fewer than 8 bytes arrived.
inline std::optional<Header> readHeader(std::string_view bytes) {
    if (bytes.size() < 8) return std::nullopt;
    const auto get = [bytes](size_t at) {
        std::uint32_t value = 0;
        for (int i = 0; i < 4; ++i) value |= std::uint32_t(static_cast<unsigned char>(bytes[at + i])) << (8 * i);
        return value;
    };
    return Header{get(0), get(4)};
}

// Discord rejects text fields shorter than 2 or longer than 128 bytes. Longer text
// is cut at a character boundary; shorter text gives "" (leave the field out).
inline std::string field(std::string_view text) {
    while (!text.empty() && (text.front() == ' ')) text.remove_prefix(1);
    while (!text.empty() && (text.back() == ' ')) text.remove_suffix(1);
    if (text.size() < 2) return {};
    if (text.size() <= 128) return std::string(text);
    size_t cut = 128;
    while (cut > 0 && (static_cast<unsigned char>(text[cut]) & 0xC0) == 0x80) --cut;   // continuation byte
    return std::string(text.substr(0, cut));
}

// "41 / 57 trophies"; "" when there is nothing to show.
inline std::string trophyLine(int earned, int total) {
    if (total <= 0 || earned < 0 || earned > total) return {};
    return std::to_string(earned) + " / " + std::to_string(total) + " trophies";
}

} // namespace veyra::ui::discord
