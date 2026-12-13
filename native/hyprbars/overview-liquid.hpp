#pragma once
#include "overview-blur.hpp"

namespace HyprstackOverview {
// Two signed distance fields and a thinning quadratic bridge form ONE outline.
// The small RGBA target belongs only to the transition, never to a desktop.
class LiquidCards {
    SP<CShader> program;
    SP<Render::IFramebuffer> buffer;
    bool attempted = false;
    GLint dims, first, second, borderA, borderB, phase;

  public:
    void release() { buffer.reset(); }
    bool prepare() {
        if (attempted) return bool(program);
        attempted = true;
        auto shader = makeShared<CShader>();
        const std::string vertex = R"glsl(#version 300 es
precision highp float;
in vec2 pos;
out vec2 uv;
void main() { uv=pos; gl_Position=vec4(pos*2.-1.,0.,1.); }
)glsl";
        const std::string fragment = R"glsl(#version 300 es
precision highp float;
in vec2 uv;
uniform sampler2D tex;
uniform vec2 size;
uniform vec4 parent, child, rimA, rimB;
uniform float separation;
out vec4 result;

float rounded(vec2 p, vec4 b, float r) {
    vec2 d=abs(p-b.xy)-b.zw+r;
    return length(max(d,0.))+min(max(d.x,d.y),0.)-r;
}
float joinFields(float a,float b,float k) {
    float h=max(k-abs(a-b),0.)/k;
    return min(a,b)-k*h*h*.25;
}
vec3 paper(vec2 p,vec4 b) {
    vec2 q=clamp(.5+.5*(p-b.xy)/b.zw,.003,.997);
    return texture(tex,q).rgb;
}
void main() {
    vec2 p=uv*size;
    float u=separation, H=parent.w*2.;
    float strain=sin(3.14159265*u);
    float ar=min(parent.z,parent.w);
    float br=min(child.z,child.w);
    float da=rounded(p,parent,min(ar,10.));
    float db=rounded(p,child,mix(br,min(br,10.),smoothstep(.58,1.,u)));
    // Keep the parent rigid. Only its joining edge participates in the field.
    float side=sign(child.x-parent.x);
    float along=(p.x-parent.x)*side-parent.z;
    float local=smoothstep(-.23*H,0.,along);
    vec2 axis=child.xy-parent.xy;
    float t=clamp(dot(p-parent.xy,axis)/max(dot(axis,axis),1.),0.,1.);
    // Negative radius splits the neck at its waist. Both ends retract into
    // their respective lobes, so no isolated dot survives the break.
    float pinch=smoothstep(.30,.81,u);
    float mid=4.*t*(1.-t);
    float radius=mix(ar,br,t)*.52-H*(.025+.36*pinch)*mid*mid;
    float neck=length(p-parent.xy-t*axis)-radius;
    float k=max(.01,H*.36*smoothstep(0.,.25,u)*(1.-smoothstep(.63,.90,u)));
    float d=mix(da,joinFields(joinFields(da,db,k),neck,k),local);
    if (u<.18) d=mix(da,d,smoothstep(0.,.18,u));
    float aa=max(.25,fwidth(d)*.55);
    float alpha=1.-smoothstep(-aa,aa,d);
    float blend=local*smoothstep(-.19*H,.19*H,da-db);
    vec4 rim=mix(rimA,rimB,blend);
    vec3 fill=mix(paper(p,parent),paper(p,child),blend);
    float tension=local*strain*mid*(1.-smoothstep(.74,.96,u));
    fill=mix(fill,rim.rgb,.13*tension);
    float edge=smoothstep(-rim.a-aa,-rim.a+aa,d);
    result=vec4(mix(fill,rim.rgb,edge)*alpha,alpha);
}
)glsl";
        if (!shader->createProgram(vertex,fragment,true,true)) return false;
        program=shader;
        const auto loc=[&](const char* name){return glGetUniformLocation(program->program(),name);};
        dims=loc("size"); first=loc("parent"); second=loc("child");
        borderA=loc("rimA"); borderB=loc("rimB"); phase=loc("separation");
        return true;
    }
    SP<Render::ITexture> render(
#ifdef HICS_HYPRLAND_057
        Render::CRenderContext& ctx,
#endif
        SP<Render::IFramebuffer> target, SP<Render::ITexture> wallpaper, CBox bounds,
        double scale,CBox a,CBox b,double u,CHyprColor accent,bool activeA,bool activeB) {
        if (!target || !wallpaper || !prepare()) return {};
        auto* r=g_pHyprRenderer.get();
        GLint viewport[4],scissor[4],vao,active,texture;
        glGetIntegerv(GL_VIEWPORT,viewport); glGetIntegerv(GL_SCISSOR_BOX,scissor);
        glGetIntegerv(GL_VERTEX_ARRAY_BINDING,&vao); glGetIntegerv(GL_ACTIVE_TEXTURE,&active);
        glActiveTexture(GL_TEXTURE0); glGetIntegerv(GL_TEXTURE_BINDING_2D,&texture);
        const bool blend=glIsEnabled(GL_BLEND),stencil=glIsEnabled(GL_STENCIL_TEST),clip=glIsEnabled(GL_SCISSOR_TEST);
        auto bind=r->bindTempFB(
#ifdef HICS_HYPRLAND_057
            ctx,
#endif
            target);
        Hyprutils::Utils::CScopeGuard restore([&]{
            r->setViewport(viewport[0],viewport[1],viewport[2],viewport[3]);
            r->blend(blend);
            Render::GL::g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST,stencil);
            Render::GL::g_pHyprOpenGL->setCapStatus(GL_SCISSOR_TEST,clip);
            glScissor(scissor[0],scissor[1],scissor[2],scissor[3]);
            glBindVertexArray(vao);
            glActiveTexture(GL_TEXTURE0); glBindTexture(GL_TEXTURE_2D,texture); glActiveTexture(active);
        });
        if (!buffer) buffer=r->createFB("hics overview liquid");
        if (!buffer || !buffer->alloc(std::ceil(bounds.w*scale),std::ceil(bounds.h*scale),DRM_FORMAT_ABGR8888)) return {};
        r->bindFB(
#ifdef HICS_HYPRLAND_057
            ctx,
#endif
            buffer);
        r->setViewport(0,0,buffer->m_size.x,buffer->m_size.y);
        r->blend(false); r->disableScissor();
        Render::GL::g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST,false);
        Render::GL::g_pHyprOpenGL->useShader(program);
        glActiveTexture(GL_TEXTURE0); wallpaper->bind();
        program->setUniformInt(SHADER_TEX,0);
        glUniform2f(dims,bounds.w,bounds.h);
        glUniform1f(phase,u);
        const auto shape=[&](GLint slot,GLint rim,CBox rect,bool selected){
            glUniform4f(slot,rect.x-bounds.x+rect.w/2,rect.y-bounds.y+rect.h/2,rect.w/2,rect.h/2);
            if (selected) glUniform4f(rim,accent.r,accent.g,accent.b,3);
            else glUniform4f(rim,.52,.54,.60,1);
        };
        shape(first,borderA,a,activeA); shape(second,borderB,b,activeB);
        glBindVertexArray(program->getUniformLocation(SHADER_SHADER_VAO));
        glDrawArrays(GL_TRIANGLE_STRIP,0,4);
        return buffer->getTexture();
    }
};
}
