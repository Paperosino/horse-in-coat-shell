#pragma once
#include "../hyprland-version.hpp"
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/pass/TexPassElement.hpp>
#ifdef HICS_HYPRLAND_057
namespace Render { class CRenderContext; }
#endif
namespace hics::render {
using Draw = void (*)(void*, WP<CTexPassElement>, const CRegion&);
using Callback = void (*)(void*, WP<CTexPassElement>, const CRegion&, Draw);
// Main compositor thread only. Exactly one patch regardless of participants.
bool attach(HANDLE owner, Callback callback, int priority, bool enabled);
void enable(Callback callback, bool enabled);
void detach(HANDLE owner);
struct Diagnostics { unsigned patches, participants; int activePriority; };
Diagnostics diagnostics();
#ifdef HICS_HYPRLAND_057
// Borrowed for the duration of a synchronous draw callback only.
Render::CRenderContext* context();
class ContextScope {
  public:
    explicit ContextScope(Render::CRenderContext& context);
    ~ContextScope();
    ContextScope(const ContextScope&) = delete;
    ContextScope& operator=(const ContextScope&) = delete;
  private:
    Render::CRenderContext* previous;
};
#endif
}
