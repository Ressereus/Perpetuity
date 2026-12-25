// Machine-readable packaging contract for the Luau modules.
// build.cjs consumes this manifest: every listed artifact must exist, stay
// below maxBytes and keep its declared runtime dependencies in the release.
// The behavioural half of these contracts lives in tests/contracts.luau.
"use strict";

const maxBytes=262144;

const modules={
  main:{
    file:"InPerpetuity.luau",
    role:"Runtime orchestrator. Wires the libraries and starts VISE; contains no extracted feature code.",
    requires:["crew","people","content","ui","markers","memory","causality"],
  },
  crew:{
    file:"lib/inperpetuity_crew.luau",
    role:"Personnel, economy, world catalogue, journal and crew systems.",
    requires:[],
  },
  options:{
    file:"lib/inperpetuity_options.luau",
    role:"Per-save feature switches and option rows. Exports {features,options}.",
    requires:[],
  },
  fronts:{
    file:"lib/inperpetuity_fronts.luau",
    role:"Fronts, homes and garages data plus the headless simulation. Exports {fronts=F}; F has no VISE callback or menu method.",
    requires:["memory"],
  },
  fronts_ui:{
    file:"lib/inperpetuity_fronts_ui.luau",
    role:"Fronts interface: bank bridge, purchases, pins, menus, notices and native door leases. Extends the simulation table through its public fields.",
    requires:["fronts","memory"],
  },
  markers:{
    file:"lib/inperpetuity_markers.luau",
    role:"Self-contained map marker controller with its emblem artwork. Exports {mapMarkers=function}.",
    requires:[],
  },
  memory:{
    file:"lib/inperpetuity_memory.luau",
    role:"Pure headless memory bus: typed facts, bounded per-entity rings and queue, deterministic witness propagation and canonical pack/unpack. Exports {memory=M}.",
    requires:[],
    maxBytes:maxBytes,
  },
  causality:{
    file:"lib/inperpetuity_causality.luau",
    role:"Pure headless player-feedback presenter: turns typed facts, witness reports, rumours and motivated decisions into bounded readable lines for toast, feed, news, menus and chronicle. Exports the presenter table.",
    requires:[],
    maxBytes:maxBytes,
  },
  people:{
    file:"lib/inperpetuity_people.luau",
    role:"People and world facade. Re-exports options, the extended fronts table and the other shared libraries.",
    requires:["options","crew","fronts_ui","memory"],
  },
  content:{
    file:"lib/inperpetuity_content.luau",
    role:"Contracts, correspondence, chronicle, raids and services. Uses the fronts simulation only, never its interface.",
    requires:["crew","people","fronts","memory"],
  },
  ui:{
    file:"lib/inperpetuity_ui.luau",
    role:"Display renderer with the embedded pure Bases presenter. Exports Display directly; Display.bases.project is a pure projection with no VISE, native, RNG or mutation.",
    requires:["crew","people","content"],
  },
};

module.exports={maxBytes,modules};
