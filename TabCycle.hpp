#pragma once
#include <QtCore>
#include <algorithm>

// Keep the MRU order stable from the first Tab until release of Alt.
class TabCycle {
    QVariantList entries;
    int cursor=-1;
    int direction=1;
public:
    const QVariantList &rows() const { return entries; }
    int index() const { return cursor; }
    int selected() const { return entries.value(cursor).toMap().value("id").toInt(); }
    void clear(){ entries.clear(); cursor=-1; }

    void begin(QVariantList windows, int step){
        entries=std::move(windows);
        std::stable_sort(entries.begin(),entries.end(),[](const QVariant &a,const QVariant &b){
            return a.toMap().value("rank").toInt()>b.toMap().value("rank").toInt();
        });
        cursor=entries.isEmpty() || !entries.first().toMap().value("active").toBool()
            ? (step>0 ? -1 : 0) : 0;
        advance(step);
    }
    void advance(int step){
        const int count=int(entries.size());
        direction=step<0 ? -1 : 1;
        cursor=count ? (cursor+count+direction)%count : -1;
    }
    bool remove(int id){
        for(int i=0;i<entries.size();++i){
            if(entries.at(i).toMap().value("id").toInt()!=id) continue;
            entries.removeAt(i);
            if(entries.isEmpty()) cursor=-1;
            else if(i<cursor) --cursor;
            else if(i==cursor){
                const int count=int(entries.size());
                cursor=(i+count+(direction<0 ? -1 : 0))%count;
            }
            return true;
        }
        return false;
    }
};
