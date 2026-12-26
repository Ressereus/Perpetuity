# Perpetuity Luau module contracts

The runtime is split into libraries because VISE limits each Luau module to
262,144 bytes. Size is not the only boundary: every packaged module has an
owner, a declared dependency list and a public surface. The machine-readable
list is [contracts.cjs](contracts.cjs); the executable checks are
[tests/contracts.luau](tests/contracts.luau).

| Artifact | Role | May require |
|---|---|---|
| `InPerpetuity.luau` | Runtime orchestrator | `crew`, `people`, `content`, `ui`, `markers`, `memory`, `causality` |
| `lib/inperpetuity_crew.luau` | Personnel, economy, catalogue, journal | — |
| `lib/inperpetuity_options.luau` | `{features, options}` | — |
| `lib/inperpetuity_fronts.luau` | Fronts/homes/garages data and simulation | `memory` |
| `lib/inperpetuity_fronts_ui.luau` | Fronts interface: bank bridge, menus, pins, notices, doors | `fronts`, `memory` |
| `lib/inperpetuity_markers.luau` | Map marker controller `{mapMarkers}` | — |
| `lib/inperpetuity_memory.luau` | Pure memory bus `{memory=M}`: typed facts, rings, witness propagation, pack/unpack | — |
| `lib/inperpetuity_causality.luau` | Pure causal feedback presenter: facts, reports, decisions → bounded player-readable lines | — |
| `lib/inperpetuity_people.luau` | People/world facade | `options`, `crew`, `fronts_ui`, `memory` |
| `lib/inperpetuity_content.luau` | Contracts, mail, chronicle, raids, services | `crew`, `people`, `fronts`, `memory` |
| `lib/inperpetuity_ui.luau` | `Display` renderer with the embedded pure Bases presenter (`Display.bases`) | `crew`, `people`, `content` |

## Fronts: simulation and interface

`src/fronts.luau` is the headless contract. It owns the catalogues, validation,
packing, ownership rules, daily rival moves, laundering, payouts and the pure
HUD card presenter `F.card`. It reads no global `vise`, calls no native
function and never calls the interface. Its inputs are the state table, the
world catalogue and explicit callbacks. It exports the table `F` through
`{fronts=F}`. The packaged fronts library requires `inperpetuity_memory`; the
source module falls back to `require("./memory")` for standalone tests.

The interface lives in `src/frontsui.luau` and reads only these public
simulation fields:

- data: `catalog`, `kinds`, `homes`, `garages`, `homeHasGarage`,
  `homeDistrictValues`, `homeFilterDefs`, `defaultHomeFilters`;
- rules: `money`, `kind`, `available`, `attackable`, `homeRent`, `homesSummary`,
  `homeGarages`, `garagesSummary`, `garageHasCars`, `trade`, `cleanYield`, `baseCap`,
  `stock`, `ensure`, `levels`, `baseDefense`, `gangDefense`, `attackCost`,
  `securityCost`, `theftShareAt`, `upkeepOf`, `upkeep`, `defense`, `playerForce`, `protect`,
  `gangAssets`, `gangFronts`, `ownerOf`, `pick`, `relation`,
  `adjustRelation`, `valid`, `pack`, `unpack`, `steal`, `daily`, `payNoon`,
  `earn`, `lose`, `summary`, `accrue`, `noonWait`, `card`, `memoryBias`,
  `attackWeight`, `frontPrice`, `homePrice`, `garagePrice`, `frontSaleValue`,
  `homeSaleValue`, `garageSaleValue`, `setTestMode`, `testModeActive`;
- limits and identity: `cashCap`, `sellShare`, `noonSecond`, `trickle`,
  `startFunds`, `theftShare`, `guardCost`, `guardWage`, `cleanDivisor`, `securityCosts`,
  `securityUpkeep`, `securityTheft`, `securityNames`, `bankBucket`,
  `maxLevel`, `rentRate`, `memoryBiasPerFact`, `memoryBiasCap`, `testScale`,
  `testMode`.

Catalogue rows are `{name, kind, area, x, y, z, price[, unavailable[, protected]]}`.
`unavailable=true` keeps a shop listed but not for sale; the mechanism remains
supported for compatibility, but since 2026-12-26 all 516 fronts are active and
no catalogue row sets it. These fronts are
never open to attack or takeover: `Pay 'n' Spray`, `Car Rental` and every
`* Mod Shop` kind (cars and bikes, including Racing, Chopper and Donk Mod
Shop). They remain ordinary buyable, ownable and sellable fronts.
`F.attackable(id)` is false for them, `F.attackGang` refuses, the Market panel
shows "Not open to attack", and `F.daily` excludes them from both player-front
raids and gang-versus-gang takeovers. The optional 9th catalogue field
`protected=true` can also mark an individual front explicitly; the four mod
shops added on 2026-12-26 carry it in addition to the kind rule. **Car washes
(`Car Wash`/`CarWash`) and gas stations remain attackable.**

