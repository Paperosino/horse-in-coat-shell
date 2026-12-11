#pragma once
#include "../hyprland-version.hpp"
#include <hyprland/src/render/pass/PassElement.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/WindowRenderPresentation.hpp>
#endif

class CHyprBar;

class CBarPassElement : public IPassElement {
  public:
    struct SBarData {
        CHyprBar* deco = nullptr;
        float     a    = 1.F;
#ifdef HICS_HYPRLAND_057
        Render::SWindowRenderPresentation presentation;
#endif
    };

    CBarPassElement(const SBarData& data_);
    virtual ~CBarPassElement() = default;

#ifdef HICS_HYPRLAND_057
    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override;
    bool needsLiveBlur(Render::CRenderContext& ctx) override;
    bool needsPrecomputeBlur(Render::CRenderContext& ctx) override;
    std::optional<CBox> boundingBox(Render::CRenderContext& ctx) override;
#else
    std::vector<UP<IPassElement>> draw() override;
    bool needsLiveBlur() override;
    bool needsPrecomputeBlur() override;
    std::optional<CBox> boundingBox() override;
#endif

    virtual const char*                   passName() override {
        return "CBarPassElement";
    }

    virtual ePassElementType type() override {
        return EK_CUSTOM;
    }

  private:
    SBarData data;
};
