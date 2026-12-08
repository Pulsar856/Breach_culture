class_name SimBot
extends RefCounted
## Joueur scripté pour les tests d'intégration : exécute une liste d'étapes,
## chacune réessayée à chaque tick jusqu'à succès.
##
## Étapes : {"goto": [x,y]} (étend le réseau case par case, plus court chemin),
##          {"pioneer": [x,y], "strain": id}, {"mutate": id}, {"wait": objective_id}.

var w: SimWorld
var steps: Array
var _path: Array = []


func _init(world: SimWorld, plan: Array) -> void:
	w = world
	steps = plan.duplicate(true)


func done() -> bool:
	return steps.is_empty()


## Avance d'un tick. Renvoie false si le plan est terminé.
func tick() -> bool:
	if steps.is_empty():
		return false
	var s: Dictionary = steps[0]
	if s.has("goto"):
		_do_goto(Vector2i(s.goto[0], s.goto[1]))
	elif s.has("pioneer"):
		if w.apply_command({"type": "pioneer", "cell": s.pioneer, "strain": s.strain}).ok:
			steps.pop_front()
	elif s.has("mutate"):
		if w.apply_command({"type": "mutate", "id": s.mutate}).ok:
			steps.pop_front()
	elif s.has("wait"):
		if w.objectives_done.has(s.wait):
			steps.pop_front()
	w.step()
	return true


func _do_goto(target: Vector2i) -> void:
	if w.is_network(target):
		_path = []
		steps.pop_front()
		return
	if not w.front.is_empty():
		return
	if _path.is_empty():
		_path = shortest_path(w, target)
		if _path.is_empty():
			push_error("bot: pas de chemin vers %s" % target)
			steps.pop_front()
			return
	var nxt: Vector2i = _path[0]
	if w.is_network(nxt):
		_path.pop_front()
		return
	if w.apply_command({"type": "extend", "cell": [nxt.x, nxt.y]}).ok:
		_path.pop_front()


## BFS sur les cases franchissables depuis le réseau ; renvoie les cases à coloniser, dans l'ordre.
static func shortest_path(w: SimWorld, target: Vector2i) -> Array:
	var prev := {}
	var queue := []
	for c in w.network_cells():
		prev[c] = null
		queue.append(c)
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if c == target:
			break
		for d in SimWorld.DIRS:
			var n: Vector2i = c + d
			if w.is_passable(n) and not prev.has(n):
				prev[n] = c
				queue.append(n)
	if not prev.has(target):
		return []
	var path := []
	var cur = target
	while cur != null and not w.is_network(cur):
		path.push_front(cur)
		cur = prev[cur]
	return path
