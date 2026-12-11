#pragma once
#include "globals.hpp"
#include <hyprland/src/config/shared/complex/ComplexDataTypes.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include "../../native/render-state.hpp"
#ifdef HICS_RENDER_CONTEXT
#include <hyprland/src/render/WindowRenderPresentation.hpp>
#endif

class CScrollOverviewPassElement : public IPassElement {
  public:
    CScrollOverviewPassElement();
    ~CScrollOverviewPassElement() override = default;

    HICS_PASS_CONTEXT_DECL std::vector<UP<IPassElement>> draw(HICS_PASS_CONTEXT_ARG) override;
    ePassElementType              type() override {
        return EK_CUSTOM;
    }
    bool needsLiveBlur(HICS_PASS_CONTEXT_ARG) override;
    bool needsPrecomputeBlur(HICS_PASS_CONTEXT_ARG) override;
    std::optional<CBox> boundingBox(HICS_PASS_CONTEXT_ARG) override;
    CRegion opaqueRegion(HICS_PASS_CONTEXT_ARG) override;

    const char*                   passName() override {
        return "CScrollOverviewPassElement";
    }
};

class COverviewShadowPassElement : public IPassElement {
  public:
    struct SData {
        PHLMONITORREF monitor;
        CBox          fullBox;
        CBox          cutoutBox;
        int           rounding      = 0;
        float         roundingPower = 2.F;
        int           range         = 0;
        int           renderPower   = 0;
        Config::CGradientValueData color;
        float         alpha        = 1.F;
        bool          ignoreWindow = true;
#ifdef HICS_RENDER_CONTEXT
        Render::SWindowRenderPresentation presentation;
#endif
    };

    COverviewShadowPassElement(const SData& data_);
    ~COverviewShadowPassElement() override = default;

    HICS_PASS_CONTEXT_DECL std::vector<UP<IPassElement>> draw(HICS_PASS_CONTEXT_ARG) override;
    ePassElementType              type() override {
        return EK_CUSTOM;
    }
    bool needsLiveBlur(HICS_PASS_CONTEXT_ARG) override;
    bool needsPrecomputeBlur(HICS_PASS_CONTEXT_ARG) override;
    std::optional<CBox> boundingBox(HICS_PASS_CONTEXT_ARG) override;
    CRegion opaqueRegion(HICS_PASS_CONTEXT_ARG) override;

    const char*                   passName() override {
        return "COverviewShadowPassElement";
    }

  private:
    SData data;
};
