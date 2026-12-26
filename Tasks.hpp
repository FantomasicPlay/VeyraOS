#pragma once
#include <QtCore>
#include "PanelPins.hpp"
#include "TabCycle.hpp"
#include <climits>
#include <algorithm>
#include <QLocalSocket>
#include <cstring>
#include <unistd.h>
#include <xkbcommon/xkbcommon.h>
#include <QImage>
#include <wayland-client.h>
#include "veyra-wlr.h"
#include "veyra-ext.h"

// A separate connection keeps registry dispatch independent of Qt's Wayland queue.
class Tasks : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList groups READ groups NOTIFY changed)
    Q_PROPERTY(QString layoutCode READ layoutCode NOTIFY layoutChanged)
    using Handle = zwlr_foreign_toplevel_handle_v1;
    using Ext = ext_foreign_toplevel_handle_v1;
    struct Window {
        Tasks *owner;
        int id;
        Handle *handle = nullptr;
        Ext *ext = nullptr;
        QString app, title, identifier;
        bool active = false, minimized = false, ready = false;
        int last = 0;
    };
    wl_display *display = nullptr;
    wl_seat *seat = nullptr;
    wl_keyboard *keyboard = nullptr;
    QStringList layouts;
    QString language = QStringLiteral("—");
    uint32_t groupIndex = 0;

    bool haveHyprLayout = false;
    static QString layoutLabel(const QString &name){
        if(name.startsWith("English")) return "EN";
        if(name.startsWith("Russian")) return "RU";
        if(name.startsWith("German")) return "DE";
        if(name.startsWith("Ukrainian")) return "UA";
        return name.left(2).toUpper();
    }
    void publishLayout(const QString &label){
        if(label!=language){ language=label; emit layoutChanged(); }
    }
    void selectLayout(uint32_t index){
        groupIndex=index;
        if(!haveHyprLayout)
            publishLayout(layouts.value(int(index), QStringLiteral("—")));
    }
    void hyprLayout(const QString &name){
        const auto label=layoutLabel(name.trimmed());
        if(label.isEmpty()) return;
        haveHyprLayout=true;
        publishLayout(label);
    }
    void watchLayout(){
        // Our separate wl_keyboard does not have the focused application's surface.
        const auto instance=qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
        const auto runtime=qEnvironmentVariable("XDG_RUNTIME_DIR");
        if(instance.isEmpty() || runtime.isEmpty()) return;
        const auto path=runtime+"/hypr/"+instance+"/.socket2.sock";
        const auto tabPath=runtime+"/hypr/"+instance+"/veyra-tabs";
        auto stream=new QFile(tabPath,this);
        if(stream->open(QIODevice::ReadWrite|QIODevice::Unbuffered)){
            stream->seek(stream->size());
            auto watcher=new QFileSystemWatcher(this);
            watcher->addPath(tabPath);
            connect(watcher,&QFileSystemWatcher::fileChanged,this,[this,stream]{
                const auto commands=stream->readAll();
                for(char key:commands) tabCommand(key);
            });
        }
        auto events=new QLocalSocket(this);
        auto retry=new QTimer(this);
        retry->setSingleShot(true);
        retry->setInterval(2500);
        auto openEvents=[events,path]{
            if(events->state()==QLocalSocket::UnconnectedState)
                events->connectToServer(path);
        };
        connect(retry,&QTimer::timeout,this,openEvents);
        auto lost=[this,retry]{
            haveHyprLayout=false;
            if(!retry->isActive()) retry->start();
        };
        connect(events,&QLocalSocket::disconnected,this,lost);
        connect(events,&QLocalSocket::errorOccurred,this,lost);
        connect(events,&QLocalSocket::readyRead,this,[this,events]{
            while(events->canReadLine()){
                const auto line=events->readLine();
                if(!line.startsWith("activelayout>>")) continue;
                const auto comma=line.indexOf(',');
                if(comma>=0) hyprLayout(QString::fromUtf8(line.mid(comma+1)));
            }
        });
        connect(events,&QLocalSocket::connected,this,[this,events,retry]{
            retry->stop();
            // Subscribe first. A switch during the initial query wins over its snapshot.
            auto query=new QProcess(events);
            connect(query,&QProcess::errorOccurred,query,[query](QProcess::ProcessError e){
                if(e==QProcess::FailedToStart) query->deleteLater();
            });
            connect(query,&QProcess::finished,this,[this,query,events](int code,QProcess::ExitStatus status){
                query->deleteLater();
                if(haveHyprLayout || events->state()!=QLocalSocket::ConnectedState ||
                   code || status!=QProcess::NormalExit) return;
                const auto doc=QJsonDocument::fromJson(query->readAllStandardOutput());
                const auto keyboards=doc.object().value("keyboards").toArray();
                QString current;
                for(const auto &item:keyboards){
                    const auto kb=item.toObject();
                    const auto name=kb.value("active_keymap").toString().trimmed();
                    if(name.isEmpty()) continue;
                    if(current.isEmpty()) current=name;
                    if(kb.value("main").toBool()){ current=name; break; }
                }
                hyprLayout(current);
            });
            query->start("hyprctl",{"-j","devices"});
            QTimer::singleShot(1800,query,&QProcess::kill);
        });
        openEvents();
    }
    void readMap(uint32_t format,int fd,uint32_t size){
        QFile file;
        if(!file.open(fd,QIODevice::ReadOnly,QFileDevice::AutoCloseHandle)){
            ::close(fd); return;
        }
        if(format!=WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 || !size || size>16*1024*1024) return;
        if(!file.seek(0)) return;
        QByteArray bytes=file.read(size);
        if(bytes.isEmpty()) return;
        auto ctx=xkb_context_new(XKB_CONTEXT_NO_FLAGS);
        if(!ctx) return;
        auto map=xkb_keymap_new_from_string(ctx,bytes.constData(),XKB_KEYMAP_FORMAT_TEXT_V1,XKB_KEYMAP_COMPILE_NO_FLAGS);
        if(map){
            layouts.clear();
            for(xkb_layout_index_t i=0;i<xkb_keymap_num_layouts(map);++i){
                auto name=QString::fromUtf8(xkb_keymap_layout_get_name(map,i)).trimmed();
                const auto label=layoutLabel(name);
                layouts.append(label.isEmpty()?QString::number(i+1):label);
            }
            xkb_keymap_unref(map);
            selectLayout(groupIndex);
        }
        xkb_context_unref(ctx);
    }
    void capabilities(uint32_t caps){
        if(!(caps & WL_SEAT_CAPABILITY_KEYBOARD)){
            if(keyboard) wl_keyboard_destroy(keyboard);
            keyboard=nullptr; layouts.clear(); selectLayout(0); return;
        }
        if(keyboard) return;
        static const wl_keyboard_listener listener {
            [](void*p,wl_keyboard*,uint32_t format,int32_t fd,uint32_t size){
                static_cast<Tasks*>(p)->readMap(format,fd,size);
            },
            [](void*,wl_keyboard*,uint32_t,wl_surface*,wl_array*){},
            [](void*,wl_keyboard*,uint32_t,wl_surface*){},
            [](void*,wl_keyboard*,uint32_t,uint32_t,uint32_t,uint32_t){},
            [](void*p,wl_keyboard*,uint32_t,uint32_t,uint32_t,uint32_t,uint32_t group){
                static_cast<Tasks*>(p)->selectLayout(group);
            },
            [](void*,wl_keyboard*,int32_t,int32_t){}
        };
        keyboard=wl_seat_get_keyboard(seat);
        wl_keyboard_add_listener(keyboard,&listener,this);
    }
    QMap<int,Window*> windows;
    PanelPins pinStore;
    QVariantList pinned, programs, items;
    int serial = 0;
    QTimer refresh, dismiss;
    QSet<QProcess*> captures;
    QSet<int> geniePending;
    int generation = 0, locationEpoch = 0, located = 0;
    QHash<int,QString> thumbnails;
    QSet<int> fetching;
    QString current;
    bool listing = false;

    static QString key(const QString &s) { return PanelPins::key(s); }
    static Window *win(void *p) { return static_cast<Window*>(p); }
    static void done(void *p) {
        auto w=win(p);
        w->ready=true;
        w->owner->refresh.start();
    }
    static void removeWindow(void *p) {
        auto w=win(p);
        if(w->owner->located==w->id) w->owner->locate(0);
        w->owner->thumbnails.remove(w->id);
        w->owner->windows.remove(w->id);
        w->owner->removeTab(w->id);
        w->owner->refresh.start();
        if(w->handle) zwlr_foreign_toplevel_handle_v1_destroy(w->handle);
        if(w->ext) ext_foreign_toplevel_handle_v1_destroy(w->ext);
        delete w;
    }
    void add(Handle *h) {
        static const zwlr_foreign_toplevel_handle_v1_listener listener {
            [](void*p,Handle*,const char*s){win(p)->title=QString::fromUtf8(s);},
            [](void*p,Handle*,const char*s){win(p)->app=QString::fromUtf8(s);},
            [](void*,Handle*,wl_output*){}, [](void*,Handle*,wl_output*){},
            [](void*p,Handle*,wl_array*a){
                auto w=win(p);
                w->active=w->minimized=false;
                auto states=static_cast<uint32_t*>(a->data);
                for(size_t i=0;i<a->size/sizeof(uint32_t);++i){
                    if(states[i]==ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_ACTIVATED) w->active=true;
                    if(states[i]==ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_MINIMIZED) w->minimized=true;
                }
                if(w->active) w->last=++w->owner->serial;
            },
            [](void*p,Handle*){done(p);}, [](void*p,Handle*){removeWindow(p);},
            [](void*,Handle*,Handle*){}
        };
        auto w=new Window{this,++serial,h};
        windows.insert(w->id,w);
        zwlr_foreign_toplevel_handle_v1_add_listener(h,&listener,w);
    }
    void add(Ext *h) {
        static const ext_foreign_toplevel_handle_v1_listener listener {
            [](void*p,Ext*){removeWindow(p);}, [](void*p,Ext*){done(p);},
            [](void*p,Ext*,const char*s){win(p)->title=QString::fromUtf8(s);},
            [](void*p,Ext*,const char*s){win(p)->app=QString::fromUtf8(s);},
            [](void*p,Ext*,const char*s){win(p)->identifier=QString::fromUtf8(s);}
        };
        auto w=new Window{this,++serial,nullptr,h};
        windows.insert(w->id,w);
        ext_foreign_toplevel_handle_v1_add_listener(h,&listener,w);
    }
    static void global(void *p,wl_registry*r,uint32_t id,const char *name,uint32_t) {
        auto t=static_cast<Tasks*>(p);
        if(!strcmp(name,"wl_seat") && !t->seat){
            t->seat=static_cast<wl_seat*>(wl_registry_bind(r,id,&wl_seat_interface,1));
            static const wl_seat_listener listener {
                [](void*p,wl_seat*,uint32_t caps){static_cast<Tasks*>(p)->capabilities(caps);}, [](void*,wl_seat*,const char*){}
            };
            wl_seat_add_listener(t->seat,&listener,t);
        } else if(!strcmp(name,"zwlr_foreign_toplevel_manager_v1")){
            using M=zwlr_foreign_toplevel_manager_v1;
            static const zwlr_foreign_toplevel_manager_v1_listener listener {
                [](void*p,M*,Handle*h){static_cast<Tasks*>(p)->add(h);},
                [](void*,M*m){zwlr_foreign_toplevel_manager_v1_destroy(m);}
            };
            auto m=static_cast<M*>(wl_registry_bind(r,id,&zwlr_foreign_toplevel_manager_v1_interface,1));
            zwlr_foreign_toplevel_manager_v1_add_listener(m,&listener,t);
        } else if(!strcmp(name,"ext_foreign_toplevel_list_v1")){
            using L=ext_foreign_toplevel_list_v1;
            static const ext_foreign_toplevel_list_v1_listener listener {
                [](void*p,L*,Ext*h){static_cast<Tasks*>(p)->add(h);},
                [](void*,L*l){ext_foreign_toplevel_list_v1_destroy(l);}
            };
            auto l=static_cast<L*>(wl_registry_bind(r,id,&ext_foreign_toplevel_list_v1_interface,1));
            ext_foreign_toplevel_list_v1_add_listener(l,&listener,t);
        }
    }

    QTimer tabTimeout;
    TabCycle tabs;
    void removeTab(int id){
        if(current!="@tabs" || !tabs.remove(id)) return;
        if(tabs.rows().isEmpty()){ hide(); return; }
        emit openGroup(current,false,int(tabs.rows().size()));
        emit tabSelection(tabs.rows(),tabs.index());
    }
    void tabCommand(char command){
        if(command=='!' || command=='x'){
            if(current!="@tabs") return;
            const int id=tabs.selected();
            hide();
            if(command=='!' && windows.contains(id)) act(id,"activate");
            return;
        }
        if(command!='+' && command!='-') return;
        const int step=command=='+' ? 1 : -1;
        if(current!="@tabs"){
            hide();
            rebuild();
            QVariantList tabRows;
            for(const auto &entry:items){
                const auto group=entry.toMap();
                for(const auto &v:group["rows"].toList()){
                    auto row=v.toMap();
                    const auto w=windows.value(row["id"].toInt());
                    if(!w) continue;
                    row["icon"]=group["icon"];
                    row["rank"]=w->active ? INT_MAX : w->last;
                    tabRows.append(row);
                }
            }
            if(tabRows.isEmpty()) return;
            tabs.begin(std::move(tabRows),step);
            current="@tabs";
            listing=false;
            emit openGroup(current,false,int(tabs.rows().size()));
        } else tabs.advance(step);
        emit tabSelection(tabs.rows(),tabs.index());
        tabTimeout.start(12000);
    }
    void rebuild(){
        QStringList order;
        QMap<QString,QVariantMap> apps;
        for(auto v:pinned){
            auto a=v.toMap();
            auto k=key(a["key"].toString());
            if(!apps.contains(k)) order<<k;
            apps[k]=a;
        }
        for(auto w:windows){
            if(!w->handle || !w->ready) continue;
            QString k=key(w->app);
            if(k.isEmpty()) k=QString("unknown-%1").arg(w->id);
            for(auto v:pinned) {
                auto a=v.toMap();
                if(key(a["startup"].toString())==k) {k=key(a["key"].toString()); break;}
            }
            if(!apps.contains(k)){
                QVariantMap app{{"name",w->app},{"icon",w->app},{"key",""}};
                for(auto v:programs){
                    auto a=v.toMap();
                    if(key(a["key"].toString())==k || key(a["startup"].toString())==k){
                        app=a; break;
                    }
                }
                const int pin=pinStore.index(app.value("key").toString());
                if(pin>=0) k=key(pinStore.keys().at(pin));
                if(!apps.contains(k)){
                    order<<k;
                    apps[k]=app;
                }
            }
            auto &a=apps[k];
            auto rows=a["rows"].toList();
            rows.append(QVariantMap{{"id",w->id},{"title",w->title.isEmpty()?w->app:w->title},
                                   {"active",w->active},{"minimized",w->minimized}});
            a["rows"]=rows;
            if(w->active) a["active"]=true;
            if(!a.contains("recent") || w->last>a["last"].toInt()){
                a["recent"]=w->id; a["last"]=w->last;
            }
        }
        QVariantList result;
        bool found=false;
        for(const auto &k:order){
            auto a=apps.value(k);
            a["group"]=k;
            a["pinIndex"]=pinStore.keys().indexOf(a.value("key").toString());
            if(!a.contains("rows")) a["rows"]=QVariantList{};
            if(k==current) found=true;
            result.append(a);
        }
        if(items!=result){
            items=result;
            emit changed();
            if(current!="@tabs" && !current.isEmpty() && (!found || (!listing && rowsFor(current).isEmpty()))) hide();
        }
    }
    QVariantList rowsFor(const QString &k) const {
        for(auto v:items) if(v.toMap()["group"].toString()==k) return v.toMap()["rows"].toList();
        return {};
    }
