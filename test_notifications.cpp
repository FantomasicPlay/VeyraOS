#include "NotificationFeed.hpp"
#include <cassert>
#include <cstdio>

// The child acts as makoctl. No session bus or private notifications are read.
static int respond(const QStringList &args){
    if(args.size()!=3 || args.at(2)!="-j") return 2;
    const auto mode=qgetenv("FEED_RESPONSE");
    if(mode=="fail") return 1;
    if(mode=="slow") QThread::msleep(600);
    QByteArray data;
    if(mode=="invalid") data="not json";
    else if(mode=="empty") data="[]";
    else if(mode=="large") data=QByteArray(5*1024*1024,' ');
    else {
        QJsonArray rows;
        rows.append(42);
        for(int i=0;i<120;++i){
            rows.append(QJsonObject{{"id",i},{"app_name"," Example  App "},
                {"summary",args.at(1)},{"body",QString(4100,'X')}});
        }
        data=QJsonDocument(rows).toJson(QJsonDocument::Compact);
    }
    return fwrite(data.constData(),1,data.size(),stdout)==size_t(data.size()) ? 0 : 1;
}

int main(int argc,char **argv){
    QCoreApplication app(argc,argv);
    if(argc>1) return respond(app.arguments());
    QTemporaryDir bin;
    assert(bin.isValid());
    assert(QFile::link(app.applicationFilePath(),bin.filePath("makoctl")));
    qputenv("PATH",bin.path().toUtf8());
    NotificationFeed feed;
    auto wait=[&]{
        QEventLoop loop;
        QTimer::singleShot(3000,&loop,&QEventLoop::quit);
        QObject::connect(&feed,&NotificationFeed::changed,&loop,&QEventLoop::quit);
        if(feed.loading()) loop.exec();
        assert(!feed.loading());
    };
    qputenv("FEED_RESPONSE","normal");
    feed.open(false);
    wait();
    assert(!feed.failed() && feed.items().size()==100);
    const auto row=feed.items().first().toMap();
    assert(row["uid"]=="0" && row["title"]=="list");
    assert(row["app"]=="Example App" && row["body"].toString().size()==4096);
    qputenv("FEED_RESPONSE","slow");
    feed.open(false);
    assert(feed.loading());
    qputenv("FEED_RESPONSE","normal");
    feed.open(true);
    wait();
    assert(feed.history() && feed.items().first().toMap()["title"]=="history");
    for(auto mode:{"empty","invalid","fail","large"}){
        qputenv("FEED_RESPONSE",mode);
        feed.open(true);
        wait();
        assert(feed.items().isEmpty());
        assert(feed.failed()==(QByteArray(mode)!="empty"));
    }
    qputenv("FEED_RESPONSE","slow");
    feed.open(false);
    feed.clear();
    assert(!feed.loading() && !feed.failed() && feed.items().isEmpty());
    assert(QFile::remove(bin.filePath("makoctl")));
    feed.open(false);
    wait();
    assert(feed.failed());
}
