# TOY — a laptop-sized model for exercising APP

`toy` is a small MPI/C++ stand-in for a coupled climate model. It exists so APP (timing, resolutions,
weak/strong scaling, trace cut) can be tested anywhere, without an HPC allocation, a model checkout or
a real release:

- **Timesteps.** It runs a plain `for (step …)` loop, so a trace has the repeating pattern that
  `magiccut/magicCut` cuts a single iteration out of.
- **Components.** The MPI ranks are split into component blocks, the way the EC-Earth 4 multiprogram
  layout splits them (`oifs=0-1 nemo=2-4 xios=5`).
- **Resolutions.** Each component sweeps its own grid every timestep, so `--grid` is the resolution
  and cost follows it.
- **Coupling.** Once per timestep the components exchange a value over `MPI_COMM_WORLD`, which is the
  coupling structure APP reports on.
- **Performance report.** Every run writes a report file with the wall time of each component and the
  SYPD of the run.

Everything runs in seconds on a laptop.

## Requirements

An MPI C++ compiler and `make`: `mpicxx`, `mpirun`.

```bash
# Debian/Ubuntu
sudo apt install libopenmpi-dev openmpi-bin
# macOS
brew install open-mpi
```

With environment modules, load your machine's OpenMPI in `cfg/arch/local/toy/toy_{prod,trace}.env`
(one `case "$(hostname)"` branch per host; `bsceshub0*` ships loaded).

## Quick start

```bash
cd toy
make                             # mpicxx -O2 toy.cpp -o toy
./run.sh -p 4                    # 4 ranks, 2 components, 20 timesteps
cat toy-timing.output            # the performance report
```

```
[toy] 4 ranks, 2 components, 20 steps, dt 1800 s, work 200
[toy]   atmos    ranks 0-1 (2) grid 100000 cells (50000/rank)
[toy]   ocean    ranks 2-3 (2) grid 100000 cells (50000/rank)
[toy] ts   1/20 atmos=0.0470s ocean=0.0486s coupler=0.00160s step=0.0486s
...
[toy]   total    mean step 0.0482 s   wall 0.9648 s   sypd 102.440000
```

`run.sh` is only a wrapper: it builds the toy if the binary is missing and calls
`mpirun --oversubscribe -np <procs> ./toy "$@"` (`--oversubscribe` is added for OpenMPI, since a
laptop usually has fewer cores than the ranks you want to try).

## Options

| Option | Meaning | Default |
|---|---|---|
| `--components NAME[:RANKS],...` | Component blocks, in rank order. Without `:RANKS` the ranks are split evenly. | `atmos,ocean` |
| `--grid NAME:CELLS,...` | Grid points of each component — this is the resolution. | `100000` |
| `--steps N` | Timesteps to run. | `20` |
| `--dt SECONDS` | Simulated seconds per timestep, used for the SYPD. | `1800` |
| `--work N` | Grid sweeps per timestep per component: the cost knob. | `200` |
| `--report FILE` | Performance report path. | `toy-timing.output` |
| `--quiet` | No per-timestep output. | off |

A rank layout must add up to the `mpirun` rank count; the toy errors out otherwise.

## The performance report

`toy-timing.output` is a text file: `#` comment lines, a CSV summary, then the per-timestep series:

```
# TOY performance report
# generated: 2026-11-13T09:32:18
# steps: 5   dt: 1800.0 s   work: 200   simulated years: 0.00028539
# layout: atmos=0-1 ocean=2-3
#
# summary (seconds; sypd = simulated years per wall day)
component,ranks,first_rank,last_rank,cells,cells_per_rank,mean_step_s,min_step_s,max_step_s,wall_s,sypd
atmos,2,0,1,100000,50000,0.047036,0.046961,0.047151,0.235181,104.84512001
ocean,2,2,3,100000,50000,0.048173,0.047201,0.049136,0.240864,102.37131810
coupler,4,,,,,0.001253,0.000320,0.002191,0.006263,
total,4,0,3,,,0.048213,0.047224,0.049219,0.241162,102.24482359
Model speed excl overhead: 102.284953
# checksum: 2.000406e+00
#
# timeseries (seconds per timestep, max over the ranks of the component)
ts,component,seconds
0,atmos,0.047033
0,ocean,0.048570
0,coupler,0.001601
0,total,0.048606
```

- one row per component, one for the coupling exchange, one for the whole coupling loop;
- `mean_step_s` is the max over the component's ranks of its compute time, `wall_s` its sum over the
  run, so a component row answers "how fast would this component be on its own";
- the `coupler` row is the exchange as seen by the slowest rank, so it includes waiting for the
  components that finish earlier: a large value means the components are imbalanced, not that the
  exchange is slow;
- the `total` row is the wall time of the timestep loop (components run **concurrently** on their rank
  blocks, so it is not the sum of the component rows);
- `Model speed excl overhead:` is the exact string the EC-Earth 4 post-processing greps, so a hand
  written APP mapping can already read this file;
- `pandas.read_csv(path, comment="#", nrows=4)` reads the summary rows directly; the series below
  them is not commented, so `nrows` is what stops the read at the summary.

## Simulating resolutions and scaling

Strong scaling — same grid, more ranks:

```bash
for p in 2 4 8; do ./run.sh -p $p --steps 10 --report strong-$p.output --quiet; done
```

Weak scaling — grid grows with the ranks, so `cells/rank` stays constant and the step time should
stay flat until the machine runs out of cores:

```bash
for p in 2 4 8; do
    ./run.sh -p $p --steps 10 --grid atmos:$((25000*p)),ocean:$((25000*p)) \
        --report weak-$p.output --quiet
done
```

A higher resolution is just a bigger grid: `--grid atmos:30000,ocean:150000` next to
`--grid atmos:120000,ocean:600000`.

