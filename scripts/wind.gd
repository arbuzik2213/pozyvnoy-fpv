class_name Wind
extends RefCounted
## Ветер: среднее направление, порывы и турбулентность, растущие с высотой.

var mean := Vector3.ZERO
var gust := 0.0
var t := 0.0
var ground := Callable()
var _n := FastNoiseLite.new()

func _init(speed: float, g: float, seed_: int) -> void:
	var a := float(seed_ % 628) / 100.0
	mean = Vector3(cos(a), 0, sin(a)) * speed
	gust = g
	_n.seed = seed_
	_n.frequency = 1.0
	_n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH

func at(p: Vector3) -> Vector3:
	var h := p.y
	if ground.is_valid():
		h -= float(ground.call(p.x, p.z))
	# логарифмический профиль: у земли тихо, на высоте сильнее
	var k := clampf(log(maxf(h, 0.0) / 0.5 + 1.0) / 3.0, 0.1, 1.5)
	var s := t * 0.32
	var x := p.x * 0.012
	var z := p.z * 0.012
	var g := Vector3(_n.get_noise_3d(x + s, z, 1.0), _n.get_noise_3d(x, z + s, 7.0) * 0.45, _n.get_noise_3d(x - s, z, 13.0))
	var puff := maxf(_n.get_noise_2d(t * 0.11, 91.0), 0.0) * 1.6
	return (mean * (1.0 + puff * gust / 8.0) + g * gust * 1.5) * k

func turb(p: Vector3) -> Vector3:
	var s := t * 2.6
	return Vector3(_n.get_noise_2d(s, p.x * 0.1), _n.get_noise_2d(s, 40.0 + p.z * 0.1) * 0.4, _n.get_noise_2d(s, 80.0)) * (gust + mean.length() * 0.3)
