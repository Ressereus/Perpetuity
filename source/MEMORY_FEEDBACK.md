# Memory feedback: causal consequences the player can read

This is the design note for Chantier 1's player-facing causal feedback layer.
The pure presenter in [src/causality.luau](src/causality.luau) takes normalized
facts, reports and decisions and returns bounded English lines and stays
independent of `Memory`; the runtime wiring and its ephemeral seen maps are
described in section 8.

The player must be able to answer three questions after every consequence:
what happened, who made it happen or carried it, and why the next decision
changed. A hidden memory entry is not feedback. A vague article is not feedback
either. Every line produced here names the cause, the people and the outcome,
and says plainly when the information is only a rumour.

## 1. Audit: what already carries feedback or memory

### Immediate toasts

- `source/src/runtime.luau:90-96` defines `notify(title,body,seconds,shortcut,pay,offer,signal)`.
  It appends to the slot-local `rt.notices` queue, never to `w`. A card carries
  `title`, `body`, `signal`, optional `shortcut`/`pay`/`offer`/`event` and a
  lifetime of `(seconds or 6)+3`.
- `source/src/runtime.luau:3669-3695` bridges new `w.feed` entries to
  `notify`. Every new feed entry becomes a toast unless alerts are off (only
  `Ledger` bypasses that gate). War and planned-raid entries get special
  bodies and longer lifetimes. This is why a propagation must not casually use
  `S.say`: it would toast every rumour.
- `source/src/runtime.luau:2720` exposes `rt.notices` to the view; `431-439`
  of `source/src/display.luau` draws them through `Notices.draw`.
  `Display.noticeCount=4` (`source/src/display.luau:51`) caps the stack at four
  cards. `source/src/frontsui.luau:1628-1650` ages and slides that stack.
- `source/src/notices.luau:217-256` is the card renderer. Title is 20 px bold;
  body is 18 px and is drawn with a two-line limit (`248`). The card width is
  clamped between 239 and 372 px when a motif icon is present, 456 px otherwise
  (`228-230`). A toast is therefore roughly 30 title characters and two lines
  of about 44 body characters. A separate reason is not rendered today.
- `source/src/notices.luau:42-85` already has burst aggregation by category:
  deaths, promotions, betrayals and grudges reuse an active card from the last
  six seconds and become `2 deaths`, `3 promotions`, and so on. `13-31` posts
  `Betrayal` and `Revenge` toasts by diffing `w.links` flags (`crossed`,
  `blames`, `lossAt`); `129-169` selects the strongest new cue and plays it.
  Existing sound priorities are contract 7, betrayal 6, revenge 5, death 4,
  promotion 3, event 2 (`4-5`).
- Existing card accents (`source/src/notices.luau:177-178`): promotion mint
  `{.42,.9,.73}`, death blue-grey `{.79,.81,.92}`, betrayal amber
  `{1,.69,.35}`, revenge red `{1,.46,.46}`, event blue `{.48,.75,1}`, contract
  gold `{1,.82,.48}`. Hand-drawn symbols live in `179-215`. There is no
  dedicated rumour glyph or colour yet.

### Feed, newspaper and local coverage

- `source/src/sim.luau:61-69` is the topic table used by news and toasts.
  `70-72` filters private lines; `97-101` files a report at the front of
  `w.news` and caps it at 100 entries. `102-137` `S.news` freezes the event
  and calls `city.report` for public topics. `138-143` `S.say` additionally
  pushes `{who,text,time,signal}` into `w.feed` (cap 22) and increments `w.seq`.
- `source/src/sim.luau:74-96` `S.stories` builds the newspaper edition;
  `32-37` `S.relation` is only a pair score (default -25) with no attached
  reason. `1260` reads it when choosing raid targets; `1278` files a dispute
  line. `1961-1962` forwards front events to `S.say`.
- `source/src/runtime.luau:3128-3154` builds the News tab view: `headline`,
  `copy or text`, `context`, `place`, `topic`, and a `War` signal for battle
  topics. `source/src/display.luau:756-802` renders it: headlines wrap to three
  lines at 42 px (`781`), body copy gets the remaining height (`788-793`), and
  the muted `context` gets the reserved space at 28 px line steps (`794`).
  `signalColor` is at `10`; family colours are at `17-19`.
- `source/src/chronicle.luau:354-520` `N.report` turns a filed event into
  frozen editorial copy: `headline`, `copy`, `context`. `294-318` `N.edition`
  picks the printable edition, using `routine`/`personal`/`importance` and
  `sameIncident` (`283-293`). `321-335` `N.related` links earlier coverage
  only by the same actor or the same place; it has no causal-parent lookup.
  `259-265` `N.age` formats the display age. `524-549` `N.remark` adds a
  personal aside to a broker letter.
- `source/src/localnews.luau:47-56` publishes read-only local stories through
  `S.fileReport` with `localReport=true`, `headline`, `text`, `context`.
  `116-124` turns sightings into field notes; `125-129` rewrites only the
  closing `context` as an update. This is ambient coverage, not a memory.

### Journal, personal histories and reasons in menus

- `source/src/history.luau` is the encounter journal, not a memory of acts.
  `200-251` `Journal:record` packs one row per person (10,000 maximum,
  128-row blocks, 94 bytes per row); `432-441` `Journal:detail` keeps at most
  96 rich reports; `380-389` `lookup`; `406-430` `page`.
- `source/src/people.luau:5-8` calls `Connections` and exposes it as
  `P.memory`; this is the existing personal-history facade, not the new
  `Memory` library. `126-130` `react` only samples live ped reactions
  (`source/src/reactions.luau:66-70` computes a questioning baseline from
  `grudge`/tier; `72+` samples the live reaction). `163-179` `record` writes
  the journal and files Death/Injury news; `392-431` `observe` updates the
  journal, resentment, insults and reactions; `418` calls `react`, `430`
  calls `record`.
- `source/src/connections.luau:15-23` `S.displayName` inserts a nickname.
  `26-72` defines nickname banks and the matching `reason` sentence;
  `73-98` `earn` picks a nickname from the actual history; `158-191`
  `touch`/`note` stores `first`, `turn`, `latest` and a weight, not typed
  facts; `209-238` `S.rivalRead` returns a tag/cue/pressure read;
  `276-309` `M.view` returns the record shown in menus, including `earned`
  (the nickname reason); `361-383` `S.context` writes a rival or loss reason;
  `249-252` `S.grievanceAt`; `327-334` `M.offend`; `384-389` `M.hurt`;
  `524-542` `M.peace`; `562-575` `S.warning` consumes `owes` for a raid tip.
  `source/src/crew.luau:52` refuses a recruit while `S.hostile` holds a
  grudge; `source/src/fronts.luau:530` weights attack targets by relation.
- `source/src/runtime.luau:2940` attaches `people.memory.view` to a Person
  card; `3101` does the same for a family officer. `source/src/display.luau:897-925`
  draws the notes: first meeting, former gang, turning point, read tag/cue,
  trait, relationship and nickname reason. `source/src/familyview.luau:179-214`
  draws the grudge meter, history and latest story for an officer.
- `source/src/siteview.luau:201-274` `M.card` builds only the ownership and
  guard HUD; `276-321` draws it. It has no reason text and is not a good place
  for memory feedback.

### The existing "front defended" message

`source/src/frontsui.luau:601-616` `F.defend` is the only current front-defence
feedback: on success it returns
`"Defended <name> (<defense> vs <strength>). Recovered $<amount> of the stolen dirty cash."`
and clears the attack; on failure it returns the failed comparison and marks
the attempt. `722-734` puts the result in `a.msg`, drawn inline in mint/amber
at `1245-1255`, `1295-1297`, `1346-1348`, `1393-1395`, `1411-1413`, `1445-1447`
and `1522-1524`, and on success also calls `S.say(w,"Fronts",msg)`. The pure
simulation emits text events in `source/src/fronts.luau:482-484` from
`F.daily` (`488-565`, including the gang repelling a rival at `561`) and
`F.payNoon` (`568-609`, including seizure at `606`). `F.attackGang` (`617-634`)
changes relation with `F.adjustRelation(...,-15)` without stating a reason.

The interface is therefore the right place to notice witnesses and emit a
`defended` fact: the simulation has no actors or positions. The existing
numeric result must stay; the causal line can sit beside it.

## 2. Feedback principles

1. **Explain the why in the same card.** A direct fact says what happened and
   why it matters. A report names its source. A decision names its motive.
2. **Never launder a rumour into a fact.** Confirmed witness accounts are
   attributed (`heard from Élodie`, `According to Élodie`). Unconfirmed ones
   are always labelled (`Rumor from ...`, `unconfirmed rumor`) and use the
   `rumour` tone. `confirmed` defaults to false on a report.
3. **Keep the actor, the witness and the holder distinct.** The actor did it,
   the witness saw or carries it, the holder now knows it. Do not collapse
   them into "people are saying".
4. **A decision is real even when its motive is not.** The decision line is
   confirmed, but its reason quotes the rumour as a rumour and sets
   `basedOnRumour=true`.
5. **Be concise per channel.** Toast copy must fit two lines; news and
   chronicle copy can carry the full chain. One presenter, bounded per channel.
6. **Do not spam.** Bursts of the same fact collapse to one line with a count
   and every parent id. Propagations go to the news/feed, not to a toast per
   hop. Only facts or decisions that concern the player should interrupt.
7. **Admit missing information.** A missing name becomes `Someone`/`someone`,
   a missing place is omitted or becomes `a local front`, an unknown motive
   becomes `Because the reason was not recorded.`, and an unknown fact
   reference falls back to the claim or to a plain "details are unclear".
8. **Stay deterministic, pure and handle-free.** No `vise`, no native call, no
   entity handle, no clock, no RNG, no mutation of inputs. The same record and
   context always produce the same lines. All copy is English and uses the
   same US spelling as the existing UI (`favor`, `rumor`, `defense`); the tone
   enum keeps the requested spelling `rumour`.

## 3. Normalized input schema

The presenter works on three record kinds and one chain wrapper. Entity
references may be literal display strings, `{id=...,name=...}` tables, or ids
resolved through `ctx.names`. Memory-core ids (`p<uid>`, `f<family>`,
`l<place>`, `d<district>`) are resolved through `ctx.names`; an unresolved
memory entity id is never printed.

The real `Memory` shapes are accepted directly since the second slice:

