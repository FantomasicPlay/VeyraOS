#include <gio/gdesktopappinfo.h>
#include <QtQuick>
#include <LayerShellQt/Window>
#include <LayerShellQt/Shell>
#include <QIcon>
#include <QPainter>
#include <QStandardPaths>
#include <algorithm>

class Icons : public QQuickImageProvider {
public:
    Icons(): QQuickImageProvider(Pixmap) {}
    QPixmap requestPixmap(const QString &key, QSize *size, const QSize &) override {
        QString name = QUrl::fromPercentEncoding(key.toUtf8());
        QPixmap p = name.startsWith('/') ? QIcon(name).pixmap(96) : QIcon::fromTheme(name).pixmap(96);
        if (p.isNull()) p = QIcon::fromTheme("application-x-executable").pixmap(96);
        if(size) *size=p.size();
        return p;
    }
};

class Shell : public QObject {
    Q_OBJECT
public:
    QQuickView menu, panel;
    QVariantList apps, pins;
    Shell() {
        GList *list = g_app_info_get_all();
        for(auto it=list; it; it=it->next) {
            auto a=G_APP_INFO(it->data);
            const char *id=g_app_info_get_id(a);
            if(!id || !g_app_info_should_show(a) || !G_IS_DESKTOP_APP_INFO(a)) continue;
            char *icon=g_desktop_app_info_get_string(G_DESKTOP_APP_INFO(a),"Icon");
            apps << QVariantMap{{"name",QString(id).startsWith("pcmanfm-qt") ? QStringLiteral("Файлы") : QString::fromUtf8(g_app_info_get_display_name(a))},
                                {"key",QString::fromUtf8(id)},{"icon",QString::fromUtf8(icon?icon:"")}};
            g_free(icon);
        }
        g_list_free_full(list,g_object_unref);
        std::sort(apps.begin(),apps.end(),[](const QVariant &a,const QVariant &b){
            return a.toMap()["name"].toString().localeAwareCompare(b.toMap()["name"].toString())<0;
        });
        for(auto prefix:{"brave","pcmanfm-qt","foot.desktop","code.desktop","org.kde.kate","org.videolan.vlc"}) {
            for(const auto &a:apps) if(a.toMap()["key"].toString().startsWith(prefix,Qt::CaseInsensitive)){
                pins<<a; break;
            }
        }
    }
    Q_INVOKABLE void toggle() {
        if(menu.isVisible()) menu.hide(); else menu.show();
    }
    Q_INVOKABLE QString launch(QString id) {
        auto app=g_desktop_app_info_new(id.toUtf8().constData());
        if(!app) return "Приложение недоступно";
        GError *err=nullptr;
        bool ok=g_app_info_launch(G_APP_INFO(app),nullptr,nullptr,&err);
        g_object_unref(app);
        QString message=err?QString::fromUtf8(err->message):QString();
        g_clear_error(&err);
        if(ok) menu.hide();
        return message;
    }
    Q_INVOKABLE QString battery() {
        QDir d("/sys/class/power_supply");
        for(QString dev:d.entryList({"BAT*"},QDir::Dirs | QDir::System)) {
            QFile f(d.filePath(dev+"/capacity"));
            if(f.open(QIODevice::ReadOnly)) return QString::fromLatin1(f.readAll().trimmed())+"%";
        }
        return {};
    }
    bool prepare(QQuickView &v,bool bar) {
        using W=LayerShellQt::Window;
        v.setColor(Qt::transparent);
        v.setResizeMode(QQuickView::SizeRootObjectToView);
        auto layer=W::get(&v);
        layer->setScope(bar?"veyra-panel":"veyra-menu");
        layer->setLayer(bar?W::LayerBottom:W::LayerOverlay);
        layer->setAnchors(W::AnchorBottom);
        layer->setExclusiveZone(bar?68:-1);
        layer->setMargins(QMargins(0,0,0,bar?10:80));
        layer->setKeyboardInteractivity(bar?W::KeyboardInteractivityNone:W::KeyboardInteractivityExclusive);
        v.engine()->addImageProvider("theme",new Icons);
        v.rootContext()->setContextProperty("backend",this);
        v.rootContext()->setContextProperty("programs",apps);
        v.rootContext()->setContextProperty("pinned",pins);
        v.setSource(QUrl(bar?"qrc:/Panel.qml":"qrc:/Menu.qml"));
        auto resize=[this,&v,layer,bar]{
            QSize s=v.screen()->geometry().size();
            QSize target(bar?s.width()-24:qMin(490,s.width()-24),bar?60:qMin(qMin(565,135+86*qMax(1,int((apps.size()+3)/4))),s.height()-104));
            v.resize(target);
            layer->setDesiredSize(target);
        };
        resize();
        connect(v.screen(),&QScreen::geometryChanged,&v,resize);
        return v.status()==QQuickView::Ready;
    }
};

int main(int argc,char **argv){
    LayerShellQt::Shell::useLayerShell();
    QGuiApplication app(argc,argv);
    if(!app.platformName().startsWith("wayland")) return 1;
    QIcon::setThemeName("Papirus-Dark");
    Shell shell;
    if(!shell.prepare(shell.menu,false)||!shell.prepare(shell.panel,true)) return 2;
    shell.panel.show();
    qunsetenv("QT_WAYLAND_SHELL_INTEGRATION");
    // Only child applications use qt6ct. Respect a user-selected platform theme.
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORMTHEME") &&
        !QStandardPaths::findExecutable("qt6ct").isEmpty() &&
        !QStandardPaths::locate(QStandardPaths::GenericConfigLocation,
                                "qt6ct/qt6ct.conf").isEmpty()) {
        qputenv("QT_QPA_PLATFORMTHEME", "qt6ct");
    }
    return app.exec();
}
#include "main.moc"
