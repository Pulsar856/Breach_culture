extends RefCounted
## Pseudopode éclaireur pilotable : révèle le terrain, reste attaché au réseau.


static func tether_distance(w: SimWorld, c: Vector2i) -> int:
	var best := 1 << 30
	for i in w.network.size():
		if w.network[i] == 1:
			var d := absi(c.x - i % w.width) + absi(c.y - i / w.width)
			if d < best:
				best = d
	return best


static func move(w: SimWorld, dir: Vector2i) -> Dictionary:
	if absi(dir.x) + absi(dir.y) != 1:
		return SimWorld.fail("unknown")
	if w.pseudopod_cooldown > 0:
		return SimWorld.fail("cooldown")
	var target := w.pseudopod + dir
	if not w.is_passable(target):
		return SimWorld.fail("not_passable")
	if tether_distance(w, target) > int(w.data.bal("pseudopod.tether")):
		return SimWorld.fail("tether")
	var k := float(w.data.bal("pseudopod.step_cost"))
	var dlevel := absi(w.level_at(target) - w.level_at(w.pseudopod))
	if dlevel > 0:
		k *= 1.0 + (w.stat("network.climb_multiplier") - 1.0) * dlevel
	if w.energy < k:
		return SimWorld.fail("energy")
	w.energy -= k
	w.pseudopod = target
	w.pseudopod_cooldown = int(round(float(w.data.bal("pseudopod.step_interval_s")) / w.dt))
	w.reveal(target, int(w.data.bal("pseudopod.reveal_radius")))
	w.emit("pseudopod_moved", {"cell": target})
	return SimWorld.ok()