The interface adds the bank bridge, purchases and sales, guards, attacks,
menus, pins, notices, save wiping and native door leases. It returns the same
extended `{fronts=F}` table. `people.fronts` and the runtime use this extended
table; `sim.luau`, `mail.luau` and `content` use only the simulation.

Rules for changes:

1. Never call `F.input`, `F.view`, `F.draw`, `F.syncPins` or another interface
   method from the simulation. Add a pure function to `fronts.luau` instead.
2. When the interface needs new simulation data, export it explicitly on `F`
   in `fronts.luau`, alias it in the contract header of `frontsui.luau` and
   add it to the lists above. Do not rely on an upvalue shared by bundling.
3. Keep `w` and every save pure data: strings, finite numbers, booleans and
   tables. Native handles, functions and userdata stay in runtime-local
   tables such as `rt` or inside closures, never in the campaign state.
4. A front has at most one owner. Player ownership (`f.owned`), rival estate
   (`f.estate`) and attacks (`f.attacks`) must agree; `F.valid` enforces the
   invariant and the golden suite checks it during the simulation.
5. Money moves between the fronts' dirty reservoirs, clean balance, pending
   BuckMe payout and arrears. `F.accrue` may only mint strip receipts (dirty)
   and the small clean operating profit; rents and base income enter at noon;
   fees and upkeep are the only expenses.
6. The daily attacker choice may read `w.memory` only through the pure
   `memoryBias`/`attackWeight` rules. Memory never changes the RNG sequence:
   with an absent, empty, packed or corrupt memory the legacy weights and the
   event text are byte-for-byte unchanged.

### Guards, security, theft and club receipts

Guards remain the cheap upfront defense option: up to three per front, each
costs `$5,000` and `$150/day` and adds `+2` defense. Security is a separate
three-level investment with fixed costs and benefits independent of the
purchase price, so an alarm costs the same for a thrift store and for the
private bank:

| Level | Name | Install cost | Daily upkeep at this level | Defense | Share stolen if this front is raided |
|---|---|---:|---:|---:|---:|
| 0 | None | — | $0 | +0 | 25% |
| 1 | Alarm system | $8,000 | $35 | +1 | 20% |
| 2 | Camera monitoring | $18,000 | $70 | +2 | 15% |
| 3 | Reinforced vault | $35,000 | $130 | +3 | 10% |

`F.securityCost(id,currentLevel)` returns the install cost of the next level
(`$8,000`, `$18,000`, `$35,000` for current levels `0`, `1`, `2`).
`F.upkeepOf(id,g,s)` is `floor(price/2000) + g*$150 + securityUpkeep[s]`, with
the cumulative daily security upkeep from the table (`$0`, `$35`, `$70`,
`$130`). `F.defense` stays `baseDefense + g*2 + s`; each security level adds
one defense point, each guard adds two. The existing `f.up[id]={g,s}` save
shape is unchanged, so older campaigns keep their guard and security levels.

`F.theftShareAt(w,id,f)` returns the fraction stolen from all dirty
reservoirs and strip cash when `id` is the raid target: `25%` with no
security, then `20%`, `15%`, `10%`. `F.daily` calls `F.steal` with that share
for the selected target and appends a sentence to the attack event when
security reduced the loss. `F.theftShare` remains the base `0.25` constant.
The new public fields are `securityCosts`, `securityUpkeep`, `securityTheft`
and `securityNames`; `frontsui.luau` aliases them explicitly.

Strip clubs are the only fronts that mint dirty receipts. Their `trade`
divisor is `1500`: Delights Cabaret (`$540,000`) adds `$360` per cycle and
The Vault and NINE1NINE (`$840,000`) add `$560` each. All other fronts only
launder existing dirty money. At the 20% club rate and 16% fee, a club's
steady-state net is about `$302` or `$470` per cycle, roughly a twelve-day
payback in game cycles rather than a money printer.

### Clean operating profit

In addition to laundering, every owned front that is not under attack earns a
small legitimate profit in clean money every playable cycle:
`F.cleanYield(id) = floor(price / 5000)` (`F.cleanDivisor = 5000`). A $90,000
thrift store earns `$18` per cycle, a $280,000 car wash `$56`, a $540,000 club
`$108`, the $1,200,000 bank `$240`. `F.accrue` adds the sum for all owned,
non-attacked fronts to `f.clean` and `f.earned` once per elapsed cycle,
independently of the dirty stock or laundering fees. The amount then follows
the normal noon payout and upkeep rules. The profit pauses while the front is
under attack and while Operations are disabled, exactly like laundering.

## Map markers

`src/markers.luau` exports one factory:
`mapMarkers(vise, Nav, C, log, S, cfg)`. It returns a controller used by the
runtime. The packaged `inperpetuity_markers.luau` embeds the emblem artwork it
needs, so it has no dependency on `content` or any other mod library. The
correspondence library no longer exports `mapMarkers`; headless marker tests
load the markers library directly.

