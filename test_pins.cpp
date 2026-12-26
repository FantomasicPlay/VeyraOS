#include "PanelPins.hpp"
#include <cassert>
#include "PanelPreferences.hpp"

int main(){
    QTemporaryDir tmp;
    assert(tmp.isValid());
    const auto prefsPath=tmp.filePath("orbita/panel.json");
    PanelPreferences prefs(prefsPath);
    assert(!prefs.values()["seconds"].toBool());
    assert(!prefs.toggle("unsupported"));
    assert(prefs.toggle("seconds"));
    PanelPreferences restored(prefsPath);
    assert(restored.values()["seconds"].toBool());
    assert(restored.reset());
    assert(!PanelPreferences(prefsPath).values()["seconds"].toBool());
    const auto path=tmp.filePath("orbita/panel-pins.json");
    QVariantMap terminal{{"key","foot.desktop"}};
    QVariantMap client{{"key","footclient.desktop"}};
    QVariantMap browser{{"key","brave-bin.desktop"}};
    QVariantMap chat{{"key","chat.desktop"},{"startup","MyChat"}};
    QVariantMap alias{{"key","mychat.desktop"}};
    QVariantList catalog{terminal,client,browser,chat,alias};
    PanelPins pins;
    pins.load(path,catalog,{terminal,client});
    assert(pins.keys()==QStringList{"foot.desktop"});
    assert(!pins.update("fake.desktop","pin"));
    assert(!pins.update("footclient.desktop","pin"));
    assert(pins.update("chat.desktop","pin"));
    assert(!pins.update("mychat.desktop","pin"));
    assert(pins.index("mychat.desktop")==pins.index("chat.desktop"));
    assert(pins.update("brave-bin.desktop","pin"));
    assert(pins.update("brave-bin.desktop","left"));
    assert(pins.index("chat.desktop")==2);
    assert(!pins.update("chat.desktop","right"));
    pins.load(path,catalog,{});
    assert(pins.index("brave-bin.desktop")==1);
    assert(pins.update("chat.desktop","unpin"));
    assert(pins.update("foot.desktop","unpin"));
    assert(pins.update("brave-bin.desktop","unpin"));
    pins.load(path,catalog,{browser});
    assert(pins.apps().isEmpty());
    assert(pins.update("foot.desktop","pin"));
    assert(pins.update("brave-bin.desktop","pin"));
    assert(pins.update("chat.desktop","pin"));
    PanelPins stale;
    stale.load(path,catalog,{});
    pins.load(path,{terminal,chat},{});
    assert(pins.keys().size()==2);
    assert(pins.update("foot.desktop","right"));
    assert(!stale.update("foot.desktop","unpin"));
    pins.load(path,catalog,{});
    assert(pins.index("chat.desktop")==0);
    assert(pins.index("brave-bin.desktop")==1);
    assert(pins.index("foot.desktop")==2);
    QFile f(path);
    assert(f.open(QIODevice::WriteOnly));
    f.write(R"(["foot.desktop",false])");
    f.close();
    pins.load(path,catalog,{browser});
    assert(!pins.update("chat.desktop","pin"));
    assert(f.open(QIODevice::WriteOnly));
    f.write("{???");
    f.close();
    pins.load(path,catalog,{browser});
    assert(!pins.update("foot.desktop","pin"));
    assert(f.open(QIODevice::ReadOnly));
    assert(f.readAll()=="{???");
}
