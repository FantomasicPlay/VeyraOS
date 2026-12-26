#pragma once
#include <QtCore>
#include <functional>
#include <QtDBus>

// Async only. A failed service must not freeze the layer surfaces.
class SystemStatus final : public QObject {
    Q_OBJECT
    Q_PROPERTY(int volume READ volume NOTIFY changed)
    Q_PROPERTY(bool muted READ muted NOTIFY changed)
    Q_PROPERTY(int radio READ radio NOTIFY changed)
    Q_PROPERTY(QString ssid READ ssid NOTIFY changed)
    Q_PROPERTY(int strength READ strength NOTIFY changed)
    Q_PROPERTY(int charge READ charge NOTIFY changed)
    Q_PROPERTY(QString powerState READ powerState NOTIFY changed)
    Q_PROPERTY(QString notice READ notice NOTIFY changed)
    Q_PROPERTY(bool wifiBusy READ wifiBusy NOTIFY changed)
    Q_PROPERTY(int brightness READ brightness NOTIFY changed)
    Q_PROPERTY(bool powerBusy READ powerBusy NOTIFY changed)
    Q_PROPERTY(bool preview READ preview CONSTANT)
    Q_PROPERTY(bool powerTest READ powerTest CONSTANT)
    Q_PROPERTY(QStringList allowedActions READ allowedActions NOTIFY changed)
    Q_PROPERTY(int microphone READ microphone NOTIFY changed)
    Q_PROPERTY(bool micBusy READ micBusy NOTIFY changed)
    Q_PROPERTY(QVariantList deviceRows READ deviceRows NOTIFY devicesChanged)
    Q_PROPERTY(bool deviceBusy READ deviceBusy NOTIFY devicesChanged)
    Q_PROPERTY(QString deviceError READ deviceError NOTIFY devicesChanged)
    Q_PROPERTY(QVariantList checks READ checks NOTIFY checksChanged)
    Q_PROPERTY(bool checking READ checking NOTIFY checksChanged)
    Q_PROPERTY(bool checkError READ checkError NOTIFY checksChanged)
    Q_PROPERTY(QString platformInfo READ platformInfo CONSTANT)
    QVariantList results;
    bool testing=false, failedCheck=false;
    QString requestedPage, error;
    QVariantList rows;
    bool fetching=false;
    int mic=-1;
    bool micWriting=false, executing=false;
    uint micVersion=0, checkVersion=0;
    QStringList allowed;
    const QString source=QStringLiteral("@DEFAULT_AUDIO_SOURCE@");
    const QMap<QString,QString> methods{
        {"suspend","Suspend"}, {"reboot","Reboot"},
        {"poweroff","PowerOff"}, {"hibernate","Hibernate"}
    };
    void readMic(){
        if(micWriting || running.contains("mic")) return;
        auto version=micVersion;
        command("mic","wpctl",{"get-volume",source},[this,version](bool ok,QString out){
            if(version!=micVersion){ readMic(); return; }
            mic=ok && out.startsWith("Volume:") ? (out.contains("MUTED") ? 0 : 1) : -1;
            emit changed();
        });
    }
    static QDBusMessage loginCall(const QString &method){
        return QDBusMessage::createMethodCall("org.freedesktop.login1",
            "/org/freedesktop/login1","org.freedesktop.login1.Manager",method);
    }
    void completePower(bool ok){
        executing=false;
        emit changed();
        if(ok) emit powerDone();
        else warn("Не удалось выполнить действие");
    }
    int light=-1, nextLight=-1;
    bool lightBusy=false;
    void readLight(){
        if(lightBusy || QDir("/sys/class/backlight").entryList(QDir::Dirs|QDir::NoDotAndDotDot).isEmpty()) return;
        command("light","brightnessctl",{"-c","backlight","-m","info"},[this](bool ok,QString out){
            if(lightBusy) return;
            bool valid=false;
            auto pct=out.section(',',3,3).remove('%').toInt(&valid);
            light=ok && valid ? qBound(0,pct,100) : -1;
            emit changed();
        });
    }
    int level=-1, enabled=-1, signalLevel=-1, percent=-1;
    QString network, power, message;
    bool silent=false, writing=false, wifiWriting=false;
    int pending=-1;
    uint audioVersion=0, netVersion=0;
    QTimer audioTimer, wifiTimer, powerTimer, clearTimer;
    QHash<QString,QProcess*> running;
    using Reply=std::function<void(bool,QString)>;
    const QString sink=QStringLiteral("@DEFAULT_AUDIO_SINK@");

