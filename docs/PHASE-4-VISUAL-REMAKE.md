# Visual Remake — Building Architecture and Surface Materials

## Scope

This pass addresses the visual regression reported after the cutaway/entry stabilization. It does not change simulation behavior, navigation, citizen needs, or the phase roadmap.

## Changes

- Replaced the single solid facade box with separate back/side/front wall sections and a real doorway aperture. The old door was a shallow box placed on top of a completely solid facade, so it could not read as an actual entrance.
- Added a distinct door assembly (recess, jambs, header, timber leaf, inset panels, handle, threshold). It is batched separately from the exterior shell, so cutaway can hide the shell without deleting the visible entrance.
- Door position is derived from the configured simulation door tile. North-facing entrances are supported as well as south-facing entrances; the current map contains both.
- Opaque architectural materials now use opaque depth drawing rather than alpha transparency. This avoids transparent sorting/depth artifacts on walls and roofs while cutaway continues to use visibility switches.
- Reworked asphalt, concrete, grass, plaster and roof procedural textures with tileable multi-scale variation. Added a subtle wood-grain texture for doors.
- Visual building placement uses the lot footprint (`zone`) rather than treating the collision footprint (`solid_rect`) as the render footprint. This prevents collision-only geometry from silently shrinking the visible building.

## Scale assessment

The map uses one world unit per tile. Typical houses occupy 5x4 tiles and the new entrance width is clamped to 0.82–1.12 world units. The citizen rig is scaled independently. The existing footprint has enough room for a legible entrance; enlarging the entire city would also alter road widths, navigation, station positions and traffic clearances, so global map scaling was not justified by the evidence.

## Validation

- Added `tests/test_building_visuals.gd` to check entrance-side resolution, doorway fit and procedural texture generation.
- JSON/config and source-level structural checks were run in the packaging environment.
- Godot runtime parsing and visual rendering were not run in this environment. The new test should be included in `tests/run_all.gd` automatically and run with the project's documented headless command.
