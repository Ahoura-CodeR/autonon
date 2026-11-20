# CIVITAS — شهر زنده

A living miniature society: 40 autonomous citizens in a colorful town, built with Godot 4.4 and GDScript. Brand direction: CIVITAS — «شهر زنده».
Citizens decide what to do from needs, personality, goals, memories, relationships and the economy.
Nothing about their stories is scripted; crises are introduced by you, reactions emerge.

> **Build status:** work in progress. Godot 4.4 headless runtime and regression tests pass; known limitations are listed in `docs/KNOWN_ISSUES.md`.

## Visual direction

CIVITAS uses a 3D city view, a perspective camera and a compact HUD for the event feed, inspector and simulation controls.

## Run

1. Install Godot 4.4 (standard build, no .NET).
2. `godot --path . --import` once (registers the `class_name` scripts), or just open the project in the editor.
3. Press F5 (main scene: `scenes/main.tscn`).

## Controls

| Key / mouse | Action |
|---|---|
| Space | pause / resume |
| 1 / 2 / 3 / 4 / 5 | speed 1x / 2x / 5x / 10x / 20x |
| Left click | select citizen or building (inspector on the right) |
| Wheel, middle/right drag, WASD / arrows | zoom, pan |
| F | follow the selected citizen |
| N | always show names |
| Tab | trends chart |
| E | crisis menu (food shortage, supply disruption, export slump, layoffs, storm, heatwave) |
| R | text report (exportable as Markdown) |
| F5 / F9 | quick save / quick load |
| Esc | clear selection |

One in-game day is 1440 ticks (1 tick = 1 simulated minute). At 1x a tick takes 0.3 s (`sim.seconds_per_tick` in `data/config.json`).

## Run an experiment

Interactive: let the city run for a few days, press **E**, trigger *Crop blight*, watch citizens (feed on the left, inspector, charts), press **R** for the report with before/during/after tables.

Headless (no window):

```
godot --headless --path . -s res://tests/run_experiment.gd -- --seed 7 --days 16 --event food_shortage --event-day 6
```

Prints a report and writes `user://logs/experiment_<seed>.jsonl` and `user://reports/experiment_<seed>.md`.
Try other events with `--event supply_disruption | economic_downturn | layoffs | storm | heatwave`.

## Testing

```
godot --headless --path . --import
godot --headless --path . -s res://tests/run_tests.gd        # the in-process unit suite (fast)
godot --headless --path . -s res://tests/run_all.gd          # every suite; the only number that counts
```

`run_all.gd` runs `run_tests.gd` plus every `tests/test_*.gd` as its own child process, so a
feature test that was never wired in still counts. It exits non-zero if any suite fails and warns
about a suite that prints no summary line. Files in `tests/pending/` are excluded on purpose —
they call functions that do not exist yet (see `tests/pending/README.md`).

Checks: config, reachability of every door, clock, movement, need decay, 3 simulated days of actions, social links,
event log JSONL validity, money conservation, determinism per seed, save/load round trip, crisis trigger/expiry, 7-day run.

## Where files go (`user://`)

- Linux: `~/.local/share/godot/app_userdata/CIVITAS/`
- Windows: `%APPDATA%\Godot\app_userdata\CIVITAS\`
- macOS: `~/Library/Application Support/Godot/app_userdata/CIVITAS/`
- `saves/quicksave.json`, `logs/events_<seed>_<time>.jsonl`, `reports/*.md`

## Names

- **CIVITAS**: the only product name. It is `config/name` in `project.godot`, so it is also the
  window title, and it is the brand on screen (with the Persian tagline «شهر زنده · هر شهروند، یک داستان»).
- **Autonomous City**: the technical codename of the project (repository and design documents).
- **RootVoid**: the maker brand (channel and visual style), not a name inside the game.

`config/name` decides the `user://` folder, so renaming it leaves the old saves, settings and logs
behind. The product has been through two names: the folder is now `CIVITAS/`; data written as
`Autonomous City/` or `CIVITAS - شهر زنده/` is not picked up — move it under the new name if you want it.

## Architecture

`src/sim` is pure `RefCounted` code and never touches nodes, sprites or cameras; `src/view` and `src/ui` only observe it.

| File | Responsibility |
|---|---|
| `sim/world.gd` | state, tick loop, time, daily/hourly bookkeeping, save/load dictionaries |
| `sim/world_builder.gd` | initial population (personalities, homes, jobs) |
| `sim/world_events.gd` | global events (modify yields, prices, stocks, employment) |
| `sim/citizen.gd` | identity, traits, needs, relationships, bounded memory, death |
| `sim/agent.gd` | per-tick FSM: idle -> moving -> acting |
| `sim/decision.gd` | utility AI + goals (find job, save money, stock food, make friends, explore) |
| `sim/actions.gd` | action execution: travel phase, conditions, per-tick effects, completion |
| `sim/economy.gd` | prices, trade, wages, hiring/firing, exports, taxes, daily accounting |
| `sim/social.gd` | encounters, friendship, conflict, help, theft fallout |
| `sim/nav.gd` | AStarGrid2D wrapper |
| `sim/event_log.gd`, `sim/report.gd` | structured log (JSONL) and analytics |
| `sim/save_system.gd` | JSON save/load of plain data |
| `view/*`, `ui/*`, `main.gd` | rendering, lighting, camera, HUD, input, clock driver |

Everything random in the simulation uses one seeded `RandomNumberGenerator` stored in saves. Tunable numbers (needs, prices, wages, map, buildings, events) are in `data/config.json`.

## Known limitations

- Long-run economic balance remains unfinished: some wages remain unpaid in 14-day simulations.
- Citizens "know" a close friend's hunger (familiarity and friendship >= 30) without being told; a deliberate simplification.
- Loading a save starts a new JSONL log file; earlier log lines stay in the old file.
- No collision between citizens (they may overlap; the view spreads idle ones slightly).
- Citizens inside buildings are hidden, shown by window glow at night.
