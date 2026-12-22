#pragma once
// Story-mode bank transaction adapter for Xbox Series game build 1.0.2.1.
// Adapted from ACDevkit/Kerosene PR #125, src/wallet.cpp, MIT. See LICENSE-KEROSENE.txt.
// VISE supplies the matched image and player reference. No raw balance writes.
#include "protocol.hpp"
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <cstring>
#include <limits>
#include <utility>

namespace inperpetuity::game {
static_assert(sizeof(void*) == 8 && sizeof(vise::NativeHandle) == 16);
constexpr uint32_t kStamp = 0x6AF783D4u;
constexpr uint32_t kBankPathset = 0x545AA73A;
constexpr uint64_t kBankRva = 0x00B7C910;
constexpr uint32_t kImageSize = 0x0B06D000u;
constexpr uint32_t kMoneyItem = 0x7C407083u;      // joaat("currency_cash"): the item's type
constexpr uint64_t kPedHandleOff = 0x9C;
constexpr uint64_t kEntityFromHandleRva = 0x050AB0D0;  // entity* (uint32 handle)
constexpr uint64_t kReadyRva = 0x00129270;        // uint32 (uint32 ped[+0x0C], uint64 ped[+0x10]): the inventory is usable
constexpr uint64_t kCurrencyDefRva = 0x03338D40;  // void* (uint32 currency hash)
constexpr uint64_t kPedEntityRva = 0x0526E340;      // entity* (const 16-byte ped reference*)
constexpr uint64_t kNoTransactionRva = 0x0AB3CD80;  // uint32: the transaction id the game uses for "none"
constexpr uint64_t kQueryOff = 0x198;               // inventory -> its transaction query
constexpr uint32_t kPayReason = 0xBC9403C8u;        // the reason the game files a cash credit under
constexpr uint64_t kBeginTxRva = 0x02EC2410;
constexpr uint64_t kPlanAddRva = 0x008F8C70;
constexpr uint64_t kBuildOpRva = 0x02EBA520;
constexpr uint64_t kAppendOpRva = 0x015A4F20;
constexpr uint64_t kDestroyOpRva = 0x00BFE920;
constexpr uint64_t kCommitTxRva = 0x00DAABA0;
constexpr uint64_t kFreeRva = 0x04D9C130;
constexpr uint64_t kGuidZeroRva = 0x0ABB6900;
struct Sig { uint32_t rva; uint8_t b[12]; };
const Sig kSigs[] = {
    {uint32_t(kBankRva), {0x48, 0x83, 0xEC, 0x28, 0x48, 0x8B, 0x05, 0x1D, 0xA5, 0xFD, 0x09, 0x48}},
    {uint32_t(kReadyRva), {0x48, 0x89, 0xD0, 0x48, 0x85, 0xD2, 0x74, 0x0A, 0x89, 0xCA, 0x48, 0x89}},
    {uint32_t(kCurrencyDefRva), {0x56, 0x48, 0x8B, 0x05, 0x58, 0xE8, 0x87, 0x07, 0x48, 0x85, 0xC0, 0x74}},
    {uint32_t(kEntityFromHandleRva), {0x48, 0x83, 0xEC, 0x28, 0xE8, 0x17, 0x00, 0x00, 0x00, 0x48, 0x85, 0xC0}},
    {uint32_t(kPedEntityRva), {0x56, 0x48, 0x83, 0xEC, 0x20, 0xE8, 0x86, 0x8F, 0x1C, 0xFB, 0x48, 0x85}},
    {uint32_t(kBeginTxRva), {0x48, 0x83, 0xEC, 0x28, 0x89, 0xD0, 0x48, 0x8D, 0x54, 0x24, 0x27, 0x44}},
    {uint32_t(kPlanAddRva), {0x41, 0x57, 0x41, 0x56, 0x41, 0x54, 0x56, 0x57, 0x55, 0x53, 0x48, 0x81}},
    {uint32_t(kBuildOpRva), {0x41, 0x57, 0x41, 0x56, 0x56, 0x57, 0x55, 0x53, 0x48, 0x81, 0xEC, 0x48}},
    {uint32_t(kAppendOpRva), {0x41, 0x56, 0x56, 0x57, 0x53, 0x48, 0x81, 0xEC, 0x18, 0x02, 0x00, 0x00}},
    {uint32_t(kDestroyOpRva), {0x41, 0x57, 0x41, 0x56, 0x56, 0x57, 0x53, 0x48, 0x83, 0xEC, 0x20, 0x48}},
    {uint32_t(kCommitTxRva), {0x56, 0x57, 0x53, 0x48, 0x83, 0xEC, 0x20, 0x48, 0x89, 0xD6, 0x49, 0x8B}},
    {uint32_t(kFreeRva), {0xE9, 0x1B, 0x00, 0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC}},
};
struct alignas(16) PlanVec {
    uint32_t capacity;
    uint32_t count;
    uint8_t* data;
    uint8_t inlineBuf[4 * 0x38];
};
using BeginTxFn = void*(__fastcall*)(uint64_t query, uint32_t reason, uint8_t flag, uint32_t zero);
using PlanAddFn = uint8_t(__fastcall*)(uint64_t query, uint32_t item, int64_t amount, PlanVec* out, void* pathsetDef, void* zero);
using BuildOpFn = void(__fastcall*)(void* opBuf, uint32_t item, int64_t amount, const void* planEntry, uint32_t slotHash, uint8_t zero1, uint32_t reason, const void* guid16, uint64_t zero2, uint8_t one);
using AppendOpFn = void(__fastcall*)(void* tx, void* opBuf, uint8_t flag);
using DestroyOpFn = void(__fastcall*)(void* opBuf);
using CommitTxFn = void(__fastcall*)(uint64_t query, uint32_t* outTxId, void** txPtr);
using FreeFn = void(__fastcall*)(void* p);

using PedEntityFn = uint64_t(__fastcall*)(const vise::NativeHandle*);
using BalanceFn = int64_t(__fastcall*)();
using ReadyFn = uint32_t(__fastcall*)(uint32_t, uint64_t);
using CurrencyDefFn = void*(__fastcall*)(uint32_t);
using EntityFn = uint64_t(__fastcall*)(uint32_t);
using DtorFn = void(__fastcall*)(void*, int);
static_assert(sizeof(PlanVec)==0xF0 && offsetof(PlanVec, inlineBuf)==0x10);

inline bool identity(const vise_target_image_info_v1& i) noexcept {
    return i.base_address >= 65536 && i.base_address < UINTPTR_MAX-kImageSize &&
           i.image_size==kImageSize && i.coff_timestamp==kStamp && vise::view(i.build)=="1.0.2.1";
}

inline bool accessible(uintptr_t p, size_t size, bool code = false) noexcept {
    if (p<65536 || p>UINTPTR_MAX-size) return false;
    MEMORY_BASIC_INFORMATION m{};
    if (VirtualQuery(reinterpret_cast<const void*>(p),&m,sizeof(m))!=sizeof(m)
        || m.State!=MEM_COMMIT || (m.Protect & (PAGE_NOACCESS|PAGE_GUARD))!=0) return false;
    constexpr DWORD execute = PAGE_EXECUTE_READ|PAGE_EXECUTE_READWRITE|PAGE_EXECUTE_WRITECOPY;
    if (code && !(m.Protect&execute)) return false;
    return p+size <= reinterpret_cast<uintptr_t>(m.BaseAddress)+m.RegionSize;
}

inline bool signatures(uintptr_t base) noexcept {
    __try {
        for (auto& sig : kSigs) {
            if (size_t(sig.rva)+sizeof(sig.b)>kImageSize || !accessible(base+sig.rva,sizeof(sig.b),true)
                || std::memcmp(reinterpret_cast<const void*>(base+sig.rva),sig.b,sizeof(sig.b))!=0)
                return false;
        }
        return accessible(base+kNoTransactionRva,4) && accessible(base+kGuidZeroRva,16);
    } __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
}

// Read from packed entries using memcpy so field accesses are alignment-independent.
template<class T>
inline T field(uintptr_t p, size_t offset) noexcept {
    T v{};
    std::memcpy(&v,reinterpret_cast<const void*>(p+offset),sizeof(v));
    return v;
}
inline bool storyModel(uint64_t m) noexcept {
    // VISE's trainer accepts the story archetypes and the two protagonist keys.
    return m==0x6B13B6B43F959856ULL || m==0xFBF1DAE41545B75DULL ||
           m==0xB7431D4F0C0A634FULL || m==0xA6B910D64A400959ULL;
}
inline bool currentPlayer(vise::Host api, Actor& who) noexcept {
    vise::NativeCall call;
    if (api.invoke_native(0x6471F11FF69D8A77ULL,call)!=VISE_OK) return false; // PLAYER_PED_ID
    who.ped=call.return_handle();
    if (!who.ped.valid()) return false;
    call.reset();
    call.push_handle(who.ped);
    if (api.invoke_native(0xD1F0E9882BD42914ULL,call)!=VISE_OK || !call.return_bool()) return false; // DOES_ENTITY_EXIST
    call.reset();
    call.push_handle(who.ped);
    if (api.invoke_native(0x18AFB44582A4E077ULL,call)!=VISE_OK || !call.ctx.return_count ||
        call.return_bool()) return false; // IS_ENTITY_DEAD
    call.reset();
    call.push_handle(who.ped);
    if (api.invoke_native(0x6DEF2C9A2589560CULL,call)!=VISE_OK) return false; // GET_ENTITY_MODEL
    who.model=call.return_u64();
    return storyModel(who.model);
}

inline bool planMatches(const PlanVec& plan, int64_t expected) noexcept {
    if (expected<=0 || expected>ceiling || !plan.data || !plan.count || plan.count>plan.capacity
        || plan.count>64 || (plan.data==plan.inlineBuf && plan.count>4)) return false;
    if (!accessible(reinterpret_cast<uintptr_t>(plan.data),size_t(plan.count)*0x38)) return false;
    int64_t left=expected;
    for (uint32_t i=0; i<plan.count; ++i) {
        const auto entry=reinterpret_cast<uintptr_t>(plan.data+size_t(i)*0x38);
        const auto amount=field<int64_t>(entry,0x20);
        if (amount==0) continue;
        if (amount<0 || amount>left || !field<uint32_t>(entry,0x30)
            || !field<uint64_t>(entry,0) || !field<uint64_t>(entry,8)) return false;
        left-=amount;
    }
    return left==0;
}

// Only a matched game image is used. Signature mismatches and native faults
// disable this backend until the runner restarts. There is no fallback writer.
struct Bank {
    vise::Host host{};
    uintptr_t base=0;
    bool disabled=false;
    bool match() noexcept {
        vise_target_image_info_v1 image{};
        if (disabled || !host.has_natives() || host.target_image(&image)!=VISE_OK ||
            !identity(image)) return false;
        if ((base && base!=image.base_address) || !signatures(image.base_address)) {
            disabled=true;
            host.log(VISE_LOG_ERROR,"InPerpetuityBank: unsupported game code, bank disabled");
            return false;
        }
        base=image.base_address;
        return true;
    }

