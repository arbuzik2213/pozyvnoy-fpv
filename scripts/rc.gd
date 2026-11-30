class_name Rc
extends RefCounted
## Настройка пульта: настоящая аппаратура по USB (режим джойстика).
## Канал -> {a: ось, lo, mid, hi}. lo соответствует «вниз» или «влево».

const CH := ["thr", "yaw", "pitch", "roll"]
const ASK := ["Газ: веди стик ВВЕРХ до упора", "Поворот: веди стик ВПРАВО до упора", "Тангаж: веди стик ВПЕРЁД до упора", "Крен: веди стик ВПРАВО до упора"]

static func axes(dev: int) -> Array:
	var a := []
	for i in 10:
		a.append(Input.get_joy_axis(dev, i as JoyAxis))
	return a

## Самая сильно сдвинутая ось, которая ещё не занята.
static func moved(base: Array, now: Array, used: Array) -> int:
	var best := -1
	var m := 0.35
	for i in mini(base.size(), now.size()):
		if not i in used and absf(now[i] - base[i]) > m:
			m = absf(now[i] - base[i])
			best = i
	return best

static func value(c: Dictionary, raw: float) -> float:
	# знак хода: hi может быть меньше lo, если канал перевёрнут
	var up := float(c["hi"]) - float(c["mid"])
	var dn := float(c["mid"]) - float(c["lo"])
	var d := raw - float(c["mid"])
	var v := 0.0
	if d * up >= 0.0 and absf(up) > 0.05:
		v = d / up
	elif absf(dn) > 0.05:
		v = d / dn
	return 0.0 if absf(v) < 0.012 else clampf(v, -1.0, 1.0)

static func read(map: Dictionary, raw: Array) -> Vector4:
	var v := []
	for c in CH:
		v.append(value(map[c], float(raw[int(map[c]["a"])])))
	return Vector4(v[3], v[2], v[1], v[0] * 0.5 + 0.5)

static func ok(map: Dictionary) -> bool:
	for c in CH:
		if not (map.get(c) is Dictionary and map[c].has_all(["a", "lo", "mid", "hi"]) and int(map[c]["a"]) < 10):
			return false
	return true
