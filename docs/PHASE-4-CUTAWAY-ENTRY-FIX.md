# Phase 4 Stabilization — Cutaway and Building Entry

## Changes

- Replaced camera-distance alpha fading of building materials with an occupancy-driven opaque shell visibility switch. Only the building currently occupied by one or more citizens is revealed.
- Split exterior and interior geometry into separate per-building MultiMesh batches. Cutaway hides the exterior batch while keeping the floor and furniture visible.
- Roof signage and the interior light now follow the same reveal state.
- Removed the old alpha/cull-mode/outline-pass mutation path that could create dark silhouettes and unstable transparent depth sorting.
- Citizens now preserve their rendered position when entering and walk from the doorway to their assigned interior station instead of being teleported when the station is more than three units away.
- Citizens approaching the same building entrance receive deterministic visual queue offsets. This is presentation-only and does not alter simulation coordinates or navigation.

## Validation

- Added `tests/test_cutaway_entry.gd` for deterministic, unique, bounded entrance queue offsets.
- Source-level checks verified that exterior and furniture batches are separated, cutaway is driven by actual building occupancy, and the previous alpha-fade logic is absent.
- Godot runtime validation was not available in the build environment. The project still needs to be opened and run in Godot 4 to confirm parser/runtime behavior and visual results.

## Expected behavior

- Empty nearby buildings remain fully opaque when the camera zooms in.
- When a citizen is marked inside a building, that building's exterior shell is hidden as a unit; interior furniture and citizens remain visible without transparent shell fragments.
- When the last citizen leaves, the exterior shell is restored.
- Citizens at a shared entrance are visually spaced, then move from the entrance to their assigned station.
