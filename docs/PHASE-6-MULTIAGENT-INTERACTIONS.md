# Phase 6 — Multi-agent interaction state

> **Not merged.** Nothing below exists in `src/` yet: `Actions.PAIRED_ACTIVITIES`,
> `Actions._try_start_pair` and `Actions._attach_counter_service` are all absent.
> `tests/pending/test_paired_interactions.gd` is the test that calls them; it is excluded from
> `run_all.gd` until they exist. Read the rest of this file as a design note, not as a description
> of the running build.

## Implemented

- Added a shared rendezvous protocol for date, confession, kiss, gift, invite-home, marriage, and divorce. Both citizens travel to one selected venue, wait for the other participant, start with one duration, and cannot independently abandon the interaction once it has started. Only the lead commits the result; the second participant waits, preventing duplicate relationship changes or duplicate event logs.
- Enabled marriage and divorce in the activity catalog. Marriage writes reciprocal `spouse` IDs and divorce clears both IDs.
- Added synchronized verbal arguments with a conflict-based counterpart and deterministic relationship consequences on both participants. Physical fights remain a separate crime/reaction path and now also damage both sides of the relationship.
- Added a dedicated procedural kiss pose; paired participants face one another using their persisted target IDs.
- Added a doctor/patient treatment encounter. A patient can only start a hospital visit when an on-shift doctor/nurse is working at that hospital. The provider keeps their original work action and wages while a linked service overlay drives the treatment animation. If the provider leaves or the encounter is cancelled, the patient's encounter is cancelled too.
- Added teacher/student lesson encounters using the same provider-overlay pattern and the existing school/teacher job activities.
- Added explicit cafe/market customer-to-worker service links for `eat_out` and `buy_food`. The server receives a short serving overlay while retaining the underlying work shift; cancellation or completion removes the overlay.
- Murder keeps its selected victim ID from the simulation action through the non-graphic fall reaction and the mortality/death resolution. The view labels the reaction as an attack; the death outcome remains controlled by the simulation's configured mortality and daily cap.

## Deliberate boundaries

- This phase adds the shared state and concrete role logic above; it does not claim full multi-stage dialogue trees, consent negotiation, imported skeletal animation clips, or a full emergency-response/forensic chain for murder.
- Teacher/student is a lesson encounter, not a complete school timetable or classroom roster system.
- Doctor/patient uses the existing health activity's treatment effect and job presence; it is not a diagnostic system with multiple procedures or medicine inventory.
- Fight/argument and murder remain separate event types. Murder is non-graphic and its mortality is configuration-driven.

## Validation

- Added `tests/test_paired_interactions.gd` for synchronized starts, one-time resolution, marriage/divorce state, pair cancellation, doctor/patient provider overlays, cafe service links, and murder death resolution.
- Updated the activity catalog count assertion to 69 activities (`data/activities.json` holds 69).
- Godot runtime execution remains unverified in this environment because no Godot executable is installed. Static structure/JSON/archive checks are performed separately; they are not substitutes for running the project in Godot.
