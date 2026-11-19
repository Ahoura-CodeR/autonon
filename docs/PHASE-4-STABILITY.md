# Phase 4 — Citizen visibility and interaction stability

## Scope

This phase is intentionally limited to the existing simulation and presentation paths. It does not add new activity types, social systems, or animation sets.

## Changes

- World-space citizen labels and status bubbles now respect depth testing. They no longer render through opaque roofs and walls as detached overlays; they become visible with the citizen when the building cutaway reveals the interior.
- The building cutaway now isolates and fades all exterior materials per building (including trim, windows, porches, and feature geometry), rather than fading only the main wall and roof. Interior furniture retains opaque materials, and shared materials used by other buildings or the city are not modified.
- Indoor citizens are selectable when visible. Picking no longer filters out every citizen whose `inside` flag is true.
- Camera-follow and other position queries use the actual rendered actor transform when available. Indoor follow now targets the assigned bed, table, desk, or workstation rather than the building centre.
- Interior station overflow no longer wraps every extra citizen onto the first furniture slots. A deterministic bounded fallback layout spreads additional occupants through the room.
- Navigation now resolves a blocked or unreachable destination to a nearby reachable tile within a small radius. It never teleports citizens; fully disconnected destinations still fail cleanly. This also recovers stale destinations from saved actions.
- Added `tests/test_actor_stability.gd` for deterministic, bounded overflow station placement and `tests/test_navigation_recovery.gd` for blocked and disconnected destinations.

## Verification limits

The project was statically inspected and the patch was checked for expected source changes. The Godot executable is not installed in this environment, so the GDScript suite and an interactive visual pass could not be run here. In particular, depth sorting and the cutaway must still be visually checked in Godot 4.4 / GL Compatibility on the target machine.

## Deferred

New work/date/romance/crime/hospital/restaurant animation sequences and broad behaviour-system changes remain out of scope until the existing citizen rendering and movement issues are stable.
