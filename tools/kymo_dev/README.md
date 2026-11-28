# Development scripts for the kymograph tools (not used by the course)

Experiments of November 2026 toward better kymographs for notebook 04 (called 05b in 2026). They are **not** loaded by any
notebook. Status and plan: see the notes below.

* `batch_kymos.jl`, `extend_end.jl` — how the 46 kymographs of `data/kymographs_movies/` were extracted
  from Mireia Andreu-Carbó's raw movies (not in the repository, 1.6 GB each), then lengthened at the tip end.
* `ref_viterbi.jl`, `ref_events.jl` — the automatic tracing currently in `reference_traces.csv`.
* `sawtooth.jl` — a new tracer: constant-speed growth, fast shrinkage, penalties per event.
* `eval_lib.jl`, `tune.jl`, `overlay.jl` — comparison with the hand tracings saved in `data/movies/`
  (`traces.csv`, `seeds.csv`): edge error and event counts.
* `perline.jl`, `register2.jl`, `seeds.jl`, `crops.jl` — channel 2 (seeds) of the raw movies.

Results (vs 41 hand-traced movie kymographs): the current tracing has a median edge error of 0.96 µm
and misses ~20 % of catastrophes; the sawtooth tracer reaches 0.34–0.52 µm but does not yet count
events better. Channel 2 is imaged one frame in 20 and is aligned with channel 1; it places the seed
within 6 px of the hand-placed seed in 17 of 27 kymographs. Next step: extract kymographs starting
from the seeds (channel 2), on both sides of each seed, then trace them with the known seed.

The scripts expect `REPO` (this folder) in the environment and use `PNGFiles`, `ColorTypes`,
`FixedPointNumbers` (not in the course environment). Paths to scratch folders may need adapting.
