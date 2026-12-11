#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#if __has_include(<hyprland/src/render/Context.hpp>)
#include <hyprland/src/render/WindowRenderPresentation.hpp>
#endif
#include <hyprland/src/render/gl/GLTexture.hpp>
#include <hyprland/src/devices/IPointer.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRule.hpp>
#include <hyprland/src/helpers/AnimatedVariable.hpp>
#include <hyprland/src/helpers/time/Time.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include "globals.hpp"
#include "decoration-policy.hpp"
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <map>

#include <hyprland/src/managers/input/InputManager.hpp>

namespace Event {
    struct SCallbackInfo;
}

class CHyprBar : public IHyprWindowDecoration {
  public:
    CHyprBar(PHLWINDOW);
    static void dispatchPointerMove(Vector2D, Event::SCallbackInfo&);
    static void dispatchPointerButton(IPointer::SButtonEvent, Event::SCallbackInfo&);
    virtual ~CHyprBar();

    virtual SDecorationPositioningInfo getPositioningInfo();

    virtual void                       onPositioningReply(const SDecorationPositioningReply& reply);

#if __has_include(<hyprland/src/render/Context.hpp>)
    void draw(Render::CRenderContext& ctx, PHLMONITOR, float const& a, const Render::SWindowRenderPresentation& presentation) override;
#else
    void draw(PHLMONITOR, float const& a) override;
#endif

    virtual eDecorationType            getDecorationType();

    virtual void                       updateWindow(PHLWINDOW);

    virtual void                       damageEntire();

    virtual eDecorationLayer           getDecorationLayer();

    virtual uint64_t                   getDecorationFlags();

    bool                               m_bButtonsDirty = true;
    std::optional<bool>                m_nativeMinimizeCapability;
    bool                               m_ownsMaximizePolicy = false;

    virtual std::string                getDisplayName();

    PHLWINDOW                          getOwner();
    double visibleHeight() const { return hics::decoration::evaluate(m_pWindow.lock()).height; }

    void                               updateRules();
    void                               onConfigReloaded();
    void                               syncNativePolicy();

    WP<CHyprBar>                       m_self;

  private:
    SBoxExtents                m_seExtents;

    PHLWINDOWREF               m_pWindow;

    CBox                       m_bAssignedBox;
    std::optional<CBox>         m_lastResizeGoal;
    std::optional<CBox>         m_resizeViewport;
    SP<CEventLoopTimer>         m_fitResizeTimer;
    void fitAfterResize(const CBox& previous, const CBox& viewport);
    bool                       m_fittingResize = false;

    SP<Render::ITexture>       m_pTextTex;
    std::map<std::string, SP<Render::ITexture>> m_controlIcons;

    bool                       m_bWindowSizeChanged = false;
    bool                       m_hidden             = false;
    bool                       m_bTitleColorChanged = false;
    bool                       m_bButtonHovered     = false;
    bool                       m_bLastEnabledState  = false;
    bool                       m_bWindowHasFocus    = false;
    std::optional<CHyprColor>  m_bForcedBarColor;
    std::optional<CHyprColor>  m_bForcedTitleColor;

    Time::steady_tp            m_lastMouseDown = Time::steadyNow();

    PHLANIMVAR<CHyprColor>     m_cRealBarColor;

    Vector2D                   cursorRelativeToBar();

#if __has_include(<hyprland/src/render/Context.hpp>)
    void renderPass(Render::CRenderContext& ctx, PHLMONITOR, float const& a, const Render::SWindowRenderPresentation& presentation);
    void renderBarButtons(Render::CRenderContext& ctx, CBox* barBox, float scale, float a);
    void renderBarButtonsText(Render::CRenderContext& ctx, CBox* barBox, float scale, float a);
    CBox assignedBoxGlobal(const Render::SWindowRenderPresentation& presentation);
#else
    void renderPass(PHLMONITOR, float const& a);
    void renderBarButtons(CBox* barBox, float scale, float a);
    void renderBarButtonsText(CBox* barBox, float scale, float a);
#endif
    void                       renderBarTitle(const Vector2D& bufferSize, const float scale);
    void damageOnButtonHover();

    bool inputIsValid();
    void onMouseButton(Event::SCallbackInfo& info, IPointer::SButtonEvent e);
    void onTouchDown(Event::SCallbackInfo& info, ITouch::SDownEvent e);
    void onTouchUp(Event::SCallbackInfo& info, ITouch::SUpEvent e);
    void onMouseMove(Vector2D coords);
    void onTouchMove(Event::SCallbackInfo& info, ITouch::SMotionEvent e);

    void handleDownEvent(Event::SCallbackInfo& info, std::optional<ITouch::SDownEvent> touchEvent, bool primary = true);
    void handleUpEvent(Event::SCallbackInfo& info);
    void handleMovement();
    bool armButtonPress(Vector2D coords);
    std::optional<size_t> buttonAt(Vector2D coords);
    struct SPendingButton {
        size_t index;
        std::string icon, command;
    };
    std::optional<SPendingButton> m_pressedButton;
    Vector2D m_touchCoords;

    CBox assignedBoxGlobal();


    CHyprSignalListener m_pTouchDownCallback;
    CHyprSignalListener m_pTouchUpCallback;

    CHyprSignalListener m_pTouchMoveCallback;


    std::string         m_szLastTitle;

    bool                m_bDraggingThis  = false;
    bool                m_bTouchEv       = false;
    bool                m_bDragPending   = false;
    bool                m_bCancelledDown = false;
    int                 m_touchId        = 0;

    // store hover state for buttons as a bitfield
    unsigned int m_iButtonHoverState = 0;

    // for dynamic updates
    int    m_iLastHeight = 0;

    size_t getVisibleButtonCount(Config::INTEGER barButtonPadding, Config::INTEGER barPadding, const Vector2D& bufferSize, const float scale);

    friend class CBarPassElement;
};
