extends RefCounted
## Pseudopode éclaireur pilotable : révèle le terrain, reste attaché au réseau.


## Distance de chemin (cases franchissables, gaines comprises) jusqu'au réseau le plus proche,
## explorée jusqu'à `limit` ; renvoie limit + 1 au-delà.
static func tether_distance(w: SimWorld, c: Vector2i, limit: int = -1) -> int:
	if limit < 0:
		limit = int(w.data.bal("pseudopod.tether"))
	if w.is_network(c):
		return 0
	var seen := {c: 0}
	var q := [c]
	var head := 0
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		var d: int = seen[cur]
		if d >= limit:
			continue
		for n in w.neighbors(cur):
			if seen.has(n) or not w.is_passable(n):
				continue
			if w.is_network(n):
				return d + 1
			seen[n] = d + 1
			q.append(n)
	return limit + 1


## dir = (0,0) : traverser la gaine sur laquelle se trouve le pseudopode.
static func move(w: SimWorld, dir: Vector2i) -> Dictionary:
	if absi(dir.x) + absi(dir.y) > 1:
		return SimWorld.fail("unknown")
	if w.pseudopod_cooldown > 0:
		return SimWorld.fail("cooldown")
	var target := w.pseudopod + dir
	if dir == Vector2i.ZERO:
		var ls: Array = w.links.get(w.idx(w.pseudopod), [])
		if ls.is_empty():
			return SimWorld.fail("no_link")
		target = ls[0]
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
	w.reveal(target, int(round(w.stat("pseudopod.reveal_radius"))))
	w.emit("pseudopod_moved", {"cell": target})
	return SimWorld.ok()