## Memory: typed facts and witness propagation

`src/memory.luau` is a pure headless library exported as `{memory=M}` by
`lib/inperpetuity_memory.luau`. It reads no global `vise`, calls no native
function, performs no I/O, stores no handles and draws no random number. Its
only module-level state is the fact-type catalogue extended by
`M.defineType`. Everything a save needs is in the `mem` table returned by
`M.new` or `M.unpack`; `M.pack` returns one bounded canonical string.

The campaign owns one memory in `w.memory`. `S.new` creates it, `S.update`
settles it once per tick and `Mail.storage`/`Mail.restore` persist it. The
runtime emits a `defended` fact when the player successfully defends a front;
`F.daily` reads family rings to bias the daily attacker choice when that
rumour reaches the attacking gang, and records an attacker decision for that
choice. `F.attackGang` emits a `grievance` after a successful takeover, and
`S.hired`, `S.question` and `S.spare` emit `recruitment`, `interrogation` and
`favor` facts after their success paths. Each emission is guarded so a
missing or corrupt memory never blocks the action. No other gameplay module
emits facts or reads memory for decisions yet.

### Campaign lifecycle

- `S.new(seed)` sets `w.memory = M.new({seed = w.rng, tick = 0})`. The seed is
  a bounded integer; `w.rng` is already in `[1, 2147483646]`.
- `S.valid(w)` accepts `w.memory == nil` (older saves), a live state accepted
  by `M.valid(w.memory)`, or the canonical packed string produced by
  `Mail.storage` when it can be restored by `M.unpack`. It never creates or
  repairs memory.
- `S.update(w, dt, ...)` creates an empty memory when `w.memory == nil`, using
  the bounded integer seed derived from `w.rng` (1 when unusable). It calls
  `M.settle(w.memory, (w.memory.tick or 0) + 1)` exactly once at the end of
  the tick and returns `applied, report` from that call. Existing callers
  ignore the return values. With no emitted facts the queue stays empty and
  the memory tick still advances by one per `S.update`.
- `Mail.storage(w)` is a pure projection. When `w.memory` is a table it
  replaces the copy's field with `M.pack(w.memory)`, a canonical bounded
  string; `w.memory` itself is never modified. A memory that cannot be packed
  is omitted from the storage projection instead of crashing the save.
  `Mail.storage(w).memory` is therefore a string, while live `w.memory` is a
  table.
- `Mail.restore(w)` turns a packed `w.memory` string back into a table with
  `M.unpack`. An invalid or corrupt packed memory is dropped (`w.memory=nil`)
  without raising; the rest of the save is still restored and the next
  `S.update` creates a fresh empty memory. Older saves without `memory` stay
  readable and are migrated at their first tick.
- The packaged main script and content library require
  `inperpetuity_memory`; source tests fall back to `require("./memory")`.
  `memory` has no dependency, so there is no cycle. `main` and `content`
  declare the `memory` dependency in `contracts.cjs`.
- The golden reference changed deliberately: the thirty-day state,
  mid-run checkpoint and saved projection now contain the empty memory
  (seed `63994`, tick equal to the number of simulated ticks, serial 0).
  Financial totals and accounting are unchanged.

### Data shapes

- `mem = {version=1, seed, tick, serial, queue={id,...}, rings={[entity]={id,...}}, facts={[id]=fact}, decisions?={decision,...}}`.
  `queue` is FIFO. Each ring is oldest-to-newest and holds at most
  `M.limits.ring` ids. `facts` is the bounded index of retained records.
  `decisions` is an optional oldest-to-newest ring of at most
  `M.limits.decisions` (16) records. It is created only when the first
  decision is recorded, so a memory without decisions keeps the exact old
  state shape and packed bytes.
- Entity keys: `p<uid>` (person), `f<family>` (family/gang), `l<site>`
  (place/front), `d<district>`. Person and place ids are positive integers;
  family and district ids are printable tokens without packing delimiters.
- `fact = {id, type, at, actor?, target, place?, district?, value, note?, cause?, settled, witnesses={...}, deliveries={{to, via, channel}}}`.
  `id` is assigned once by `emit` and never changes. `at` is the game date.
  `cause` is the id of an earlier fact (causal parent, DAG guaranteed by
  `cause < id`). `settled` is 0 while queued and the settling tick afterwards.
  `witnesses` keeps the explicit `{person, trait, loyalty, family?, district?, kin?}`
  records. `deliveries` explains every recipient: `channel` is `target` or
  `place` for a confirmed direct delivery, or `family`, `district` or `kin`
  with `via` set to the witness person for a rumour.
- `M.new(opts?)`: `opts = {seed?, tick?}`. The seed is stored provenance only;
  rules never draw from it. Defaults are `seed=1`, `tick=0`.
