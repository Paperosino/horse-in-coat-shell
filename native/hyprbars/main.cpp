#include "../../native/render-state.hpp"
#define WLR_USE_UNSTABLE
#include "../window-compat.hpp"

#include <unistd.h>
#include <fstream>

#include <any>
#include <hyprland/src/Compositor.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/shared/parserUtils/ParserUtils.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleEffectContainer.hpp>
#include <hyprland/src/config/lua/bindings/LuaBindingsInternal.hpp>
#include <hyprland/src/config/lua/types/LuaConfigColor.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <hyprutils/string/VarList.hpp>

#include <algorithm>

#include "barDeco.hpp"
#include "above-windows.hpp"
#include "decoration-policy.hpp"
#include "globals.hpp"
#include "task-animation.hpp"
#include "scrolling-opening.hpp"
#include "client-surface.hpp" // HYPRSTACK_CLIENT_SURFACE
#include <set>
#include <nlohmann/json.hpp>
#include "../../native/keybind-compat.hpp"
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#endif
#include <hyprland/src/devices/IKeyboard.hpp>
#include <hyprland/src/layout/target/WindowTarget.hpp>
#include "floating-dialogs.hpp"

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

#include "keyboard-focus.hpp"
#include "chalk.hpp"
#include <sys/socket.h>
#include <sys/un.h>
#include <chrono>
#include "stacking-input.hpp" // HYPRSTACK_STACKING_INPUT
#include "overview-scene.hpp" // HYPRSTACK_OVERVIEW_SCENE
#include "wallpaper-coverage.hpp"
#include "autoscroll.hpp"
#include "tiling-hover.hpp"
#include "shader-warmup.hpp"

// Do NOT change this function.
APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

// HYPRSTACK_SOLO_SUPER: any chord or pointer action cancels the bare modifier.
static std::set<uint32_t> superPressedKeys;
static bool superUsed = true;
static bool superHeld() { return superPressedKeys.contains(125) || superPressedKeys.contains(126); }
// Only release pulses cross this private connection. Never pass key codes,
// coordinates or text, and never wait for a slow audio consumer.
namespace {
struct SoundFeedback {
    int fd = -1;
    bool keys = false, buttons = false;
    using Clock = std::chrono::steady_clock;
    Clock::time_point lastKey{}, lastButton{};

    void reset() {
        if (fd >= 0) close(fd);
        fd = -1;
        keys = buttons = false;
    }
    bool enable(bool keyboard, bool mouse) {
        reset();
        if (!keyboard && !mouse) return true;
        sockaddr_un addr{};
        addr.sun_family = AF_UNIX;
        const auto path = g_pCompositor->m_instancePath + "/hics-tick";
        if (path.size() >= sizeof(addr.sun_path)) return false;
        path.copy(addr.sun_path, path.size());
        fd = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (fd < 0 || connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
            reset();
            return false;
        }
        keys = keyboard;
        buttons = mouse;
        return true;
    }
    void release(bool key) {
        if (!(key ? keys : buttons) || !g_pSessionLockManager || g_pSessionLockManager->isSessionLocked()) return;
        auto& last = key ? lastKey : lastButton;
        const auto now = Clock::now();
        if (now - last < std::chrono::milliseconds(key ? 25 : 45)) return;
        last = now;
        const auto sent = send(fd, key ? "k\n" : "b\n", 2, MSG_NOSIGNAL | MSG_DONTWAIT);
        if (sent != 2 && !(sent < 0 && (errno == EAGAIN || errno == EINTR))) reset();
    }
};
SoundFeedback feedback;
int soundFeedbackLua(lua_State* L) {
    lua_pushboolean(L, feedback.enable(lua_toboolean(L, 1), lua_toboolean(L, 2)));
    return 1;
}
}

static int soloSuperLua(lua_State* L) { lua_pushboolean(L, !superUsed); return 1; }

