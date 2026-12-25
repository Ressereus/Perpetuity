# Memory feedback: causal consequences the player can read

This is the design note for the first slice of Chantier 1's player-facing
layer. It is deliberately independent of `Memory`: the pure presenter in
[src/causality.luau](src/causality.luau) takes normalized facts, reports and
decisions and returns bounded English lines. Nothing is wired into the runtime
in this slice; no save, golden or native surface changes.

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

### Fact

```lua
{
    id = "f1",                 -- stable string/number; used as a parent id
    kind = "defended",         -- canonical kind (or type=)
    actor = "p1",              -- who acted / initiated / is blamed (optional)
    target = "f1",             -- counterpart (required by Memory; see roles)
    victim = "p3",             -- only for loss: the person who died (optional)
    place = "l1",              -- place reference (optional)
    witnesses = {"p2"},        -- array of refs, a count, or nil
    cause = "r0",              -- optional parent id(s) of this fact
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
bereaved and `victim` is the person lost. For `defended`, `actor` defended
`place` against `target`.

### Report (propagation, rumour or witness account)

```lua
{
    kind = "report",           -- aliases: propagation, rumour, rumor, gossip
    id = "r1",
    fact = "f1",               -- fact id, or an inline fact table
    witness = "p2",            -- named source; aliases: via, source
    holder = "f1",             -- who now knows / repeats it; aliases: knownBy, to
    confirmed = true,          -- false or nil = unconfirmed rumour
    claim = "you took the money", -- used when fact is missing/unresolved
}
```

`confirmed=true` means a verified/confirmed account, normally from the named
witness. A named witness alone does not set it: omitting `confirmed` yields
the conservative rumour wording. `claim` is a lower-case clause used only as
a fallback when the referenced fact cannot be resolved.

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
    date = "Day 12, 14:30",    -- only when ctx.date was given
    basedOnRumour = true,      -- only on a decision with an unconfirmed cause
}
```

Exports of `require("./causality")` (or the packaged library):

- `C.present(input, context) -> {line,...}` — accepts a single record, an
  array of records, or a chain; always returns at least one non-empty line.
- `C.line(record, context) -> line` — first line for one record.
- `C.fact(fact, context)`, `C.report(report, context)`,
  `C.decision(decision, context)` — single-record conveniences.
- `C.chain(chain, context) -> {line,...}` — same as `present` for a chain.
- `C.aggregate(facts, context) -> {line,...}` — same grouping as `present`
  for a list of facts.
- `C.fromMemory(entry)` — provisional adapter from the memory-core fact shape
  `{id,type,at,actor?,target,place?,district?,value?,note?,cause?,witnesses?}`
  to the normalized fact, plus the same adapter for report/decision records.
  This is the only function that knows memory-core field names; no memory
  module is imported. `M.explain(fact)` stays a memory-core concern.
- Data: `C.version`, `C.factKinds`, `C.tones`, `C.limits`
  (`C.limits[channel] = {title,body,reason}` in UTF-8 bytes), `C.defaultChannel`.

Parent ids: a fact's `parents` are its optional `cause` ids; a report's parent
is its fact id; a decision's parents are all its cause ids; an aggregate's
parents are every fact id it represents. Missing ids get deterministic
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
| `defended` | Front defended | You defended Vespucci Arcade against Kolt. | Kolt failed to take Vespucci Arcade. | positive |
| `betrayal` | Betrayal recorded | You betrayed Élodie at the docks. | Élodie will remember the broken trust. | negative |
| `humiliation` | Humiliation recorded | You humiliated Kolt at Vespucci Arcade. | Kolt will remember the humiliation. | negative |
| `interrogation` | Interrogation recorded | You questioned M7 at the docks. | Answers were demanded from M7. | info |
| `recruitment` | Recruitment recorded | You recruited Élodie at the docks. | Élodie will remember who made the offer. | positive |
| `loss` | A loss to remember | Élodie lost François. | Élodie blames you. (no actor: Élodie will not forget.) | negative |

Optional place phrases are omitted when no place is known. `defended` without
a place says `a local front`; without a target it omits `against ...` and its
reason is `The front held.`

### Propagation: confirmed versus rumour

`<clause>` is the lower-case fact clause, for example
`you defended Vespucci Arcade against Kolt`.

