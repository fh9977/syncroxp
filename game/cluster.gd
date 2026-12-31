extends RefCounted



const INK: = Color("#1b2020")
const HAND: = Color("#fff8df")
const RED: = Color("#ff2922")
const AMBER: = Color("#ffb131")
const SPEED: = [116.0, 136.0, 173.0, 206.0, 242.0, 277.0, 312.0, 344.0, 372.0, 401.0]
const REV: = [165.0, 194.0, 232.0, 270.0, 308.0, 345.0, 375.0]
const DIGITS: = [63, 6, 91, 79, 102, 109, 125, 7, 127, 111]
const LEDGES: = [
	Vector4(1, 0, 11, 0), Vector4(12, 1, 12, 10), Vector4(12, 12, 12, 21),
	Vector4(11, 22, 1, 22), Vector4(0, 21, 0, 12), Vector4(0, 10, 0, 1), Vector4(1, 11, 11, 11)]
var origin: Vector2
var scale_xy: Vector2
var unit: float
var local_clock: = ""
var clock_tick: = -1
var hot_since: = 0.0



static func coolant_sweep(celsius: float) -> float:
	var degrees: = clampf(celsius, 0.0, 120.0)
	return degrees / 160.0 if degrees <= 80.0 else 0.5 + (degrees - 80.0) / 80.0




const COOLANT_ANGLES: = [102.0, 110.0, 125.0, 134.0, 155.0]

func coolant_angle(sweep: float) -> float:
	return _angle(COOLANT_ANGLES, sweep * 4.0)


func _xy(x: float, y: float) -> Vector2:
	return origin + Vector2(x, y) * scale_xy

func _angle(scale_marks: Array, value: float) -> float:
	var u: = clampf(value, 0.0, scale_marks.size() - 1.0)
	var i: = mini(floori(u), scale_marks.size() - 2)
	return deg_to_rad(lerpf(scale_marks[i], scale_marks[i + 1], u - i))

func _needle(c: Control, x: float, y: float, angle: float, rx: float, ry: float) -> void :
	var hub: = _xy(x, y)
	var dir: = Vector2.from_angle(angle)
	var tip: = hub + dir * Vector2(rx, ry) * scale_xy
	var tail: = hub - dir * 15.0 * unit
	var shadow: = Vector2(1.0, 3.0) * unit
	c.draw_circle(hub, 15.0 * unit, Color("#17181d"), true, -1, true)
	c.draw_circle(hub, 11.0 * unit, Color("#353843"), true, -1, true)
	c.draw_line(tail + shadow, tip + shadow, Color(0, 0, 0, 0.64), 9.0 * unit, true)
	c.draw_line(tail, tip, Color("#c4b69d"), 7.0 * unit, true)
	c.draw_line(tail, tip, HAND, 4.6 * unit, true)

func _small_gauge(c: Control, sign_x: float, value: float) -> void :
	var hub: = _xy(943.0 + 23.0 * sign_x, 201.0)
	if sign_x < 0.0:


		c.draw_colored_polygon(PackedVector2Array([
			_xy(902, 243), _xy(911, 247), _xy(907, 267), _xy(899, 264)
		]), Color("#393941"))
		var d: = Vector2.from_angle(coolant_angle(value))
		var axis: = _xy(919.0, 196.0)
		var start: = axis + d * scale_xy * 52.0
		var end: = axis + d * scale_xy * 75.0
		var edge: = d.orthogonal() * scale_xy
		c.draw_line(start, end, Color("#16171d"), 10.0 * unit, true)
		c.draw_colored_polygon(PackedVector2Array([
			start + edge * 3.4, start - edge * 3.4, end - edge * 3.4,
			end + d * scale_xy * 4.0, end + edge * 3.4
		]), HAND)
		return
	for i in range(1, 4):
		var a: = lerpf(0.36, 1.18, i * 0.25)
		var d: = Vector2(cos(a) * sign_x, sin(a)) * scale_xy
		c.draw_line(hub + d * 65.0, hub + d * 73.0, Color("#dadcdd"), 2.0 * unit, true)
	var alpha: = lerpf(0.36, 1.18, clampf(value, 0.0, 1.0))
	var v: = Vector2(cos(alpha) * sign_x, sin(alpha)) * scale_xy
	var offset: = Vector2.DOWN * unit * 1.8
	c.draw_line(hub + v * 39.0 + offset, hub + v * 73.0 + offset, Color("#131415"), 8.0 * unit, true)
	c.draw_line(hub + v * 39.0, hub + v * 73.0, HAND, 5.0 * unit, true)