static void onNewWindow(PHLWINDOW window) {
    hics::decoration::observe(window);
    if (!hics::window::overrideRedirect(window)) {
        if (std::ranges::any_of(hics::window::decorations(window), [](const auto& d) { return d && d->getDisplayName() == "Hyprbar"; }))
            return;

#ifdef HICS_PINNED_WINDOW_DECORATION
        // 0.57 hands the decoration over as a shared pointer; keeping the unique
        // pointer here would make it own a second copy.
        auto bar = SP<CHyprBar>(new CHyprBar(window));
        bar->m_self = bar;
        g_pGlobalState->bars.emplace_back(bar);
        HyprlandAPI::addWindowDecoration(PHANDLE, window, std::move(bar));
#else
        auto bar = makeUnique<CHyprBar>(window);
        g_pGlobalState->bars.emplace_back(bar);
        bar->m_self = bar;
        HyprlandAPI::addWindowDecoration(PHANDLE, window, std::move(bar));
#endif
    }
}

// The plugin can be loaded after windows already exist (a reload, or a session
// that fixes its configuration on the fly). Those windows never saw the
// openWindow event, so give them a bar too; otherwise the titlebars appear only
// for windows opened afterwards.
static void adoptExistingWindows() {
    for (const auto& window : Desktop::windowState()->windows())
        if (Desktop::View::validMapped(window))
            onNewWindow(window);
}

static void onPreConfigReload() {
    g_pGlobalState->buttons.clear();
}

static void onConfigReloaded() {
    for (auto& b : g_pGlobalState->bars) {
        if (!b)
            continue;

        b->onConfigReloaded();
    }
    // A reload is also the moment a session repairs its configuration, so
    // windows that predate the plugin get their titlebar here.
    adoptExistingWindows();
}

static void onUpdateWindowRules(PHLWINDOW window) {
    const auto BARIT = std::find_if(g_pGlobalState->bars.begin(), g_pGlobalState->bars.end(), [window](const auto& bar) { return bar->getOwner() == window; });

    if (BARIT == g_pGlobalState->bars.end())
        return;

    (*BARIT)->updateRules();
    hics::window::updateDecorations(window);
}

Hyprlang::CParseResult onNewButton(const char* K, const char* V) {
    std::string                 v = V;
    Hyprutils::String::CVarList vars(v);

    Hyprlang::CParseResult      result;

    // hyprbars-button = bgcolor, size, icon, action, fgcolor

    if (vars[0].empty() || vars[1].empty()) {
        result.setError("bgcolor and size cannot be empty");
        return result;
    }

    float size = 10;
    try {
        size = std::stof(vars[1]);
    } catch (std::exception& e) {
        result.setError("failed to parse size");
        return result;
    }

    bool userfg  = false;
    auto fgcolor = Config::ParserUtils::parseColor("rgb(ffffff)");
    auto bgcolor = Config::ParserUtils::parseColor(vars[0]);

    if (!bgcolor) {
        result.setError("invalid bgcolor");
        return result;
    }

    if (vars.size() == 5) {
        userfg  = true;
        fgcolor = Config::ParserUtils::parseColor(vars[4]);
    }

    if (!fgcolor) {
        result.setError("invalid fgcolor");
        return result;
    }

    g_pGlobalState->buttons.push_back(SHyprButton{vars[3], userfg, *fgcolor, *bgcolor, size, vars[2]});

    for (auto& b : g_pGlobalState->bars) {
        b->m_bButtonsDirty = true;
    }

    return result;
}

// HYPRSTACK_TASK_TRANSFORMER: client geometry is never part of a task animation.
// HYPRSTACK_TASK_BUTTON_TARGET: enter the real task rectangle behind the bar.
static int unresponsiveLua(lua_State* L) {
    nlohmann::json rows = nlohmann::json::array();
    for (const auto& window : Desktop::windowState()->windows()) {
        if (!window || !Desktop::View::validMapped(window) || !window->isNotResponding()) continue;
        rows.push_back({{"address",std::format("0x{:x}",reinterpret_cast<uintptr_t>(window.get()))},
            {"stableId",std::format("{:x}",hics::window::stableID(window))}, {"application",hics::window::appID(window).substr(0,256)}, {"title",hics::window::title(window).substr(0,512)}});
        if(rows.size()>=64)break;
    }
    const auto json=rows.dump(-1,' ',false,nlohmann::json::error_handler_t::replace);
    lua_pushlstring(L,json.data(),json.size());return 1;
}

