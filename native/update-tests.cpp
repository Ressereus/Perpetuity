#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <cassert>
#include <iostream>
#include "updates.hpp"

namespace {
vise_event_fn callback{};
std::string answer, feed;
std::atomic_bool hold{}, cancelled{};
std::atomic_int calls{};
const auto script=GetCurrentThreadId();

std::string local(const std::atomic_bool& stop) {
    assert(GetCurrentThreadId()!=script);
    ++calls;
    while (hold && !stop) Sleep(1);
    if (stop) {
        cancelled=true;
        return {};
    }
    return feed;
}

std::string row(std::string number,bool alpha=true) {
    const auto tag="v"+number+(alpha?"-alpha":"");
    const auto zip="Perpetuity-"+number+(alpha?"-Alpha":"")+"-Windows.zip";
    return R"({"tag_name":")"+tag+R"(","body":"Notes \"here\"\nLine 2","assets":[{"name":")"+
        zip+R"(","size":123,"state":"uploaded","digest":"sha256:)"+std::string(64,'a')+R"("}]})";
}
void submit(std::string_view payload) {
    callback(nullptr,vise::view("inperpetuity.update.check"),vise::view(payload));
}
void wait() {
    const auto start=GetTickCount64();
    while (answer.empty() && GetTickCount64()-start<18000) {
        updates::tick();
        Sleep(1);
    }
    assert(!answer.empty());
}
void expect(const std::string& data,std::string_view expected) {
    feed=data;
    answer.clear();
    submit(R"({"id":13})");
    wait();
    if (!answer.starts_with(R"({"id":13,)") || answer.find(expected)==answer.npos) {
        std::cerr << "Expected " << expected << ", got " << answer.substr(0,200) << '\n';
        std::abort();
    }
}
}

int main(int argc,char** argv) {
    vise_host_api_v1 host{};
    host.size=sizeof(host);
    host.abi_major=VISE_ABI_MAJOR;
    host.abi_minor=VISE_ABI_MINOR;
    host.subscribe_event=[](void*,vise_str_view_t name,vise_event_fn fn,void*,vise_handle_t* out) {
        assert(vise::view(name)=="inperpetuity.update.check");
        callback=fn;
        *out={1,1};
        return VISE_OK;
    };
    host.unsubscribe_event=[](void*,vise_handle_t) {callback=nullptr;return VISE_OK;};
    host.emit_event=[](void*,vise_str_view_t name,vise_str_view_t data,uint32_t flags) {
        assert(GetCurrentThreadId()==script && (flags&VISE_EVENT_EMIT_DEFERRED));
        assert(vise::view(name)=="inperpetuity.update.result" && answer.empty());
        answer=vise::view(data);
        return VISE_OK;
    };
    if (argc==2 && std::string_view(argv[1])=="--check-public-release") {
        updates::start(vise::Host(&host));
        submit(R"({"id":1})");
        wait();
        updates::stop();
        std::cout << answer.substr(0,answer.find(",\"notes\"")) << (answer.find(",\"notes\"")==answer.npos?"":"}") << '\n';
        return answer.find("\"tag\"")==answer.npos;
    }
    updates::start(vise::Host(&host),local);
    submit(R"({})");
    submit(R"({"id":0})");
    submit(R"({"id":1,"url":"ignored"})");
    updates::tick();
    assert(!calls && answer.empty());
    const auto fresh=row("0.5.16");
    hold=true;
    feed="["+fresh+"]";
    submit(R"({"id":7})");
    submit(R"({ "id" : 8 })");
    updates::tick();
    assert(answer.empty());
    hold=false;
    wait();
    assert(calls==1 && answer.starts_with(R"({"id":8,"tag":"v0.5.16-alpha")"));
    assert(answer.find(R"(Notes \"here\"\nLine 2)")!=answer.npos);
    expect("["+row("0.5.9")+","+fresh+R"(,{"draft":true,"tag_name":"v1.0.0"},{"tag_name":"v2.1.0-rc1"},{"tag_name":"v002.0.0"}])","v0.5.16-alpha");
    expect("["+row("0.5.16",false)+","+fresh+"]",R"("tag":"v0.5.16")");
    expect("["+fresh+","+row("1.0.0",false)+"]","v1.0.0");
    expect("["+fresh+R"(,{"tag_name":"v1.0.0","assets":[]}])","package");
    for (auto key: {"sha256:","uploaded","-Alpha-Windows.zip"}) {
        auto invalid=fresh;
        invalid[invalid.find(key)]='?';
        expect("["+invalid+"]","package");
    }
    auto longer=fresh;
    longer.replace(longer.find("Notes"),5,std::string(1023,'a')+"🌴");
    expect("["+longer+"]","v0.5.16-alpha");
    assert(answer.size()<1200 && answer.ends_with(R"(a"})"));
    expect("[]","package");
    expect("invalid JSON","offline");
    expect(std::string(4*1024*1024+1,'x'),"offline");
    expect("","offline");
    answer.clear();
    hold=true;
    submit(R"({"id":17})");
    updates::stop();
    for(int i=0;i<2000 && !cancelled;++i) Sleep(1);
    assert(cancelled && !callback);
    updates::tick();
    assert(answer.empty());
    hold=false;
    updates::start(vise::Host(&host),local);
    expect("["+fresh+"]","v0.5.16-alpha");
    updates::stop();
    std::cout << "PASS manual checks, metadata, alpha ordering, missing assets, bounds, worker shutdown and reload\n";
}