| `confirmed` | Witness | Holder | Title | Body | Reason | Tone |
|---|---|---|---|---|---|---|
| true | Élodie | Kolt | Witness account | Kolt heard from Élodie that `<clause>`. | Named source: Élodie. | info |
| true | Élodie | — | Witness account | According to Élodie, `<clause>`. | Named source: Élodie. | info |
| true | — | Kolt | Confirmed report | Kolt received confirmation that `<clause>`. | Confirmed, but no source was named. | info |
| true | — | — | Confirmed report | It is confirmed that `<clause>`. | Confirmed, but no source was named. | info |
| false/nil | Élodie | Kolt | Rumor reaches Kolt | Rumor from Élodie reaches Kolt: `<clause>`. | Unconfirmed; attributed to Élodie. | rumour |
| false/nil | Élodie | — | Unconfirmed rumor | A rumor attributed to Élodie says `<clause>`. | Unconfirmed; attributed to Élodie. | rumour |
| false/nil | — | Kolt | Rumor reaches Kolt | An unconfirmed rumor reached Kolt: `<clause>`. | Unconfirmed; no source was named. | rumour |
| false/nil | — | — | Unconfirmed rumor | An unconfirmed rumor says `<clause>`. | Unconfirmed; no source was named. | rumour |

An unresolved fact reference uses the optional `claim` clause or
`something happened, but the details are unclear`. It still records the
referenced id as its parent and still uses the correct confirmed/rumour tone.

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

## 7. Repetition and anti-spam guidance

- Use `C.present(list,ctx)` on a tick's burst so consecutive same-key facts
  collapse before anything is filed or toasted. The existing
  `Notices.collect` window (`notices.luau:44-85`) is six seconds; align a
  memory burst to one tick or one short window, not a whole session.
- Never merge a rumour with a confirmed account: reports are not aggregated,
  and `confirmed` is part of their key.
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

## 8. Integration points (proposal only, not wired here)

1. **Packaging.** Add a small `causality` library (source
   `src/causality.luau`, packaged `lib/inperpetuity_causality.luau`, no
   requires) to `contracts.cjs` and `build.cjs`, or bundle it into `ui` /
   `content`. Its source is 27,399 bytes; the packaged compact form will be
   smaller. Do not add it to `people` or `crew`: after the baseline release
   build, `inperpetuity_people.luau` is 256,985 bytes and
   `inperpetuity_crew.luau` is 256,130 bytes against the 262,144-byte limit,
   while `content` is 216,861 and `ui` is 48,961. A new library is the
   recommended target.
2. **Runtime toast bridge.** In `runtime.luau:3669-3695`, when the memory bus
   yields a player-facing record, call
   `Causality.present(record,{channel="toast",names=...,place=...,date=...})`
   and pass `line.title`/`line.body` to `notify`. Add an optional `motif`
   (from `line.tone`) to the notice card or extend `notify`; do not overload
   `signal`. Store only pure data in the record; `rt.notices` stays local.
   Do not call the presenter every frame for an unchanged record: render once
   when the event is emitted or first displayed.
3. **News and feed.** Add memory topics (for example `Rumour="Rumours"`,
   `Memory="Word on the street"`) to `sim.luau:61-69`, otherwise `S.public`
   (`70-72`) will not pass a new `who` to `city.report`. A helper near
   `S.news` (`102-137`) can file
   `{who=line.kind, headline=line.title, text=line.body, context=line.reason,
   parents=line.parents, tone=line.tone, count=line.count}` through
   `S.fileReport` (`97-101`). For propagation use this news path, not
   `S.say`.
4. **Chronicle.** In `chronicle.luau:354-520` add a memory branch that keeps
   `e.headline=line.title`, `e.copy=line.body`, `e.context=line.reason`, plus
   `e.parents`, `e.tone`, `e.count`. `N.edition` (`294-318`) should treat
   memory articles by importance and dedupe an aggregate once, not per
   parent. `N.related` (`321-335`) only matches actor/place; add a causal link
   that follows `parents` so a decision can show its earlier report/fact.
   Pass the new fields into `v.news` in `runtime.luau:3147-3153`; the existing
   News panel already renders `context` muted at `display.luau:794`.