```lua
-- Applied fact returned by Memory.get / Memory.recent and carried in settle reports:
{id, type, at, actor?, target, place?, district?, value, note?, cause?,
 settled, witnesses={{person="p42",trait="Loyal",loyalty=3,
                       family="fKolt",district="dVice City",kin={...}}},
 deliveries={{to="p42",via="",channel="target"}}}

-- One Memory.settle(mem,tick) report entry (one per delivery):
{fact=<source id>, type, at, actor?, target, place?, district?, value,
 note?, cause?, settled, to, via, channel, trait?, loyalty?,
 confirmed, rumor}
```

`Memory.settle` returns `applied, report`; `report` is an ordered list of
deliveries. `to` is the recipient (`p...`, `f...`, `l...` or `d...`), `via`
is empty for the confirmed `target`/`place` channels and names the witness
person for `family`/`district`/`kin`, and `confirmed` is true only for
`target`/`place` (`rumor` is then false). `cause` is the source fact's causal
parent id. `C.present(report,ctx)`, `C.report(entry,ctx)` and `C.select`
normalize these entries internally with `C.fromReport`; callers do not need
to pre-convert them.

### Fact

```lua
{
    id = "f1",                 -- stable string/number; used as a parent id
    kind = "defended",         -- canonical kind (or type=)
    actor = "p1",              -- who acted / initiated / is blamed (optional)
    target = "l12",            -- counterpart; for real defended, the defended place
    victim = "p3",             -- only for loss: the person who died (optional)
    place = "l1",              -- place reference (optional)
    witnesses = {{person="p42",trait="Loyal",loyalty=3}}, -- Memory tables, refs, count or nil
    cause = 1,                 -- optional parent id(s) of this fact
    -- note, value, district, at are carried by the adapter but not rendered
}
```

Canonical kinds match memory-core: `favor`, `grievance`, `defended`,
`betrayal`, `humiliation`, `interrogation`, `recruitment`, `loss`. Accepted
aliases: `front_defended` -> `defended`, `questioning` -> `interrogation`,
`grudge` -> `grievance`. `type` is accepted in place of `kind`.

Roles are consistent across kinds: `actor` is the doer (for `loss`, the party
held responsible), `target` is the counterpart. For `grievance`, `target` is
the one who holds the grievance and `actor` is who offended them. For `favor`,
`target` is the beneficiary who owes the favor. For `loss`, `target` is the
bereaved and `victim` is the person lost (Memory has no victim field, so a
real loss says `someone close`). For `defended`, the real Memory shape has
`target` = the defended place entity (`l...`) and `actor` = the defender; the
presenter detects a place target and says `You defended Vespucci Arcade.` /
`Vespucci Arcade held.` The older normalized shape (`target` = attacker,
`place` = front) is still supported and says `You defended Vespucci Arcade
against Kolt.` / `Kolt failed to take Vespucci Arcade.` Memory does not encode
more direction than `actor`/`target`; emission code must align the roles for
the other kinds with the grammar below.

### Report (propagation, rumour or witness account)

Two forms are accepted: the real `Memory.settle` delivery above (normalized by
`C.fromReport`), or this normalized record:

```lua
{
    kind = "report",           -- aliases: propagation, rumour, rumor, gossip
    id = "r1",
    fact = "f1",               -- fact id, or an inline fact table
    witness = "p2",            -- named source; aliases: via, source
    holder = "f1",             -- who now knows / repeats it; aliases: knownBy, to
    confirmed = true,          -- false or nil = unconfirmed rumour
    claim = "you took the money", -- used when fact is missing/unresolved
    cause = "r0",              -- optional causal parent id(s)
}
```

`confirmed=true` means a verified/confirmed account, normally from the named
witness. A named witness alone does not set it: omitting `confirmed` yields
the conservative rumour wording. `claim` is a lower-case clause used only as
a fallback when the referenced fact cannot be resolved. `C.fromReport(entry)`
maps a real delivery as follows: `fact` -> inline source fact with `id=entry.fact`
and `kind=entry.type`; `via` -> `witness` (empty becomes nil); `to` -> `holder`;
`channel`/`trait`/`loyalty` kept for inspection; `confirmed=entry.confirmed==true
and entry.rumor~=true`; `cause` -> `cause` on both the report and its inline
fact. Its stable id is `report:<fact>:<to>:<channel>`.

### Decision

```lua
{
    kind = "decision",         -- alias: choice
    id = "d1",
    decider = "f1",            -- alias: by; actor also accepted
    action = "raised its prices on you", -- past-tense verb phrase
    effect = "Its prices at the arcade are up 20%.", -- optional consequence
    causes = {"f2","r1"},      -- ids and/or inline fact/report tables
    tone = "negative",         -- optional: info, positive or negative
}
```

`action` is appended to the decider for the title and body. `effect` is an
optional second sentence. `causes` (aliases `because`, `motives`) may be a
single id/record or an array. Ids resolve through the chain, `ctx.records`, or
`ctx.causes`; `ctx.causes[id]` may also be a ready-made clause string. A
decision is confirmed; `tone="rumour"` is not accepted for it and falls back
to `info`. The motive may still be a rumour.

### Chain and context

```lua
chain = {kind="chain", steps={fact1, report1, fact2, decision1}}
-- or {kind="chain", facts={...}, reports={...}, decisions={...}}
-- or simply an array of records

context = {
    channel = "toast",         -- toast, menu, feed, news (default), chronicle
    names = {p1="You", p2="Élodie", f1="Kolt", l1="Vespucci Arcade"},
    place = "l1",              -- default place when a record has none
    date = "Day 12, 14:30",    -- opaque display label, echoed as line.date
    records = {fact1, report1}, -- records used to resolve cause/fact ids
    causes = {f1=fact1, old="a clause"}, -- fallback lookup for causes
}
```

The player label is supplied by the caller (`names.p1="You"` or a crew name).
The presenter only lower-cases the exact labels `You` and `Your ...` when they
appear mid-sentence. All other names are returned byte-for-byte, accents
included.

## 4. Output line schema and API

```lua
line = {
    id = "d1",                 -- record id, or "summary:<first-id>"
    kind = "decision",         -- fact kind, "report", "decision", "incident", "empty"
    title = "Kolt raised its prices on you",
    body = "Kolt raised its prices on you. Its prices at the arcade are up 20%.",
    reason = "Because Kolt took offense at you ...",
    tone = "negative",         -- info, positive, negative, rumour
    parents = {"f2","r1"},     -- ids that caused this line, for the chronicle
    confirmed = true,          -- false only for an unconfirmed report
    channel = "news",
    count = 1,                 -- number of facts represented (aggregation)
    key = "decision|f1|raised its prices on you",
    dedup = "decision|f1|raised its prices on you", -- stable dedup key, same as key
    date = "Day 12, 14:30",    -- only when ctx.date was given
    basedOnRumour = true,      -- only on a decision with an unconfirmed cause
}
```

Exports of `require("./causality")` (or the packaged library):

- `C.present(input, context) -> {line,...}` — accepts a single record, an
  array of records, or a chain; real `Memory.settle` report arrays and entries
  are accepted directly and normalized. Always returns at least one non-empty
  line. On a report list it returns one line per delivery (use `C.select` for
  a bounded toast/feed view).
- `C.line(record, context) -> line` — first line for one record.
- `C.fact(fact, context)`, `C.report(report, context)`,
  `C.decision(decision, context)` — single-record conveniences.
- `C.chain(chain, context) -> {line,...}` — same as `present` for a chain.
- `C.aggregate(facts, context) -> {line,...}` — same grouping as `present`
  for a list of facts.
- `C.fromMemory(entry)` — maps a real Memory fact (including witness tables
  `{person,trait,loyalty,family?,district?,kin?}`) to the normalized fact. It
  also accepts a real delivery entry (delegates to `fromReport`) and the
  normalized report/decision shapes used by this presenter. No memory module
  is imported; `M.explain(fact)` stays a memory-core concern.
- `C.fromReport(entry)` — maps one real `Memory.settle` delivery entry to the
  normalized report described above, embedding the source fact inline so the
  line can be rendered without `ctx.records` or a retained memory ring entry.
- `C.select(report, context, options) -> {line,...}` — pure anti-spam
  selection for one tick's report list (real or normalized), with
  `options = {max=2, channel?, seen?}`. See section 7 for the exact rules.
  Returns `{}` for an empty report; `opts.seen` is read-only.
- `C.toast(line) -> {title, body}` — notice-card copy for one selected line.
  Notice cards render only title and body, never the presenter reason, so a
  `rumour` line gets the explicit title `Unconfirmed rumor`; confirmed and
  direct lines keep their specific title. News, chronicles and menus keep the
  original presenter line.
- `C.memoryNames(data)` — pure entity-key -> display-name map for runtime
  feedback. `data = {player, groups, catalog, people?, rows?, crew?, links?,
  bases?, displaced?}`. Maps the player family to `You`, rival families to
  their group labels, `l<id>` to the catalogue name, `d<area>` to the area and
  `p<uid>` to actor/roster names. No native call and no iteration-order output.
- `C.defendFact(outcome, rows, opts)` — pure builder for the runtime
  `Defend` outcome. Returns a real `Memory.emit` `defended` event (or nil for
  a refused/non-Defend outcome) using `opts.M`, `opts.catalog`, `opts.groups`
  and the safe callbacks `exists`, `dead`, `pos`, `attitude`. Witness rules
  are in section 8.1.
- `C.newsArticle(fact, report, ctx, opts) -> article | nil` — pure builder for
  one persistent News/Chronicle article per built-in fact source (defended,
  grievance, favor, betrayal, humiliation, interrogation, recruitment, loss).
  `fact` is a real Memory fact (settled or pending) or a normalized record;
  `report` is the real settle list (optional: `fact.deliveries` is used when
  absent); `ctx` holds the name map; `opts = {time?, world?}`. A decision
  record dispatches to `C.decisionArticle`. The compact article fields and
  lifecycle are in section 8.2.
- `C.decisionArticle(decision, ctx, opts) -> article | nil` — pure builder for
  a remembered Memory decision (`kind="decision"`, id `d<n>`). `ctx` must carry
  the cause facts/decisions in `ctx.records` (or `ctx.causes`) so `C.decision`
  can render `Because …`; `opts = {time?, world?}`. Article fields are in
  section 8.3.
- `C.memoryNotes(facts, ctx, opts) -> {string,...}` — pure menu-note formatter
  for a list of real Memory facts (typically `M.recent(mem,entity,limit)`):
  newest fact id first, duplicates removed, at most `opts.limit` notes
  (default 3, clamped 1..3), each one the `C.fact(...).reason` rendered in
  `channel="menu"` (<=96 bytes). Unknown/non-fact records are skipped and
  missing names use the normal honest fallbacks. No native call and no handle.