    bool read(Sample& out) noexcept {
        if (!match() || !currentPlayer(host,out.actor)) return false;
        auto& p=out.actor;
        alignas(16) const vise::NativeHandle ref=p.ped;
        __try {
            const auto entity=reinterpret_cast<PedEntityFn>(base+kPedEntityRva)(&ref);
            if (!entity) return false;
            const auto handle=field<uint32_t>(entity,kPedHandleOff);
            if (!handle) return false;
            p.inventory=reinterpret_cast<EntityFn>(base+kEntityFromHandleRva)(handle);
            if (!accessible(p.inventory,kQueryOff+8)) return false;
            p.itemId=field<uint32_t>(p.inventory,0x0C);
            p.storage=field<uint64_t>(p.inventory,0x10);
            p.query=field<uint64_t>(p.inventory,kQueryOff);
            if (!accessible(p.query,8) ||
                !reinterpret_cast<ReadyFn>(base+kReadyRva)(p.itemId,p.storage)) return false;
            out.balance=reinterpret_cast<BalanceFn>(base+kBankRva)();
            return out.balance>=0 && out.balance<=INT32_MAX;
        } __except(EXCEPTION_EXECUTE_HANDLER) {
            disabled=true;
            host.log(VISE_LOG_ERROR,"InPerpetuityBank: bank read failed, disabled until restart");
            return false;
        }
    }

