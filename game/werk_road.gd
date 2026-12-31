extends RefCounted

const LENGTH: = 700.0
const GATE_START: = 510.0
const GATE_STEP: = 40.0
const GATE_OFFSET: = 3.0
const GATE_HALF_WIDTH: = 2.1
const MARKS: = [0.0, 13.0, 220.0, 300.0, 344.0, 380.0, 409.0, 438.0, 488.0, 605.0]
const NAMES: = ["Startplatz", "Schnellbahn", "Bremszone", "Sandbank", "Schlamm", "Spurrinnen", "Steilrampe", "Lastprüfung", "Lenkprobe", "Rückfahrt"]




var cut: = Vector4.ZERO
var depths: = Vector2.ZERO
var radius: = 0.0
var settling: = 0.0

func clear_ruts(material):
	cut = Vector4.ZERO
	depths = Vector2.ZERO
	settling = 0.0
	if material: material.set_shader_parameter("cut", cut)

func open_ruts(sim, diagonal: bool):
	var half_base: float = sim.base_length * 0.5
	cut = Vector4(sim.progress + half_base, sim.progress - half_base, sim.half_track, 0.0)
	radius = sim.m.radius
	var extension: float = minf(0.25 * radius, sim.droop * 0.5)
	depths = Vector2(extension + 0.5 * radius if diagonal else 0.0,
		extension + radius * (0.5 if diagonal else 2.0 / 3.0))
	settling = 0.0

func ruts_active() -> bool:
	return depths.y > 0.0

func settle_ruts(dt: float, station: float, material):
	if absf(station - (cut.x + cut.y) * 0.5) > 32.0:
		clear_ruts(material)
		return
	if settling >= 1.0: return
	settling = minf(1.0, settling + dt / 0.38)
	cut.w = smoothstep(0.0, 1.0, settling)
	if material:
		material.set_shader_parameter("cut", cut)
		material.set_shader_parameter("depths", depths)

func rut_weight(s: float, x: float) -> float:
	var along: = absf(s - (cut.x if x < 0.0 else cut.y))
	var cross: = absf(x) - cut.z
	return cut.w * (1.0 - smoothstep(0.52, 1.12, along)) * smoothstep( - 0.59, - 0.32, cross) * (1.0 - smoothstep(0.41, 1.04, cross))

func wheel_gap(i: int) -> float:
	if depths.x > 0.0: return 0.5 * radius
	return - 0.5 * radius if i == 0 else 2.0 * radius / 3.0

func gate_offset(s: float) -> float:
	return - GATE_OFFSET * cos((s - GATE_START) * PI / GATE_STEP)

func section(s: float) -> int:
	var t: = fposmod(s, LENGTH)
	for i in range(MARKS.size() - 1, 0, -1):
		if t >= MARKS[i]: return i
	return 0

func heading(_s: float) -> float:
	return 0.0

func flat(s: float, x: float = 0.0) -> Vector2:
	return Vector2(x, - s)

func locate(p: Vector2, guess: float) -> Vector2:

	return Vector2( - p.y + roundf((guess + p.y) / LENGTH) * LENGTH, p.x)

func width(s: float) -> float:
	var t: = fposmod(s, LENGTH)

	return (5.7 - 3.1 * smoothstep(305.0, 317.0, t) - 0.2 * smoothstep(343.0, 349.0, t)
		- 0.65 * smoothstep(379.0, 384.0, t) + 3.15 * smoothstep(432.0, 438.0, t) + 0.8 * smoothstep(472.0, 486.0, t))

func bedrock(_s: float) -> float:
	return 0.0

func _span(a: float, b: float, t: float, r: float) -> float:
	return smoothstep(a - r, a + r, t) * (1.0 - smoothstep(b - r, b + r, t))

func _transition(t: float, w: float) -> float:
	return maxf(0.0, t) if absf(t) >= w else (t + w) * (t + w) / (4.0 * w)

func _rise(t: float, a: float, b: float, grade: float, r: float) -> float:
	return grade * (_transition(t - a, r) - _transition(t - b, r))


const HILL_GRADE: = 0.533
const RAMP: = 449.0
const CREST: = 472.0
const SUMMIT: = 0.27 * 17.0 - 0.222 * 11.0 + 0.031 * 21.0 + 0.202 * 22.0 + HILL_GRADE * 23.0 + 0.012 * 97.0

func _bed(t: float) -> float:
	if t < 347.0: return 0.0
	if t > 568.0: return SUMMIT - _rise(t, 572.0, 694.0, SUMMIT / 122.0, 4.0)
	return (_rise(t, 350.0, 367.0, 0.27, 2.0) - _rise(t, 368.0, 379.0, 0.222, 2.0)
		+ _rise(t, 384.0, 405.0, 0.031, 1.6) + _rise(t, 413.0, 435.0, 0.202, 1.6)
		+ _rise(t, RAMP, CREST, HILL_GRADE, 2.5) + _rise(t, 468.0, 565.0, 0.012, 1.8))

func spray(s: float, _x: float) -> float:
	var t: = fposmod(s, LENGTH)
	if t < 309.0: return 0.0


	if t >= 438.0: return 258.0 * _span(442.0, 470.0, t, 3.0)
	return (192.0 * _span(315.0, 338.0, t, 2.0) + 315.0 * _span(347.0, 365.0, t, 2.0)
		+ 174.0 * _span(384.0, 405.0, t, 2.0) + 276.0 * _span(413.0, 435.0, t, 2.0))