- `M.emit(mem, event) -> id | nil, err`: validates and queues without
  applying. `event = {type, at, target, actor?, place?, district?, value?, note?, cause?, witnesses?}`.
  `type` accepts a catalogue name or code. `at` is an integer in
  `[0, 1e9]`, `value` an integer in `[-3, 3]` (default: type valence),
  `note` at most 24 printable characters without delimiters. A witness has
  `person` (required), `trait` (default `Neutral`), `loyalty` in `[0, 5]`
  (default 1), optional `family`, `district`, and up to four `kin` people.
  Duplicate witness people are refused. Rejected emissions do not consume an
  id or change the state.
- `M.settle(mem, tick) -> applied, report | nil, err` (alias `M.step`):
  drains the queue only when `tick` is strictly greater than `mem.tick`;
  a repeated or older tick returns `0, {}`. Each queued fact is applied
  exactly once. `report` is the ordered list of applications for this tick,
  one entry per delivery:
  `{fact, type, at, actor?, target, place?, district?, value, note?, cause?, settled, to, via, channel, trait?, loyalty?, confirmed, rumor}`.
  `fact` is the source fact id, `cause` its causal parent (or nil), and
  `confirmed` is true only for `target`/`place` channels; witness channels
  are `rumor=true`.
- `M.recent(mem, entity, limit?) -> {fact,...}`: newest first, read-only
  views, at most `M.limits.ring` entries. `M.get(mem, id)` returns a retained
  fact or nil. `M.stats(mem)` returns `{facts, pending, entities, entries, decisions, bytes}`.
  `M.explain(fact)` returns readable lines naming the cause, witnesses and
  delivery channels.
- `M.recordDecision(mem, decision) -> id | nil, err`: validates and appends a
  causal decision. `decision = {kind?="decision", at, decider, action, target?, effect?, causes, tone?}`.
  Memory assigns `id = "d1"`, `"d2"`, ... (a separate namespace from numeric
  fact ids) and callers must not pass `id`. `at` is an integer in `[0, 1e9]`;
  `decider` is a person or family entity; `action` is 1..64 printable bytes;
  `target` is an optional entity; `effect` is optional 1..64 printable bytes;
  `causes` is an array of 1..4 unique ids of retained facts (numbers) or
  earlier retained decisions (`"d<n>"`); `tone` is optional `info`,
  `positive`, `negative` or `rumour`. Unknown fields, duplicate/unknown
  causes, self or future decision causes and invalid values are refused
  without changing memory. Recording the 17th decision evicts the oldest.
- `M.recentDecisions(mem, entity?, limit?) -> {decision,...}`: newest first.
  With an entity, keeps decisions whose `decider` or `target` is that entity.
  A numeric second argument is treated as the limit. `M.getDecision(mem, id)`
  returns a retained decision or nil. A stored decision is
  `{kind="decision", id, at, decider, action, target?, effect?, causes, tone?}`,
  directly accepted by `Causality.fromMemory`.
- `M.propagate(fact, witnesses) -> {delivery,...} | nil, err`: pure primitive
  used by `settle`; the input fact and witnesses are never modified.
- `M.valid(mem) -> true | false, err`; `M.pack(mem) -> string | nil, err`;
  `M.unpack(text) -> mem | nil, err`. Packing is canonical and rejects any
  invalid state. Unpacking refuses malformed text, duplicate or dangling
  references, causal cycles, non-finite numbers, oversized strings and
  non-data values (functions, threads, userdata or metatables).
  The packed form is `M1|seed|tick|serial|rings|queue|facts` and is
  byte-identical to the previous format while `decisions` is empty. Only
  when decisions exist is an eighth field `D<record>;<record>...` appended,
  with each record `id~at~decider~action~target~effect~causes~tone`.
  Decision action/effect bytes are percent-encoded when needed, so commas,
  accents and delimiters in front names round-trip exactly. Old seven-field
  strings unpack with no `decisions` field and repack to the same bytes.
  A cause may name an earlier decision or fact that has since left its ring:
  at recording time the parent must be retained, and `M.valid` accepts an
  earlier id in range (`d<parent>` with parent < child id, or fact id <=
  `mem.serial`) so eviction never invalidates retained causal history.

### Catalogue and propagation rules

Built-in types (`name`, `code`, `valence`, `gravity`, allowed witness
channels, targets):

| Type | Code | Valence | Gravity | Channels | Targets |
|---|---|---:|---:|---|---|
| `favor` | `F` | +2 | 1 | kin, family | person |
| `grievance` | `G` | -1 | 1 | kin, family | person, family |
| `defended` | `D` | +1 | 2 | family, district (+ place) | place |
| `betrayal` | `B` | -2 | 3 | kin, family, district | person |
| `humiliation` | `H` | -1 | 2 | family, district | person |
| `interrogation` | `Q` | -1 | 1 | kin, family | person |
| `recruitment` | `R` | +1 | 1 | family, district | person |
| `loss` | `L` | -2 | 3 | kin, family, district | person |

