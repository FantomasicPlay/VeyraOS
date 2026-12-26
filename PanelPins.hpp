#pragma once
#include <QtCore>

// Persist desktop IDs only. Never restore commands or window titles from settings.
class PanelPins {
    QString fileName;
    QHash<QString,QVariantMap> catalog;
    QStringList ids, stored;
    QByteArray snapshot;
    bool valid=true, existed=false;
    QVariantMap app(const QString &id) const { return catalog.value(id); }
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
        catalog.clear();
        for(const auto &item:all){
            const auto a=item.toMap();
            const auto id=a.value("key").toString();
            if(!id.isEmpty()) catalog.insert(id,a);
        }
        ids.clear();
        stored.clear();
        snapshot.clear();
        valid=true;
        QFile file(path);
        auto add=[this](const QString &id){
            if(!id.isEmpty() && !app(id).isEmpty() && find(id)<0) ids.append(id);
        };
        existed=file.exists();
        if(existed){
            if(file.open(QIODevice::ReadOnly) && file.size()<=1024*1024){
                snapshot=file.readAll();
                const auto doc=QJsonDocument::fromJson(snapshot);
                if(doc.isArray()){
                    QSet<QString> seen;
                    bool wellFormed=true;
                    for(auto value:doc.array()){
                        const auto id=value.toString();
                        if(id.isEmpty()){ wellFormed=false; break; }
                        if(seen.contains(id)) continue;
                        seen.insert(id);
                        if(!catalog.contains(id)) stored.append(id);
                        else if(find(id)<0){ ids.append(id); stored.append(id); }
                    }
                    if(wellFormed) return;
                    stored.clear();
                    ids.clear();
                }
            }
            valid=false; // Don't overwrite a damaged file with defaults.
        }
        for(const auto &item:defaults) add(item.toMap().value("key").toString());
        stored=ids;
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
        // Preserve the slots of temporarily missing applications during upgrades.
        auto persisted=stored;
        if(operation=="pin" || operation=="unpin"){
            // A deliberate edit supersedes an offline alias of the same application.
            const auto names=aliases(app(id));
            persisted.removeIf([&](const QString &old){
                return !catalog.contains(old) && names.contains(key(old));
            });
            if(operation=="pin") persisted.append(id);
            else persisted.removeAll(ids.at(pos));
        } else {
            const int other=pos+(operation=="left" ? -1 : 1);
            persisted.swapItemsAt(stored.indexOf(ids.at(pos)),stored.indexOf(ids.at(other)));
        }
        QLockFile lock(fileName+".lock");
        if(!lock.tryLock()) return false;
        QFile previous(fileName);
        if(previous.exists()!=existed) return false;
        if(existed && (!previous.open(QIODevice::ReadOnly) ||
                       previous.size()!=snapshot.size() || previous.readAll()!=snapshot)) return false;
        previous.close();
        QSaveFile out(fileName);
        auto json=QJsonDocument(QJsonArray::fromStringList(persisted)).toJson();
        if(json.size()>1024*1024) return false;
        if(!out.open(QIODevice::WriteOnly) || out.write(json)!=json.size() || !out.commit()) return false;
        ids=next;
        snapshot=json;
        existed=true;
        stored=persisted;
        return true;
    }
};
