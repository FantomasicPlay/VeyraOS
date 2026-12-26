#pragma once
#include <QtCore>

// Only keep notification text while the user is looking at this page.
class NotificationFeed final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)
    Q_PROPERTY(bool loading READ loading NOTIFY changed)
    Q_PROPERTY(bool failed READ failed NOTIFY changed)
    Q_PROPERTY(bool history READ history NOTIFY changed)
    QVariantList entries;
    bool archive=false, error=false, active=false;
    QProcess *current=nullptr;
    QTimer poll;

    void query(){
        if(!active || current) return;
        auto p=new QProcess(this);
        current=p;
        constexpr qint64 limit=4*1024*1024;
        connect(p,&QProcess::readyReadStandardOutput,this,[p]{
            if(p->bytesAvailable()>limit) p->kill();
        });
        auto finish=[this,p](bool ok){
            if(current!=p) return;
            current=nullptr;
            const auto doc=ok && p->bytesAvailable()<=limit
                ? QJsonDocument::fromJson(p->readAllStandardOutput()) : QJsonDocument{};
            p->deleteLater();
            error=!ok || !doc.isArray();
            QVariantList updated;
            if(!error){
                for(auto entry:doc.array()){
                    if(!entry.isObject()) continue;
                    const auto n=entry.toObject();
                    updated.append(QVariantMap{
                        {"uid",n.value("id").toVariant().toString()},
                        {"app",n.value("app_name").toString().left(160).simplified()},
                        {"title",n.value("summary").toString().left(500)},
                        {"body",n.value("body").toString().left(4096)}
                    });
                    if(updated.size()>=100) break;
                }
            }
            if(entries!=updated || entries.isEmpty() || error){
                entries=updated;
                emit changed();
            }
            if(active && !archive && !error) poll.start();
        };
        connect(p,&QProcess::finished,this,[finish](int code,QProcess::ExitStatus status){
            finish(code==0 && status==QProcess::NormalExit);
        });
        connect(p,&QProcess::errorOccurred,this,[finish](QProcess::ProcessError e){
            if(e==QProcess::FailedToStart) finish(false);
        });
        QTimer::singleShot(4000,p,&QProcess::kill);
        p->start("makoctl",{archive ? "history" : "list","-j"});
    }
    void stop(){
        poll.stop();
        if(current){
            auto p=current;
            current=nullptr;
            p->disconnect(this);
            connect(p,&QProcess::finished,p,&QObject::deleteLater);
            if(p->state()==QProcess::NotRunning) p->deleteLater();
            else p->kill();
        }
        entries.clear();
        active=false;
        error=false;
    }
public:
    NotificationFeed(){
        poll.setInterval(3500);
        poll.setSingleShot(true);
        connect(&poll,&QTimer::timeout,this,&NotificationFeed::query);
    }
    ~NotificationFeed() override {
        stop();
        for(auto p:findChildren<QProcess*>()){
            p->kill();
            p->waitForFinished(300);
        }
    }
    QVariantList items() const { return entries; }
    bool loading() const { return current && entries.isEmpty(); }
    bool failed() const { return error; }
    bool history() const { return archive; }
    Q_INVOKABLE void open(bool past){
        stop();
        archive=past;
        active=true;
        query();
        emit changed();
    }
    Q_INVOKABLE void clear(){
        stop();
        emit changed();
    }
signals:
    void changed();
};
