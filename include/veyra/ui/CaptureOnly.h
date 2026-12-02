#pragma once
// Capture-only build: the C++ half of the feature switches in qml/Veyra/Theme.qml.
//
// The interface hides these features through Theme.feature*; the paths below can
// start them without any button (a saved last source, a path or veyra:// link on
// the command line, a second instance, a saved preference, start-up timers), so
// they are switched here as well. Keep both lists in step.
namespace veyra::ui::capture_only {

inline constexpr bool kFiles = false;           // video files, playlists, URLs
inline constexpr bool kStreaming = false;       // PS5 / PC / Xbox streaming
inline constexpr bool kScreen = false;          // screen capture
inline constexpr bool kVirtualCamera = false;
inline constexpr bool kBeauty = false;          // beauty filter (left out of the add-effect menus)
inline constexpr bool kUpdates = true;          // update check; still off unless CMake NICX_UPDATE_REPO is set
inline constexpr bool kStartupMusic = false;

} // namespace veyra::ui::capture_only