- `C.testNames` — reserved test identities `p990001` `Élodie (test)`,
  `p990002` `François (test)`, `p990003` `Sam (test)` (reserved uid range
  990001..990099). `C.memoryNames` adds them only when a real name is absent,
  so real campaign people always win.
- `C.testActions` — ordered list of the Tests-tab actions:
  `favor`, `grievance`, `defended`, `betrayal`, `humiliation`,
  `interrogation`, `recruitment`, `loss`, `decision`, `pricemode`, `reset`
  with English labels and short descriptions.
- `C.testEvent(kind, opts)` — pure builder for one valid `Memory.emit` event
  of the eight fact kinds. `opts = {M, now?, player?, rivals?, catalog?,
  frontId?, realPeople?}`. Real people in `realPeople` are preferred for
  target roles; reserved test people are used only when none is valid. Values
  and notes: favor 2/`Spared your life`, grievance -1/`Lost the front`,
  defended 1/`Held the front` with two reserved witnesses (Loyal/3 and
  Hotheaded/2), betrayal -2/`Broke the truce`, humiliation -1/`Public
  humiliation`, interrogation -1/`Gave up a lead`, recruitment 1/`Joined your
  crew`, loss -2/`Lost someone close` (no actor/victim fields). Returns nil
  when Memory or a required entity is unavailable.
- `C.testDecision(opts, causeId)` — pure `M.recordDecision` payload:
  decider = first rival family, action `attacked your front <front>`, effect
  `Attacking <front>.`, target = front place, `causes={causeId}`,
  `tone="negative"`, clipped to `M.limits.decisionText`; `causeId` must be a
  positive integer.
- `C.testReset(M, opts)` — returns a fresh valid empty memory from
  `M.new({seed?,tick?})` without mutating the old one, or `nil, err`.
- `C.testLabAction(actionId, env)` — live Tests-tab runner with all game state
  and side effects injected through `env = {M, w, cfg, Fronts, rt, lab,
  player, rivals, catalog, rows, save?, log?, notify?, context?}`. `lab` is
  the ephemeral `ui.testlab` table; the function writes `lab.msg`, `lab.good`
  and `lab.confirmReset` and returns true when the action ran. Price mode
  needs only `Fronts.setTestMode` (not Memory); reset needs only `M.new` and
  can recover a missing or corrupt `w.memory`; fact/decision actions require a
  valid table memory and report Memory's refusal reason without throwing.
- Data: `C.version`, `C.factKinds`, `C.tones`, `C.limits`
  (`C.limits[channel] = {title,body,reason}` in UTF-8 bytes), `C.defaultChannel`.

Parent ids: a fact's `parents` are its optional `cause` ids; a report's parent
is its source `fact` id, followed by `cause` when the source fact has a causal
parent (so a real delivery of fact 2 caused by fact 1 has `parents={"2","1"}`);
a decision's parents are all its cause ids; an aggregate's parents are every
fact id it represents. Missing ids get deterministic
placeholders (`fact:1`, `report:1`, `decision:1`, `summary:<first-id>`,
`<report-id>:fact`, `<decision-id>:cause:<n>`).

### Channel budgets

| Channel | Title | Body | Reason | Intended surface |
|---|---:|---:|---:|---|
| `toast` | 32 | 88 | 64 | `rt.notices` card: title + two body lines |
| `menu` | 40 | 140 | 96 | People/Family note, front `a.msg`, menu reason |
| `feed` | 48 | 180 | 150 | `w.feed` / short activity row |
| `news` | 64 | 300 | 170 | `w.news` headline, copy, muted context |
| `chronicle` | 64 | 360 | 180 | frozen causal article / archive |

Budgets are UTF-8 bytes. ASCII counts as characters; accented letters count
as two bytes but the UI font gives them roughly one glyph width, so the byte
budget is conservative. Overlong text is clipped to the budget minus three
bytes, trailing spaces are dropped, and `...` is appended. Clipping never
splits a multi-byte UTF-8 sequence. Whitespace and control characters are
collapsed to single spaces first. Empty fields fall back to non-empty English
text. The budgets are deliberately conservative estimates from the existing
layout, not pixel measurements; verify them in-game once wired.

## 5. Message grammar

### Direct facts

`<Body>` is the event sentence plus a witness sentence. Witness sentence:
no witnesses -> `No witnesses.`; one named -> `Élodie saw it.`; two named ->
`Élodie and François saw it.`; more -> `Élodie, François and 1 other saw it.`;
unnamed count -> `2 witnesses.` / `1 witness.`.

| Kind | Direct title | Direct body | Reason | Tone |
|---|---|---|---|---|
| `favor` | Favor done | You did Élodie a favor at the docks. | Élodie will remember the favor. | positive |
| `grievance` | Grievance recorded | Kolt took offense at you over what happened at Vespucci Arcade. | Kolt will remember it. | negative |
| `defended` (real Memory: target is the place) | Front defended | You defended Vespucci Arcade. | Vespucci Arcade held. | positive |
| `defended` (normalized: target is the attacker) | Front defended | You defended Vespucci Arcade against Kolt. | Kolt failed to take Vespucci Arcade. | positive |
| `betrayal` | Betrayal recorded | You betrayed Élodie at the docks. | Élodie will remember the broken trust. | negative |
| `humiliation` | Humiliation recorded | You humiliated Kolt at Vespucci Arcade. | Kolt will remember the humiliation. | negative |
| `interrogation` | Interrogation recorded | You questioned M7 at the docks. | Answers were demanded from M7. | info |
| `recruitment` | Recruitment recorded | You recruited Élodie at the docks. | Élodie will remember who made the offer. | positive |
| `loss` | A loss to remember | Élodie lost François. | Élodie blames you. (no actor: Élodie will not forget.) | negative |

Optional place phrases are omitted when no place is known. A real Memory
`defended` fact uses its `target` place as the defended front; an optional
different `place` is appended as ` at <place>`. Without a resolved place it
says `a local front` and the reason is `The front held.` A normalized
`defended` fact without a target omits `against ...` and also uses `The front
held.`

### Propagation: confirmed versus rumour

`<clause>` is the lower-case fact clause, for example
`you defended Vespucci Arcade` (real Memory defended) or
`you defended Vespucci Arcade against Kolt` (normalized defended).

| `confirmed` | Witness | Holder | Title | Body | Reason | Tone |
|---|---|---|---|---|---|---|
| true | Élodie | Kolt | Witness account | Kolt heard from Élodie that `<clause>`. | Named source: Élodie. | info |
| true | Élodie | — | Witness account | According to Élodie, `<clause>`. | Named source: Élodie. | info |
| true | — | Kolt | Confirmed report | Kolt received confirmation that `<clause>`. | Confirmed, but no source was named. | info |
| true | — | Vespucci Arcade (place holder) | Confirmed report | Confirmed at Vespucci Arcade: `<clause>`. | Confirmed at Vespucci Arcade. | info |
| true | — | — | Confirmed report | It is confirmed that `<clause>`. | Confirmed, but no source was named. | info |
| false/nil | Élodie | Kolt | Rumor reaches Kolt | Rumor from Élodie reaches Kolt: `<clause>`. | Unconfirmed; attributed to Élodie. | rumour |
| false/nil | Élodie | — | Unconfirmed rumor | A rumor attributed to Élodie says `<clause>`. | Unconfirmed; attributed to Élodie. | rumour |
| false/nil | — | Kolt | Rumor reaches Kolt | An unconfirmed rumor reached Kolt: `<clause>`. | Unconfirmed; no source was named. | rumour |
| false/nil | — | — | Unconfirmed rumor | An unconfirmed rumor says `<clause>`. | Unconfirmed; no source was named. | rumour |

An unresolved fact reference uses the optional `claim` clause or
`something happened, but the details are unclear`. It still records the
referenced id as its parent and still uses the correct confirmed/rumour tone.
Real Memory confirmed `target`/`place` deliveries have no witness (`via=""`),
so they use the `Confirmed report` rows; `family`/`district`/`kin` deliveries
use the `rumour` rows with `via` as the named witness and `to` as the holder.
An unresolved `via`/`to` entity key is omitted and the honest fallback row is
used; a raw `p42`/`fKolt`/`l12`/`dVice City` is never printed.

### Decisions

- Title: `<decider> <action>` (for example `Kolt raised its prices on you`).
- Body: title as a sentence, followed by `effect` when present.
- Reason: `Because <cause clause> [and <cause clause> ...].`
  - fact cause: the lower-case fact clause (`you defended ...`, `you did
    Élodie a favor`, `Kolt took offense at you ...`);
  - confirmed report cause: `a witness account from Élodie says <clause>` or
    `a confirmed report says <clause>`;
  - unconfirmed report cause: `a rumor attributed to Élodie says <clause>` or
    `an unconfirmed rumor says <clause>`, and `basedOnRumour=true`;
  - unresolved cause: `of an earlier event`;
  - no causes: `Because the reason was not recorded.`
- Tone: explicit `info`/`positive`/`negative`, otherwise `info`. `confirmed`
  is always true. Two causes join with `and`; three or more use commas and a
  final `and`.

### Repeated facts

Consecutive facts with the same key collapse into one line. The key is
`kind|actor|target|place|victim` using raw reference ids, so names with accents
or spelling changes do not split a group. The summary keeps the first id as
`summary:<id>`, sets `count`, and lists every represented fact in `parents`.
Reports and decisions are never merged.

| Kind (example count) | Title | Body | Reason |
|---|---|---|---|
| favor (3) | 3 favors remembered | You did Élodie 3 favors at the docks. | Élodie will remember each one. |
| grievance (2) | 2 grievances recorded | Kolt logged 2 grievances against you over what happened at the arcade. | None of them has been settled. |
| defended (3) | 3 fronts defended | You defended the arcade 3 times against Kolt. | Kolt failed 3 times to take it. |
| defended, real Memory place target (3) | 3 defenses recorded | You defended Vespucci Arcade 3 times. | The front kept holding. |
| betrayal (2) | 2 betrayals recorded | You betrayed Élodie 2 times at the docks. | Élodie will not forget any of them. |
| humiliation (2) | 2 humiliations recorded | You humiliated Kolt 2 times at the arcade. | Kolt will remember every one. |
| interrogation (2) | 2 interrogations recorded | You questioned M7 2 times at the docks. | Answers were demanded from M7 more than once. |
| recruitment (2) | 2 recruitments recorded | You recruited Élodie 2 times at the docks. | Élodie will remember who made the offer. |
| loss (2) | 2 losses remembered | Élodie lost 2 people close to them. | Élodie will carry every loss. |
| unknown | N incidents recorded | There were N incidents involving ... | Details are limited. |