`grievance` keeps its code `G` and its channels. For a collective gang
grievance, `actor` is the offender (`f<C.player>`, the player family) and
`target` is the keeper of the grievance, either a person or a family. A
direct family target receives the fact through the `target` channel without
any witness; `betrayal` and `loss` remain person-only. The family form packs
and unpacks exactly like the person form (the target entity key is stored in
the same fact field).

`recruitment` targets a person, `interrogation` targets a person with an
optional place, and `favor` targets a person with an optional place. None of
these emissions invents witnesses: the direct target receives the confirmed
fact, while the witness channels remain available for future witnesses.

`M.defineType({name, code, valence, gravity, channels, place?, targets?})`
extends the catalogue at load time. Names are unique, codes are unique and
at most three uppercase alphanumerics. The packed form stores the code, so a
save using a custom type requires the same definition before unpacking.

`M.propagate` always delivers to `target`, then to `place` when the type has
`place=true` and the fact names a different place. Witnesses are visited in
their explicit list order and channels in `family`, `district`, `kin` order.
Recipients are unique, so a witness cannot duplicate the target or another
witness's recipient. The list stops at `M.limits.deliveries` (12).

For each witness, `effective = min(5, loyalty + gravity - 1)`. A channel is
carried when the type allows it, the witness has a recipient for it, and
`effective` reaches the temperament threshold:

| Temperament | family | district | kin |
|---|---:|---:|---:|
| `Cautious` | 4 | 5 | 1 |
| `Hotheaded` | 1 | 0 | 1 |
| `Resourceful` | 2 | 3 | 2 |
| `Loyal` | 1 | 4 | 0 |
| `Bold` | 1 | 1 | 1 |
| `Neutral` | 3 | 5 | 1 |

There is no randomness and no dependence on `pairs` iteration order.
`M.limits`: `ring=6`, `queue=32`, `facts=64`, `entities=128`, `witnesses=6`,
`kin=4`, `deliveries=12`, `note=24`, `id=24`, `bytes=49152`, `decisions=16`,
`decisionCauses=4`, `decisionText=64`. The packed
string is at most 49,152 bytes; the oldest settled facts fade first when the
byte budget is reached, and the oldest decisions fade if their own suffix
would exceed the budget. Pending facts keep their place until settled.
The contract test loads `lib/inperpetuity_memory.luau` directly,
`tests/memory.luau` exercises the headless rules from `src/memory.luau`, and
`tests/memory-campaign.luau` covers campaign creation, tick settling,
old-save migration, save/restore and corrupt-memory refusal.
`tests/memory-decisions.luau` covers the decision ring, validation, causal
parents, eviction and pack/unpack compatibility.

### First memory-driven decision: daily attacker weights

`F.daily` adds a bounded integer bonus to each rival family's attacker weight
from the facts retained in that family's memory ring:

`weight(family) = 1 + max(0, -F.relation(w, family, C.player)) + memoryBias(w, C, family)`

`memoryBias` is `min(6, 2 * count)`. The live `w.memory` must be a valid
Memory state (`M.valid` succeeds), and only facts in
`M.recent(w.memory, M.family(family))` count. Two kinds qualify:

- `defended`: actor is `M.family(C.player)`, target is a known front `l<id>`
  with `1 <= id <= #F.catalog`, and the family ring received it through a
  `family` delivery from a witness whose `family` is that same family.
- `grievance`: actor is `M.family(C.player)`, target is exactly
  `M.family(family)`, and the family ring received it through a direct
  `target` delivery (`via=""`). Its `place` names the taken front when known.

Betrayals, facts delivered only to another family, another district, another
actor, pending facts, evicted facts and packed/corrupt memories contribute
zero. `M.recent` returns newest first, so the newest qualifying fact of
either kind supplies the explanation and the `fact` id, even when defended
rumours and grievances are mixed. The cap means at most three facts count.

When the chosen attacker has a positive bonus, the existing `"War"` event
keeps its `who`, `text` and `signal` fields and its existing sentences, then
appends a readable sentence chosen by the newest qualifying fact: for a
`defended` rumour `They remember you defending <front name>.`; for a direct
grievance `They remember you taking <front name>.` (or
`They remember what you did.` if the grievance has no known place). Front
names come from `F.catalog[targetId][1]`, never a raw entity id. The same
event carries the optional structured fields `cause="memory"`,
`reason=<that sentence>` and `fact=<newest qualifying fact id>`. Without a
positive bonus those fields are absent and no decision is recorded. `F.daily`
never calls `F.pick` for memory; the RNG sequence is identical with or
without memory.

