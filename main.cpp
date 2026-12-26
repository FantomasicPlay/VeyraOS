#include <gio/gdesktopappinfo.h>
#include <QtQuick>
#include <LayerShellQt/Window>
#include <LayerShellQt/Shell>
#include <QIcon>
#include <QPainter>
#include <QStandardPaths>
#include <algorithm>
#include <memory>
#include "Tasks.hpp"
#include "SystemStatus.hpp"
#include "NotificationFeed.hpp"
#include "PanelPreferences.hpp"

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

class WindowOutline : public QQuickPaintedItem {
public:
    using QQuickPaintedItem::QQuickPaintedItem;
    QImage frame;
    void paint(QPainter *p) override {
        if(!frame.isNull()){
            p->setRenderHint(QPainter::SmoothPixmapTransform);
            p->drawImage(boundingRect().toRect(),frame);
        }
        p->setRenderHint(QPainter::Antialiasing);
        p->setBrush(QColor(119,193,255,36));
        p->setPen(QPen(QColor(164,218,255,240),3));
        p->drawRoundedRect(boundingRect().adjusted(2,2,-2,-2),10,10);
    }
};

class Shell : public QObject {
    Q_OBJECT
public:
    Tasks tasks;
    SystemStatus status;
    NotificationFeed notifications;
    PanelPreferences panelPrefs;
    QQuickView menu, panel, popup, quick;
    QQuickWindow marker;
    QVariantList apps, pins;
    QTimer catalogTimer;
    GAppInfoMonitor *monitor=nullptr;
    Q_SIGNAL void catalogChanged();
    explicit Shell(bool preview=false) {
        if(preview) return;
        readApps();
        if(QCoreApplication::arguments().contains("--check-ui")) return;
        tasks.init(pins,apps);
        catalogTimer.setSingleShot(true);
        catalogTimer.setInterval(350);
        connect(&catalogTimer,&QTimer::timeout,this,[this]{
            const auto previous=apps;
            readApps();
            if(previous==apps) return;
            tasks.hide();
            tasks.updateCatalog(pins,apps);
            menu.rootObject()->setProperty("pinId",QString());
            menu.rootContext()->setContextProperty("programs",apps);
            emit catalogChanged();
        });
        monitor=g_app_info_monitor_get();
        g_signal_connect(monitor,"changed",G_CALLBACK(onCatalogChanged),this);
    }
    ~Shell() override {
        if(monitor){
            g_signal_handlers_disconnect_by_data(monitor,this);
            g_object_unref(monitor);
        }
    }
    static void onCatalogChanged(GAppInfoMonitor *,gpointer data){
        static_cast<Shell*>(data)->catalogTimer.start();
    }
    void readApps(){
        apps.clear();
        pins.clear();
        GList *list = g_app_info_get_all();
        for(auto it=list; it; it=it->next) {
            auto a=G_APP_INFO(it->data);
            const char *id=g_app_info_get_id(a);
            if(!id || !g_app_info_should_show(a) || !G_IS_DESKTOP_APP_INFO(a)) continue;
            char *icon=g_desktop_app_info_get_string(G_DESKTOP_APP_INFO(a),"Icon");
            char *startup=g_desktop_app_info_get_string(G_DESKTOP_APP_INFO(a),"StartupWMClass");
            QStringList terms;
            auto desktop=G_DESKTOP_APP_INFO(a);
            if(auto generic=g_desktop_app_info_get_generic_name(desktop)) terms<<QString::fromUtf8(generic);
            if(auto words=g_desktop_app_info_get_keywords(desktop))
                for(;*words;++words) terms<<QString::fromUtf8(*words);
            apps << QVariantMap{{"name",QString(id).startsWith("pcmanfm-qt") ? QStringLiteral("Файлы") : QString::fromUtf8(g_app_info_get_display_name(a))},
                                {"keywords",terms.join(" ")},{"startup",QString::fromUtf8(startup?startup:"")},{"key",QString::fromUtf8(id)},{"icon",QString::fromUtf8(icon?icon:"")}};
            g_free(icon); g_free(startup);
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
        quick.hide();
        tasks.hide();
        if(menu.isVisible()) menu.hide(); else menu.show();
    }
    Q_INVOKABLE QString newWindow(QString id) {
        auto app=g_desktop_app_info_new(id.toUtf8().constData());
        if(!app) return "Приложение недоступно";
        auto actions=g_desktop_app_info_list_actions(app);
        for(auto it=actions; it && *it; ++it){
            if(!g_ascii_strcasecmp(*it,"new-window") || !g_ascii_strcasecmp(*it,"newwindow")){
                g_desktop_app_info_launch_action(app,*it,nullptr);
                g_object_unref(app);
                return {};
            }
        }
        g_object_unref(app);
        return launch(id);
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
    Q_INVOKABLE void panelSettings(){ showQuickPage("panel"); }
    Q_INVOKABLE void calendar(){ showQuickPage("calendar"); }
    Q_INVOKABLE void toggleQuick(){ showQuickPage("main"); }
    Q_INVOKABLE void openMenuPower(){ showQuickPage("power", true); }
    Q_INVOKABLE void closeQuick(){ quick.hide(); }

    Q_INVOKABLE void backFromPower(){
        if(quick.rootObject()->property("fromMenu").toBool()){
            toggle();
        } else {
            showQuickPage("main");
        }
    }

    void showQuickPage(const QString &page, bool fromMenu = false){
        auto *content = quick.rootObject();
        if(quick.isVisible() && content->property("page").toString() == page){
            quick.hide();
            return;
        }
        menu.hide();
        tasks.hide();
        content->setProperty("pending", QString());
        content->setProperty("prefError",false);
        content->setProperty("fromMenu", fromMenu);
        if(page=="calendar") content->setProperty("month",QDateTime::currentDateTime());
        content->setProperty("page", page);
        status.refresh();
        if(page=="power") status.checkPower();
        quick.show();
    }
    bool setupQuick(){
        using W=LayerShellQt::Window;
        connect(&status,&SystemStatus::powerDone,&quick,&QWindow::hide);
        quick.setColor(Qt::transparent);
        quick.setResizeMode(QQuickView::SizeRootObjectToView);
        auto layer=W::get(&quick);
        layer->setScope("veyra-quick");
        layer->setLayer(qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW") ? W::LayerTop : W::LayerOverlay);
        layer->setAnchors(QFlags<W::Anchor>{W::AnchorBottom,W::AnchorRight});
        layer->setExclusiveZone(-1);
        layer->setKeyboardInteractivity(W::KeyboardInteractivityExclusive);
        quick.rootContext()->setContextProperty("systemInfo",&status);
        quick.rootContext()->setContextProperty("panelPrefs",&panelPrefs);
        quick.rootContext()->setContextProperty("feed",&notifications);
        connect(&quick,&QWindow::visibleChanged,this,[this](bool visible){
            if(!visible) notifications.clear();
        });
        quick.rootContext()->setContextProperty("tasks",&tasks);
        quick.rootContext()->setContextProperty("backend",this);
        quick.rootContext()->setContextProperty("compositorBlur", qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW"));
        auto resize=[this,layer]{
            auto size=panel.screen()->geometry().size();
            quick.resize(size);
            layer->setDesiredSize(size);
        };
        resize();
        connect(panel.screen(),&QScreen::geometryChanged,&quick,resize);
        quick.setSource(QUrl("qrc:/QuickSettings.qml"));
        return quick.status()==QQuickView::Ready;
    }
    bool setupPopup() {
        using W=LayerShellQt::Window;
        marker.setColor(Qt::transparent);
        marker.setFlags(Qt::FramelessWindowHint|Qt::WindowTransparentForInput|Qt::WindowDoesNotAcceptFocus);
        auto mark=W::get(&marker);
        mark->setScope("veyra-outline");
        mark->setLayer(W::LayerTop);
        mark->setAnchors(QFlags<W::Anchor>{W::AnchorLeft,W::AnchorTop});
        mark->setExclusiveZone(-1);
        mark->setKeyboardInteractivity(W::KeyboardInteractivityNone);
        auto ink=new WindowOutline(marker.contentItem());
        connect(&tasks,&Tasks::refreshOutline,this,[ink](QImage frame){
            ink->frame=frame; ink->update();
        });
        connect(&tasks,&Tasks::outline,this,[this,mark,ink](QRect rect,QImage frame){
            ink->frame=frame; ink->update();
            if(!rect.isValid() || !popup.isVisible()){ marker.hide(); return; }
            auto screen=QGuiApplication::screenAt(rect.center());
            if(!screen) return;
            marker.setScreen(screen);
            const auto origin=screen->geometry().topLeft();
            const auto area=rect.intersected(screen->geometry()).translated(-origin);
            mark->setMargins(QMargins(area.x(),area.y(),0,0));
            mark->setDesiredSize(area.size());
            ink->setSize(area.size());
            marker.resize(area.size());
            marker.show();
        });
        popup.setColor(Qt::transparent);
        popup.setResizeMode(QQuickView::SizeRootObjectToView);
        auto layer=W::get(&popup);
        layer->setScope("veyra-tasks");
        layer->setLayer(qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW") ? W::LayerTop : W::LayerOverlay);
        layer->setAnchors(QFlags<W::Anchor>{W::AnchorLeft, W::AnchorBottom});
        layer->setExclusiveZone(-1);
        layer->setKeyboardInteractivity(W::KeyboardInteractivityNone);
        popup.engine()->addImageProvider("theme",new Icons);
        popup.rootContext()->setContextProperty("panelPrefs",&panelPrefs);
        popup.rootContext()->setContextProperty("tasks",&tasks);
        popup.rootContext()->setContextProperty("backend",this);
        popup.rootContext()->setContextProperty("compositorBlur", qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW"));
        connect(&tasks,&Tasks::dismissed,this,[this]{popup.hide();});
        connect(&tasks,&Tasks::openGroup,this,[this,layer](QString k,bool context,int x){
            quick.hide();
            menu.hide();
            auto screen=panel.screen()->geometry().size();
            int count=0;
            bool movable=false;
            for(auto v:tasks.groups()){
                auto a=v.toMap();
                if(a["group"].toString()==k){
                    count=a["rows"].toList().size();
                    movable=a["pinIndex"].toInt()>=0 && tasks.pinKeys().size()>1;
                }
            }
            const bool tabs=k=="@tabs";
            if(tabs) count=x;
            QSize size(qMin(screen.width()-32,context?310:qMin(4,count)*240+20),
                       qMin(screen.height()-100,context?qMin(9,count)*38+(movable?198:160):204));
            int left=qBound(12,x+12-size.width()/2,screen.width()-size.width()-12);
            if(tabs) left=(screen.width()-size.width())/2;
            layer->setMargins(QMargins(left,0,0,tabs?(screen.height()-size.height())/2:70));
            layer->setDesiredSize(size);
            popup.resize(size);
            popup.show();
        });
        popup.setSource(QUrl("qrc:/Switcher.qml"));
        return popup.status()==QQuickView::Ready;
    }
    bool prepare(QQuickView &v,bool bar) {
        using W=LayerShellQt::Window;
        v.setColor(Qt::transparent);
        v.setResizeMode(QQuickView::SizeRootObjectToView);
        auto layer=W::get(&v);
        layer->setScope(bar?"veyra-panel":"veyra-menu");
        const auto popupLayer = qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW") ? W::LayerTop : W::LayerOverlay;
        layer->setLayer(bar ? W::LayerBottom : popupLayer);
        layer->setAnchors(W::AnchorBottom);
        layer->setExclusiveZone(bar?68:-1);
        layer->setMargins(QMargins(0,0,0,bar?10:80));
        layer->setKeyboardInteractivity(bar?W::KeyboardInteractivityNone:W::KeyboardInteractivityExclusive);
        v.engine()->addImageProvider("theme",new Icons);
        v.rootContext()->setContextProperty("systemInfo",&status);
        v.rootContext()->setContextProperty("tasks",&tasks);
        v.rootContext()->setContextProperty("backend",this);
        v.rootContext()->setContextProperty("compositorBlur", qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW"));
        v.rootContext()->setContextProperty("panelPrefs",&panelPrefs);
        v.rootContext()->setContextProperty("programs",apps);
        v.setSource(QUrl(bar?"qrc:/Panel.qml":"qrc:/Menu.qml"));
        auto resize=[this,&v,layer,bar]{
            QSize s=v.screen()->geometry().size();
            QSize target(bar?s.width()-24:qMin(490,s.width()-24),bar?60:qMin(qBound(280,135+86*int((apps.size()+3)/4),565),s.height()-104));
            v.resize(target);
            layer->setDesiredSize(target);
        };
        resize();
        if(!bar) connect(this,&Shell::catalogChanged,&v,resize);
        connect(v.screen(),&QScreen::geometryChanged,&v,resize);
        return v.status()==QQuickView::Ready;
    }
};

int main(int argc,char **argv){
    LayerShellQt::Shell::useLayerShell();
    QGuiApplication app(argc,argv);
    if(!app.platformName().startsWith("wayland")) return 1;
    QIcon::setThemeName("Papirus-Dark");
    const bool preview=app.arguments().contains("--preview-quick");
    std::unique_ptr<QTemporaryDir> isolated;
    if(preview){
        isolated=std::make_unique<QTemporaryDir>();
        if(!isolated->isValid()) return 2;
        qputenv("XDG_CONFIG_HOME",isolated->path().toUtf8());
        qputenv("ORBITA_POWER_TEST","1");
    }
    Shell shell(preview);
    if(preview){
        if(!shell.setupQuick()) return 2;
        QObject::connect(&shell.quick,&QWindow::visibleChanged,&app,
                         [&app](bool visible){ if(!visible) app.quit(); });
        shell.status.start();
        shell.quick.show();
        const int timeout=app.arguments().contains("--smoke-quick") ? 800 : 600000;
        QTimer::singleShot(timeout,&shell.quick,&QWindow::hide);
        return app.exec();
    }
    if(!shell.setupQuick() || !shell.setupPopup() || !shell.prepare(shell.menu,false)||!shell.prepare(shell.panel,true)) return 2;
    if(app.arguments().contains("--check-ui")) return 0;
    shell.status.start();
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