5. **Menus.** In `runtime.luau:2940` / `3101` the Person and Family views
   already receive `v.memory`. Add a short `Memory` note (rendered at
   `display.luau:908-925` or `familyview.luau:179-214`) from
   `Causality.line(latest,{channel="menu",...}).reason`. This gives the
   player a durable why after the toast is gone. `channel="menu"` keeps it
   within one or two lines.
6. **Front defence.** In `frontsui.luau:601-616` / `722-734`, keep the
   numeric `F.defend` result. When the defence succeeds and nearby actors are
   known in the interface, emit a `defended` fact with those witnesses and
   show the presenter line beside or instead of the bare `a.msg`; file the
   longer `news`/`chronicle` line through the memory helper. Do not make
   `fronts.luau`'s pure simulation depend on actors or on this module.
7. **Nicknames.** `connections.luau:73-98` `earn` and `26-72` `reason` already
   explain a nickname in the Person card (`display.luau:924`). A confirmed
   fact can select an existing bank or add a reason sentence; a rumour must
   not. Keep the nickname itself as the existing compact string; do not store
   a second list of facts in `w.links`.
8. **No new state in this slice.** The memory ring, event bus and save
   migration belong to memory-core. The presenter has no state, no handles and
   no write path; its lines are derived views that need not be saved.

## 9. Risks and decisions to settle

- **Memory-core schema.** `fromMemory` currently maps the announced fact shape
  and provisional report/decision shapes. When the bus's actual propagation
  and decision records are fixed, adjust only that adapter and the docs.
  Confirm whether `witnesses` are entity ids or display names, and whether a
  propagation carries `via`/`holder`/`confirmed` or a different vocabulary.
- **Player label and crew rename.** The presenter does not know "you". The
  caller must map the player entity to `"You"` or the crew name; grammar was
  written so past tense and modals work with either. A custom crew name may
  change width and agreement; check it in toast.
- **Meaning of `defended`.** Today `F.defend` is a front business defence;
  site raids use separate `Defend your turf`/`Raid` topics (`sim.luau:1278`,
  `1522`, `runtime.luau:3687`). Decide whether memory facts cover only fronts
  or both; the presenter is neutral (`actor`, `target`, `place`) and works
  for either. Emit the fact where witnesses exist, not in pure `F.daily`.
- **Truth of a witness account.** `confirmed=true` is a caller claim. A named
  witness is not proof; memory-core must decide when an account is verified.
  Omitting `confirmed` is intentionally treated as a rumour.
- **Ring eviction and parent ids.** A chronicle article may outlive the fact
  in the memory ring. Keep ids stable across save/reload, and decide whether
  the chronicle stores a label fallback for an evicted parent. The presenter
  only emits ids; it cannot recover a forgotten fact.
- **Spelling split.** The tone enum is `rumour` (the requested API name) while
  player copy uses US `rumor` to match existing lines such as
  `replies.luau:176`. If the project prefers one spelling everywhere, change
  the template literals in one place.
- **Toast budget validation.** The 88-byte body limit is derived from the
  existing 18 px/two-line layout and 372 px span (`notices.luau:227-248`), not
  from a new in-game measurement. Check long crew, gang and place names on
  the real font once wired. A rumour needs an explicit visual marker; the
  current motif set has none.
- **No new runtime wiring here.** `Run.luau`, `golden.luau`, `fronts.luau`
  and `contracts.luau` were run against the packaged baseline to confirm
  nothing moved. The new presenter is covered only by
  `tests/causality.luau` until the lead integrates it.

## 10. Verification

```text
luau source/tests/causality.luau        -> All 14 causal feedback tests passed
luau source/tests/Run.luau              -> All campaign tests passed 102
luau source/tests/golden.luau           -> All 4 Chantier 0 golden tests passed
luau source/tests/fronts.luau           -> All 54 business-front tests passed
luau source/tests/contracts.luau        -> All 6 Chantier 0 module contract tests passed
```

The causal suite covers every canonical fact kind and alias, witnesses
present/absent/unnamed, confirmed versus unconfirmed reports in all
witness/holder combinations, single and multiple decision causes, a
rumour-driven decision, aggregation and anti-spam ordering, every channel
budget with hostile long accented names, malformed/empty inputs, accent and
case preservation, UTF-8 clipping, the Memory adapter and entity-id leak
protection, the full worked chain, frozen-input purity and determinism.