When `w.memory` is a table and the chosen attacker has a positive bonus,
`F.daily` also calls `M.recordDecision(w.memory, ...)` with:
`at=math.floor(w.t)`, `decider=M.family(attacker)`, `action="attacked your front "..F.catalog[target][1]`,
`target=M.place(target)`, `effect="Attacking "..F.catalog[target][1].."."`,
`causes={info.fact}` (the newest relevant defended fact) and
`tone="negative"`. The event then carries `decision=<new decision id>`.
If recording is refused (invalid date, corrupt state, byte budget, missing
API), the attack and the existing `who/text/signal/cause/reason/fact` fields
still happen, and `decision` is absent. Without memory bias `w.memory` is
never modified.
`S.update` still copies only `who`, `text` and `signal` into the campaign
feed, so existing consumers are unaffected; the structured fields remain on
the event tables returned by `F.daily`/`F.accrue`.

### Grievance emission on a taken front

`F.attackGang(w, C, id, call)` in `frontsui.luau` emits one `grievance` fact
after a successful takeover (and only then; failed attacks emit nothing).
With `owner` the robbed rival family and `id` the taken front:
`type="grievance"`, `at=math.floor(w.t)`, `actor=M.family(C.player)`,
`target=M.family(owner)`, `place=M.place(id)`, `note="Lost the front"`,
`value=-1`, no witnesses. The owner family receives it directly through the
`target` channel. The emit is wrapped so a missing, corrupt or full memory
never blocks the takeover; the third return of `F.attackGang` is the emitted
fact id (or nil when nothing was emitted), and the confirm path of
`F.input` returns `{action="Attack", id, ok, fact}` while the existing
`Defend` outcome is unchanged. The packaged fronts interface requires
`inperpetuity_memory`; the source falls back to `require("./memory")`.

### Recruitment, interrogation and favor emissions

Three campaign actions emit a fact after their existing success path. Every
emission goes through a guarded helper (`pcall`, `w.memory` must be a table,
`M.emit` must exist); a missing, corrupt, full or out-of-range memory never
blocks the action, adds no RNG draw and leaves the existing return values
unchanged. No handle enters a fact.

- **Recruitment** — `S.hired(p)` in `connections.luau`, called by `crew.luau`
  `M.hire` only after a successful hire (not `M.offer` previews and not
  `M.release`): `{type="recruitment", at=math.floor(w.t), actor=M.family(C.player), target=M.person(p.uid), value=1, note="Joined your crew"}`.
  No place and no witnesses. The target person receives the confirmed fact;
  a recruit from a rival family does not deliver anything directly to the old
  family ring. The people bundle carries `MemoryBook` and declares `memory`.
- **Interrogation** — `S.question(w, person, id, role, topic, score, r)` in
  `sim.luau`, on the three success returns only: the `tip` branch (raid site),
  the `name` branches (boss or vacancy site) and the `memorial` branch (no
  base site, so `place` is omitted). The local `disclose(site, tip, key)`
  helper emits once and returns the original triple unchanged:
  `{type="interrogation", at=math.floor(w.t), actor=M.family(C.player), target=M.person(person.uid), place=M.place(site) if known, value=-1, note="Gave up a lead"}`.
  Refusals (`told`, `repeatAsk`, `wait`, `unknown`, `noVacancy`, `vacant`,
  `noLead`, `fear`, `odds==0` or a failed roll, and the `"boss"`/topic
  refusal keys) emit nothing.
- **Favor** — `S.spare(w, uid)` in `sim.luau`, only when `S.canSpare` is true
  and the existing mercy/truce path succeeds:
  `{type="favor", at=math.floor(w.t), actor=M.family(C.player), target=M.person(uid), place=M.place(j.site) if the site is valid, value=2, note="Spared your life"}`.
  A failed `S.spare` emits nothing. Other favor acts are not emitted yet.

`recruitment`, `interrogation` and `favor` facts are ordinary Memory facts:
they are queued by `emit`, applied by the next `M.settle`, validated by
`M.valid`, and preserved by `M.pack`/`M.unpack` and `Mail.storage`/`Mail.restore`.
The `Causality.fromMemory`/`Causality.fact` presenter already renders them.

### Manual test pricing mode

The manual-test switch lives on the same `F` table extended by `frontsui`:

- `F.testScale = 1000` and `F.testMode = false` by default in the headless
  library. `F.setTestMode(enabled)` sets `F.testMode = (enabled == true)` and
  returns the real boolean state; `F.testModeActive()` returns it read-only.
- `F.frontPrice(id)`, `F.homePrice(id)`, `F.garagePrice(id)` return the
  effective purchase price: outside test mode the catalogue price unchanged;
  in test mode `math.max(1, math.floor(original / F.testScale))`.
- `F.frontSaleValue(id)`, `F.homeSaleValue(id)`, `F.garageSaleValue(id)`
  return `math.floor(effectivePurchasePrice * F.sellShare)` (share 0.5).
  Buying in test mode and reselling therefore never returns more than half
  the price actually paid; a price of 1 resells for 0.

