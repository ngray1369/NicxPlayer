#pragma once
// NicxPlayer: hardware-recommended settings (user request 2026-12-01).
//
// The engine already refuses effects a GPU cannot run at all (EffectAvailability).
// This adds the second question: how hard should this GPU be pushed? The adapter
// name and dedicated VRAM pick a tier; the tier caps the SR target, the FG
// multiplier, the VFG quality and double SR. The interface hides choices above the
// cap and lowers saved settings above it, unless the user turns on
// "Show all settings". The tiers are a conservative starting point for a live
// capture-card pipeline (SR + FG on every frame), not measured per card.
//
// Pure logic, no Windows/Qt types, so it is unit-testable anywhere.
#include <algorithm>
#include <cstdint>
#include <string_view>

namespace veyra::ui::hardware {

enum class Tier : int { Entry = 0, Mid = 1, High = 2, Ultra = 3 };

constexpr const char* tierKey(Tier t) {
    switch (t) {
    case Tier::Mid: return "mid";
    case Tier::High: return "high";
    case Tier::Ultra: return "ultra";
    case Tier::Entry: break;
    }
    return "entry";
}

struct Gpu {
    uint32_t vendor = 0;     // 0x10DE NVIDIA, 0x1002 AMD, 0x8086 Intel
    int series = 0;          // NVIDIA 20/30/40/50..., AMD 6/7/9 (RX 6000/7000/9000)
    int modelClass = 0;      // 50/60/70/80/90
    bool laptop = false;
    uint64_t vramBytes = 0;
};

namespace detail {
constexpr wchar_t lower(wchar_t c) { return c >= L'A' && c <= L'Z' ? wchar_t(c - L'A' + L'a') : c; }
constexpr bool digit(wchar_t c) { return c >= L'0' && c <= L'9'; }
// Case-insensitive find; npos when absent.
constexpr size_t find(std::wstring_view hay, std::wstring_view needle, size_t from = 0) {
    if (needle.size() > hay.size()) return std::wstring_view::npos;
    for (size_t i = from; i + needle.size() <= hay.size(); ++i) {
        size_t j = 0;
        while (j < needle.size() && lower(hay[i + j]) == lower(needle[j])) ++j;
        if (j == needle.size()) return i;
    }
    return std::wstring_view::npos;
}
// The 4-digit model number right after `prefix` ("RTX 4070", "RX 7900"); 0 if none.
constexpr int modelAfter(std::wstring_view name, std::wstring_view prefix) {
    for (size_t at = find(name, prefix); at != std::wstring_view::npos; at = find(name, prefix, at + 1)) {
        size_t i = at + prefix.size();
        while (i < name.size() && name[i] == L' ') ++i;
        int value = 0, digits = 0;
        while (i < name.size() && digit(name[i]) && digits < 5) { value = value * 10 + int(name[i] - L'0'); ++digits; ++i; }
        if (digits == 4) return value;
    }
    return 0;
}
} // namespace detail

// DXGI adapter description + dedicated VRAM -> parsed GPU.
constexpr Gpu parseGpu(uint32_t vendor, std::wstring_view name, uint64_t vramBytes) {
    Gpu g;
    g.vendor = vendor;
    g.vramBytes = vramBytes;
    g.laptop = detail::find(name, L"Laptop") != std::wstring_view::npos ||
               detail::find(name, L"Mobile") != std::wstring_view::npos ||
               detail::find(name, L"Max-Q") != std::wstring_view::npos;
    if (vendor == 0x10DE) {
        // "RTX 4070 Ti SUPER" -> series 40, class 70. GTX cards keep series 0 (no RTX features).
        if (const int m = detail::modelAfter(name, L"RTX"); m >= 2000) { g.series = m / 100; g.modelClass = m % 100; }
    } else if (vendor == 0x1002) {
        // RX 6000/7000 put the class in the hundreds ("RX 7900 XTX" -> 7, 90);
        // RX 9000 moved it to the tens ("RX 9070 XT" -> 9, 70).
        if (const int m = detail::modelAfter(name, L"RX"); m >= 5000) {
            g.series = m / 1000;
            g.modelClass = g.series >= 9 ? m % 100 : (m / 100 % 10) * 10;
        }
    }
    return g;
}

constexpr Tier lowerTier(Tier t) { return t == Tier::Entry ? t : Tier(int(t) - 1); }
constexpr Tier minTier(Tier a, Tier b) { return int(a) < int(b) ? a : b; }

constexpr Tier tierFor(const Gpu& g) {
    Tier t = Tier::Entry;
    if (g.vendor == 0x10DE && g.series >= 20) {
        const int c = g.modelClass;
        if (g.series >= 50) t = c >= 80 ? Tier::Ultra : c >= 70 ? Tier::High : c >= 60 ? Tier::Mid : Tier::Entry;
        else if (g.series == 40) t = c >= 90 ? Tier::Ultra : c >= 70 ? Tier::High : c >= 60 ? Tier::Mid : Tier::Entry;
        else if (g.series == 30) t = c >= 80 ? Tier::High : c >= 70 ? Tier::Mid : Tier::Entry;
        else t = c >= 80 ? Tier::Mid : Tier::Entry; // RTX 20
    } else if (g.vendor == 0x1002 && g.series >= 6) {
        const int c = g.modelClass;
        if (g.series >= 9) t = c >= 70 ? Tier::High : Tier::Mid;
        else if (g.series == 7) t = c >= 90 ? Tier::High : c >= 70 ? Tier::Mid : Tier::Entry;
        else t = c >= 80 ? Tier::Mid : Tier::Entry; // RX 6000
    }
    // Laptop parts share names with much faster desktop cards.
    if (g.laptop) t = lowerTier(t);
    // SR + FG at 4K hold several full-size textures and model weights; VRAM caps the tier.
    constexpr uint64_t GB = 1024ull * 1024 * 1024;
    if (g.vramBytes) {
        if (g.vramBytes < 6 * GB) t = Tier::Entry;
        else if (g.vramBytes < 8 * GB) t = minTier(t, Tier::Mid);
        else if (g.vramBytes < 12 * GB) t = minTier(t, Tier::High);
    }
    return t;
}

// UI SR target ids (QmlPlayerBridge::srTargetIndex): 1=2K 2=4K 3=8K 4=5K 5=6K 6=7K.
constexpr int srTargetWidth(int id) {
    switch (id) {
    case 1: return 2560; case 2: return 3840; case 3: return 7680;
    case 4: return 5120; case 5: return 6144; case 6: return 7168;
    }
    return 0;
}
// VFG quality ids (EnhancementSettings::vfgQuality) by GPU cost, cheapest first:
// 0 Low, 5 Medium+Low, 1 Medium, 4 High+Low, 3 High+Medium, 2 High.
constexpr int vfgCostRank(int quality) {
    switch (quality) { case 0: return 0; case 5: return 1; case 1: return 2; case 4: return 3; case 3: return 4; case 2: return 5; }
    return 99;
}
constexpr int vfgQualityAtRank(int rank) {
    constexpr int byRank[] = {0, 5, 1, 4, 3, 2};
    return byRank[std::clamp(rank, 0, 5)];
}

struct Limits {
    int maxSrTargetWidth = 7680;
    int maxFgMultiplier = 8;
    int maxVfgCostRank = 5;
    bool dualSr = true;

