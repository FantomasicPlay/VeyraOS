#include "SystemStatus.hpp"
#include <cassert>

int main(int argc, char **argv){
    QCoreApplication app(argc,argv);
    const QString python=QStandardPaths::findExecutable("python3");
    assert(!python.isEmpty());
    QTemporaryDir bin;
    assert(bin.isValid());
    // Isolate probes from real device tools, even on a developer laptop.
    qputenv("PATH",bin.path().toUtf8());
    qputenv("WAYLAND_DISPLAY","test-session");
    SystemStatus status;
    if(app.arguments().contains("--preview-quick")){
        assert(status.preview());
        status.start();
        const auto blocked=[&]{
            assert(status.notice().contains("Предпросмотр"));
            assert(!status.deviceBusy() && !status.wifiBusy() && !status.micBusy());
        };
        status.loadDevices("saved","unused");
        blocked();
        status.setWifi(false);
        status.setVolume(50);
        status.toggleMic();
        status.mute();
        status.setBrightness(50);
        assert(!status.networks() && !status.bluetooth());
        blocked();
        return 0;
    }
    int transitions=0;
    QEventLoop loop;
    QObject::connect(&status,&SystemStatus::checksChanged,&loop,[&]{
        ++transitions;
        if(!status.checking()) loop.quit();
    });
    auto run=[&]{
        int previous=transitions;
        status.diagnose();
        if(status.checking()){
            status.diagnose();
            assert(transitions==previous+1);
            QTimer watchdog;
            watchdog.setSingleShot(true);
            QObject::connect(&watchdog,&QTimer::timeout,&loop,&QEventLoop::quit);
            watchdog.start(5000);
            loop.exec();
        }
        assert(!status.checking());
        assert(transitions==previous+2);
    };
    run();
    assert(status.checkError() && status.checks().isEmpty());
    assert(QFile::link(python,bin.filePath("python3")));
    run();
    assert(!status.checkError());
    const auto rows=status.checks();
    assert(rows.size()==11);
    assert(rows.first().toMap().value("state").toString()=="ok");
    for(int i=1;i<rows.size();++i){
        const auto row=rows.at(i).toMap();
        assert(row.value("state").toString()=="missing");
        assert(!row.value("hint").toString().isEmpty());
    }
    assert(rows.at(1).toMap().value("required").toBool());
    assert(!rows.last().toMap().value("required").toBool());
    assert(QFile::remove(bin.filePath("python3")));
    run();
    assert(status.checkError() && status.checks().isEmpty());
}