`F.buy`, `F.buyHome` and `F.buyGarage` debit exactly the effective purchase
price and their receipts show it. `F.sell`, `F.sellHome` and `F.sellGarage`
credit exactly the effective sale value and show it. `F.rows` filters and
sorts homes, garages and fronts by effective prices. The Fronts/Homes/Garages
menu rows, purchase-price rows, resale rows, sell-action lines, confirmation
prompts, the owned-front sell line, the HUD cards (`F.card`), the pause-map
pin labels (`F.homePinLabel`, `F.garagePinLabel`) all show effective prices,
so the old catalogue price is never displayed in test mode. Rent, upkeep,
guard/security/attack costs, dirty receipts, trade income and gang economy
keep their original catalogue values.

`source/src/config.luau` now ships `testMode = true` as the temporary build
setting for manual testing. The library does not read the config: the runtime
is expected to call `Fronts.setTestMode(cfg.testMode ~= false)` at launch and
the Tests tab may call `Fronts.setTestMode(not Fronts.testModeActive())`.
Headless suites and the golden scenario never call `setTestMode`, so they
keep normal prices and identical fingerprints.

## Options and display

`inperpetuity_options.luau` exports `{features, options}` and has no runtime
dependency. `inperpetuity_ui.luau` exports `Display` (`useGroups`, `order`,
`tabCount`, `noticeCount`, `draw`, `bases`). The people facade re-exports both.
`Display.order` is `{1,4,6,5,3,9,11,8,7,10}`: Contracts, Map, News, People,
Crew, Living, Bases, Fronts, Options, Tests. `Display.tabCount` is 10 and the
navigation bar draws ten icons and labels between its shoulder hints.

## Bases presenter

`src/basesview.luau` is the pure Bases presenter. The packager embeds it inside
the existing `inperpetuity_ui.luau` library, before `Display`, and attaches it
as `Display.bases`; it adds no library artifact and no runtime dependency.
It reads no global `vise`, calls no native function, draws no random number and
never mutates `w`, `S`, `C` or `Fronts`. It only reads the public crew helpers
on the `S.crew` table it receives and the pure `Fronts.baseCap`; dirty stock is
read directly from `w.fronts.stock[i]` so `Fronts.ensure` is never triggered.

`Display.bases.project(w, S, C, Fronts, opts)` returns
`{summary = ..., rows = {...}, count = #rows}`. `opts` is optional and never
modified: `opts.outlook` is the trait-to-text table for manager outlooks
(the runtime passes `Team.management`) and `opts.distance(i)` supplies the
displayed distance string. `Display.bases.status` and `Display.bases.base`
remain available as single-site helpers.

Rows cover only the player's perimeter: owned bases, secured sites waiting for
staff (`owner == "Vacant"` with `vacantUntil`), teams en route and takeovers in
progress. Rival sites that are merely known stay on Map/Operations. Rows are
sorted by priority, then current rate descending, then name and id.

Each row exposes `id`, `name`, `storefront`, `distance`, `status`, `statusKey`,
`priority`, `tone`, `owned`, `secured`, `enRoute`, `home`, `protected`,
`baseRate`, `rate`, `incomeBonus`, `defense`, `stock`, `stockCap`, `manager`,
`posted`, `enRouteStaff`, `etaSeconds`, `etaMinutes`, `vacancy`, `homeBlock`,
`homeWait` and `actions`.

- `statusKey` is one of `under_raid`, `raid_due`, `objectives`,
  `claim_pending`, `staff_needed`, `staff_en_route`, `vacant`, `home` or
  `operating`; `status` is the display label and `tone` is a palette key
  (`red`, `gold`, `lilac`, `blue` or `mint`).
- `enRoute` is a boolean (a team is travelling to the site). The travelling
  team is the always-present array `enRouteStaff`, each entry
  `{uid, name, trait, trust, wage, first, futureRole}`; it is empty outside
  `staff_en_route`. `etaSeconds` and `etaMinutes` are set only while en route.
  This splits the two meanings the original prose gave to `enRoute`.
- `manager` is `{role, name, trait, outlook, trust, trustMax, trustProgress,
  trustNext, wage, income, defense}` with `role` `Manager`, `Foreman`, `Vacant`
  or `None`. A recruited Manager earns `budget.wage` per cycle and can build
  Trust; a local Foreman has `wage = 0`, no Trust gauge and contributes defense
  only. `posted` lists named recruits posted at an owned site as `{uid, name,
  trait, wage, income = 0, defense = 0}`: they are paid but give no income or
  defense bonus today.
- `vacancy` is `{need, each, total, available, funds}` only for
  `staff_needed`: required headcount, fee per person, total fee, recruits
  available in reserve and crew reserves money. `homeBlock` is the reason Home
  cannot move (or `nil`) for an owned site; `homeWait` is the remaining Home
  cooldown string.
