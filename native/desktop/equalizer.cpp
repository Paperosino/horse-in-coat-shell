// A passive smart filter. WirePlumber owns routing and the physical default.
#include <pipewire/pipewire.h>
#include <pipewire/impl-module.h>
#include <pipewire/extensions/metadata.h>
#include <spa/param/props.h>
#include <spa/pod/builder.h>
#include <nlohmann/json.hpp>
#include <array>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <string>
#include <sys/inotify.h>
#include <unistd.h>

namespace {
using Json = nlohmann::json;
constexpr std::array frequencies{31,63,125,250,500,1000,2000,4000,8000,16000};
struct Settings {
    bool enabled = false, bypass = false;
    std::array<float,10> gains{};
};

Settings readSettings(const std::filesystem::path& path) {
    std::error_code error;
    if (!std::filesystem::is_regular_file(path,error) || std::filesystem::file_size(path,error)>16384)
        return {};
    std::ifstream input(path);
    std::array<char,16385> bytes{};
    input.read(bytes.data(),bytes.size());
    if (input.gcount()>=static_cast<long>(bytes.size())) return {};
    auto json = Json::parse(bytes.data(),bytes.data()+input.gcount(),nullptr,false);
    if (!json.is_object() || !json["enabled"].is_boolean() || !json["bypass"].is_boolean()
        || !json["gains"].is_array() || json["gains"].size()!=10) return {};
    Settings s{json["enabled"],json["bypass"]};
    for (size_t i=0;i<s.gains.size();++i) {
        const auto& value=json["gains"][i];
        if (!value.is_number() || value < -12 || value > 12) return {};
        s.gains[i]=value.get<float>();
    }
    return s;
}

std::string graph(const Settings& settings) {
    Json nodes=Json::array(),links=Json::array();
    for (size_t i=0;i<frequencies.size();++i) {
        const std::string name="eq"+std::to_string(i);
        nodes.push_back({{"type","builtin"},{"name",name},{"label","bq_peaking"},
            {"control",{{"Freq",frequencies[i]},{"Q",1.4},{"Gain",settings.gains[i]}}}});
        if (i) links.push_back({{"output","eq"+std::to_string(i-1)+":Out"},{"input",name+":In"}});
    }
    Json args={
        {"node.description","hics Equalizer"},{"media.name","hics Equalizer"},
        {"filter.graph",{{"nodes",nodes},{"links",links}}},
        {"audio.channels",2},{"audio.position",{"FL","FR"}},
        {"capture.props",{{"node.name","hics.eq.input"},{"media.class","Audio/Sink"},
            {"filter.smart",true},{"filter.smart.name","hics.eq"},{"filter.smart.targetable",false},
            {"filter.smart.disabled",true},{"node.link-group","hics.eq"},{"priority.session",0}}},
        {"playback.props",{{"node.name","hics.eq.output"},{"node.passive",true},{"node.link-group","hics.eq"}}}
    };
    return args.dump();
}

struct Controller {
    std::filesystem::path file;
    Settings settings;
    pw_main_loop* mainLoop{};
    pw_core* core{};
    pw_registry* registry{};
    pw_metadata* metadata{};
    pw_node* node{};
    uint32_t id=PW_ID_ANY, metadataId=PW_ID_ANY;
    int closing=-1, result=0;
    spa_source* deadline{};

    void route(bool disabled) {
        if (metadata && node)
            pw_metadata_set_property(metadata,id,"filter.smart.disabled","Spa:String:JSON",disabled?"true":"false");
    }
    void stop() {
        if (closing>=0) return;
        route(true);
        closing=pw_core_sync(core,PW_ID_CORE,0);
        timespec timeout{1,0};
        pw_loop_update_timer(pw_main_loop_get_loop(mainLoop),deadline,&timeout,nullptr,false);
    }
    void gain(size_t index) {
        uint8_t buffer[256];
        spa_pod_builder builder=SPA_POD_BUILDER_INIT(buffer,sizeof(buffer));
        spa_pod_frame props,params;
        spa_pod_builder_push_object(&builder,&props,SPA_TYPE_OBJECT_Props,SPA_PARAM_Props);
        spa_pod_builder_prop(&builder,SPA_PROP_params,0);
        spa_pod_builder_push_struct(&builder,&params);
        spa_pod_builder_string(&builder,("eq"+std::to_string(index)+":Gain").c_str());
        spa_pod_builder_float(&builder,settings.gains[index]);
        spa_pod_builder_pop(&builder,&params);
        auto* pod=static_cast<spa_pod*>(spa_pod_builder_pop(&builder,&props));
        pw_node_set_param(node,SPA_PARAM_Props,0,pod);
    }
    void reload() {
        if (closing>=0) return;
        const auto previous=settings;
        settings=readSettings(file);
        if (!settings.enabled) return stop();
        if (node) for (size_t i=0;i<10;++i)
            if (settings.gains[i]!=previous.gains[i]) gain(i);
        if (previous.bypass!=settings.bypass) route(settings.bypass);
    }
    static void global(void* data,uint32_t object,uint32_t,const char* type,uint32_t version,const spa_dict* props) {
        auto& s=*static_cast<Controller*>(data);
        if (!props || s.closing>=0) return;
        const auto match=[&](const char* key,const char* value) {
            const auto* actual=spa_dict_lookup(props,key);
            return actual && !strcmp(actual,value);
        };
        if (!strcmp(type,PW_TYPE_INTERFACE_Metadata) && !s.metadata && match("metadata.name","filters")) {
            s.metadataId=object;
            s.metadata=static_cast<pw_metadata*>(pw_registry_bind(s.registry,object,type,std::min(version,static_cast<uint32_t>(PW_VERSION_METADATA)),0));
        } else if (!strcmp(type,PW_TYPE_INTERFACE_Node) && !s.node && match("node.name","hics.eq.input")) {
            s.id=object;
            s.node=static_cast<pw_node*>(pw_registry_bind(s.registry,object,type,std::min(version,static_cast<uint32_t>(PW_VERSION_NODE)),0));
            if (s.node) for (size_t i=0;i<10;++i) s.gain(i);
        } else return;
        s.route(s.settings.bypass);
    }
    static void removed(void* data,uint32_t object) {
        auto& s=*static_cast<Controller*>(data);
        if (object==s.metadataId && s.metadata) {
            pw_proxy_destroy(reinterpret_cast<pw_proxy*>(s.metadata));
            s.metadata=nullptr;
        }
        if (object==s.id && s.closing<0) {
            s.result=1;
            pw_main_loop_quit(s.mainLoop);
        }
    }
};
}