func mud(s: float, x: float) -> float:

	var t: = fposmod(s, LENGTH)
	if t < 310.0 or t >= 438.0: return 0.0
	if t < 344.0: return _span(315.0, 341.0, t, 3.0)
	if t < 380.0: return _span(348.0, 368.0, t, 2.0)
	var side: = smoothstep( - 0.18, 0.18, x)
	return (1.0 - side) * _span(384.0, 405.0, t, 1.7) + side * _span(413.0, 435.0, t, 1.7)

func grip(s: float, x: float) -> float:
	var t: = fposmod(s, LENGTH)
	if t < 309.0 or t >= 606.0: return 0.94
	if t >= 438.0:
		var base: = 0.785 - 0.03 * sin(t * 1.07 + x * 0.94)


		var side: = 2.0 * smoothstep(-0.45, 0.45, x) - 1.0
		var ramp_grip: = 0.67 + side * 0.304 * tanh(3.0 * sin((t - RAMP) * 1.25 + 1.04))
		base = lerpf(base, ramp_grip, _span(447.0, 473.0, t, 2.5))
		base = lerpf(base, 0.52 + 0.017 * sin(t * 0.65 + x), smoothstep(481.0, 488.0, t))
		return lerpf(base, 0.94, smoothstep(604.0, 606.0, t))
	var dry: = 0.79 - 0.047 * sin(t * 1.05 + x * 0.94)
	var wet: = 0.202 + 0.005 * sin(t * 1.24 + x * 2.0) if t < 344.0 else (0.64 if t < 380.0 else 0.068)
	return lerpf(dry, wet, mud(t, x))

func drag(s: float, x: float) -> float:
	var t: = fposmod(s, LENGTH)
	if t < 309.0 or t >= 606.0: return 0.0
	if t >= 438.0:
		var loose: = 0.015 + 0.059 * _span(448.0, 472.0, t, 2.3)
		loose = lerpf(loose, 0.049, smoothstep(481.0, 488.0, t))
		return loose * (1.0 - smoothstep(604.0, 606.0, t))
	var gravel: = 0.015 * _span(311.0, 562.0, t, 2.0)
	if t < 345.0: return gravel + 0.076 * _span(315.0, 338.0, t, 2.0)
	if t < 380.0: return gravel + 0.048 * _span(350.0, 367.0, t, 1.65)
	if t < 409.0: return gravel + 0.057 * _span(384.0, 405.0, t, 1.6) + 0.102 * mud(t, x)
	return gravel + 0.026 * _span(413.0, 435.0, t, 1.6) + 0.047 * mud(t, x)

func level(s: float) -> float: return height(s)
func gradient(s: float) -> float: return (height(s + 0.1) - height(s - 0.1)) * 5.0

func height(s: float, x: float = 0.0, _stones = true) -> float:
	var t: = fposmod(s, LENGTH)
	if t < 309.0 or t > 699.0 or absf(x) >= 56.0: return 0.0
	var edge: = absf(x)
	var fade: = 1.0 - smoothstep(12.0, 56.0, edge)
	var y: = _bed(t)
	if t > 309.0 and t < 345.0:
		var rut: = 1.0 - smoothstep(0.1, 0.52, absf(edge - 0.785))

		var fan: = 0.15 + 0.19 * smoothstep(1.15, 2.7, edge)
		y += mud(t, x) * (fan - 0.058 * rut + 0.009 * sin(2.0 * x + t * 2.1)) * (1.0 - smoothstep(3.0, 6.0, edge))
	if t > 345.0 and t < 378.0:
		var trench: = 1.0 - smoothstep(0.12, 0.5, absf(edge - 0.79))
		y -= mud(t, x) * (0.057 * trench + 0.009 * sin(t * 1.85 + x * 1.79)) * (1.0 - smoothstep(2.2, 4.0, edge))
	if t > 380.0 and t < 438.0:
		var clay: = mud(t, x)
		var texture: = clay * ( - 0.18 + 0.026 * sin(t * 1.54 + x * 2.42))

		if t >= 410.0:
			var opposite: = cos((t - 415.0) * PI / 2.52) * (1.0 - 2.0 * smoothstep( - 0.18, 0.18, x))
			texture += 0.102 * _span(414.0, 433.0, t, 1.35) * (1.0 + opposite)
		y += texture * (1.0 - smoothstep(2.45, 5.0, edge))
	if t > 446.0 and t < 475.0:

		var rib: = 0.087 * _span(RAMP, CREST, t, 2.5) * sin((t - RAMP) * PI / 2.52)
		y += rib * clampf(x / 0.785, -1.0, 1.0) * (1.0 - smoothstep(4.0, 7.0, edge))
	if ruts_active():
		y -= rut_weight(t, x) * (depths.x if x < 0.0 else depths.y)
	return y * fade

func point(s: float, x: float = 0.0) -> Vector3:
	var p: = flat(s, x)
	return Vector3(p.x, height(s, x), p.y)

func frame(s: float) -> Basis:
	return Basis(Vector3.UP, - heading(s)) * Basis(Vector3.RIGHT, atan(gradient(s)))