Only a consecutive burst collapses. A report or a different fact between two
same-key facts keeps them as separate lines. The count describes the facts
given to the presenter, not a lifetime total; the memory ring remains the
source of truth.

## 6. What the player sees, stage by stage

| Stage | Suggested channel | Why this surface | What must be visible |
|---|---|---|---|
| Fact happens | `toast` if the player is actor/target or it is a major public act; otherwise `news` | Immediate consequence should not wait for the paper | Actor, target, place, witness sentence, why it matters |
| Witness carries it | `news` / `feed` (not `toast` per hop) | Propagation is world activity; toasting every hop is spam | Confirmed attribution or explicit unconfirmed rumour, witness, holder |
| Gang draws a grievance | `news` / `chronicle` (toast only if it targets the player) | A change of standing is a consequence, not a hidden counter | Who now holds the grievance and over what |
| Decision changes | `toast` + `news` / `chronicle` | The player must connect the changed behaviour to its cause | Decider, changed action, effect, full motive chain, `basedOnRumour` if applicable |
| Player opens a person/family/front menu | `menu` | Durable explanation when the player asks why | Latest relevant reason as a short note |

Toasts use the existing motif vocabulary: `positive` -> `promotion` (mint),
`negative` -> `revenge` (red) or `betrayal` (amber) for a broken trust,
`info` -> `event` (blue). `rumour` has no dedicated motif yet; the proposal is
`event` plus an explicit `Rumour` badge or a new motif in `notices.luau`.
Do not reuse `signal` for tone: `War`/`Planned` drive expiry, badges and
special bodies in `runtime.luau:3684-3690` and `frontsui.luau:1633-1635`.

### Worked example: a defended front travels to a price decision

Input chain:

```lua
local names={p1="You",p2="Élodie",f1="Kolt",l1="Vespucci Arcade"}
local f1={id="f1",kind="defended",actor="p1",target="f1",place="l1",witnesses={"p2"}}
local f2={id="f2",kind="grievance",actor="p1",target="f1",place="l1"}
local r1={id="r1",kind="report",fact="f1",witness="p2",holder="f1",confirmed=true}
local d1={id="d1",kind="decision",decider="f1",
    action="raised its prices on you",
    effect="Its prices at the arcade are up 20%.",
    causes={"f2","r1"},tone="negative"}
local chain={kind="chain",facts={f1,f2},reports={r1},decisions={d1}}
local ctx={channel="chronicle",names=names,records={f1,f2,r1}}
```

`C.present(chain,ctx)` returns, in order:

```text
f1  Front defended              positive  confirmed=true  parents={}
    You defended Vespucci Arcade against Kolt. Élodie saw it.
    Kolt failed to take Vespucci Arcade.

f2  Grievance recorded          negative  confirmed=true  parents={}
    Kolt took offense at you over what happened at Vespucci Arcade. No witnesses.
    Kolt will remember it.

r1  Witness account             info      confirmed=true  parents={f1}
    Kolt heard from Élodie that you defended Vespucci Arcade against Kolt.
    Named source: Élodie.

d1  Kolt raised its prices on you negative confirmed=true parents={f2,r1}
    Kolt raised its prices on you. Its prices at the arcade are up 20%.
    Because Kolt took offense at you over what happened at Vespucci Arcade and a
    witness account from Élodie says you defended Vespucci Arcade against Kolt.
```

The same events with `channel="toast"`, in order `{f1,r1,f2,d1}`, return:

```text
Front defended              You defended Vespucci Arcade against Kolt. Élodie saw it.
Witness account             Kolt heard from Élodie that you defended Vespucci Arcade against Kolt.
Grievance recorded          Kolt took offense at you over what happened at Vespucci Arcade. No witnesses.
Kolt raised its prices on you  Kolt raised its prices on you. Its prices at the arcade are up 20%.
```

The first body is 58 bytes, the witness card 71, the grievance 77, and the
decision 67; all fit the 88-byte toast body budget. The decision's `reason`
is clipped in `toast` (the card does not render it separately), but the full
153-byte reason fits the 180-byte `chronicle` reason budget and the 170-byte
`news` budget. The body of a toast is self-contained because the existing
card shows only title and body.

Rumour variant: replace `r1` with
`{id="r2",kind="report",fact="f1",witness="p2",holder="f1",confirmed=false}`
and let `d2` have `causes={"r2"}` with `action="pulled its offer"`:

```text
r2  Rumor reaches Kolt        rumour    confirmed=false parents={f1}
    Rumor from Élodie reaches Kolt: you defended Vespucci Arcade against Kolt.
    Unconfirmed; attributed to Élodie.

d2  Kolt pulled its offer     negative  confirmed=true  parents={r2}  basedOnRumour=true
    Kolt pulled its offer.
    Because a rumor attributed to Élodie says you defended Vespucci Arcade against Kolt.
```

The player can see that Kolt acted on an unconfirmed account, not on a proven
fact. `r2` is never shown as a witness account, and `d2` is still reported as
a real decision with `confirmed=true`.

### Real `Memory.settle` example: defended with Loyal and Hotheaded witnesses

This is the shape produced by the packaged `lib/inperpetuity_memory.luau`; the
integration suite `tests/causality_memory.luau` runs it against that library.

```lua
local M=require("lib/inperpetuity_memory").memory
local mem=assert(M.new({seed=7}))
local id=assert(M.emit(mem,{type="defended",at=100,
    target=M.place(12),actor=M.person(1),district=M.district("Vice City"),
    note="Held the front",witnesses={
        {person=M.person(42),trait="Loyal",loyalty=3,
         family=M.family("Kolt"),district=M.district("Vice City"),kin={M.person(7)}},
        {person=M.person(43),trait="Hotheaded",loyalty=2,
         family=M.family("S4S"),district=M.district("Downtown"),kin={M.person(8)}},
    }}))
local applied,report=assert(M.settle(mem,10)) -- applied=1, #report=5
local ctx={channel="toast",names={
    p1="You",p42="Élodie",p43="François",p7="Marco",p8="Chloé",
    fKolt="Kolt",fS4S="S4S",l12="Vespucci Arcade",
    ["dVice City"]="Vice City",dDowntown="Downtown"}}
```

`defended` has gravity 2 and allows the `family` and `district` channels, so
the five real deliveries are: confirmed `target` to `l12`; family `fKolt` via
`p42`; district `dVice City` via `p42`; family `fS4S` via `p43`; district
`dDowntown` via `p43`. `C.present(report,{channel="chronicle",names=ctx.names})`
returns one line per delivery:

```text
report:1:l12:target       Confirmed report       info    confirmed=true   parents={1}
    Confirmed at Vespucci Arcade: you defended Vespucci Arcade.
    Confirmed at Vespucci Arcade.
report:1:fKolt:family     Rumor reaches Kolt     rumour  confirmed=false  parents={1}
    Rumor from Élodie reaches Kolt: you defended Vespucci Arcade.
    Unconfirmed; attributed to Élodie.
report:1:dVice City:district Rumor reaches Vice City rumour confirmed=false parents={1}
    Rumor from Élodie reaches Vice City: you defended Vespucci Arcade.
    Unconfirmed; attributed to Élodie.
report:1:fS4S:family      Rumor reaches S4S      rumour  confirmed=false  parents={1}
    Rumor from François reaches S4S: you defended Vespucci Arcade.
    Unconfirmed; attributed to François.
report:1:dDowntown:district Rumor reaches Downtown rumour confirmed=false parents={1}
    Rumor from François reaches Downtown: you defended Vespucci Arcade.
    Unconfirmed; attributed to François.
```

For toasts, `C.select(report,ctx,{max=2})` returns exactly two bounded lines
instead of five:

```text
report:1:l12:target   Confirmed report   info    confirmed=true   dedup=report|1|l12|true
    Confirmed at Vespucci Arcade: you defended Vespucci Arcade.
    Confirmed at Vespucci Arcade.
spread:1              Word is spreading  rumour  confirmed=false  count=4  dedup=spread|1
    Élodie and François are spreading the word that you defended Vespucci Arcade.
    Unconfirmed; reaching Kolt, Vice City, S4S and Downtown.
```

The direct fact from the retained Memory record,
`C.fact(C.fromMemory(M.get(mem,id)),{channel="news",names=ctx.names})`, is:

```text
Front defended  positive  confirmed=true  parents={}
    You defended Vespucci Arcade. Élodie and François saw it.
    Vespucci Arcade held.
```

Without a names map, the same report never leaks raw entity keys: the
confirmed line becomes `It is confirmed that someone defended a local front.`
with reason `Confirmed, but no source was named.`, and every rumour becomes
`An unconfirmed rumor says someone defended a local front.` with
`Unconfirmed; no source was named.` If only the witness names are mapped, a
rumour keeps the named source: `A rumor attributed to Élodie says someone
defended a local front.` / `Unconfirmed; attributed to Élodie.`

For a causal parent, emit a second fact with `cause=id` (for example a
`betrayal` targeting `p1`, actor `p42`, witnesses `p44`/`p9`), then settle at
a newer tick. Every report entry carries `fact=2` and `cause=1`, and every
presented line has `parents={"2","1"}`. `C.select` keeps the confirmed line
first and one `Word is spreading` summary second, both with the same two
parents. The source fact itself has `parents={"1"}`.

## 7. Repetition and anti-spam guidance

- Use `C.present(list,ctx)` on a tick's burst of facts so consecutive same-key
  facts collapse before anything is filed or toasted. The existing
  `Notices.collect` window (`notices.luau:44-85`) is six seconds; align a
  memory burst to one tick or one short window, not a whole session.
- A real `Memory.settle` report has one entry per delivery: a single defended
  fact with two witnesses can produce five entries (one confirmed, four
  rumours). Never call `C.present(report,{channel="toast"})` per entry. Use
  `C.select(report,ctx,{max=2,seen=...})` for the bounded toast/feed view;
  `C.present(report,{channel="news"|"chronicle"})` is the per-delivery view
  for the newspaper or archive.
