#pragma once
#include <QtCore>

class PanelPreferences final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap values READ values NOTIFY changed)
    const QVariantMap defaults{{"seconds",false},{"clock24",true},{"battery",true},{"layout",true},{"english",false}};
    QVariantMap options=defaults;
    QString path;
    bool valid=true;
    bool save(const QVariantMap &next){
        if(!valid) return false;
        if(next==options) return true;
        if(!QDir().mkpath(QFileInfo(path).absolutePath())) return false;
        QSaveFile out(path);
        const auto data=QJsonDocument(QJsonObject::fromVariantMap(next)).toJson();
        if(!out.open(QIODevice::WriteOnly) || out.write(data)!=data.size() || !out.commit()) return false;
        options=next;
        emit changed();
        return true;
    }
public:
    explicit PanelPreferences(QString file=QStandardPaths::writableLocation(
            QStandardPaths::GenericConfigLocation)+"/orbita/panel.json") : path(file){
        QFile in(path);
        if(!in.exists()) return;
        valid=false;
        if(!in.open(QIODevice::ReadOnly) || in.size()>65536) return;
        auto doc=QJsonDocument::fromJson(in.readAll());
        if(!doc.isObject()) return;
        auto saved=doc.object();
        for(auto it=saved.constBegin();it!=saved.constEnd();++it)
            if(defaults.contains(it.key()) && !it.value().isBool()) return;
        for(auto it=saved.constBegin();it!=saved.constEnd();++it)
            if(defaults.contains(it.key())) options[it.key()]=it.value().toBool();
        valid=true;
    }
    QVariantMap values() const { return options; }
    Q_INVOKABLE bool toggle(const QString &key){
        if(!defaults.contains(key)) return false;
        auto next=options;
        next[key]=!options.value(key).toBool();
        return save(next);
    }
    Q_INVOKABLE bool reset(){ return save(defaults); }
signals:
    void changed();
};