// An unresponsive shell dialog shares its process with the entire desktop.
// Resolve its PID from the compositor and fail closed if procfs is absent.
static bool protectedShellWindow(PHLWINDOW window) {
    if (!window || hics::window::appID(window) == "org.hics.Shell") return true;
    const auto pid = hics::window::processID(window);
    if (pid < 2) return true;
    std::ifstream input("/proc/" + std::to_string(pid) + "/comm");
    std::string name;
    if (!std::getline(input, name)) return true;
    return name == "hics-qs" || name == "quickshell" || name == "hics-shell";
}

int animateLuaWindow(lua_State* L) {
    const std::string address = luaL_checkstring(L, 1), id = luaL_checkstring(L, 2), operation = luaL_checkstring(L, 3);
    PHLWINDOW window;
    for (const auto& w : Desktop::windowState()->windows()) {
        if (Desktop::View::validMapped(w) && std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get())) == address &&
            std::format("{:x}", hics::window::stableID(w)) == id) { window = w; break; }
    }
    if (!window) { lua_pushboolean(L, false); return 1; }
    if (operation == "keep-above") {
        lua_pushboolean(L,hics::above::set(window,lua_toboolean(L,4)));
        return 1;
    }
    if (operation == "terminate-unresponsive") {
        // Resolve both compositor identities in this event-loop turn. Never
        // accept a PID from QML or target the newly focused application.
        if (protectedShellWindow(window) || !window->isNotResponding()) {lua_pushboolean(L,false);return 1;}
        lua_pushboolean(L,hics::keybinds::signalWindow(address,9));return 1;
    }
    if (operation == "telegram-webview-parent") {
        const auto parent = telegramWebviewParent(window);
        if (parent) {
            const auto parentAddress = std::format("0x{:x}", reinterpret_cast<uintptr_t>(parent.get()));
            lua_pushlstring(L, parentAddress.data(), parentAddress.size());
        } else lua_pushboolean(L, false);
        return 1;
    }
    if (operation == "decoration-policy") {
        const auto policy = hics::decoration::evaluate(window);
        const auto json = nlohmann::json{{"mode", hics::decoration::name(policy.mode)},
            {"source", policy.source}, {"titlebar", policy.titlebar}, {"height", policy.height}}.dump();
        lua_pushlstring(L, json.data(), json.size()); return 1;
    }
    if (operation == "titlebar-height") {
        lua_pushnumber(L, hics::decoration::evaluate(window).height); return 1;
    }
    if (operation == "geometry-state") {
        const auto position = window->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
        const auto size = window->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
        const auto goalPosition = window->position(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        const auto goalSize = window->size(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        const auto json = nlohmann::json{{"at", {position.x, position.y}}, {"size", {size.x, size.y}},
            {"settled", (position-goalPosition).size() < .5 && (size-goalSize).size() < .5}}.dump();
        lua_pushlstring(L, json.data(), json.size()); return 1;
    }
    if (operation == "center") {
        lua_pushboolean(L, centerFloatingWindow(window, lua_toboolean(L, 4)));
        return 1;
    }
    if (operation == "normalize-tiled-maximize") {
        lua_pushboolean(L, normalizeTiledMaximize(window));
        return 1;
    }
    if (operation == "client-state") {
        for (auto& bar : g_pGlobalState->bars)
            if (bar && bar->getOwner() == window) bar->syncNativePolicy();
        window->sendWindowSize(true);
        return 0;
    }
    if (operation == "decorations") {
        for (auto& bar : g_pGlobalState->bars)
            if (bar && bar->getOwner() == window) bar->onConfigReloaded();
        return 0;
    }
    if (operation == "clear-maximize-echo") {
        hics::window::setSuppressMaximizeEcho(window, false);
        return 0;
    }
    if (operation == "busy") {
        const auto task = CTaskAnimation::find(window);
        lua_pushboolean(L, task && task->busy());
        return 1;
    }
    if (operation == "workspace-opacity") {
        hics::window::alpha(window, Desktop::View::WINDOW_ALPHA_MOVE_TO_WORKSPACE)->setValueAndWarp(1.F);
        hics::window::alpha(window, Desktop::View::WINDOW_ALPHA_MOVE_FROM_WORKSPACE)->setValueAndWarp(1.F);
        return 0;
    }
    if (operation == "clear") { CTaskAnimation::clear(window); return 0; }
    const Vector2D pos{luaL_checknumber(L, 4), luaL_checknumber(L, 5)};
    const Vector2D size{std::max(1.0, luaL_checknumber(L, 6)), std::max(1.0, luaL_checknumber(L, 7))};
    const CBox target{pos, size};
    if (operation == "geometry") {
        // One target update avoids the center-preserving intermediate resize.
        window->layoutTarget()->setPositionGlobal(target);
        lua_pushboolean(L, true);
        return 1;
    }
    const auto monitor = window->m_monitor.lock();
    const double panelTop = luaL_optnumber(L, 8, pos.y - 4.0);
    const auto previous = CTaskAnimation::find(window);
    const bool reversing = previous != nullptr;
    const CBox current = previous ? previous->current() : window->getFullWindowBoundingBox();
    CTaskAnimation::clear(window);
    if (operation == "from") {
#ifdef HICS_HYPRLAND_057
        window->effects().transformers()->emplace<CTaskAnimation>(window, reversing ? current : target, window->getFullWindowBoundingBox(), panelTop);
#else
        window->m_transformers.emplace_back(makeUnique<CTaskAnimation>(window, reversing ? current : target, window->getFullWindowBoundingBox(), panelTop));
#endif
    } else if (operation == "to") {
#ifdef HICS_HYPRLAND_057
        window->effects().transformers()->emplace<CTaskAnimation>(window, current, target, panelTop);
#else
        window->m_transformers.emplace_back(makeUnique<CTaskAnimation>(window, current, target, panelTop));
#endif
    } else if (operation == "reset") {
        window->positionAnimation()->setValueAndWarp(pos);
        window->sizeAnimation()->setValueAndWarp(size);
    }
    g_pHyprRenderer->damageWindow(window);
    return 0;
}

int clearLuaButtons(lua_State*) {
    g_pGlobalState->buttons.clear();
    for (auto& bar : g_pGlobalState->bars) {
        if (bar) bar->m_bButtonsDirty = true;
    }
    return 0;
}

int newLuaButton(lua_State* L) {
    if (!lua_istable(L, 1))
        return Config::Lua::Bindings::Internal::configError(L, "add_button: expected a table { bg_color, fg_color, size, icon, action }");

    SHyprButton button;

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "bg_color");

        Config::Lua::CLuaConfigColor parser(0);
        auto                         err = parser.parse(L);
        if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
            return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse bg_color");

        button.bgcol = parser.parsed();
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "fg_color");

        Config::Lua::CLuaConfigColor parser(0);
        auto                         err = parser.parse(L);
        if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
            return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse fg_color");

        button.userfg = true;
        button.fgcol = parser.parsed();
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "size");

        if (!lua_isnumber(L, -1))
            return Config::Lua::Bindings::Internal::configError(L, "add_button: size must be an integer");

        button.size = lua_tointeger(L, -1);
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "icon");

        if (!lua_isstring(L, -1))
            return Config::Lua::Bindings::Internal::configError(L, "add_button: icon must be a string");

        button.icon = lua_tostring(L, -1);
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "action");

        if (!lua_isstring(L, -1))
            return Config::Lua::Bindings::Internal::configError(L, "add_button: action must be a string");

        button.cmd = lua_tostring(L, -1);
    }

    g_pGlobalState->buttons.push_back(std::move(button));

    for (auto& b : g_pGlobalState->bars) {
        b->m_bButtonsDirty = true;
    }

    return 0;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    const std::string HASH        = __hyprland_api_get_hash();
    const std::string CLIENT_HASH = __hyprland_api_get_client_hash();

    if (HASH != CLIENT_HASH) {
        HyprlandAPI::addNotification(PHANDLE, "[hyprbars] Failure in initialization: Version mismatch (headers ver is not equal to running hyprland ver)",
                                     CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
        throw std::runtime_error("[hb] Version mismatch");
    }

    struct PolicyStartupGuard {
        HANDLE handle;
        bool committed = false;
        ~PolicyStartupGuard() { if (!committed) { hics::above::remove(handle); HicsKeyboardFocus::remove(); hics::decoration::remove(handle); } }
    } policyGuard{PHANDLE};
    hics::decoration::install(PHANDLE);
    hics::above::install(PHANDLE);
    installClientSurfacePolicy(PHANDLE);
    HyprstackOverview::install(PHANDLE);
    HyprstackShaders::install();

    g_pGlobalState                    = makeUnique<SGlobalState>();
    g_pGlobalState->pointerMove = Event::bus()->m_events.input.mouse.move.listen([](Vector2D point, Event::SCallbackInfo& info) { hics::chalk::move(point); CHyprBar::dispatchPointerMove(point,info); });
    g_pGlobalState->pointerButton = Event::bus()->m_events.input.mouse.button.listen([](IPointer::SButtonEvent event, Event::SCallbackInfo& info) { CHyprBar::dispatchPointerButton(event,info); });
    g_pGlobalState->nobarRuleIdx      = Desktop::Rule::windowEffects()->registerEffect("hyprbars:no_bar");
    g_pGlobalState->barColorRuleIdx   = Desktop::Rule::windowEffects()->registerEffect("hyprbars:bar_color");
    g_pGlobalState->titleColorRuleIdx = Desktop::Rule::windowEffects()->registerEffect("hyprbars:title_color");

#ifdef HICS_HYPRLAND_057
    hics::wallpaper::listen();
#endif
    static auto P  = Event::bus()->m_events.window.open.listen([&](PHLWINDOW w) { onNewWindow(w); });
    static auto P3 = Event::bus()->m_events.window.updateRules.listen([&](PHLWINDOW w) { onUpdateWindowRules(w); });

    g_pGlobalState->config.barColor            = makeShared<Config::Values::CColorValue>("plugin:hyprbars:bar_color", "Change the bar color", 0x88333333);
    g_pGlobalState->config.textColor           = makeShared<Config::Values::CColorValue>("plugin:hyprbars:col.text", "Change the text color", 0xffffffff);
    g_pGlobalState->config.inactiveButtonColor = makeShared<Config::Values::CColorValue>(
        "plugin:hyprbars:inactive_button_color", "Change the inactive button's color. 0x00000000 means unset", 0x00000000);
    g_pGlobalState->config.barHeight       = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_height", "Change the bar's height", 15);
    g_pGlobalState->config.barTextSize     = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_text_size", "Change the bar's text size", 10);
    g_pGlobalState->config.barTextWeight   = makeShared<Config::Values::CFontWeightValue>("plugin:hyprbars:bar_text_weight", "Bar's title text weight (e.g. \"bold\" or an integer 100-1000)", 400);
    g_pGlobalState->config.barTitleEnabled = makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_title_enabled", "Whether to enable titles in the bar", true);
    g_pGlobalState->config.barBlur         = makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_blur", "Whether to enable blur of the bar", false);
    g_pGlobalState->config.barTextFont     = makeShared<Config::Values::CStringValue>("plugin:hyprbars:bar_text_font", "Bar's text font", "Sans");
    g_pGlobalState->config.barTextAlign    = makeShared<Config::Values::CStringValue>("plugin:hyprbars:bar_text_align", "Bar's text alignment", "center");
    g_pGlobalState->config.barPartOfWindow =
        makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_part_of_window", "Whether the bar is a part of the window (reserves space)", true);
    g_pGlobalState->config.barPrecedenceOverBorder =
        makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_precedence_over_border", "Whether the bar is before, or after the border", false);
    g_pGlobalState->config.barButtonsAlignment = makeShared<Config::Values::CStringValue>("plugin:hyprbars:bar_buttons_alignment", "Alignment of the bar buttons", "right");
    g_pGlobalState->config.barPadding          = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_padding", "Padding of the bar", 7);
    g_pGlobalState->config.barButtonPadding    = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_button_padding", "Padding of the bar buttons", 5);
    g_pGlobalState->config.enabled             = makeShared<Config::Values::CBoolValue>("plugin:hyprbars:enabled", "Whether bars are enabled", true);
    g_pGlobalState->config.iconOnHover         = makeShared<Config::Values::CBoolValue>("plugin:hyprbars:icon_on_hover", "Whether to use an icon on hover of the buttons", false);
    g_pGlobalState->config.onDoubleClick       = makeShared<Config::Values::CStringValue>("plugin:hyprbars:on_double_click", "Action to execute on double click of the bar", "");

    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.textColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.inactiveButtonColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barHeight);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextSize);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextWeight);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTitleEnabled);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barBlur);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextFont);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextAlign);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barPartOfWindow);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barPrecedenceOverBorder);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barButtonsAlignment);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barPadding);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barButtonPadding);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.enabled);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.iconOnHover);
    g_pGlobalState->config.onMinimize = makeShared<Config::Values::CStringValue>("plugin:hyprbars:on_minimize", "Addressed native minimize action", "");
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.onMinimize);
    g_pGlobalState->config.onMaximize = makeShared<Config::Values::CStringValue>("plugin:hyprbars:on_maximize", "Addressed native maximize action", "");
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.onMaximize);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.onDoubleClick);

