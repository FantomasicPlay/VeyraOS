#pragma once
#include <QtCore>
#include <functional>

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

    void command(QString key,QString program,QStringList args,Reply reply){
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
        QTimer::singleShot(4500,p,&QProcess::kill);
        p->start(program,args);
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
                    if(network.isEmpty()) network="Скрытая сеть";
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
    int brightness() const { return light; }
    Q_INVOKABLE void setBrightness(int percent){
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
        if(QProcess::startDetached("blueman-manager",QStringList{})) return true;
        warn("Нужен пакет blueman");
        return false;
    }
    Q_INVOKABLE void powerAction(QString action){
        if(action!="suspend" && action!="poweroff" && action!="reboot" && action!="logout") return;
        bool logout=action=="logout";
        const bool hyprland = logout && qEnvironmentVariableIsSet("VEYRA_GLASS_PREVIEW");
        const QString program = hyprland ? "hyprctl" : logout ? "labwc" : "systemctl";
        const QStringList args = hyprland ? QStringList{"eval", "hl.dispatch(hl.dsp.exit())"} : QStringList{logout ? QString("-e") : action};
        command("power", program, args,
            [this](bool ok,QString){
                if(!ok) warn("Действие недоступно");
                else emit powerDone();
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
    void refresh(){readLight();readPower();readAudio();readWifi();}
    Q_INVOKABLE void setVolume(int value){
        if(level<0) return;
        value=qBound(0,value,100);
        level=value;
        emit changed();
        if(writing){pending=value;return;}
        writeAudio({"set-volume",sink,QString::number(value)+"%"});
    }
    Q_INVOKABLE void mute(){
        if(level>=0 && !writing) writeAudio({"set-mute",sink,"toggle"});
    }
    Q_INVOKABLE void toggleWifi(){
        if(enabled<0 || wifiWriting) return;
        ++netVersion;
        wifiWriting=true; emit changed();
        command("writeWifi","nmcli",{"radio","wifi",enabled?"off":"on"},[this](bool ok,QString){
            wifiWriting=false;
            if(!ok) warn("NetworkManager не изменил состояние Wi-Fi");
            emit changed();
            readWifi();
            QTimer::singleShot(2500,this,&SystemStatus::readWifi);
        });
    }
    Q_INVOKABLE bool networks(){
        if(!QStandardPaths::findExecutable("nmtui").isEmpty() &&
           QProcess::startDetached("foot",QStringList{"nmtui","connect"})) return true;
        warn("Для выбора сети нужны Foot и nmtui");
        return false;
    }
signals:
    void powerDone();
    void changed();
};
