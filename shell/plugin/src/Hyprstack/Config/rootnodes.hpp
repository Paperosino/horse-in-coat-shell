#pragma once

#include <qjsengine.h>
#include <qjsonobject.h>
#include <qqmlengine.h>

#include "settings/layerregistry.hpp"
#include "settings/rootnode.hpp"
#include "appearanceconfig.hpp"
#include "backgroundconfig.hpp"
#include "barconfig.hpp"
#include "borderconfig.hpp"
#include "common.hpp"
#include "dashboardconfig.hpp"
#include "generalconfig.hpp"
#include "launcherconfig.hpp"
#include "lockconfig.hpp"
#include "nexusconfig.hpp"
#include "notifsconfig.hpp"
#include "osdconfig.hpp"
#include "serviceconfig.hpp"
#include "sessionconfig.hpp"
#include "sidebarconfig.hpp"
#include "tokens.hpp"
#include "scaledtokens.hpp"
#include "userpaths.hpp"
#include "utilitiesconfig.hpp"

namespace hyprstack::config {

class ConfigRoot : public settings::RootNode {
    CONFIG_NODE_NO_CTOR(ConfigRoot, settings::RootNode)
    QML_ANONYMOUS

    CONFIG_PROPERTY(bool, enabled, true)
    CONFIG_SUBOBJECT(AppearanceConfig, appearance)
    CONFIG_SUBOBJECT(GeneralConfig, general)
    CONFIG_SUBOBJECT(BackgroundConfig, background)
    CONFIG_SUBOBJECT(BarConfig, bar)
    CONFIG_SUBOBJECT(BorderConfig, border)
    CONFIG_SUBOBJECT(DashboardConfig, dashboard)
    CONFIG_SUBOBJECT(LauncherConfig, launcher)
    CONFIG_SUBOBJECT(LockConfig, lock)
    CONFIG_SUBOBJECT(NexusConfig, nexus)
    CONFIG_SUBOBJECT(NotifsConfig, notifs)
    CONFIG_SUBOBJECT(OsdConfig, osd)
    CONFIG_SUBOBJECT(ServiceConfig, services)
    CONFIG_SUBOBJECT(SessionConfig, session)
    CONFIG_SUBOBJECT(SidebarConfig, sidebar)
    CONFIG_SUBOBJECT(UtilitiesConfig, utilities)
    CONFIG_SUBOBJECT(UserPaths, paths)

public:
    explicit ConfigRoot(const QString& path, ConfigRoot* fallback = nullptr, QObject* parent = nullptr);

    Q_PROPERTY(int undoDepth READ undoDepth NOTIFY historyChanged)
    Q_INVOKABLE void beginHistory();
    Q_INVOKABLE void flushHistory();
    Q_INVOKABLE bool undoSettings();
    int undoDepth() const { return static_cast<int>(m_history.size()); }

signals:
    void historyChanged();
    void settingsCommitted();

private:
    QJsonObject snapshot() const;
    void rememberSettings();
    QList<QJsonObject> m_history;
    QJsonObject m_current;
    bool m_tracking = false;
    bool m_restoring = false;
    // Binds the computed appearance values to the global token base values
    void bindTokens();
};

class TokensRoot : public settings::RootNode {
    CONFIG_NODE_NO_CTOR(TokensRoot, settings::RootNode)
    QML_ANONYMOUS

    CONFIG_SUBOBJECT(AppearanceTokens, appearance)
    CONFIG_SUBOBJECT(SizeTokens, sizes)

public:
    explicit TokensRoot(const QString& path, TokensRoot* fallback = nullptr, QObject* parent = nullptr);
    [[nodiscard]] ScaledSizeTokens* scaledSizes() const { return m_scaledSizes; }
private:
    ScaledSizeTokens* m_scaledSizes;
};

namespace detail {

enum class ConfigKind : quint8 {
    Shell,
    Tokens,
};

void loaded(ConfigKind kind, settings::RootNode* layer, const QString& screen);
void loadFailed(ConfigKind kind, const QString& error, const QString& screen);
void saveFailed(ConfigKind kind, const QString& error, const QString& screen);

} // namespace detail

#define SINGLETON_DECL(Type, Root, QmlName)                                                                            \
    class Type : public Root {                                                                                         \
        Q_OBJECT                                                                                                       \
        QML_NAMED_ELEMENT(QmlName)                                                                                     \
        QML_SINGLETON                                                                                                  \
                                                                                                                       \
    public:                                                                                                            \
        static Type* instance();                                                                                       \
        static Type* create(QQmlEngine*, QJSEngine*);                                                                  \
                                                                                                                       \
        [[nodiscard]] Q_INVOKABLE Root* forScreen(const QString& screen);                                              \
                                                                                                                       \
    private:                                                                                                           \
        explicit Type(QObject* parent = nullptr);                                                                      \
                                                                                                                       \
        void onTreeLoaded(settings::RootNode* layer);                                                                  \
        void onTreeLoadFailed(settings::RootNode* layer, const QString& error);                                        \
        void onTreeSaveFailed(settings::RootNode* layer, const QString& error);                                        \
                                                                                                                       \
        void initLayer(Root* layer);                                                                                   \
                                                                                                                       \
        settings::LayerRegistry<Root> m_layers;                                                                        \
    };

SINGLETON_DECL(ConfigSingleton, ConfigRoot, GlobalConfig)
SINGLETON_DECL(TokensSingleton, TokensRoot, TokenConfig)

#undef SINGLETON_DECL

} // namespace hyprstack::config