#ifndef HICS_CONFIG_LUA_ONLY
    if (Config::mgr()->type() == Config::CONFIG_LEGACY)
        HyprlandAPI::addConfigKeyword(PHANDLE, "plugin:hyprbars:hyprbars-button", onNewButton, Hyprlang::SHandlerOptions{});
    else
#endif
    {
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "unresponsive", ::unresponsiveLua);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "chalk", +[](lua_State*) {
            hics::chalk::begin();
            return 0;
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "input_status", +[](lua_State* L) {
            const auto report = HicsKeyboardFocus::routeReport();
            lua_pushlstring(L, report.data(), report.size());
            return 1;
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "shell_ready", +[](lua_State*) {
            HicsKeyboardFocus::repairFocus(true);
            return 0;
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "ready", +[](lua_State* L) {
            lua_pushboolean(L, g_pCompositor && g_pCompositor->m_initialized);
            return 1;
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "add_button", ::newLuaButton);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "titlebar_height", [](lua_State* L) -> int {
            lua_settop(L, 2); lua_pushliteral(L, "titlebar-height"); return animateLuaWindow(L);
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "decoration_stats", [](lua_State* L) -> int {
            const auto stats = hics::decoration::diagnostics();
            const auto json = nlohmann::json{{"xdgSurfaces", stats.xdgSurfaces}, {"kdeSurfaces", stats.kdeSurfaces},
                {"xdgBindings", stats.xdgBindings}, {"kdeBindings", stats.kdeBindings},
                {"x11Surfaces", stats.x11Surfaces}, {"pendingX11", stats.pendingX11}}.dump();
            lua_pushlstring(L, json.data(), json.size()); return 1;
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "decoration_policy", [](lua_State* L) -> int {
            lua_settop(L, 2); lua_pushliteral(L, "decoration-policy"); return animateLuaWindow(L);
        });
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "clear_buttons", ::clearLuaButtons);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "animate_window", ::animateLuaWindow);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "sound_feedback", ::soundFeedbackLua);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "solo_super", ::soloSuperLua);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "clear_focus", ::clearFocusLua);
        HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "task_focused", ::taskFocusedLua);
    }
    static auto superKey = Event::bus()->m_events.input.keyboard.key.listen([](IKeyboard::SKeyEvent event, Event::SCallbackInfo&) {
        if (event.state == WL_KEYBOARD_KEY_STATE_PRESSED) {
            if (event.keycode == 125 || event.keycode == 126) superUsed = !superPressedKeys.empty();
            else if (superHeld()) superUsed = true;
            superPressedKeys.insert(event.keycode);
        } else {
            superPressedKeys.erase(event.keycode);
            if (event.state == WL_KEYBOARD_KEY_STATE_RELEASED) feedback.release(true);
        }
    });
    static auto superButton = Event::bus()->m_events.input.mouse.button.listen([](IPointer::SButtonEvent event, Event::SCallbackInfo&) {
        if (event.button == 272) {
            hics::chalk::leftDown = event.state == WL_POINTER_BUTTON_STATE_PRESSED;
            if (!hics::chalk::leftDown) hics::chalk::end();
        }
        if (event.state == WL_POINTER_BUTTON_STATE_RELEASED) feedback.release(false);
        if (event.state == WL_POINTER_BUTTON_STATE_PRESSED && superHeld()) superUsed = true;
    });
    static auto chalkLock = g_pSessionLockManager->m_events.lock.listen([] {
        hics::chalk::drawing = hics::chalk::leftDown = false;
    });
    static auto superWheel = Event::bus()->m_events.input.mouse.axis.listen([](IPointer::SAxisEvent event, Event::SCallbackInfo& info) {
        hics::chalk::wheel(event.delta, info);
        if (superHeld()) superUsed = true;
    });
    static auto P4 = Event::bus()->m_events.config.preReload.listen([&] { hics::chalk::end(); onPreConfigReload(); });
    static auto P5 = Event::bus()->m_events.config.reloaded.listen([&] { onConfigReloaded(); });

    HicsKeyboardFocus::install(PHANDLE);
    stackingInput = makeUnique<CStackingInput>();
    HyprstackSnap::install(PHANDLE); // HYPRSTACK_SNAP_ZONES
    HyprstackAutoscroll::install(PHANDLE);
    HyprstackTilingHover::install(PHANDLE);

    // add deco to existing windows
    for (auto& w : Desktop::windowState()->windows()) {
        if (w->isHidden() || !Desktop::View::validMapped(w))
            continue;

        onNewWindow(w);
    }

    HyprlandAPI::reloadConfig();

    policyGuard.committed = true;
    return {"hyprstack-hyprbars", "Hyprstack window decorations and navigation.", "hyprwm / Hyprstack", "1.1.1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    feedback.reset();
    HicsKeyboardFocus::remove();
    hics::above::remove(PHANDLE);
    HyprstackTilingHover::remove();
    HyprstackShaders::remove();
    HyprstackAutoscroll::remove();
    HyprstackOverview::remove(PHANDLE);
    removeClientSurfacePolicy(PHANDLE);
    hics::decoration::remove(PHANDLE);
    HyprstackSnap::remove();
    stackingInput.reset();
    for (const auto& window : Desktop::windowState()->windows()) CTaskAnimation::clear(window);
    for (auto& m : State::monitorState()->monitors())
        m->m_scheduledRecalc = true;

    hics::render::passes().removeAllOfType("CBarPassElement");

    // Hyprland defers decoration removal for hidden/unmapped windows. Their
    // unique_ptr deleters live in this library, so leaving one behind until
    // after dlclose makes the eventual CWindow destructor jump into unmapped
    // code. Include closing windows reachable through our decoration registry.
    const auto bars = g_pGlobalState->bars;
    for (const auto& bar : bars) {
        if (!bar)
            continue;
        const auto window = bar->getOwner();
        auto* decoration = bar.get();
        if (!window)
            continue;
        HyprlandAPI::removeWindowDecoration(PHANDLE, decoration);
#ifndef HICS_PINNED_WINDOW_DECORATION
        const auto remaining = std::ranges::find_if(window->m_windowDecorations,
            [decoration](const auto& item) { return item.get() == decoration; });
        if (remaining != window->m_windowDecorations.end()) {
            g_pDecorationPositioner->uncacheDecoration(decoration);
            std::erase(window->m_decosToRemove, decoration);
            window->m_windowDecorations.erase(remaining);
        }
#endif
    }

    Desktop::Rule::windowEffects()->unregisterEffect(g_pGlobalState->barColorRuleIdx);
    Desktop::Rule::windowEffects()->unregisterEffect(g_pGlobalState->titleColorRuleIdx);
    Desktop::Rule::windowEffects()->unregisterEffect(g_pGlobalState->nobarRuleIdx);
}
