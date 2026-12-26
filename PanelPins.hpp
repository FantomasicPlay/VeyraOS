#pragma once
#include <QtCore>

// Persist desktop IDs only. Never restore commands or window titles from settings.
class PanelPins {
    QString fileName;
    QVariantList catalog;
    QStringList ids;
    bool valid=true;
    QVariantMap app(const QString &id) const {
        for(const auto &item:catalog){
            auto a=item.toMap();
            if(a.value("key").toString()==id) return a;
        }
        return {};
    }
    static QStringList aliases(const QVariantMap &a){
        QStringList result{key(a.value("key").toString()),key(a.value("startup").toString())};
        result.removeAll(QString());
        return result;
    }
    int find(const QString &id) const {
        const auto names=aliases(app(id));
        for(int i=0;i<ids.size();++i){
            const auto existing=aliases(app(ids.at(i)));
            for(const auto &name:names) if(existing.contains(name)) return i;
        }
        return -1;
    }
public:
    static QString key(QString s) {
        s=s.toLower();
        if(s.endsWith(".desktop")) s.chop(8);
        if(s=="brave-browser-stable" || s=="brave-browser" || s=="brave-bin" || s=="com.brave.browser") return "brave";
        if(s=="footclient" || s=="foot-client") return "foot";
        if(s=="pcmanfm-qt" || s=="org.pcmanfm-qt") return "pcmanfm-qt";
        return s;
    }
    void load(QString path, const QVariantList &all, const QVariantList &defaults){
        fileName=path;
        catalog=all;
        ids.clear();
        valid=true;
        QFile file(path);
        auto add=[this](const QString &id){
            if(!id.isEmpty() && !app(id).isEmpty() && find(id)<0) ids.append(id);
        };
        if(file.exists()){
            if(file.open(QIODevice::ReadOnly) && file.size()<=1024*1024){
                auto doc=QJsonDocument::fromJson(file.readAll());
                if(doc.isArray()){
                    for(auto value:doc.array()) add(value.toString());
                    return;
                }
            }
            valid=false; // Don't overwrite a damaged file with defaults.
        }
        for(const auto &item:defaults) add(item.toMap().value("key").toString());
    }
    QVariantList apps() const {
        QVariantList result;
        for(const auto &id:ids) result.append(app(id));
        return result;
    }
    int index(const QString &id) const { return find(id); }
    QStringList keys() const { return ids; }
    bool update(const QString &id, const QString &operation){
        if(!valid || id.isEmpty() || app(id).isEmpty()) return false;
        int pos=find(id);
        auto next=ids;
        if(operation=="pin" && pos<0) next.append(id);
        else if(operation=="unpin" && pos>=0) next.removeAt(pos);
        else if(operation=="left" && pos>0) next.swapItemsAt(pos,pos-1);
        else if(operation=="right" && pos>=0 && pos+1<next.size()) next.swapItemsAt(pos,pos+1);
        else return false;
        if(!QDir().mkpath(QFileInfo(fileName).absolutePath())) return false;
        QSaveFile out(fileName);
        auto json=QJsonDocument(QJsonArray::fromStringList(next)).toJson();
        if(!out.open(QIODevice::WriteOnly) || out.write(json)!=json.size() || !out.commit()) return false;
        ids=next;
        return true;
    }
};
