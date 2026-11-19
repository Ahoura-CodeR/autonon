# Phase 3 — Surface materials and quality profiles

## Delivered

- Added five deterministic, runtime-generated surface families: asphalt, concrete, grass, plaster and roof tile. They require no downloaded assets or third-party dependencies.
- Applied textured asphalt and concrete to the road/sidewalk batches, grass to the terrain, and plaster/roof surfaces to procedural building shells. Existing building palette colours remain the tint, so the material pass does not erase architectural colour variation.
- Added mipmaps and repeat sampling for the surface maps. The roof map is neutral grayscale so each building's configured roof colour remains authoritative.
- Replaced the former two-state quality toggle with Low / Medium / High profiles:
  - **Low:** 64px surface maps, linear filtering, no dynamic street lamps, no fog, no glow, no directional shadows.
  - **Medium:** 128px maps, mipmapped linear filtering, up to 4 nearby street lamps, fog enabled, glow and directional shadows disabled.
  - **High:** 256px maps, anisotropic mipmapped filtering, up to 12 nearby street lamps, fog, glow and directional shadows enabled.
- `Q` cycles all three profiles and persists the choice. Existing settings files are migrated: their old `1=High` value is not misread as the new Medium tier.
- Added `tests/test_surface_quality.gd` for texture dimensions and profile cycling.

## Scope and limitations

- Textures are generated procedurally at startup/profile changes; there are no external image assets to import.
- This phase does not replace the procedural building meshes or add normal maps. The goal is to introduce surface-frequency detail without changing the simulation or increasing per-object draw calls.
- Runtime/Godot tests still need to be run in a Godot 4.4 installation. The engine executable is not present in this environment, so the new GDScript test and full project startup could not be executed here.

## Verification record

- Archive/source checks: project tree and JSON configuration parse successfully; new source files are present; quality constants and legacy-settings migration are present.
- Runtime checks: **not executed** because no Godot executable is installed in the work environment. Run `godot --headless --path . --import` and then `godot --headless --path . -s res://tests/test_surface_quality.gd` on Godot 4.4 to validate engine parsing and resource creation.
