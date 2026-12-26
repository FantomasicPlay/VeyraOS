#include "TabCycle.hpp"
#include <cassert>

static QVariant window(int id,int rank,bool active=false){
    return QVariantMap{{"id",id},{"rank",rank},{"active",active}};
}

int main(){
    TabCycle tabs;
    const QVariantList rows{window(3,10),window(1,100,true),window(2,20)};
    tabs.begin(rows,1);
    assert(tabs.selected()==2);
    assert(!tabs.remove(9));
    assert(tabs.remove(1) && tabs.selected()==2 && tabs.index()==0);
    assert(tabs.remove(2) && tabs.selected()==3);
    assert(tabs.remove(3) && tabs.index()==-1 && tabs.rows().isEmpty());

    tabs.begin(rows,-1);
    assert(tabs.selected()==3);
    assert(tabs.remove(3) && tabs.selected()==2);
    tabs.advance(1);
    assert(tabs.selected()==1);
    tabs.advance(-1);
    assert(tabs.selected()==2);
    tabs.advance(1);
    tabs.advance(1);
    assert(tabs.remove(2) && tabs.selected()==1);
    tabs.clear();
    assert(tabs.selected()==0);

    const QVariantList background{window(8,3),window(9,3)};
    tabs.begin(background,1);
    assert(tabs.selected()==8);
    tabs.begin(background,-1);
    assert(tabs.selected()==9);
    tabs.advance(-1);
    assert(tabs.remove(8) && tabs.selected()==9);
    tabs.begin({},1);
    assert(tabs.index()==-1);
}