- `C.select` rules (pure, deterministic, stateless):
  1. Normalize real deliveries with `C.fromReport` and group them by source
     fact id (`entry.fact`), preserving first-seen group order.
  2. Per source fact, keep at most one confirmed candidate: the first
     `confirmed` delivery, preferring channel `target` over `place`. Render it
     with `C.report` in the requested channel.
  3. Per source fact, collapse all unconfirmed `family`/`district`/`kin`
     deliveries into one synthetic `Word is spreading` line: tone `rumour`,
     `confirmed=false`, `count` = number of rumour deliveries, unique named
     witnesses from `via` in first-seen order, unique recipients from `to` for
     the reason (up to four named recipients, then `N other(s)`),
     `parents={fact,cause?}`. Example: `Élodie and François are
     spreading the word that you defended Vespucci Arcade.` /
     `Unconfirmed; reaching Kolt, Vice City, S4S and Downtown.`
  4. Order candidates by priority: confirmed direct deliveries first
     (priority 1), spreading summaries second (priority 2); within a priority
     keep first-seen source-fact order.
  5. Return at most `opts.max` lines (default 2, clamped 1..8). Skip any
     candidate whose stable key is already in `opts.seen` (read-only map);
     the caller adds shown keys to its own slot-local map.
  6. Stable dedup keys: each line has `dedup == key`. A confirmed report uses
     `report|<fact>|<holder key>|true`; a rumour summary uses `spread|<fact>`.
     Keys are independent of display names and order, so they survive accents,
     renames and repeated renders. Fact lines use their `kind|actor|target|...`
     key or `summary:<first-id>`; decisions use `decision|<decider>|<action>`.
- Never merge a rumour with a confirmed account: reports are never aggregated
  into one fact line, and a confirmed delivery always outranks a rumour in
  `C.select`. A rumour-only source fact produces only the spreading line.
- Prefer `S.news`/`S.fileReport` for propagation. Reserve `S.say` (which adds
  to `w.feed` and therefore becomes a toast through `runtime.luau:3669-3695`)
  for immediate, player-facing events. `w.feed` is capped at 22 and `w.news`
  at 100; filing every hop will evict real news.
- Per tick, prioritize a decision that changes something for the player, then
  a direct fact involving the player, then a confirmed account reaching the
  player's circles, then ambient rumours in the news only. The presenter does
  not choose the channel; the caller does.
- Reuse an active toast for the same key (as `Notices.collect` already does
  for deaths/promotions) and update it to the aggregate title/body instead of
  stacking a second card. `Display.noticeCount=4` is a hard visual limit.
- A summary says "N favors", not "always" or "never". If the memory ring
  evicts old facts, the summary's count and parents only cover what was passed
  in; keep the ids stable on the chronicle side if old articles must still
  resolve them.

## 8. Integration points (real Memory shape, second and third slices)

1. **Packaging is already in main.** `c9c1566` declares `memory` and
   `causality` in `contracts.cjs` and emits `lib/inperpetuity_memory.luau`
   and `lib/inperpetuity_causality.luau` from `build.cjs`. After
   `node source/build.cjs --release`, the packaged files are about 33.5 KB
   (memory) and 31 KB (causality), each with its own 262,144-byte budget.
   The presenter still has no `require` and no dependency on `memory.luau`;
   only the test suite loads the packaged Memory library.
2. **Settle hook (when `w.memory` / `S.update` lands).** Call the presenter
   once with the `report` returned by `Memory.settle(mem,tick)`; do not
   recompute it per frame. A typical runtime-local block:

   ```lua
   local Causality=require("inperpetuity_causality")
   local applied,report=Memory.settle(mem,tick)
   if report and #report>0 then
       local ctx={channel="toast",names=names,date=dateLabel}
       local lines=Causality.select(report,ctx,{max=2,seen=rt.memorySeen})
       for _,line in ipairs(lines) do
           notify(line.title,line.body,6)
           rt.memorySeen[line.dedup]=true
       end
   end
   ```

   `names` must resolve every Memory entity key the player should read:
   people (`p<uid>`), families (`f<token>`), places (`l<site>`) and districts
   (`d<token>`). `rt.memorySeen` is slot-local, created empty on slot load and
   cleared on slot change/wipe; it is never saved in `w`. Include a campaign
   or memory generation in the key if one runtime can show reports from
   several memory instances. Pass `line.tone` to a notice `motif` mapping
   (`info` -> `event`, `positive` -> `promotion`, `negative` -> `betrayal` or
   `revenge`, `rumour` -> `event` plus a `Rumour` badge or a new motif); do
   not overload `signal` (`runtime.luau:3684-3690`).
3. **News, feed and chronicle.** Use
   `Causality.present(report,{channel="news",names=names,date=dateLabel})`
   for the per-delivery newspaper view, or
   `Causality.select(report,{channel="news",names=names},{max=4})` for a
   bounded feed summary. Add memory topics (`Rumour="Rumours"`,
   `Memory="Word on the street"`) to `sim.luau:61-69`, otherwise `S.public`
   (`70-72`) rejects an unknown `who` before `city.report`. File through
   `S.fileReport` (`97-101`) or a helper beside `S.news` (`102-137`) with
   `{who=line.kind,headline=line.title,text=line.body,context=line.reason,
   parents=line.parents,tone=line.tone,count=line.count,dedup=line.dedup}`.
   Do not use `S.say` for every delivery: each `w.feed` entry becomes a toast
   through `runtime.luau:3669-3695`, and `w.feed` holds only 22 entries.
   In `chronicle.luau:354-520` keep those fields on the frozen event;
   `N.edition` (`294-318`) should treat a confirmed delivery and a rumour
   differently by importance and dedupe once per `dedup`; `N.related`
   (`321-335`) should follow `parents` (source fact then `cause`) in addition
   to actor/place. Pass them into `v.news` at `runtime.luau:3147-3153`; the
   News panel already draws `context` muted at `display.luau:794`.
4. **Front defended emission.** `frontsui.luau:601-616` / `722-734` already
   computes the numeric result. When the other agent wires `w.memory` and
   `S.update`, emit a real Memory fact from the interface/runtime where the
   nearby actors are known:

   ```lua
   Memory.emit(mem,{type="defended",at=w.t,
       target=Memory.place(frontPlaceId),      -- defended place entity l<site>
       actor=Memory.family(crewFamily) or Memory.person(uid), -- defender
       district=Memory.district(districtName),
       note="Held the front",
       witnesses={
           {person=Memory.person(uid42),trait="Loyal",loyalty=3,
            family=Memory.family("Kolt"),district=Memory.district("Vice City")},
           {person=Memory.person(uid43),trait="Hotheaded",loyalty=2,
            family=Memory.family("S4S"),district=Memory.district("Downtown")},
       }})
   ```

   Then settle at a newer tick and pass the returned `report` to
   `Causality.select` / `present` with `names` mapping `actor` to `"You"` (or
   the crew name), `l<site>` to the front label, and witness/family/district
   keys to their display names. `defended` allows only the `family` and
   `district` witness channels in the built-in catalogue, so `kin` lists do
   not produce deliveries for it. Keep `F.defend`'s numeric `a.msg`; the
   causal line is additional feedback. Do not make `fronts.luau`'s pure
   simulation depend on actors or on `Memory`.
5. **Menus.** `runtime.luau:2940` / `3101` already attach the old personal
   history as `v.memory`; that is `Connections`, not this bus. A memory note
   can be derived with
   `Causality.fact(Causality.fromMemory(Memory.get(mem,id)),{channel="menu",names=names}).reason`
   or from the latest report line, then rendered at `display.luau:908-925` or
   `familyview.luau:179-214`. `channel="menu"` keeps it to one or two lines.
6. **Nicknames.** `connections.luau:73-98` `earn` and `26-72` `reason`
   already explain a nickname in the Person card (`display.luau:924`). Only a
   confirmed direct delivery (or the source fact) should feed a nickname;
   never a `rumor` line. Keep the existing compact nickname string in `w.links`.
7. **No new persistent state or handles.** The memory ring, event bus and save
   migration belong to memory-core. The presenter has no state, no handles,
   no write path and no native call; its lines are derived views that need not
   be saved. The runtime wiring below only adds the ephemeral
   `rt.memorySeen` map; `fronts.luau`, `frontsui.luau` and decisions were not
   changed by this slice.

### 8.1 Runtime feedback landed in the third slice

- **Packaging.** `build.cjs` loads `CausalityBook` beside `MemoryBook` in the
  main preamble; `contracts.cjs` declares `causality` in `main.requires` and
  `CONTRACTS.md` lists it. Packaged sizes after the build:
  `InPerpetuity.luau` = 230,927 bytes, `inperpetuity_causality.luau` = 50,198
  bytes, `inperpetuity_content.luau` = 218,334 bytes, `inperpetuity_crew.luau`
  = 256,512 bytes, `inperpetuity_ui.luau` = 50,714 bytes,
  `inperpetuity_memory.luau` = 43,004 bytes, `inperpetuity_people.luau` =
  257,488 bytes, all below 262,144.
- **Defend capture.** Both `Fronts.input(...)` calls (tabs 8 and 9 in
  `runtime.luau`) capture `local outcome=...`; `defendFeedback(outcome)` runs
  only for `outcome.action=="Defend" and outcome.ok`. The existing numeric
  `a.msg` and `S.say(w,"Fronts",msg)` in `frontsui.luau` are untouched.
- **Fact emitted.** `defendFeedback` calls the pure
  `CausalityBook.defendFact(outcome,rt.actors,opts)` then
  `MemoryBook.memory.emit(w.memory,event)`. The event is:
  `type="defended"`, `at=clamp(floor(w.t),0,1e9)`,
  `target=place(outcome.id)`, `place=place(outcome.id)`,
  `actor=family(C.player)`, `note="Held the front"`, and
  `district=district(F.catalog[id][3])` only when Memory accepts the token
  (all 512 current catalogue areas are accepted; an invalid area is omitted).
  Emission is wrapped in `pcall`; a full queue/budget refusal logs and the
  game action continues. No handle enters the fact.
- **Witness rules.** Candidate rows are `rt.actors` with an `identity` and a
  positive integer `uid`, excluding the player handle (`rt.me`) and player uid,
  animals, dead rows (`row.killed`, `lastState=="Dead"`, dead observation),
  missing entities (`exists(h)==true`), dead handles (`dead(h)==false`) and
  rows without finite coordinates. A candidate must be within 60 m of the
  front's catalogue coordinates (`F.catalog[id][4..6]`, falling back to the
  player coordinates if absent). Sorting is distance ascending, then uid
  ascending; the list is capped at `M.limits.witnesses` (6). Each witness is
  `{person=M.person(uid),trait=<identity.trait if in M.traits else "Neutral">,
  loyalty=clamp(floor(raw/6)+1,0,5)}` where `raw` is the second value from
  `S.attitude(identity,"Officer" if row.role is head/officer else "Member")`
  (default loyalty 1 when absent). `family=M.family(owner)` is added only when
  `owner` is a known rival group in `C.groups` (not the player crew, Vacant,
  Civilian or Animal); `district` is the front district when valid. No valid
  witness still emits the direct fact without `witnesses`.
