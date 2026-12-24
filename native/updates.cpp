// Optional, manual release lookup. No updater, credentials or game data on the worker.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <winhttp.h>
#include <winrt/Windows.Data.Json.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <array>
#include <charconv>
#include <memory>
#include <string_view>
#include "updates.hpp"

#pragma comment(lib, "winhttp.lib")
#pragma comment(lib, "windowsapp.lib")

namespace updates {
namespace {
using namespace winrt::Windows::Data::Json;
using Http = std::unique_ptr<void, decltype(&WinHttpCloseHandle)>;
constexpr size_t maxBytes = 4 * 1024 * 1024;

// Match Setup's numeric order (including public alphas). Never follow asset URLs.
using Version = std::array<unsigned,3>;
bool version(std::string_view tag, Version& out) {
    if (!tag.starts_with("v")) return false;
    tag.remove_prefix(1);
    for (size_t i=0; i<out.size(); ++i) {
        if (i) {
            if (!tag.starts_with(".")) return false;
            tag.remove_prefix(1);
        }
        auto [end,ec]=std::from_chars(tag.data(),tag.data()+tag.size(),out[i]);
        const auto digits=static_cast<size_t>(end-tag.data());
        if (ec!=std::errc{} || digits>5 || (digits>1 && tag.front()=='0')) return false;
        tag.remove_prefix(digits);
    }
    return tag.empty() || tag=="-alpha";
}

bool packaged(const JsonObject& release,const std::string& tag) {
    auto number=tag.substr(1);
    const bool alpha=number.ends_with("-alpha");
    if (alpha) number.resize(number.size()-6);
    const auto expected=winrt::to_hstring("Perpetuity-"+number+(alpha?"-Alpha":"")+"-Windows.zip");
    bool found=false;
    for (const auto& item: release.GetNamedArray(L"assets")) {
        if (item.ValueType()!=JsonValueType::Object) continue;
        const auto a=item.GetObject();
        if (a.GetNamedString(L"name",L"")!=expected) continue;
        const auto size=a.GetNamedNumber(L"size",0);
        const auto digest=winrt::to_string(a.GetNamedString(L"digest",L""));
        if (found || a.GetNamedString(L"state",L"")!=L"uploaded" || size<1 || size>32*1024*1024 ||
            !digest.starts_with("sha256:") || digest.size()!=71 ||
            digest.find_first_not_of("0123456789abcdef",7)!=std::string::npos) return false;
        found=true;
    }
    return found;
}

std::string latest(const std::string& data) {
    if (data.empty() || data.size()>maxBytes) return {};
    // Use request-local factories. The pool can tear down the last COM apartment
    // between two checks, invalidating cached JSON statics in a standalone host.
    const auto arrays=winrt::get_activation_factory<IJsonArrayStatics>(L"Windows.Data.Json.JsonArray");
    const auto list=arrays.Parse(winrt::to_hstring(data));
    JsonObject best{nullptr};
    std::string tag;
    Version number{};
    for (const auto& item: list) {
        if (item.ValueType()!=JsonValueType::Object) continue;
        const auto row=item.GetObject();
        if (row.GetNamedBoolean(L"draft",false)) continue;
        const auto name=winrt::to_string(row.GetNamedString(L"tag_name",L""));
        Version candidate{};
        if (!version(name,candidate)) continue;
        if (!best || candidate>number || (candidate==number && !name.ends_with("-alpha"))) {
            best=row;
            number=candidate;
            tag=name;
        }
    }
    if (!best || !packaged(best,tag)) return R"("error":"package")";
    // Bounded plain-text excerpt. Let the JSON encoder escape quotes and newlines.
    auto notes=best.GetNamedString(L"body",L"");
    auto n=(std::min)(notes.size(),1024u);
    if (n && IS_HIGH_SURROGATE(notes[n-1])) --n;
    const auto values=winrt::get_activation_factory<IJsonValueStatics>(L"Windows.Data.Json.JsonValue");
    const auto quoted=values.CreateStringValue(winrt::hstring(notes.data(),n)).Stringify();
    return R"("tag":")"+tag+R"(","notes":)"+winrt::to_string(quoted);
}

struct Job {
    explicit Job(Fetch f):fetch(f){}
    Fetch fetch;
    std::atomic_bool cancelled{},done{};
    std::string result;
    HMODULE module{};
};
using Ticket=std::shared_ptr<Job>;
Ticket pending;
vise::Host api{};
vise_handle_t listener{};
Fetch source{};
unsigned serial{};

void CALLBACK work(PTP_CALLBACK_INSTANCE instance,void* context) noexcept {
    std::unique_ptr<Ticket> owner(static_cast<Ticket*>(context));
    auto& job=**owner;
    // A script/plugin reload can drop its ticket without waiting on DNS or HTTP.
    FreeLibraryWhenCallbackReturns(instance,job.module);
    try {
        auto data=job.fetch(job.cancelled);
        if (!job.cancelled && !data.empty()) {
            winrt::init_apartment();
            struct Apartment { ~Apartment(){ winrt::uninit_apartment(); } } apartment;
            job.result=latest(data);
        }
    } catch (...) {} // Includes invalid JSON. Report a failed check, never "up to date".
    job.done.store(true,std::memory_order_release);
}

void reply(std::string_view fields) noexcept {
    try {
        const std::string payload="{\"id\":"+std::to_string(serial)+","+std::string(fields)+"}";
        api.emit_event("inperpetuity.update.result",payload,VISE_EVENT_EMIT_DEFERRED|VISE_EVENT_EMIT_EXCLUDE_SELF);
    } catch (...) {} // The menu also has a timeout.
}

void VISE_CALL check(void*,vise_str_view_t,vise_str_view_t payload) noexcept {
    // Accept only a positive request ID. No URLs, paths or arguments from scripts.
    auto text=vise::view(payload);
    if (text.empty() || text.size()>64) return;
    auto trim=[&] {
        while (!text.empty() && (text.front()==' ' || text.front()=='\t' || text.front()=='\n' || text.front()=='\r')) text.remove_prefix(1);
    };
    auto eat=[&](std::string_view token) {
        if (!text.starts_with(token)) return false;
        text.remove_prefix(token.size());
        trim();
        return true;
    };
    trim();
    if (!eat("{") || !eat("\"id\"") || !eat(":") || text.empty()) return;
    unsigned id{};
    const auto [end,ec]=std::from_chars(text.data(),text.data()+text.size(),id);
    if (ec!=std::errc{} || !id) return;
    text.remove_prefix(static_cast<size_t>(end-text.data()));
    trim();
    if (!eat("}") || !text.empty()) return;
    serial=id;
    if (pending) return; // Reuse an in-flight check after a script restart.
    try {
        auto ticket=std::make_unique<Ticket>(std::make_shared<Job>(source));
        auto& module=(*ticket)->module;
        if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,reinterpret_cast<LPCWSTR>(&work),&module)) {
            pending=*ticket;
            auto* raw=ticket.release();
            if (TrySubmitThreadpoolCallback(work,raw,nullptr)) return;
            FreeLibrary(module);
            delete raw;
            pending.reset();
        }
    } catch (...) {}
    reply(R"("error":"unavailable")");
}
}

