# Changes made by Claude on top of the Hermes snapshot (ac.zip)

Sim (steps 4-5)
- World.drama() reads profiles (calm / balanced / chaos) from data/config.json -> drama.profiles; drama.profile picks one.
- justice_cases are saved/loaded; has_case(); an arrested citizen with no pending case is released (agent.gd).
- conflict_mult, crime_mult, event_mult hooks (social.gd, activities.gd, world_events.gd).
- director.gd: story_arcs() (love triangle, betrayal, feud, crime and punishment, murder case, corrupt mayor,
  downfall, rise and fall), kinds_of(), seed_score() (variety first).
- tools/scan_seeds.gd (-> out/seeds.md) and tools/compare_profiles.gd (-> out/profiles.md).

View
- stations.gd: interior stations for all 14 interior kinds; furniture chairs follow the same table.
- city_actors.gd: chibi citizens (x1.45), hair styles, thief hat + mask, status bubbles drawn from primitives,
  inside-building placement at stations, poses sit / fight / exercise / fall, staged mugging (victim falls).
- city_view.gd: roof signs per building type (hidden when the cutaway opens), flat painted ground with flowers,
  no grass shards, lighter trees, outline pass fades with the cutaway (it used to show as a dark slab).
- lighting.gd: softer shadows, brighter ambient, bluer sky.

Not verified here: FPS on the target PC, full test suite, per-kind rendering of school / hospital / bank / court.
After copying: open the project once in the Godot editor (or run `godot --headless --path . --import`) so the new
class Stations is registered.
