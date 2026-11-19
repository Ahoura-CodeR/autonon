# Phase 4 — Environmental Detail

## Scope

- Expanded public-venue dressing with benches, waste bins and planted features.
- Improved bench geometry with backs, legs and deterministic orientation variants.
- Added low-cost procedural bin and planter meshes.
- Kept tree foliage in the existing wind-shader MultiMesh path.
- Kept repeated static props batched through the existing MultiMesh collector, now keyed by both material and mesh so boxes and cylinders cannot be mixed in one batch.

## Correctness fix

The previous decor path created a translated child node for each lamp/bench, then sent geometry to a batch collector. The collector stored local transforms but emitted the resulting MultiMesh under the city root, discarding the child transform. Repeated props could therefore collapse toward the origin. Phase 4 now submits world-space transforms directly to the shared city batch and flushes it once. The batch key also includes mesh identity; the previous material-only key could combine box and cylinder instances and render them all using the first mesh in that batch.

## Simulation safety

- Decorative RNG remains separate from the simulation RNG.
- Prop placement is deterministic and does not perturb citizen or event randomness.
- Trees remain navigation obstacles; benches, bins and planters are decorative and do not alter the simulation's pathfinding model.
- New public-space props avoid occupied decoration tiles, solid building tiles and door approaches.

## Validation

Added `tests/test_environment_decor.gd` for deterministic placement, supported prop types, non-overlapping in-bounds positions, and tree navigation blocking. Godot runtime validation was not run in the authoring environment because no Godot executable is installed; run the test with:

```sh
godot --headless --path . --import
godot --headless --path . -s res://tests/test_environment_decor.gd
```