- `actions` is an ordered array of `{id, label}`: `gps` ("GPS site") and
  `history` ("Site history") always; `manage` ("Assign Crew") for owned sites;
  `home` ("Move Home here" or "Set as Home") for an owned, non-Home site whose
  `homeBlock` is nil; `send_staff` ("Send staff") only for `staff_needed`.
  Nothing else is offered, in particular no assignment, Home or staff action
  on a site whose team is en route.

`summary` exposes `held`, `secured`, `enRoute`, `total`, `gross`, `wages`,
`net`, `fees`, `next`, `reserveCount`, `wage`, `signing` and `funds`.
`held` counts owned rows, `secured` counts `staff_needed`, `enRoute` counts
`staff_en_route`, `total` is `#rows`. The money and payroll values come from
`S.crew.budget(w)`; `reserveCount` is a head count of idle recruits and `funds`
is the crew reserves money.

The runtime keeps its view state in the ephemeral `ui.bases` table (selected
site id, action index, the action id and row id that opened the menu, last
message); it is never part of `w` or a save and is cleared on tab changes,
session resets, the blind-HUD fallback, fatal errors, GPS success and menu
closure. The selected site is kept by id when the projected order changes; if
it leaves the perimeter the selection falls back to a valid row and its stale
message is cleared. An open action menu is bound to both its row id and action
id: when the row disappears or its offered action disappears, the menu closes
instead of clamping to a different action or target. The Bases actions
delegate to existing systems: `rt.gpsSite` for GPS (consumed by the same map
route request, with the same `map.siteGPS` validation and `GPS requested`
toast; a refusal keeps Bases open and shows the map error), Map tab 4 with
`ui.timeline` for Site history, `Team.forSite` for Assign Crew (Back follows
Map navigation to the same operation's actions), `S.crew.home` followed by
`save()` for Home, and `orders.staffQuote` through `ui.raidOrder` for Send
staff. A Home save failure rolls back `w.hq`, `w.homeMoveAt`, `w.seq` and the
feed and News announcements made by `S.crew.home`, then reports the error; a
successful retry moves and saves normally. A failed staff save keeps the order
open with the locked-funds message and `S.crew.deploy` restores the funds,
roster and site; cancelling returns to Bases. `tests/bases-tab-mock.luau`
exercises the runtime with a fake VISE host and real bundled-font metrics at
1280x720 and 1440x900: order and controller input, ephemeral state, every
action and failure path, all nine statuses, long generated names, twelve
posted recruits with bounded overflow, five-digit banner amounts and the
38-row scrolling window with its rail. The Bases core suites cover the
presenter and the crew quota.

The renderer sizes text with the real bundled fonts. The operational banner
uses the shared payroll from `S.crew.budget(w)` (gross, wages, net, fees,
reserve headcount and Crew reserves), not territorial totals. Posted staff
names shrink or wrap onto a second line; only the rows that fit above the
message line and footer are drawn, and the heading states
`Showing X of N. See Crew > Roster.` when some are hidden. The Home line shows
the actual block reason before the generic move delay, and the list rail is
drawn with the visible row count so it appears whenever more than six rows
exist.

`S.crew.used(w)` is the public crew-place count: reserves, recruited managers,
posted staff and teams still travelling. `crew.candidate`, `Team`'s roster
counter and its Recruit offer guard all use that same count, so a full crew
shows `12 / 12` even with a team en route and `Crew -> Recruit` lists no offer
that `M.offer`/`M.hire` would refuse. `S.crew.budget(w)` continues to charge
travelling teams only on arrival; the quota count does not change payroll.

## Guardrails

- `build.cjs` reads `contracts.cjs`, refuses any module over the byte limit and
  verifies that every contracted artifact was emitted.
- `tests/contracts.luau` loads the packaged libraries directly, checks the
  export surfaces and proves that the simulation library is free of interface
  methods and that the interface extends it through public fields.
- `tests/golden.luau` replays thirty in-game days from a fixed seed, checks
  single ownership, front-wealth accounting and the absence of handles in `w`,
  compares the final/checkpoint/saved states with stored references and
  verifies save/restore and mid-run resume.
- Run the headless suites after `node source/build.cjs --release`:
  `luau source/tests/memory.luau`, `luau source/tests/memory-campaign.luau`,
  `luau source/tests/memory-decisions.luau`, `luau source/tests/memory-decision.luau`,
  `luau source/tests/memory-grievance.luau`, `luau source/tests/memory-events.luau`,
  `luau source/tests/test-mode-prices.luau`, `luau source/tests/contracts.luau`,
  `luau source/tests/golden.luau`,
  `luau source/tests/causality.luau`, `luau source/tests/Run.luau`,
  `luau source/tests/fronts.luau`, `luau source/tests/bases-tab-mock.luau`,
  `luau source/tests/basesview.luau`, `luau source/tests/basesquota.luau`.
