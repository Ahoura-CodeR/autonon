# CIVITAS — شهر زنده

A living miniature society: 15 autonomous citizens in a colorful town, built with Godot 4.4 and GDScript. Brand direction: CIVITAS — «شهر زنده».
Citizens decide what to do from needs, personality, goals, memories, relationships and the economy.
Nothing about their stories is scripted; crises are introduced by you, reactions emerge.

> **Build status:** visual redesign pass 1. The project still requires a local Godot 4.4 parse check and runtime test before publication.

## Visual direction

CIVITAS uses a warm natural palette, forest-dark interface panels, ivory typography and a compact broadcast-friendly HUD. The city remains readable while the event feed, inspector and simulation controls occupy predictable screen zones. The current map renderer is 2D top-down with dimensional building illustration; a true isometric conversion is a separate rendering milestone, not claimed as complete.

## Run

1. Install Godot 4.3 or newer (standard build, no .NET).
2. `godot --path . --import` once (registers the `class_name` scripts), or just open the project in the editor.
3. Press F5 (main scene: `scenes/main.tscn`).

## Controls

| Key / mouse | Action |
|---|---|
| Space | pause / resume |
| 1 / 2 / 3 / 4 | speed 1x / 2x / 5x / 10x (HUD buttons too) |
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

## Visual direction

CIVITAS uses a warm natural palette, forest-dark interface panels, ivory typography and a compact broadcast-friendly HUD. The city remains readable while the event feed, inspector and simulation controls occupy predictable screen zones. The current map renderer is 2D top-down with dimensional building illustration; a true isometric conversion is a separate rendering milestone, not claimed as complete.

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
godot --headless --path . -s res://tests/run_tests.gd
```

Checks: config, reachability of every door, clock, movement, need decay, 3 simulated days of actions, social links,
event log JSONL validity, money conservation, determinism per seed, save/load round trip, crisis trigger/expiry, 7-day run.

## Where files go (`user://`)

- Linux: `~/.local/share/godot/app_userdata/Autonomous City/`
- Windows: `%APPDATA%\Godot\app_userdata\Autonomous City\`
- macOS: `~/Library/Application Support/Godot/app_userdata/Autonomous City/`
- `saves/quicksave.json`, `logs/events_<seed>_<time>.jsonl`, `reports/*.md`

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

- Not executed in Godot yet (see status). Economy balance is tuned by reasoning, not by measurement.
- Citizens "know" a close friend's hunger (familiarity and friendship >= 30) without being told; a deliberate simplification.
- Loading a save starts a new JSONL log file; earlier log lines stay in the old file.
- No collision between citizens (they may overlap; the view spreads idle ones slightly).
- Citizens inside buildings are hidden, shown by window glow at night.

## Visual pass — CIVITAS

This package includes a presentation polish pass for the existing Godot 4 project:
- refined forest-green / warm-stone palette;
- subtle deterministic ground grain and sidewalk/road surface detail;
- layered building contact shadows and more finished house windows/facade trim;
- fuller tree canopies and softer citizen ground-contact shading;
- warmer dusk/night lighting;
- refreshed CIVITAS application icon.

The simulation logic and citizen decision systems are intentionally unchanged in this visual pass.

Open `project.godot` with Godot 4.4. The archive has not been run in the Godot editor in this environment, so please treat this as a source-level visual update rather than a verified engine build.
