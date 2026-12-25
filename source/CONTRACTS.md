# Perpetuity Luau module contracts

The runtime is split into libraries because VISE limits each Luau module to
262,144 bytes. Size is not the only boundary: every packaged module has an
owner, a declared dependency list and a public surface. The machine-readable
list is [contracts.cjs](contracts.cjs); the executable checks are
[tests/contracts.luau](tests/contracts.luau).

| Artifact | Role | May require |
|---|---|---|
| `InPerpetuity.luau` | Runtime orchestrator | `crew`, `people`, `content`, `ui`, `markers` |
| `lib/inperpetuity_crew.luau` | Personnel, economy, catalogue, journal | — |
| `lib/inperpetuity_options.luau` | `{features, options}` | — |
| `lib/inperpetuity_fronts.luau` | Fronts/homes/garages data and simulation | — |
| `lib/inperpetuity_fronts_ui.luau` | Fronts interface: bank bridge, menus, pins, notices, doors | `fronts` |
| `lib/inperpetuity_markers.luau` | Map marker controller `{mapMarkers}` | — |
| `lib/inperpetuity_people.luau` | People/world facade | `options`, `crew`, `fronts_ui` |
| `lib/inperpetuity_content.luau` | Contracts, mail, chronicle, raids, services | `crew`, `people`, `fronts` |
| `lib/inperpetuity_ui.luau` | `Display` renderer | `crew`, `people`, `content` |

## Fronts: simulation and interface

`src/fronts.luau` is the headless contract. It owns the catalogues, validation,
packing, ownership rules, daily rival moves, laundering, payouts and the pure
HUD card presenter `F.card`. It reads no global `vise`, calls no native
function and never calls the interface. Its inputs are the state table, the
world catalogue and explicit callbacks. It exports the table `F` through
`{fronts=F}`.

The interface lives in `src/frontsui.luau` and reads only these public
simulation fields:

- data: `catalog`, `kinds`, `homes`, `garages`, `homeHasGarage`,
  `homeDistrictValues`, `homeFilterDefs`, `defaultHomeFilters`;
- rules: `money`, `kind`, `available`, `homeRent`, `homesSummary`,
  `homeGarages`, `garagesSummary`, `garageHasCars`, `trade`, `baseCap`,
  `stock`, `ensure`, `levels`, `baseDefense`, `gangDefense`, `attackCost`,
  `securityCost`, `upkeepOf`, `upkeep`, `defense`, `playerForce`, `protect`,
  `gangAssets`, `gangFronts`, `ownerOf`, `pick`, `relation`,
  `adjustRelation`, `valid`, `pack`, `unpack`, `steal`, `daily`, `payNoon`,
  `earn`, `lose`, `summary`, `accrue`, `noonWait`, `card`;
- limits and identity: `cashCap`, `sellShare`, `noonSecond`, `trickle`,
  `startFunds`, `theftShare`, `guardCost`, `guardWage`, `bankBucket`,
  `maxLevel`, `rentRate`.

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
   BuckMe payout and arrears. `F.accrue` may only mint strip receipts; rents
   and base income enter at noon; fees and upkeep are the only expenses.

## Map markers

`src/markers.luau` exports one factory:
`mapMarkers(vise, Nav, C, log, S, cfg)`. It returns a controller used by the
runtime. The packaged `inperpetuity_markers.luau` embeds the emblem artwork it
needs, so it has no dependency on `content` or any other mod library. The
correspondence library no longer exports `mapMarkers`; headless marker tests
load the markers library directly.

## Options and display

`inperpetuity_options.luau` exports `{features, options}` and has no runtime
dependency. `inperpetuity_ui.luau` exports `Display` (`useGroups`, `order`,
`tabCount`, `noticeCount`, `draw`). The people facade re-exports both.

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
  `luau source/tests/contracts.luau`, `luau source/tests/golden.luau`,
  `luau source/tests/Run.luau`, `luau source/tests/fronts.luau`.