std::string github(const std::atomic_bool& cancelled) {
    const auto start=GetTickCount64();
    auto expired=[&]{return cancelled.load() || GetTickCount64()-start>12000;};
    Http session(WinHttpOpen(L"Perpetuity-UpdateCheck",WINHTTP_ACCESS_TYPE_NO_PROXY,
        WINHTTP_NO_PROXY_NAME,WINHTTP_NO_PROXY_BYPASS,0),WinHttpCloseHandle);
    if (!session || !WinHttpSetTimeouts(session.get(),3000,3000,3000,4000)) return {};
    Http server(WinHttpConnect(session.get(),L"api.github.com",INTERNET_DEFAULT_HTTPS_PORT,0),WinHttpCloseHandle);
    if (!server || expired()) return {};
    Http request(WinHttpOpenRequest(server.get(),L"GET",L"/repos/wShimp/Perpetuity/releases?per_page=30",
        nullptr,WINHTTP_NO_REFERER,WINHTTP_DEFAULT_ACCEPT_TYPES,WINHTTP_FLAG_SECURE),WinHttpCloseHandle);
    DWORD disabled=WINHTTP_DISABLE_REDIRECTS|WINHTTP_DISABLE_COOKIES|WINHTTP_DISABLE_AUTHENTICATION;
    if (!request || !WinHttpSetOption(request.get(),WINHTTP_OPTION_DISABLE_FEATURE,&disabled,sizeof(disabled)) ||
        !WinHttpSendRequest(request.get(),WINHTTP_NO_ADDITIONAL_HEADERS,0,WINHTTP_NO_REQUEST_DATA,0,0,0) ||
        expired() || !WinHttpReceiveResponse(request.get(),nullptr)) return {};
    DWORD status{},size=sizeof(status);
    if (!WinHttpQueryHeaders(request.get(),WINHTTP_QUERY_STATUS_CODE|WINHTTP_QUERY_FLAG_NUMBER,
        WINHTTP_HEADER_NAME_BY_INDEX,&status,&size,WINHTTP_NO_HEADER_INDEX) || status!=200) return {};
    std::string data;
    char buffer[16384];
    while (!expired()) {
        DWORD n{};
        if (!WinHttpReadData(request.get(),buffer,sizeof(buffer),&n) || data.size()+n>maxBytes) return {};
        if (!n) return data;
        data.append(buffer,n);
    }
    return {};
}

void start(vise::Host host,Fetch fetch) noexcept {
    if (host.subscribe_event("inperpetuity.update.check",check,nullptr,&listener)==VISE_OK) {
        api=host;
        source=fetch;
    } else host.log(VISE_LOG_WARN,"Perpetuity: optional update check unavailable");
}
void tick() noexcept {
    if (!pending || !pending->done.load(std::memory_order_acquire)) return;
    auto job=std::move(pending);
    if (job->result.empty()) reply(R"("error":"offline")");
    else reply(job->result);
}
void stop() noexcept {
    if (api && vise_handle_valid(listener)) api.unsubscribe_event(listener);
    if (pending) pending->cancelled=true;
    pending.reset();
    api={};
    listener={};
    source=nullptr;
}
}
