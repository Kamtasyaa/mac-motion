#pragma once
// A few things in Hyprland have no getter or setter: the spring's state inside an animated variable, the
// pointer's picture and its name, which buttons are held. Same layout, only the access differs. All in
// one place because it has to come before anything else includes these headers; the standard ones come
// first, they don't stand it.
#include <any>
#include <array>
#include <chrono>
#include <cmath>
#include <functional>
#include <list>
#include <map>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <tuple>
#include <unordered_map>
#include <vector>
#define private public
#define protected public
#include <hyprutils/animation/AnimatedVariable.hpp>
#include <hyprland/src/managers/input/UnifiedWorkspaceSwipeGesture.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/pointer/cursor/CursorManager.hpp>
#undef private
#undef protected