func _led(c: Control, x: float, y: float, tint: Color) -> void :
	var p: = _xy(x, y)
	c.draw_circle(p, 24.0 * unit, Color(tint, 0.12), true, -1, true)
	c.draw_circle(p, 15.0 * unit, Color(tint, 0.37), true, -1, true)
	c.draw_circle(p, 9.0 * unit, tint, true, -1, true)
	c.draw_circle(p, 5.0 * unit, tint.lightened(0.78), true, -1, true)

func _clock(c: Control) -> void :
	var now: = int(Time.get_unix_time_from_system())
	if clock_tick != now:
		clock_tick = now
		local_clock = Time.get_time_string_from_system().replace(":", "").left(4)

	for digit in 4:
		var mask: int = DIGITS[local_clock.unicode_at(digit) - 48]
		var x: = 644.0 + digit * 19.0 + (7.0 if digit > 1 else 0.0)
		for i in 7:
			if mask & (1 << i):
				var e: Vector4 = LEDGES[i]
				c.draw_line(_xy(x + e.x, 309.0 + e.y), _xy(x + e.z, 309.0 + e.w), INK, 3.6 * unit, true)
	for y in [315.0, 325.0]:
		c.draw_circle(_xy(682.0, y), 2.1 * unit, INK, true, -1, true)

func _parking_light(c: Control) -> void :
	var p: = _xy(128.0, 221.0)
	c.draw_rect(Rect2(_xy(75, 215), Vector2(103, 13) * scale_xy), Color(1.0, 0.04, 0.02, 0.3))
	c.draw_circle(p, 22.0 * unit, Color(1.0, 0.03, 0.02, 0.22), true, -1, true)
	c.draw_circle(p, 15.0 * unit, Color("#d70a0f"), true, -1, true)
	c.draw_arc(p, 10.6 * unit, 0, TAU, 26, Color.WHITE, 2.6 * unit, true)
	for a in [0.0, PI]:
		c.draw_arc(p, 17.0 * unit, a - 0.74, a + 0.74, 10, Color.WHITE, 3.0 * unit, true)
	c.draw_line(_xy(128.0, 215.0), _xy(128.0, 222.0), Color.WHITE, 3.2 * unit, true)
	c.draw_circle(_xy(128.0, 226.0), 1.6 * unit, Color.WHITE, true, -1, true)

static func oil_lit(stage: int, seconds: float) -> bool:
	if stage != 1: return stage == 2
	var t: = fposmod(seconds, 1.39)
	return t < 0.18 or (t > 0.26 and t < 0.36) or (t > 0.76 and t < 1.08) or (t > 1.2 and t < 1.25)

func display(c: Control, r: Rect2, m, blink: float, _brake: float) -> void :
	origin = r.position
	scale_xy = r.size / Vector2(1352.0, 412.0)
	unit = minf(scale_xy.x, scale_xy.y)
	var on: bool = m.state != "off" and not m.blackout
	var ignition: bool = m.state == "ignition"
	var running: bool = m.state == "running"
	var pulse: = fmod(blink, 0.8) < 0.4
	_needle(c, 413.0, 179.0, _angle(SPEED, absf(m.speed) * 3.6 / 20.0), 107.0, 99.0)
	_needle(c, 944.0, 177.0, _angle(REV, m.rpm / 1000.0), 104.0, 92.0)
	_small_gauge(c, -1.0, coolant_sweep(m.temp) if on else 0.0)
	_small_gauge(c, 1.0, 1.0 - m.fuel if on else 1.0)
	if m.blackout: return
	_clock(c)
	if m.handbrake:
		_parking_light(c)
	if on:
		if not running or ( not m.charged and pulse):
			_led(c, 626.0, 130.0, RED)
		if not running or oil_lit(m.oil_warning, m.critical_seconds):
			_led(c, 738.0, 130.0, RED)
		if m.glowing():
			_led(c, 626.0, 168.0, AMBER)
		if (fposmod(blink - hot_since, 0.8) < 0.4 if m.temp >= 100.0 else ignition):
			_led(c, 872.0, 245.0, RED)
