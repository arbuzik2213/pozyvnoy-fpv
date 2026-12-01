class_name Brain
extends Node
## Решения групп NPC. Раз в несколько секунд сводка уходит на сервер с нейросетью, назад приходят приказы
## из короткого списка. Ключ лежит только на сервере. Нет сети или ответа: решают местные правила.

const URL := "https://zona-ai.pidruchnyky.workers.dev"
const EVERY := 14.0
const ACTS := {"soldiers": ["hold", "cover", "hide", "spread", "hunt"], "convoy": ["drive", "speed", "detour", "dismount"], "civil": ["work", "shelter", "flee"], "attack": ["push", "flank", "hold", "back", "storm", "grenade"], "defend": ["push", "flank", "hold", "back", "storm", "grenade"]}
const FIRE := ["free", "aimed", "suppress", "hold"]
var f: Node
var online := false
var asked := 0
var answered := 0
var applied := 0
var _http: HTTPRequest
var _t := 8.0
var _busy := false
var _groups := {}
var _fails := 0
# бесплатная нейросеть не резиновая: не больше запросов за вылет
const LIMIT := 140

func start(flight: Node) -> void:
	f = flight
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.body_size_limit = 16384
	add_child(_http)
	_http.request_completed.connect(_done)

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or _busy or f == null or f.ended or f.tutor != null or not is_instance_valid(f.drone):
		return
	# сервер молчит: спрашиваем реже, бережём батарею
	# рядом штурм: группам нужны частые решения
	var fight: bool = f.assault.active and f.drone.global_position.distance_to(f.assault.place) < 450.0
	_t = (5.0 if fight else EVERY) * (1.0 if _fails < 3 else 5.0)
	think()

func think() -> void:
	var s := collect()
	if s.is_empty():
		return
	# местное решение сразу, ответ сети потом его уточнит
	for g in s:
		act(g["id"], local(g))
	if not Game.ai or Game.autotest != "" or asked >= LIMIT:
		return
	_busy = true
	asked += 1
	if _http.request(URL, ["content-type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"v": 1, "groups": s})) != OK:
		_busy = false
		_fails += 1

func _done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	var d: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		d = JSON.parse_string(body.get_string_from_utf8())
	online = d is Dictionary and d.get("orders") is Dictionary
	if not online:
		_fails += 6 if code == 429 else 1
		return
	_fails = 0
	answered += 1
	for id in d["orders"]:
		act(str(id), str(d["orders"][id]))
	var say: Variant = Comms.clean(str(d.get("say", "")))
	if say is String and say != "" and f.me == null and f.tutor == null and not f._dead_cam and f._msg.text == "":
		f._say(tr("Гнездо: ") + (say as String).left(110).replace("\n", " "))

## Сводка: до семи групп рядом с дроном. Только игровые числа, ничего об игроке.
func collect() -> Array:
	_groups.clear()
	var out := []
	var eye: Vector3 = f.drone.global_position
	var flying: bool = f.drone.alive and f.drone.armed
	var cells := {}
	for p: Person in f.persons:
		if p.state == Person.DEAD or p.state == Person.HIDE or p.squad != null or p.boarding != null or p.role == "ally":
			continue
		if p.global_position.distance_to(eye) > 420.0:
			continue
		var k := "%s_%d_%d" % [p.role, floori(p.global_position.x / 90.0), floori(p.global_position.z / 90.0)]
		if not cells.has(k):
			cells[k] = []
		cells[k].append(p)
	var keys := cells.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return cells[a][0].global_position.distance_to(eye) < cells[b][0].global_position.distance_to(eye))
	for k in keys.slice(0, 2 if f.assault.active else 4):
		var l: Array = cells[k]
		var seen := 0.0
		for p: Person in l:
			seen = maxf(seen, p.seen)
		_add(out, "civil" if l[0].role == "civil" else "soldiers", l, l[0].global_position, eye, flying, seen)
	var cons := []
	for v: Vehicle in f.vehicles:
		if v.dead or v.team == "civ" or not v.enemy or v.path.size() < 2 or v.global_position.distance_to(eye) > 500.0:
			continue
		var lead: Variant = v.convoy[0] if not v.convoy.is_empty() else v
		if not cons.has(lead) and cons.size() < 2:
			cons.append(lead)
			_add(out, "convoy", v.convoy if not v.convoy.is_empty() else [v], v.global_position, eye, flying, v._seen)
	if f.assault.active:
		for side in ["attack", "defend"]:
			for t in 2:
				var l: Array = (f.assault.own if side == "attack" else f.assault.foe).filter(func(p: Person) -> bool: return is_instance_valid(p) and p.team == t and p.state != Person.DEAD)
				# свою группу игрока-штурмовика нейросеть ведёт через командира
				if l.is_empty() or (side == "attack" and t == 0 and f.me != null):
					continue
				var d := 0.0
				var foes := {}
				for p: Person in l:
					d += p.flat_dist(f.assault.place) / l.size()
					if is_instance_valid(p._foe):
						foes[p._foe] = true
				_add(out, side, l, f.assault.place, eye, flying, f.assault.hold)
				out[-1]["dist"] = int(d)
				out[-1]["foes"] = foes.size()
	return out

func _add(out: Array, kind: String, l: Array, p: Vector3, eye: Vector3, flying: bool, x: float) -> void:
	var id := "g%d" % out.size()
	var copy := []
	copy.append_array(l)
	_groups[id] = [kind, copy]
	out.append({"id": id, "kind": kind, "n": l.size(), "drone_m": int(p.distance_to(eye)) if flying else -1, "noticed": snappedf(x, 0.1), "danger": f.hot(p, 60.0)})

## Правила без сети.
func local(g: Dictionary) -> String:
	var d := int(g["drone_m"])
	var aware := float(g["noticed"]) > 0.6 and d >= 0
	match g["kind"]:
		"civil":
			return "shelter" if aware and d < 60 else "flee" if g["danger"] else "work"
		"soldiers":
			if g["danger"]:
				return "cover"
			if aware and d < 50:
				return ["hide", "spread", "cover"][randi() % 3]
			return "hunt" if aware and d > 110 and randf() < 0.3 else "hold"
		"convoy":
			if g["danger"]:
				return "detour"
			return "speed" if aware else "drive"
		"attack":
			if int(g["n"]) < 2:
				return "back/aimed"
			if int(g["dist"]) < 32 and int(g["foes"]) < 3:
				return "storm/free"
			if int(g["foes"]) > 2:
				return "hold/suppress" if randf() < 0.5 else "grenade/free"
			return ["push/suppress", "flank/aimed", "push/free"][randi() % 3]
		"defend":
			return "storm/aimed" if randf() < 0.25 else "hold/suppress" if randf() < 0.6 else "flank/free"
	return ""

func act(id: String, a: String) -> void:
	if not _groups.has(id):
		return
	var kind: String = _groups[id][0]
	var w := a.split("/")
	if not w[0] in ACTS[kind] or (w.size() > 1 and not w[1] in FIRE):
		return
	applied += 1
	for n in _groups[id][1]:
		if not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		n.order(a)