- **Direct toast.** After a successful emit, the retained fact is rendered
  with `CausalityBook.fact(CausalityBook.fromMemory(fact),ctx)` where
  `ctx={channel="toast",names=...}` and shown with `notify(line.title,
  line.body,8)`: title `Front defended`, positive tone, body
  `You defended Vespucci Arcade. Élodie and François saw it.` or
  `You defended Vespucci Arcade. No witnesses.` (title <= 32 bytes, body <=
  88 bytes). The log line is `Memory defended #<id> / <front> / <n> witnesses`.
  After showing the toast, the runtime records the stable key
  `report|<id>|<place key>|true` in `rt.memorySeen` so the confirmed delivery
  returned by the next settle is not shown a second time.
- **Settle feedback.** The tick captures
  `local applied,memoryReport=S.update(...)`. When `memoryReport` is non-empty
  it calls `CausalityBook.select(memoryReport,memoryContext("toast"),
  {max=2,seen=rt.memorySeen})`, notifies each returned line with 6 seconds,
  and only then records `line.dedup` in `rt.memorySeen`. Thus the defended
  fact shows the direct toast, then one `Word is spreading` line
  (`Élodie and François are spreading the word that you defended Vespucci
  Arcade.` / `Unconfirmed; reaching Kolt, Ocean Beach and S4S.`), and
  reprocessing the same report yields no toast. A report without witnesses
  yields no spreading line. Non-empty output logs
  `Memory feedback: <n> toast(s), <r> rumor(s)`; an empty/nil report logs
  nothing. `CausalityBook.select` is called through `pcall`, so an old mock or
  malformed report cannot break the tick.
  The notice copy goes through `C.toast(line)`: a spreading summary is shown
  on the card as `Unconfirmed rumor` (body unchanged), because the card does
  not render the `reason` that carries `Unconfirmed; reaching ...`. The
  presenter line itself keeps the title `Word is spreading` for News,
  chronicles and tests.
- **Dedup lifetime.** `rt.memorySeen` is created empty in `rt`, cleared in
  `clearSession()` (slot change, restart, reset, reload) and never written to
  `w`. Keys are marked only after `notify`.
- **Name map.** `CausalityBook.memoryNames` is rebuilt only when a line is
  shown, from `C.groups`, `Fronts.catalog`, `rt.actors`, `rt.guard.identity`,
  `w.crew`, `w.links`, `w.bases` heads/vets and `w.displaced`. It maps
  `f<player>` to `You`, rival `f<gang>` to the group label, `l<id>` to the
  catalogue name, `d<area>` to the area and `p<uid>` to actor/roster names.
  Missing names fall back inside Causality (`someone`, `a local front`,
  `Unconfirmed; no source was named.`); no raw key is printed.

### 8.2 Persistent causal News/Chronicle traces (fourth and fifth slices)

- **One article per built-in fact source.** `CausalityBook.newsArticle(fact,
  report, ctx, opts)` builds a compact `w.news` entry from the direct fact
  line plus the spreading summary (`C.select` on the real deliveries) for
  `defended`, `grievance`, `favor`, `betrayal`, `humiliation`, `interrogation`,
  `recruitment` and `loss`. It returns nil only for an unknown type or a
  non-record. When called before settle (pending fact), it produces the direct
  trace alone (`count=0`); the settle update rewrites the same entry with the
  rumour recipients (`count=#deliveries`). When no report is passed, the
  settled `fact.deliveries` are converted to delivery entries with `confirmed`
  true only for `target`/`place`.
- **Compact article fields** (no handles, no duplicate body/copy/title keys):
  `who` = topic key (`Front defended`, `Grievance`, `Favor`, `Betrayal`,
  `Humiliation`, `Interrogation`, `Recruitment`, `Loss`; `Decision` for
  decisions), `headline` (<=64 bytes; `Front defended at <place>` for
  defended, `Grievance at <place>` for grievance, `<title> at <place>` for the
  other facts when a place exists), `text` (<=300 bytes: direct body +
  spreading body), `context` (`"Why: "` + direct reason + spreading reason,
  <=175 bytes),
  `place`, `time`, `world`, `tone` (positive for defended), `count`
  (deliveries represented), `parents={factId, cause?}`, `cause`, `eventId`,
  `dedup="news|<kind>|<factId>"`, `memoryTrace=true`. `sim.luau` maps the
  topic keys to display labels (`Front defense`, `Grievances`, `Favors`,
  `Betrayals`, `Humiliations`, `Interrogations`, `Recruitments`, `Losses`,
  `Decisions`).
  The defended headline and `place` use the defended front: for a real
  Memory fact that is the place entity in `target` (falling back to `place`
  when unmapped); for the older normalized shape (`target` = attacker,
  `place` = front) it is `place`, so the attacker's name never becomes the
  article's place.
  `S.public` accepts it through `topics`, and `N.edition` prints causal
  entries once per `dedup` (or `eventId`) without applying the site/time
  `sameIncident` rollup to them. Existing articles keep their old path.
- **Example persisted trace** (real defended fact at front 1, actor player
  family, witnesses Élodie Loyal/3 family Kolt and François Hotheaded/2 family
  S4S, both in Capri):

  ```text
  headline: Front defended at Gibson Brothers Bank
  text:     You defended Gibson Brothers Bank. Élodie and François saw it.
            Élodie and François are spreading the word that you defended
            Gibson Brothers Bank.
  context:  Why: Gibson Brothers Bank held. Unconfirmed; reaching
            Kolt & Associates, Capri and San4San.
  place:    Gibson Brothers Bank
  tone:     positive   count: 4   eventId: 1   dedup: news|defended|1
  parents:  {1}        memoryTrace: true
  ```

  With two witnesses in the same district the four deliveries are the
  confirmed target and three rumours (family Kolt, district Capri, family
  S4S); the article is still one entry. A no-witness defence keeps the direct
  trace `You defended Gibson Brothers Bank. No witnesses.` / `Why: Gibson
  Brothers Bank held.` with `count=1`.
- **Grievance example** (real Memory `grievance` target Élodie, actor player
  family, place front 6, witness François Loyal/3 family Kolt): the confirmed
  toast line is now the fact itself, not `Confirmed report`: title `Grievance
  recorded`, negative tone, body `Élodie took offense at you over what
  happened at Nifty Threads Island Wear.`, reason `Élodie will remember it.`;
  the spreading toast stays `Word is spreading` / rumour. The persistent
  article is:

  ```text
  who:      Grievance
  headline: Grievance at Nifty Threads Island Wear
  text:     Élodie took offense at you over what happened at Nifty Threads
            Island Wear. François saw it. François is spreading the word that
            Élodie took offense at you over what happened at Nifty Threads
            Island Wear.
  context:  Why: Élodie will remember it. Unconfirmed; reaching Kolt & Associates.
  place:    Nifty Threads Island Wear
  tone:     negative   count: 2   eventId: 1   dedup: news|grievance|1
  parents:  {1}        memoryTrace: true
  ```

  Without witnesses: `Élodie took offense at you over what happened at Nifty
  Threads Island Wear. No witnesses.` / `Why: Élodie will remember it.` with
  `count=1`. A family-targeted grievance (the rival-front reprisal shape,
  `target="fKolt"`) reads `Kolt & Associates took offense at you over what
  happened at <front>. No witnesses.` / `Why: Kolt & Associates will remember
  it.`; the current Memory built-in still validates grievance targets as
  person, so that shape is covered as a normalized future-compatible record.
- **Recording and dedup.** `S.recordCausalArticle(w, article)` checks
  `enabled(w,"news")`, searches `w.news` for the same `dedup`/`eventId`, and
  either updates that entry in place (returning `entry,false`) or inserts it
  once through `S.fileReport` (returning `entry,true`). `w.news` keeps its
  existing 100-entry cap. It never touches `w.feed`, `w.seq` or `S.say`, so
  the toast path and the `w.feed -> notify` bridge are unchanged. The runtime
  calls it in `defendFeedback` right after the direct toast (pending article)
  and in the tick for every source-fact group of `memoryReport` (settle
  update, all built-in types), logging `Memory chronicle #<id> / <place or
  topic>` only when a new article is created. `rt.newsWritten=nil` after a
  successful record forces the next `worldNews` save.
- **No re-announcement as a feed alert.** `Notices.collect` scans new
  `w.news` entries and posts a toast for `who=="Betrayal"`. Tick-time causal
  traces are therefore recorded after `Notices.tick` has collected the real
  feed stories of that tick, and `rt.bulletins.head` is then moved to
  `w.news[1]` so the collector skips the memory articles. A `betrayal` fact
  now shows only its memory card (`Betrayal recorded`, or `Unconfirmed
  rumor` for a spreading line); it is never followed by a second `Betrayal`
  card built from the article text. Feed stories added later are still
  collected normally. `defendFeedback` still records its pending
  `Front defended` article immediately; that topic is not a feed alert.
- **Persistence and reload.** Live traces live only in `w.news` (no new live
  `w` field); the runtime already persists `w.news` under its own
  `worldNews` storage key (`extra()` / `loadCampaign`). Because that key is
  separate from `Mail.storage`, `Mail.snapshot` additionally extracts up to
  the 12 newest unique causal entries into `stored.causalNews` (plain copied
  data, `stored.news` remains nil). `Mail.restore` leaves that backup on the
  restored table; `S.rehydrateCausalNews(w)` merges it into `w.news` newest
  first only when the same `dedup`/`eventId` is absent, caps at 100 and clears
  `w.causalNews`. The runtime calls it in `loadCampaign` after reading
  `worldNews` and before `Notices.reset`, so a normal reload keeps the article
  without a toast, and a missing/stale `worldNews` still recovers the last 12
  causal traces from the campaign snapshot. Campaigns without causal traces
  have an unchanged snapshot (no `causalNews` field), so golden output stays
  identical.