public:
    QString layoutCode() const { return language; }
    QVariantList groups() const { return items; }
    Q_PROPERTY(QStringList pinKeys READ pinKeys NOTIFY changed)
    QStringList pinKeys() const { return pinStore.keys(); }
    Q_INVOKABLE bool isPinned(const QString &id) const { return pinStore.index(id)>=0; }
    Q_INVOKABLE bool editPin(const QString &id,const QString &operation){
        if(!pinStore.update(id,operation)) return false;
        pinned=pinStore.apps();
        rebuild();
        return true;
    }
    void updateCatalog(const QVariantList &pins,const QVariantList &all){
        pinStore.load(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                      +"/orbita/panel-pins.json",all,pins);
        pinned=pinStore.apps(); programs=all;
        rebuild();
    }
    void init(const QVariantList &pins,const QVariantList &all){
        updateCatalog(pins,all);
        refresh.setSingleShot(true);
        refresh.setInterval(25);
        connect(&refresh,&QTimer::timeout,this,&Tasks::rebuild);
        tabTimeout.setSingleShot(true);
        connect(&tabTimeout,&QTimer::timeout,this,[this]{if(current=="@tabs") hide();});
        dismiss.setSingleShot(true);
        dismiss.setInterval(380);
        connect(&dismiss,&QTimer::timeout,this,&Tasks::hide);
        if(!QCoreApplication::arguments().contains("--check-ui")) watchLayout();
        display=wl_display_connect(nullptr);
        if(!display) return;
        static const wl_registry_listener reg{global,[](void*,wl_registry*,uint32_t){}};
        wl_registry_add_listener(wl_display_get_registry(display),&reg,this);
        wl_display_roundtrip(display);
        wl_display_roundtrip(display);
        rebuild();
        auto n=new QSocketNotifier(wl_display_get_fd(display),QSocketNotifier::Read,this);
        connect(n,&QSocketNotifier::activated,this,[this,n]{
            if(wl_display_dispatch(display)<0) n->setEnabled(false);
            wl_display_flush(display);
        });
    }
    ~Tasks() override {
        for(auto p:captures.values()){p->disconnect(this); p->kill(); p->waitForFinished(250);}
        for(auto p:findChildren<QProcess*>()) p->disconnect(this);
        qDeleteAll(windows);
        if(display) wl_display_disconnect(display);
    }
    Q_INVOKABLE void clickDock(int id,int x,int y){
        const auto w=windows.value(id);
        const auto helper=QCoreApplication::applicationDirPath()+"/../preview/genie.py";
        if(!w || !qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW") || !QFileInfo::exists(helper)){
            act(id,"toggle");
            return;
        }
        if(geniePending.contains(id)) return;
        const bool minimize=w->active && !w->minimized;
        geniePending.insert(id);
        auto p=new QProcess(this);
        auto finish=[this,p,id,minimize](bool animated){
            if(!geniePending.remove(id)) return;
            p->deleteLater();
            if(animated) return;
            const auto target=windows.value(id);
            if(!target) return;
            if(minimize){
                if(target->active && !target->minimized) act(id,"toggle");
            } else if(!target->active || target->minimized) act(id,"activate");
        };
        connect(p,&QProcess::errorOccurred,this,[finish](QProcess::ProcessError error){
            if(error==QProcess::FailedToStart) finish(false);
        });
        connect(p,&QProcess::finished,this,[finish](int code,QProcess::ExitStatus status){
            finish(status==QProcess::NormalExit && !code);
        });
        p->start("python3",{helper,"click",w->app,w->title,minimize?"minimize":"activate",
                             QString::number(x),QString::number(y)});
    }
    Q_INVOKABLE void act(int id,QString action){
        auto w=windows.value(id);
        if(!w || !w->handle) return;
        if(action=="close") zwlr_foreign_toplevel_handle_v1_close(w->handle);
        else if(action=="toggle" && w->active && !w->minimized)
            zwlr_foreign_toplevel_handle_v1_set_minimized(w->handle);
        else if(seat){
            zwlr_foreign_toplevel_handle_v1_unset_minimized(w->handle);
            zwlr_foreign_toplevel_handle_v1_activate(w->handle,seat);
        }
        wl_display_flush(display);
    }
    Q_INVOKABLE void showGroup(QString k,bool context,int x){
        if(current=="@tabs" || (!context && rowsFor(k).isEmpty())) return;
        if(current==k && listing==context){keep();return;}
        hide();
        current=k; listing=context;
        emit openGroup(k,context,x);
    }
    Q_INVOKABLE void keep(){dismiss.stop();}
    Q_INVOKABLE void leave(){if(!current.isEmpty() && current!="@tabs") dismiss.start();}
    Q_INVOKABLE void hide(){
        locate(0);
        tabTimeout.stop(); tabs.clear();
        dismiss.stop(); current.clear(); ++generation;
        for(auto p:captures.values()) p->kill();
        emit dismissed();
    }
    Q_INVOKABLE void unlocate(int id){ if(located==id) locate(0); }
    Q_INVOKABLE void locate(int id){
        const int epoch=++locationEpoch;
        located=id;
        emit outline(QRect(),QImage());
        const auto w=windows.value(id);
        if(!w || current.isEmpty() || listing || !qEnvironmentVariableIsSet("HYPRLAND_INSTANCE_SIGNATURE")) return;
        const QString app=w->app, title=w->title;
        auto p=new QProcess(this);
        connect(p,&QProcess::errorOccurred,p,[p](auto e){
            if(e==QProcess::FailedToStart) p->deleteLater();
        });
        connect(p,&QProcess::finished,this,[this,p,epoch,app,title](int code,QProcess::ExitStatus status){
            p->deleteLater();
            if(epoch!=locationEpoch || code || status!=QProcess::NormalExit) return;
            QRect box;
            int matches=0;
            for(const auto &value:QJsonDocument::fromJson(p->readAllStandardOutput()).array()){
                const auto c=value.toObject();
                if(!c["mapped"].toBool() || c["class"].toString()!=app || c["title"].toString()!=title) continue;
                if(++matches>1) return;
                const auto at=c["at"].toArray(), size=c["size"].toArray();
                if(at.size()!=2 || size.size()!=2) return;
                box=QRect(at[0].toInt(),at[1].toInt(),size[0].toInt(),size[1].toInt());
            }
            if(!box.isValid()) return;
            emit outline(box,QImage::fromData(QByteArray::fromBase64(thumbnails.value(located).section(',',1).toLatin1())));
        });
        p->start("hyprctl",{"-j","clients"});
        QTimer::singleShot(1000,p,&QProcess::kill);
    }
    Q_INVOKABLE void preview(int id){
        auto w=windows.value(id);
        if(!w || !w->handle || current.isEmpty() || listing) return;
        if(thumbnails.contains(id)) emit captured(id,thumbnails.value(id));
        if(captures.size()>=4 || fetching.contains(id)) return;
        // The two protocols don't share object IDs. Never guess on ambiguous titles.
        QString token;
        int matches=0;
        for(auto e:windows){
            if(!e->ready || e->app!=w->app || e->title!=w->title) continue;
            if(e->handle) ++matches;
            else if(!token.isEmpty()) return;
            else token=e->identifier;
        }
        if(matches!=1 || token.isEmpty()) return;
        auto p=new QProcess(this);
        captures.insert(p);
        fetching.insert(id);
        connect(p,&QObject::destroyed,this,[this,id]{fetching.remove(id);});
        int epoch=generation;
        connect(p,&QProcess::errorOccurred,this,[this,p](QProcess::ProcessError e){
            if(e==QProcess::FailedToStart){captures.remove(p);p->deleteLater();}
        });
        connect(p,&QProcess::finished,this,[this,p,id,epoch,token](int code,QProcess::ExitStatus status){
            captures.remove(p);
            p->deleteLater();
            if(epoch!=generation || code || status!=QProcess::NormalExit || !windows.contains(id)) return;
            auto img=QImage::fromData(p->readAllStandardOutput());
            if(img.isNull()) return;
            QByteArray bytes;
            QBuffer buf(&bytes);
            buf.open(QIODevice::WriteOnly);
            img.scaled(440,260,Qt::KeepAspectRatio,Qt::SmoothTransformation).save(&buf,"PNG");
            if(thumbnails.size()>=32 && !thumbnails.contains(id)) thumbnails.erase(thumbnails.begin());
            thumbnails[id]=QStringLiteral("data:image/png;base64,")+QString::fromLatin1(bytes.toBase64());
            emit captured(id,thumbnails[id]);
            if(located==id) emit refreshOutline(img);
        });
        QTimer::singleShot(1800,p,&QProcess::kill);
        p->start("grim",{"-T",token,"-t","ppm","-"});
    }
signals:
    void outline(QRect rect,QImage image);
    void refreshOutline(QImage image);
    void tabSelection(QVariantList rows,int index);
    void layoutChanged();
    void changed();
    void openGroup(QString group,bool context,int x);
    void dismissed();
    void captured(int id,QString url);
};
