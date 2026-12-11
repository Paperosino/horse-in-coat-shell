#pragma once
#include <hyprland/src/render/pass/PassElement.hpp>
#if __has_include(<hyprland/src/render/Context.hpp>)
#include <hyprland/src/render/WindowRenderPresentation.hpp>
#endif

class CHyprBar;

class CBarPassElement : public IPassElement {
  public:
    struct SBarData {
        CHyprBar* deco = nullptr;
        float     a    = 1.F;
#if __has_include(<hyprland/src/render/Context.hpp>)
        Render::SWindowRenderPresentation presentation;
#endif
    };

    CBarPassElement(const SBarData& data_);
    virtual ~CBarPassElement() = default;

#if __has_include(<hyprland/src/render/Context.hpp>)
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