- **Where the player reads it.** The existing News tab (`runtime.luau`
  `v.news`, `display.luau:756-802`) lists the article under `Front defense`
  with headline `Front defended at <front>` and shows the body plus the muted
  `context` line `Why: ...` at `display.luau:794`. No display-layout change
  was needed; the `Why:` prefix is part of the article context. The existing
  `N.related` place/actor link still works for the front name. `w.news` is
  never pushed to `w.feed`; `Notices.reset`/`rt.alertSeq` suppress replay on
  load.

### 8.3 Remembered decisions in News/Chronicle (fifth slice)

- **Source.** Memory keeps bounded decisions in `mem.decisions` (`d1…d16`,
  oldest first) with `M.recentDecisions`/`M.getDecision`. `F.daily` records
  one when a gang attacks the player's front because of a remembered defended
  fact; its War event carries `decision=<id>`, `cause="memory"`, `reason` and
  `fact`. The existing attack alert/feed text is unchanged.
- **Detection.** `rt.decisionSeen` is a slot-local ephemeral map. `rt` starts
  with `decisionSeen={}`, `clearSession()` resets it, and `loadCampaign`
  primes it from the loaded `w.memory.decisions` so old decisions are never
  treated as new. After `S.update`, the tick walks `w.memory.decisions`
  (oldest to newest); every id not in `decisionSeen` gets one persistent
  article via `recordDecisionArticle`, then is marked seen. The check runs on
  every tick after `S.update`, independent of `memoryReport`, because
  `F.daily` can record a decision in a tick where no new fact settles. No
  decision toast is added; the existing War alert remains the immediate
  feedback and the article is the durable trace.
- **Causal resolution.** `recordDecisionArticle` resolves each cause id from
  `decision.causes` through `M.get` (numeric fact id) or `M.getDecision`
  (`"d<n>"` earlier decision) and passes them in `ctx.records` to
  `CausalityBook.newsArticle(decision,nil,ctx,{time=w.t,world=w.world})`,
  which dispatches to `C.decisionArticle`. `C.decision(C.fromMemory(decision),
  ctx)` produces the title/body/reason; names come from `C.memoryNames` as
  for facts, so `fS4S` → `San4San`, `l6` → `Nifty Threads Island Wear`, and
  unresolved ids fall back honestly.
- **Article fields.** `who="Decision"`, `headline` = decision title (<=64),
  `text` = action sentence + optional effect (<=300), `context="Why: "` +
  reason with the leading `Because ` stripped (so `Why: you defended Nifty
  Threads Island Wear.`), `place` = resolved target, `time`, `world`,
  `tone` (from the decision, e.g. negative), `count=#causes`,
  `parents={cause ids as strings}`, `causes={raw cause ids}`,
  `eventId="d<n>"`, `dedup="news|decision|d<n>"`, `memoryTrace=true`
  (`basedOnRumour=true` when the decision cites an unconfirmed report).
- **Exact persisted decision example** (real `F.daily` with the defended fact
  above as cause, seed 8127, attacker San4San):

  ```text
  who:      Decision
  headline: San4San attacked your front Nifty Threads Island Wear
  text:     San4San attacked your front Nifty Threads Island Wear.
            Attacking Nifty Threads Island Wear.
  context:  Why: you defended Nifty Threads Island Wear.
  place:    Nifty Threads Island Wear
  tone:     negative   count: 1   eventId: d1   dedup: news|decision|d1
  parents:  {1}        causes: {1}   memoryTrace: true
  ```

  A decision citing a grievance fact reads `Why: Kolt took offense at you over
  what happened at Nifty Threads Island Wear.` A decision caused by an earlier
  decision says `Why: an earlier decision.`; no raw `d1` is printed in player
  text.
- **Dedup, persistence and replay.** Decisions use the same
  `S.recordCausalArticle` path (one entry per `dedup`/`eventId`, updated in
  place), so `w.news`, `N.edition`, `worldNews`, the 12-entry `causalNews`
  backup and `S.rehydrateCausalNews` work identically. On reload the restored
  article is already in `w.news` (or comes from the backup) and
  `decisionSeen` is primed from `w.memory.decisions`, so it is neither
  duplicated in News nor replayed as a new decision or toast.

### 8.4 What they remember: memory notes in Person and Family menus (sixth slice)

- **Pure formatter.** `C.memoryNotes(facts,ctx,opts)` takes real Memory facts
  (`M.recent` output), removes duplicate ids, sorts newest fact id first,
  clamps `opts.limit` to 1..3 (default 3) and returns each fact's
  `C.fact(C.fromMemory(fact),{channel="menu",names=ctx.names}).reason`
  (<=96 bytes per line). No memory / empty ring / malformed records return
  `{}` and the runtime stores `nil`, so nothing is drawn. It never mutates
  `w.memory` and has no native call.
- **Runtime fields (distinct from the old Connections view).** The existing
  `v.memory=people.memory.view(...)` (Connections) is untouched. A new
  `v.causalMemory` array is attached only while building the view:
  - Person tab: `memoryNotesForEntity("person",p.uid,2)` → up to 2 notes from
    `M.recent(w.memory,M.person(uid),4)`.
  - Family/Crew tab: `memoryNotesForFamily(id,officerUid,2)` combines
    `M.recent(w.memory,M.family(id),3)` with the selected officer's
    `M.recent(w.memory,M.person(officerUid),3)` (deduped, newest first) → up
    to 2 notes. Vacant/no selected officer uses family facts only.
  - Names are rebuilt with `memoryNames()` only for the selected card, so
    `p42`→`Élodie`, `fKolt`→`Kolt & Associates`, `fS4S`→`San4San`,
    `l12`→`Vespucci Arcade`; unresolved keys fall back to `Someone` etc.
  - Notes are derived from `w.memory` on view construction, never cached in
    `rt`/`w` and never toasted. They persist/reload with Memory automatically.
- **Rendering.**
  - Person (`display.luau:908-925`): `v.causalMemory` lines are prepended to
    the existing notes list with the title `Memory` (only the first line) and
    then the old Connections notes follow. The existing rows/step/bottom
    layout adapts the figure height, so no new panel or overlap is added. If
    there are no old notes, `Memory` still renders alone.
  - Family (`familyview.luau:210-222`, inside the existing crew/ui layout):
    after the officer's history, a muted `Memory` label and up to 3 short
    lines are drawn before the old Connections story/bond, which still draws
    if vertical room remains. Missing `v.causalMemory` is a no-op.
  - Example Person notes for Élodie after grievance/interrogation/recruitment:
    `Memory  Élodie will remember it.` / `Answers were demanded from Élodie.` /
    `Élodie will remember who made the offer.` (runtime caps to 2).
  - Example Family note for Kolt after a defended front: `Memory  Vespucci
    Arcade held.`
- **New fact feedback verified with real Memory.** For `recruitment`,
  `interrogation` and `favor`, the confirmed non-defended delivery line in
  `C.select` is the fact itself, not `Confirmed report`:
  - `Recruitment recorded` / positive / `You recruited Élodie.` / `Élodie will
    remember who made the offer.`
  - `Interrogation recorded` / info / `You questioned Élodie at Vespucci
    Arcade.` / `Answers were demanded from Élodie.`
  - `Favor done` / positive / `You did Élodie a favor.` / `Élodie will
    remember the favor.`
  With a witness, `C.select` adds the `Word is spreading` rumour line and
  `C.newsArticle` produces one article (`who` = `Recruitment`,
  `Interrogation` or `Favor`) with the direct body (`... François saw it.`),
  the spreading body and `context="Why: <reason> Unconfirmed; reaching ..."`.
  No raw ids appear; accents are preserved.

### 8.5 Tests tab: manual memory events and price test mode (seventh slice)

- **Navigation.** Tab id `10`, label `Tests`, `Display.order =
  {1,3,4,5,6,8,9,10,7}` (after Living, before Options; existing ids and
  `tabCount` derive automatically). `navigation.luau` gained `[10]=72` width
  and a checklist outline symbol distinct from the Options sliders. `map55-mock.luau` expects the new
  order. `Q/E`, `LB/RB` or tab-bar arrows reach it; Enter/A opens; Up/Down
  changes the selected action; Enter/A runs it; Backspace/B closes like the
  other tabs. `ui.testlab={choice=1}` is ephemeral, reset by `selectTab` and
  `clearSession`, never stored in `w`. Reopening the menu always starts on
  Contracts, so the Tests tab restarts clean.
- **Rendering.** `v.testlab={title,rows,choice,msg,good,intro,mode,scale}` is
  built in `buildView` for `v.tab==10`. `display.luau` draws the left list of
  11 actions with selection, the selected action's description, the price
  mode line (`Test mode: ON - prices divided by 1000` / `Test mode: OFF -
  normal prices`), the last result message in mint/red, and a note that
  reset erases all campaign memory but not fronts or money.
  The mode paragraph reads `Front, home and garage purchase prices use the
  test scale. Income and upkeep stay unchanged.` — only purchase prices are
  scaled (`effectivePurchase`), not payouts or income.
- **Actions and real emissions.** Each fact action calls
  `CausalityBook.testEvent(kind,opts)` then `Memory.emit(w.memory,event)` under
  `pcall`; the next `S.update` settles it and the existing toast/article
  pipeline runs. `opts` uses the first valid real person from `w.crew[1]`,
  `rt.actors` identities, then `w.bases[1].head`; reserved `p990001..990003`
  are fallbacks. Preferred front is `next(w.fronts.owned)`, otherwise catalog
  id 1. Grievance targets `C.rivals[1]` family; defended uses reserved
  witnesses `p990001` Élodie (test) Loyal/3 family `C.rivals[1]` and `p990002`
  François (test) Hotheaded/2 family `C.rivals[2]` (same family if only one),
  district from the front area. `Remembered decision` emits the defended fact
  then calls `M.recordDecision(w.memory,C.testDecision(opts,factId))`; the
  runtime's normal `decisionSeen` loop creates the News `Decision` article on
  the next tick, with no simulated seen state.
  The runtime delegates the whole flow to `CausalityBook.testLabAction`, which
  is headless-tested in `tests/testlab.luau`. For `Front defended` and
  `Remembered decision`, the action shows the direct `Front defended` toast
  immediately (with the witnesses) and marks the confirmed delivery key in
  `rt.memorySeen`, exactly like `defendFeedback`; the settle report then only
  adds the `Word is spreading` card and the News article. If the notice
  callback fails, the key is not marked and the settle line still appears.