    void command(QString key,QString program,QStringList args,Reply reply,int timeoutMs=4500){
        if(running.contains(key)) return;
        auto p=new QProcess(this);
        running.insert(key,p);
        auto env=QProcessEnvironment::systemEnvironment();
        env.insert("LC_ALL","C.UTF-8");
        p->setProcessEnvironment(env);
        auto finish=[this,p,key,reply](bool ok){
            if(running.value(key)!=p) return;
            running.remove(key);
            auto text=QString::fromUtf8(p->readAllStandardOutput()).trimmed();
            p->deleteLater();
            reply(ok,text);
        };
        connect(p,&QProcess::errorOccurred,this,[finish](QProcess::ProcessError e){
            if(e==QProcess::FailedToStart) finish(false);
        });
        connect(p,&QProcess::finished,this,[finish](int code,QProcess::ExitStatus exit){
            finish(code==0 && exit==QProcess::NormalExit);
        });
        QTimer::singleShot(timeoutMs,p,&QProcess::kill);
        p->start(program,args);
    }
    bool previewOnly(){
        if(!preview()) return false;
        warn("Предпросмотр · изменения отключены");
        return true;
    }
    void warn(QString msg){
        message=msg;
        clearTimer.start(5500);
        emit changed();
    }
    void readAudio(){
        if(writing) return;
        auto version=audioVersion;
        command("audio","wpctl",{"get-volume",sink},[this,version](bool ok,QString out){
            if(version!=audioVersion) return;
            static const QRegularExpression re(QStringLiteral("Volume:\\s*([0-9]+(?:\\.[0-9]+)?)"));
            auto m=re.match(out);
            level=ok && m.hasMatch()?qRound(m.captured(1).toDouble()*100):-1;
            silent=level>=0 && out.contains("MUTED");
            emit changed();
        });
    }
    void writeAudio(QStringList args){
        ++audioVersion;
        writing=true;
        command("writeAudio","wpctl",args,[this](bool ok,QString){
            writing=false;
            if(!ok) warn("Не удалось изменить громкость");
            if(pending>=0){
                int next=pending;
                pending=-1;
                setVolume(next);
            } else readAudio();
        });
    }
    void readWifi(){
        if(wifiWriting) return;
        auto version=netVersion;
        command("radio","nmcli",{"radio","wifi"},[this,version](bool ok,QString out){
            if(version!=netVersion) return;
            enabled=ok && out=="enabled"?1:(ok && out=="disabled"?0:-1);
            if(enabled!=1){
                network.clear(); signalLevel=-1; emit changed(); return;
            }
            command("net","nmcli",{"-t","-e","no","-f","ACTIVE,SIGNAL,SSID",
                                   "device","wifi","list","--rescan","no"},
                    [this,version](bool success,QString table){
                if(version!=netVersion) return;
                network.clear(); signalLevel=-1;
                if(success) for(auto row:table.split('\n')){
                    if(!row.startsWith("yes:")) continue;
                    signalLevel=qBound(0,row.section(':',1,1).toInt(),100);
                    network=row.section(':',2);
                    break;
                }
                emit changed();
            });
        });
    }
    void readPower(){
        QDir d("/sys/class/power_supply");
        percent=-1; power.clear();
        for(auto dir:d.entryList(QDir::Dirs|QDir::NoDotAndDotDot)){
            auto read=[&](QString name)->QString{
                QFile file(d.filePath(dir+"/"+name));
                if(!file.open(QIODevice::ReadOnly)) return {};
                return QString::fromUtf8(file.readAll()).trimmed();
            };
            if(read("type")!="Battery" || read("scope")=="Device") continue;
            bool ok=false;
            int value=read("capacity").toInt(&ok);
            if(!ok) continue;
            percent=qBound(0,value,100);
            power=read("status");
            break;
        }
        emit changed();
    }
public:
    QString platformInfo() const {
        return QStringLiteral("Linux %1  ·  %2  ·  Qt %3").arg(
            QSysInfo::kernelVersion(),QSysInfo::currentCpuArchitecture(),QString::fromLatin1(qVersion()));
    }
    QVariantList checks() const { return results; }
    bool checking() const { return testing; }
    bool checkError() const { return failedCheck; }
    Q_INVOKABLE void diagnose(){
        if(testing) return;
        QFile script(":/diagnostics.py");
        results.clear();
        failedCheck=!script.open(QIODevice::ReadOnly);
        testing=!failedCheck;
        emit checksChanged();
        if(!testing) return;
        command("diagnostics","python3",{"-I","-X","utf8","-c",QString::fromUtf8(script.readAll())},
            [this](bool ok,QString out){
                const auto data=QJsonDocument::fromJson(out.toUtf8());
                if(ok && data.isArray()) results=data.array().toVariantList();
                failedCheck=results.isEmpty();
                testing=false;
                emit checksChanged();
            },45000);
    }
    QVariantList deviceRows() const { return rows; }
    bool deviceBusy() const { return fetching; }
    QString deviceError() const { return error; }
    Q_INVOKABLE void loadDevices(const QString &page, const QString &selection){
        if(!selection.isEmpty() && previewOnly()) return;
        static const QStringList pages{"sink","source","profiles","saved","nearby","bluetooth"};
        if(!pages.contains(page)) return;
        if(!selection.isEmpty()){
            if(fetching || page!=requestedPage) return;
            bool found=false;
            for(const auto &item:rows){
                const auto row=item.toMap();
                if(row.value("key").toString()==selection && row.value("available").toBool())
                    found=true;
            }
            if(!found) return;
        }
        requestedPage=page;
        if(fetching) return;
        QFile script(":/devices.py");
        if(!script.open(QIODevice::ReadOnly)){
            error="query"; rows.clear(); emit devicesChanged(); return;
        }
        fetching=true;
        rows.clear();
        error.clear();
        emit devicesChanged();
        command("devices","python3",{"-I","-X","utf8","-c",QString::fromUtf8(script.readAll()),page,selection},
            [this,page,selection](bool ok,QString out){
                fetching=false;
                if(!selection.isEmpty()) refresh();
                if(requestedPage!=page){
                    loadDevices(requestedPage,{});
                    return;
                }
                const auto data=QJsonDocument::fromJson(out.toUtf8()).object();
                if(ok && data.value("items").isArray()){
                    rows=data.value("items").toArray().toVariantList();
                } else {
                    error=selection.isEmpty() ? "query" : "change";
                }
                emit devicesChanged();
            },40000);
    }
    int brightness() const { return light; }
    Q_INVOKABLE void setBrightness(int percent){
        if(previewOnly()) return;
        if(light<0) return;
        light=qBound(5,percent,100);
        emit changed();
        if(lightBusy){nextLight=light; return;}
        lightBusy=true;
        command("setLight","brightnessctl",{"-c","backlight","set",QString::number(light)+"%"},
            [this](bool ok,QString){
                lightBusy=false;
                if(!ok) warn("Проверь доступ к brightnessctl");
                if(nextLight>=0){int next=nextLight; nextLight=-1; setBrightness(next);}
                else readLight();
            });
    }
    Q_INVOKABLE bool bluetooth(){
        if(previewOnly()) return false;
        if(QProcess::startDetached("blueman-manager",QStringList{})) return true;
        warn("Нужен пакет blueman");
        return false;
    }
    int microphone() const { return mic; }
    bool micBusy() const { return micWriting; }
    Q_INVOKABLE void toggleMic(){
        if(previewOnly()) return;
        if(mic<0 || micWriting) return;
        ++micVersion;
        micWriting=true;
        emit changed();
        command("writeMic","wpctl",{"set-mute",source,mic ? "1" : "0"},[this](bool ok,QString){
            micWriting=false;
            mic=-1;
            if(!ok) warn("Не удалось переключить микрофон");
            emit changed();
            readMic();
        });
    }
    bool powerBusy() const { return executing; }
    bool preview() const { return QCoreApplication::arguments().contains("--preview-quick"); }
    bool powerTest() const { return qEnvironmentVariable("ORBITA_POWER_TEST")=="1"; }
    QStringList allowedActions() const { return allowed; }
    Q_INVOKABLE void checkPower(){
        const auto generation=++checkVersion;
        allowed=QStringList{"logout"};
        emit changed();
        for(auto it=methods.cbegin();it!=methods.cend();++it){
            auto call=loginCall("Can"+it.value());
            auto watcher=new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(call,4000),this);
            connect(watcher,&QDBusPendingCallWatcher::finished,this,
                [this,generation,action=it.key()](QDBusPendingCallWatcher *w){
                    QDBusPendingReply<QString> reply=*w;
                    w->deleteLater();
                    if(generation!=checkVersion) return;
                    if(reply.isError()){
                        warn("Служба питания недоступна");
                    } else if(reply.value()=="yes" || reply.value()=="challenge"){
                        allowed.append(action);
                        emit changed();
                    }
                });
        }
    }
    Q_INVOKABLE void powerAction(const QString &action){
        if(previewOnly()) return;
        if(executing || !allowed.contains(action)) return;
        if(powerTest()){
            qInfo()<<"[power test]"<<action;
            warn("Тестовый режим · команда не отправлена");
            return;
        }
        executing=true;
        emit changed();
        if(action=="logout"){
            const bool hypr=qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW") ||
                            qEnvironmentVariableIsSet("HYPRLAND_INSTANCE_SIGNATURE");
            command("power",hypr ? "hyprctl" : "labwc",
                hypr ? QStringList{"eval","hl.dispatch(hl.dsp.exit())"} : QStringList{"-e"},
                [this](bool ok,QString){completePower(ok);});
            return;
        }
        auto request=loginCall(methods.value(action));
        request << true;
        request.setInteractiveAuthorizationAllowed(true);
        auto watcher=new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(request,120000),this);
        connect(watcher,&QDBusPendingCallWatcher::finished,this,[this](QDBusPendingCallWatcher *w){
            QDBusPendingReply<> reply=*w;
            w->deleteLater();
            if(reply.isError()) qWarning()<<reply.error().message();
            completePower(!reply.isError());
        });
    }
    int volume() const { return level; }
    int charge() const { return percent; }
    int radio() const { return enabled; }
    int strength() const { return signalLevel; }
    bool muted() const { return silent; }
    bool wifiBusy() const { return wifiWriting; }
    QString ssid() const { return network; }
    QString notice() const { return message; }
    QString powerState() const { return power; }
    void start(){
        clearTimer.setSingleShot(true);
        connect(&clearTimer,&QTimer::timeout,this,[this]{message.clear(); emit changed();});
        connect(&audioTimer,&QTimer::timeout,this,&SystemStatus::readAudio);
        connect(&audioTimer,&QTimer::timeout,this,&SystemStatus::readLight);
        connect(&audioTimer,&QTimer::timeout,this,&SystemStatus::readMic);
        connect(&wifiTimer,&QTimer::timeout,this,&SystemStatus::readWifi);
        connect(&powerTimer,&QTimer::timeout,this,&SystemStatus::readPower);
        audioTimer.start(3500);
        wifiTimer.start(10000);
        powerTimer.start(30000);
        refresh();
    }
    ~SystemStatus() override {
        for(auto p:running.values()){
            p->disconnect(this); p->kill(); p->waitForFinished(250);
        }
    }
    void refresh(){readMic();readLight();readPower();readAudio();readWifi();}
    Q_INVOKABLE void setVolume(int value){
        if(previewOnly()) return;
        if(level<0) return;
        value=qBound(0,value,100);
        level=value;
        emit changed();
        if(writing){pending=value;return;}
        writeAudio({"set-volume",sink,QString::number(value)+"%"});
    }
    Q_INVOKABLE void mute(){
        if(previewOnly()) return;
        if(level>=0 && !writing) writeAudio({"set-mute",sink,"toggle"});
    }
    Q_INVOKABLE void setWifi(bool on){
        if(previewOnly()) return;
        if(enabled<0 || wifiWriting || bool(enabled)==on) return;
        ++netVersion;
        wifiWriting=true; emit changed();
        command("writeWifi","nmcli",{"radio","wifi",on?"on":"off"},[this](bool ok,QString){
            wifiWriting=false;
            if(!ok) warn("NetworkManager не изменил состояние Wi-Fi");
            emit changed();
            readWifi();
            QTimer::singleShot(2500,this,&SystemStatus::readWifi);
        });
    }
    Q_INVOKABLE bool networks(){
        if(previewOnly()) return false;
        if(!QStandardPaths::findExecutable("nmtui").isEmpty() &&
           QProcess::startDetached("foot",QStringList{"nmtui","connect"})) return true;
        warn("Для выбора сети нужны Foot и nmtui");
        return false;
    }
signals:
    void checksChanged();
    void devicesChanged();
    void powerDone();
    void changed();
};