int main(int argc,char** argv) {
    Controller s;
    auto* config=getenv("XDG_CONFIG_HOME");
    s.file=(config && *config ? std::filesystem::path(config) : std::filesystem::path(getenv("HOME"))/".config")/"hics/equalizer.json";
    s.settings=readSettings(s.file);
    if (!s.settings.enabled) return 0;
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals,SIGTERM);
    if (sigprocmask(SIG_BLOCK,&signals,nullptr)<0) return 1;
    pw_init(&argc,&argv);
    s.mainLoop=pw_main_loop_new(nullptr);
    if (!s.mainLoop) return 1;
    auto* loop=pw_main_loop_get_loop(s.mainLoop);
    auto* context=pw_context_new(loop,nullptr,0);
    if (!context) return 1;
    s.core=pw_context_connect(context,nullptr,0);
    if (!s.core) return 1;
    const pw_core_events coreEvents{
        .version=PW_VERSION_CORE_EVENTS,
        .done=[](void* data,uint32_t,int seq){
            auto& c=*static_cast<Controller*>(data);
            if (seq==c.closing) pw_main_loop_quit(c.mainLoop);
        },
        .error=[](void* data,uint32_t id,int,int res,const char* reason){
            auto& c=*static_cast<Controller*>(data);
            fprintf(stderr,"hics equalizer: %s\n",reason);
            if (id==PW_ID_CORE || res==-EPIPE) {
                c.result=1;
                pw_main_loop_quit(c.mainLoop);
            }
        }
    };
    spa_hook coreHook{},registryHook{};
    pw_core_add_listener(s.core,&coreHook,&coreEvents,&s);
    s.registry=pw_core_get_registry(s.core,PW_VERSION_REGISTRY,0);
    const pw_registry_events events{.version=PW_VERSION_REGISTRY_EVENTS,.global=Controller::global,.global_remove=Controller::removed};
    pw_registry_add_listener(s.registry,&registryHook,&events,&s);
    const auto args=graph(s.settings);
    auto* module=pw_context_load_module(context,"libpipewire-module-filter-chain",args.c_str(),nullptr);
    if (!module) { perror("hics: filter-chain");return 1; }
    const int fd=inotify_init1(IN_CLOEXEC|IN_NONBLOCK);
    if (fd<0 || inotify_add_watch(fd,s.file.parent_path().c_str(),IN_CLOSE_WRITE|IN_MOVED_TO|IN_MOVED_FROM|IN_DELETE|IN_MOVE_SELF|IN_DELETE_SELF)<0) return 1;
    auto* input=pw_loop_add_io(loop,fd,SPA_IO_IN,true,[](void* data,int fd,uint32_t){
        alignas(inotify_event) char events[8192];
        const auto length=read(fd,events,sizeof(events));
        for (ssize_t offset=0;offset<length;) {
            const auto* event=reinterpret_cast<const inotify_event*>(events+offset);
            if (!event->len || !strcmp(event->name,"equalizer.json")) {
                static_cast<Controller*>(data)->reload();
                break;
            }
            offset+=sizeof(*event)+event->len;
        }
    },&s);
    s.deadline=pw_loop_add_timer(loop,[](void* data,uint64_t){
        auto& c=*static_cast<Controller*>(data);
        if (c.closing<0 && c.metadata && c.node) return;
        if (c.closing<0) c.result=1;
        pw_main_loop_quit(c.mainLoop);
    },&s);
    if (!s.deadline) return 1;
    timespec timeout{8,0};
    pw_loop_update_timer(loop,s.deadline,&timeout,nullptr,false);
    auto* term=pw_loop_add_signal(loop,SIGTERM,[](void* data,int){static_cast<Controller*>(data)->stop();},&s);
    if (!input || !term) return 1;
    s.reload();
    pw_main_loop_run(s.mainLoop);
    pw_loop_destroy_source(loop,term);
    pw_loop_destroy_source(loop,input);
    pw_loop_destroy_source(loop,s.deadline);
    spa_hook_remove(&registryHook);
    spa_hook_remove(&coreHook);
    pw_context_destroy(context);
    pw_main_loop_destroy(s.mainLoop);
    pw_deinit();
    return s.result;
}
