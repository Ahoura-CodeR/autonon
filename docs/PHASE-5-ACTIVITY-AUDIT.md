# Phase 5 — Activity, Targeting, and Animation Integrity

> **Not merged.** The behaviour below was designed and written down, but it never landed in `src/`:
> `Activities.select_target` does not exist. `tests/pending/test_activity_targeting.gd` is the test
> that calls it; it is excluded from `run_all.gd` until the function does. Read the rest of this
> file as a design note, not as a description of the running build.

## Scope

This phase starts from the Phase 4 archive and strengthens the existing simulation/activity pipeline. It does not replace the utility AI or the procedural character rig.

## Audit findings

- The project already had 69 data-driven activity definitions spanning base, work, study, leisure, social, crime, health, family, and travel categories.
- Crime presentation inferred a victim independently by nearest-neighbour distance. Crime resolution separately selected a nearby citizen at completion. The two could disagree, and the staged victim did not receive a simulation state change.
- Job presentation selected a job activity using `world.tick % hit_count`. As a result, a worker's held prop/effect could change every simulated minute. Broad venue matches also allowed unrelated job poses to be selected for workers in shared building types.
- Several configured occupations had no dedicated job activity presentation, so they inherited generic or unrelated work visuals.
- Action arrival did not consistently reject stale/missing building references before dereferencing them.

## Changes

1. Crime activities that have a direct person target (`fight`, `steal`, `pickpocket`, `scam`, `murder`) now select and persist a target when the actor arrives.
2. The renderer stages only the persisted target. It no longer invents a victim by proximity.
3. The selected target receives a finite `reaction` action state. This interrupts the target's previous activity through the normal cancellation path, preserves building occupancy when applicable, and keeps the victim in a finite reaction through the active crime duration, then returns the citizen to decision-making.
4. Crime resolution uses that same persisted target. If the target is no longer valid, it does not silently substitute another nearby citizen.
5. Job activity selection is now filtered by the building's configured `job_title` and is stable for a world seed/building identity, not the live simulation tick.
6. The selected job activity ID is stored on the worker's current action. Pose, prop, and FX therefore stay consistent for the whole work shift and remain save-compatible through the existing serialized `act` dictionary.
7. Added dedicated job activity definitions for farmer, trainer, librarian, projectionist, prison guard, and judge. Existing activities were mapped to their matching configured job titles and venue types.
8. Missing building references now fail safely at action arrival/tick instead of being dereferenced by work or venue actions.
9. Continuous activity particles are stopped on state transitions, preventing steam/smoke/spark emitters from leaking after an activity ends.
10. Added `tests/test_activity_targeting.gd` for target persistence, finite reaction state, stable job visuals, catalogue metadata, and missing-venue handling.

## Activity catalogue after this phase

The catalogue now contains 75 entries. The rig maps catalogue semantics to its existing procedural pose set: idle, walk, work, eat, talk, sit, exercise, fight, fall, and sleep. Semantic catalogue poses such as cook/shop/study/drive/pray are translated to the closest supported rig pose while props and effects provide additional activity readability.

## Explicitly not claimed as complete

- This phase does not add a full paired-actor invitation protocol for dates, romance, or family activities. Those activities still need a dedicated multi-agent coordination pass.
- Hospital visits currently use the existing health/activity mechanics and a venue pose; a full doctor-patient treatment encounter with staff assignment and treatment animation remains future work.
- Arson, vandalism, and some other world-impact activities still need richer persistent world-state visuals (e.g. repairable damage, fire response, cleanup).
- The current rig remains procedural. Imported skeletal animation clips and animation blending are not introduced here.
- Godot runtime tests were not executed in this environment because no Godot executable is installed. The new test is included for execution in Godot 4.


## Phase 6 follow-up

Phase 6 adds a simulation-owned paired-action rendezvous for date, confession, kiss, gift, invite-home, marriage, and divorce. Both citizens share a venue, action identity, start gate, and duration; interruption or route failure tears down both sides, and the non-lead participant waits for the lead to commit the result exactly once. Marriage/divorce are enabled as paired activities and update reciprocal spouse IDs. Murder keeps its selected victim ID through the non-graphic fall/reaction and death resolution.

The paired protocol is a foundation, not a claim that every service interaction is complete: doctor/patient treatment, teacher/student lessons, and cafe/restaurant server assignment still require their own role-specific simulation rules.
