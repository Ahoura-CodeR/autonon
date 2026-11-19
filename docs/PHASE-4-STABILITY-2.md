# Phase 4 — Stability follow-up (visual regression fixes)

## Scope

This patch responds to the reported in-game screenshots after the first Phase 4 delivery. It does not add new simulation activities or alter economy/AI decisions.

## Changes

- Cutaway now reveals at most one building: the occupied or actively approached building under the centre of the camera view. Previously every occupied building could have its exterior shell hidden simultaneously, making unrelated parts of a dense block disappear.
- Cutaway continues to use opaque visibility switches rather than alpha transparency. Roof/wall batches, their inverted-hull outline pass, and the roof sign are hidden together; interior furniture remains a separate visible batch.
- A building can begin revealing when a citizen is inside or is in the final 2.5 world units of its travel to that building's door. This covers the visible approach/entry interval rather than waiting for the activity's `inside` flag alone.
- The visual entrance queue is now a wider semicircle on the building's front (+Z) side. The previous full-circle queue put some waiting actors behind the facade and packed the group too tightly.
- Added deterministic checks for unique entrance offsets and their front-of-facade orientation.

## Verification limits

- Source-level checks and archive integrity checks were run.
- Godot is not installed in this environment, so GDScript compilation, headless test execution, and visual confirmation on Godot 4.4 / GL Compatibility remain unverified.
- The user must confirm the result in the engine, especially cutaway selection from different camera angles and buildings with multiple simultaneous visitors.