    constexpr bool srTargetAllowed(int id) const { const int w = srTargetWidth(id); return w > 0 && w <= maxSrTargetWidth; }
    constexpr bool vfgQualityAllowed(int quality) const { return vfgCostRank(quality) <= maxVfgCostRank; }
    constexpr bool fgMultiplierAllowed(int m) const { return m <= maxFgMultiplier; }
    // Largest allowed SR target id not above `id`'s size (2K is always allowed).
    constexpr int clampSrTarget(int id) const {
        if (srTargetAllowed(id)) return id;
        int best = 1;
        for (int candidate = 1; candidate <= 6; ++candidate)
            if (srTargetAllowed(candidate) && srTargetWidth(candidate) > srTargetWidth(best)) best = candidate;
        return best;
    }
    constexpr int clampVfgQuality(int quality) const {
        return vfgQualityAllowed(quality) ? quality : vfgQualityAtRank(maxVfgCostRank);
    }
};

constexpr Limits limitsFor(Tier t) {
    switch (t) {
    case Tier::Entry: return {2560, 2, 0, false};
    case Tier::Mid:   return {3840, 2, 2, false};
    case Tier::High:  return {3840, 3, 3, true};
    case Tier::Ultra: return {7680, 4, 5, true};
    }
    return {};
}
// "Show all settings" removes every cap.
constexpr Limits unlimited() { return {7680, 8, 5, true}; }

} // namespace veyra::ui::hardware