## Cost knob

One cell sweep costs roughly 5 ns, so

$$\text{step time} \approx \text{work} \times \text{cells/rank} \times 5\,\text{ns}$$

With the defaults (`--work 200`, 50 000 cells/rank) a timestep takes ~0.05 s, i.e. a 20-timestep run
finishes in ~1 s. To get SYPD values in the range of a real model (1–30), raise `--work`: about
`--work 4000` gives ~1 s per timestep, so SYPD ≈ 5, at ~20 s per 20-timestep run. Keep in mind that
`mpirun` startup is a fixed 1–5 s, which dominates very short runs.

## Traces (Extrae / Paraver / magicCut)

```bash
make EXTRAE=1
```

That is the same source compiled with the instrumentation the Fortran models get
(`-g -finstrument-functions`), so Extrae records the entry and exit of every function and the ones
named in `cfg/trace/model/toy/extrae_functions.txt` become the trace's *function events*, which is
what `magiccut/magicCut` uses as the reference to cut a single iteration. `-g` is not cosmetic:
Extrae resolves the function addresses through the symbol table, and without it the events are
dropped.

No Extrae library is linked: the binary is plain MPI and Extrae is picked up at run time when it is
`LD_PRELOAD`ed, exactly as APP's `trace.sh` does it, so the same binary runs on a machine without
Extrae.

`toy_timestep_begin` / `toy_timestep_end` bracket one timestep, `toy_component_step` brackets the
compute of a component and `toy_coupler_exchange` the coupling exchange; they are `extern "C"` and
`noinline` so that they survive as real symbols, and
`cfg/trace/model/toy/extrae_functions.txt` lists them in the format APP's
`generate_function_list.sh` expects (`nm <binary> | grep " T "`).

Inside the workflow, the preloaded library is `TRACING.EXTRAE.TRACING_LIB`, which the toy overrides to
`libmpitrace.so` in `core/jobs/model/toy/jobs.yml`: the global value is the Fortran wrapper
(`libompitracef.so`), because the tracing test was written for NEMO.

```bash
# once Extrae and Paraver are installed: start from the template the workflow fills in
# (cfg/trace/extrae.xml.tmpl, rendered by configure_extrae in cfg/trace/utils.sh)
cp ../cfg/trace/extrae.xml.tmpl extrae.xml   # replace HOME, TRACE_NAME, the ENABLED flags...
export EXTRAE_ON=1 EXTRAE_CONFIG_FILE=$PWD/extrae.xml EXTRAE_SKIP_AUTO_LIBRARY_INITIALIZE=1
export LD_PRELOAD=$EXTRAE_HOME/lib/libmpitrace.so
mpirun -np 4 ./toy --steps 20 --report traced.output      # produces toy.prv
magicCut toy.prv 3                                        # cut 3 timesteps
```

A toy trace has one component per rank block, so the cut can be checked per component the way
`trace_cut.sh` / `cut_trace()` do it in APP (one `.prv` per component, cut with the number of
timesteps in `TRACING.TRACE_STEPS`). The toy passes **1-based** task ranges to that cut
(`["atmos"]="1-2" ["ocean"]="3-4"`): paramedir numbers trace tasks from 1 while `mpirun` numbers ranks
from 0, and a 0-based range is not rejected — it silently cuts the wrong ranks and drops the function
events magicCut needs.

## Running it inside APP

The toy is a first-class APP model (`MODEL: toy`), wired into the workflow the same way as the real
ones, so a whole experiment runs on one machine through the reserved `local` Autosubmit platform:

```bash
autosubmit expid -min -H local -d "toy on laptop" \
  --git_as_conf autosubmit/configuration/bootstrap.yml \
  -repo "https://github.com/BSC-ES/automatic-performance-profiling" -b "master"
```

Then select the model in `<AS_ROOT>/<expid>/conf/minimal.yml` (the generated file already sets
`CUSTOM_CONFIG: '%PROJDIR%/autosubmit/configuration/bootstrap.yml'`):

```bash
sed -i "/HPCARCH: .*/a \ \ MODEL: toy" conf/minimal.yml
autosubmit create <expid>
autosubmit run <expid>
```

The repository is cloned into `<AS_ROOT>/<expid>/proj/` and is what the `local` platform reads, so a
repository change needs the clone refreshed (`rm -rf` it and `autosubmit create <expid>` again).

What the workflow uses:

| Piece | Where |
|---|---|
| Model configuration (`COMPONENTS`, tests, processes, steps) | `autosubmit/configuration/user/model/toy/proj.yml` |
| Grid of each resolution | `configurations/model/toy/resolutions.sh` |
| Job chain per test | `autosubmit/configuration/core/jobs/model/toy/jobs-<test>.yml` |
| `run_toy` / `post_toy` | `autosubmit/templates/models/toy/{run,post}.sh` |
| Build settings per arch | `cfg/arch/<platform>/toy/toy_{prod,trace}.env` |
| User-function list for tracing | `cfg/trace/model/toy/extrae_functions.txt` |
| `local` platform | `autosubmit/configuration/core/platforms/LOCAL.yml`, `cfg/env/local/environment.env` |
| Report parser | `cfg/parser/src/models/toy.py` (`toy-timing` format) |

Tests shipped: strong scaling (`T42` with 2, 4 and 8 processes), weak scaling (`T21`, `T42`, `T85`,
disabled by default like in every model), compilation efficiency (`toy_prod` vs `toy_trace`) and
tracing (`toy_trace`). Tracing needs Extrae and Paraver: comment the `jobs-tracing.yml` line of
`autosubmit/configuration/bootstrap.yml` when the machine does not have them.

The users guide page `docs/source/users_guide/configure_toy.rst` has the full walkthrough.