- **Price test mode.** At launch the runtime calls
  `if Fronts.setTestMode then pcall(Fronts.setTestMode,cfg.testMode~=false) end`.
  Toggle uses `Fronts.setTestMode(not (Fronts.testMode==true))`, reads the
  returned real state, sets `cfg.testMode=state`, `w.options.testMode=state`
  (creating `w.options` if needed), saves the campaign and reports ON/OFF.
  Both directions are successful actions (`lab.good=true`, mint), including
  turning the mode OFF. The toggle works even when `w.memory` is missing or
  corrupt because it does not need Memory. When the API is absent or throws,
  the tab reports the error in red without touching cfg/options. Options row
  17, the runtime and the Tests tab share the same `cfg.testMode`,
  `w.options.testMode` and `Fronts.testMode`; `loadCampaign` restores the
  saved per-campaign value or the build default for older saves.
- **Reset memory.** Requires two Enter/A presses on the same selected Reset
  row within 5 seconds; moving selection cancels. `C.testReset(M,{seed=
  w.memory.seed or w.rng,tick=w.memory.tick or 0})` builds a fresh valid empty
  memory; the runtime assigns it to `w.memory`, clears `rt.memorySeen` and
  `rt.decisionSeen`, saves, and reports "Campaign memory reset. Fronts and
  money were kept." Existing News traces are historical and remain. On any
  failure the old `w.memory` is kept and an error message is shown. Reset
  reads seed/tick only from a table memory with finite values (falling back to
  `w.rng`/0), is wrapped in `pcall`, and therefore also recovers a missing or
  corrupt non-table `w.memory` without throwing. The current memory tick is
  preserved; the next `S.update` advances it normally.
- **Names.** `C.memoryNames` appends `C.testNames` only where no real name
  exists, so test witnesses render `Élodie (test)` / `François (test)` in
  toasts, spreading lines, News articles and menu notes, never `p990001`.
- **Coverage.** `tests/testlab.luau` emits every event into the packaged
  Memory, settles it, checks toast titles/bodies/reasons/tones and News
  `Why:`/dedup for all eight types, the two-witness defended spread, real
  person preference, reserved-name priority, decision acceptance/citation,
  reset validity/purity, and the full `C.testLabAction` flow: direct defended
  toast and seen key, decision d1, price toggle without memory and OFF as
  success, missing/throwing price API, reset double press/expiry/cancel/corrupt
  recovery, missing/corrupt/full memory refusals, throwing Memory/notify
  callbacks, owned-front selection and reserved fallbacks.

## 9. Risks and decisions to settle

- **Decisions are detected by id, not by tick.** Memory keeps at most 16
  decisions (`d1…`). `rt.decisionSeen` is primed on load; a decision recorded
  while the runtime is not ticking (or evicted before detection) will not be
  backfilled as a News article. Decision causes are resolved only from facts
  or decisions still retained by `w.memory`; an evicted cause falls back to
  `of an earlier event`. A decision caused by an earlier decision renders the
  generic `Why: an earlier decision.` rather than repeating its action.
- **Actor/target direction is not enforced by Memory.** The bus validates
  entity kinds, not narrative roles. The presenter assumes `actor` is the
  doer/offender and `target` the counterpart; for real `defended`,
  `target` is the defended place and `actor` is the defender. If a module
  emits a `grievance` with `actor` = the person holding the grievance instead
  of the offender, the wording inverts (`Élodie took offense at you` versus
  `You took offense at Élodie`). Align emission roles with this grammar or add
  a type-specific role mapping in the adapter.
- **`confirmed` means direct delivery, not universal truth.** Memory sets
  `confirmed=true` only for the `target` and `place` channels; `family`,
  `district` and `kin` are rumours by construction. `fromReport` keeps that
  distinction (`confirmed = entry.confirmed==true and entry.rumor~=true`).
  `C.select` never merges a rumour into the confirmed line.
- **Witness and recipient names.** Memory witnesses are tables; the presenter
  reads `.person` and ignores trait/loyalty in the copy (they are kept on the
  normalized report for future use). `to`, `via`, `actor`, `target`, `place`
  are Memory keys; if `ctx.names` omits one, the line uses `someone`, `a local
  front`, `Unconfirmed; no source was named.` or `no recipient was named`
  rather than printing `p42`, `fKolt`, `l12` or `dVice City`.
- **Ring eviction and parent ids.** Memory rings hold six facts per entity and
  the store holds at most 64 facts; a burst on one target can evict the oldest
  fact after settle (the tests use fresh memories for the eight-type check).
  `fromReport` embeds the source fact inline, so the current tick's report
  still renders even if the fact is later evicted, but a chronicle article
  needs stored labels for evicted `parents`. The presenter only emits ids.
- **Dedup lifetime.** `C.select` is stateless; `rt.memorySeen` must be
  slot-local and cleared on load/slot change. Memory fact ids restart from 1
  in each memory instance, so a seen key from another campaign must not
  suppress a new one.
- **Player label and crew rename.** The caller maps the player entity/family
  to `"You"` or the crew name. Only exact `You`/`Your ...` labels are
  lower-cased mid-sentence; proper names and accents are untouched. Check
  custom crew names in the toast budget.
- **`defended` scope.** `F.defend` is the front-business defence; site raids
  use separate `Defend your turf`/`Raid` topics (`sim.luau:1278`, `1522`,
  `runtime.luau:3687`). The real Memory `defended` type targets a place
  entity, so either front or site can be represented by its place key; decide
  which emissions belong to this fact type.
- **Spelling split.** Tone enum is `rumour` (requested API name) while player
  copy uses US `rumor` to match existing lines such as `replies.luau:176`.
  Change the template literals in one place if the project unifies spelling.
- **Toast budget validation.** The 88-byte body limit is derived from the
  existing 18 px/two-line layout and 372 px span (`notices.luau:227-248`), not
  from a new in-game measurement. Check long crew/gang/place names on the real
  font. A rumour still needs an explicit visual marker; the existing motif set
  has none.
- **Menu note fit.** Person notes join the existing notes rows (figure height
  adapts); Family notes are drawn in the existing right-column detail area
  before the old Connections story, which may be shortened when vertical room
  runs out. The Family edit is in `familyview.luau`, which is packaged into
  `inperpetuity_crew.luau`: it grew from 256,130 to 256,512 bytes (5,632 bytes
  under the 262,144 limit). `people`/`crew` source modules were not otherwise
  changed. Real-font wrapping and overlap remain to check in game.
- **Runtime coverage.** The pure runtime helpers are covered by
  `tests/runtime_feedback.luau` (names, witness rules, real `Memory.emit`,
  direct toast, spreading line, seen-key retry and no-witness case). The
  persistent News path is covered by `tests/memory_chronicle.luau` (pure
  article builder, in-place settle update, edition dedup, `Mail.storage/
  restore` + `S.rehydrateCausalNews`, bounded backup, simulated Defend flow,
  grievance toast/article, real `F.daily` decision -> article -> restore, and
  decision `seen` semantics). Menu notes and the new fact types are covered by
  `tests/memory_notes.luau` (real `M.recent` person/family rings, mixed types,
  newest-first, limit 1..3, bounded menu text, missing names, no memory, and
  real `recruitment`/`interrogation`/`favor` reports with and without a
  witness). The Tests tab helpers are covered by `tests/testlab.luau` (all
  eight events accepted/settled by packaged Memory, toasts/articles/Why,
  two-witness spread, reserved names and real-name priority, decision
  acceptance/citation, reset validity/purity, and the live `testLabAction`
  runner). The packaged runtime parses and
  all existing headless suites plus the 18 mock suites pass (map55 expects the
  new tab order), but no live game run was performed in this slice: the actual
  `rt.actors` population at a defended front, the real grievance emission
  timing from `F.attackGang`, the Tests-tab layout/key repeat, font widths,
  the News context line fit, the Person/Family `Memory` block fit against long
  names and the final notice stacking remain to validate in game. The Tests
  tab was additionally exercised through a temporary full-runtime headless
  harness (navigation, every action, News traces, decision dedup, reset
  preservation, price sync/save and close/reopen); the harness was not
  committed. Remaining risks: decisions recorded while News is disabled are
  marked seen and are not backfilled when News is re-enabled, and the menu
  note path still rebuilds the name map per frame when facts exist.

## 10. Verification

```text
luau source/tests/causality.luau        -> All 14 causal feedback tests passed
luau source/tests/causality_memory.luau -> All 6 real Memory causal feedback tests passed
luau source/tests/runtime_feedback.luau -> All 6 runtime feedback helper tests passed
luau source/tests/memory_chronicle.luau -> All 9 memory chronicle tests passed
luau source/tests/memory_notes.luau     -> All 4 memory notes tests passed
luau source/tests/testlab.luau          -> All 14 test lab tests passed
luau source/tests/memory.luau           -> All 19 memory tests passed
luau source/tests/memory-decisions.luau -> All 6 memory decision storage tests passed
luau source/tests/memory-decision.luau  -> All 8 memory decision tests passed
luau source/tests/memory-campaign.luau  -> All 5 memory campaign integration tests passed
luau source/tests/memory-events.luau    -> All 4 memory event tests passed
luau source/tests/memory-grievance.luau -> All 7 memory grievance tests passed
luau source/tests/Run.luau              -> All campaign tests passed 102
luau source/tests/golden.luau           -> All 4 Chantier 0 golden tests passed
luau source/tests/fronts.luau           -> All 56 business-front tests passed
luau source/tests/contracts.luau        -> All 8 module contract tests passed
18 tests/*-mock.luau                    -> all exit 0
```

The causal suite covers every canonical fact kind and alias, witnesses
present/absent/unnamed, confirmed versus unconfirmed reports in all
witness/holder combinations, single and multiple decision causes, a
rumour-driven decision, aggregation and anti-spam ordering, every channel
budget with hostile long accented names, malformed/empty inputs, accent and
case preservation, UTF-8 clipping, the Memory adapter and entity-id leak
protection, the full worked chain, frozen-input purity and determinism.
The real Memory suite emits `defended` with Loyal and Hotheaded witnesses
through the packaged `inperpetuity_memory` library, settles it, and feeds the
actual `report` into both the packaged presenter and `C.select`: it checks
direct confirmation, named rumours, accent preservation, raw-id fallback,
dedup keys, max-line ordering across two facts, a `cause` parent on facts and
every delivery, and all eight built-in fact types.
The second QA pass added a regression check in `memory_chronicle.luau` that
feeds a real `betrayal` fact through `C.select`/`C.toast`,
`S.recordCausalArticle` and `Notices.tick`: the memory card must stay the
only notice for that fact while regular `Betrayal`/`Death` feed stories are
still announced. `testlab.luau` also pins the normalized `defended` article
headline/place and the unchanged real Memory defended shape.