    // The same owner, inventory query and balance have just been checked on this
    // script tick. A second guard on the aggregate enforces the checking limit.
    Submit post(const Actor& p, int64_t amount) noexcept {
        if (!base || disabled || amount<=0 || amount>ceiling) return Submit::refused;
        __try {
            const auto before=reinterpret_cast<BalanceFn>(base+kBankRva)();
            if (before<0 || before>ceiling-amount) return Submit::refused;
            void* pathset=reinterpret_cast<CurrencyDefFn>(base+kCurrencyDefRva)(kBankPathset);
            if (!pathset) return Submit::refused;
            const uint32_t none=field<uint32_t>(base,kNoTransactionRva);
            uint32_t transaction=none;
            void* tx=reinterpret_cast<BeginTxFn>(base+kBeginTxRva)(p.query,kPayReason,0,0);
            if (!tx) return Submit::refused;

            PlanVec plan{};
            plan.capacity=4;
            plan.data=plan.inlineBuf;
            const uint8_t ok=reinterpret_cast<PlanAddFn>(base+kPlanAddRva)(
                p.query,kMoneyItem,amount,&plan,pathset,nullptr);
            // Validate the whole planned credit before attaching even one operation.
            const bool usable=ok==1 && planMatches(plan,amount);
            if (usable) {
                alignas(16) uint8_t guid[16];
                std::memcpy(guid,reinterpret_cast<const void*>(base+kGuidZeroRva),sizeof(guid));
                for (uint32_t i=0;i<plan.count;++i) {
                    const auto* entry=plan.data+size_t(i)*0x38;
                    const auto ptr=reinterpret_cast<uintptr_t>(entry);
                    const auto part=field<int64_t>(ptr,0x20);
                    if (!part) continue;
                    alignas(16) uint8_t op[0x200]{};
                    reinterpret_cast<BuildOpFn>(base+kBuildOpRva)(
                        op,kMoneyItem,part,entry,field<uint32_t>(ptr,0x30),0,kPayReason,guid,0,1);
                    reinterpret_cast<AppendOpFn>(base+kAppendOpRva)(tx,op,0);
                    reinterpret_cast<DestroyOpFn>(base+kDestroyOpRva)(op);
                }
            }
            const auto address=reinterpret_cast<uintptr_t>(tx);
            const bool commit=usable && field<uint32_t>(address,0x16C)!=0;
            if (commit) {
                reinterpret_cast<CommitTxFn>(base+kCommitTxRva)(p.query,&transaction,&tx);
            } else {
                const auto vtable=field<uintptr_t>(address,0);
                const auto release=field<uintptr_t>(vtable,3*sizeof(uintptr_t));
                if (release<base || release>=base+kImageSize || !accessible(release,1,true)) {
                    disabled=true;
                    return Submit::fault;
                }
                reinterpret_cast<DtorFn>(release)(tx,1);
            }
            if (plan.data && plan.data!=plan.inlineBuf)
                reinterpret_cast<FreeFn>(base+kFreeRva)(plan.data);
            if (!commit) return Submit::refused;
            // Even an ambiguous transaction ID must not allow a second attempt.
            return transaction==none ? Submit::fault : Submit::submitted;
        } __except(EXCEPTION_EXECUTE_HANDLER) {
            disabled=true;
            host.log(VISE_LOG_ERROR,"InPerpetuityBank: transaction fault, disabled until restart");
            return Submit::fault;
        }
    }
};
} // namespace inperpetuity::game
