class_name Agent
extends RefCounted
## Per-tick finite state machine for one citizen: idle -> moving -> acting.
## Decisions are re-evaluated when idle, and periodically while doing something interruptible.


static func step(c: Citizen, w: World) -> void:
	c.prev_pos = c.pos
	c.update_needs(w)
	if not c.alive:
		return
	if c.state == "arrested":
		if w.has_case(c.id):
			return
		c.state = "idle"      # the case was lost (old save, dead judge): never leave anyone frozen
		c.inside = false
	if Society.jailed(c, w) or c.jail_until > 0:
		Society.jail_step(c, w)
		return
	match c.state:
		"moving":
			Actions.move_step(c, w)
		"acting":
			Actions.tick(c, w)
	var due := c.state == "idle"
	if not due and w.tick >= c.next_decide and Actions.is_interruptible(c):
		due = true
	if due:
		_decide(c, w)


static func _decide(c: Citizen, w: World) -> void:
	var best := Decision.choose(c, w)
	c.next_decide = w.tick + int(w.sm("decision_interval")) + c.id % 5
	if best.is_empty():
		return
	if c.state != "idle":
		if Decision.same_action(c, best):
			return
		Actions.cancel(c, w)
	Actions.begin(c, w, best)
