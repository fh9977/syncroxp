extends RefCounted


const X: = 76.0
const Y: = 76.0
const SLOTS: = {
	"R": Vector2( - X, - Y), "1": Vector2(0, - Y), "3": Vector2(X, - Y),
	"G": Vector2( - X, Y), "2": Vector2(0, Y), "4": Vector2(X, Y), "N": Vector2.ZERO}
const TOP: = ["R", "1", "3"]
const BOTTOM: = ["G", "2", "4"]
const TAP: = 10.0
const STROKE: = 11.0
const SIDE: = 13.0
const Motor = preload("res://motor.gd")
const STOPPED: = Motor.STOP_EPS
const PICKUP_RADIUS: = 64.0
const LEFT_STROKE: = 29.0
const VERTICAL_STROKE: = 26.0



static func tap_slot(relative: Vector2, current: String = "") -> String:
	if SLOTS.has(current) and relative.distance_squared_to(SLOTS[current]) <= 42.0 * 42.0:
		return ""
	for slot in SLOTS:
		if slot == "N" or slot == current: continue
		if relative.distance_squared_to(SLOTS[slot]) <= 36.0 * 36.0:
			return slot
	return ""

var events: Array[String] = []
var lever: = Vector2.ZERO
var target: = "N"
var _from: = "N"
var _pickup: = Vector2.ZERO
var _last: = Vector2.ZERO
var _peak: = 0.0
var _side_run: = Vector2.ZERO
var _crossing: = false
var _crossbar: = Vector2.ZERO
var _lane: = 0
var _turned: = false
var _bias: = 0
var _straight_overrev: = false
var _attracted: = false
var _rescue_first: = false
var _motor
var _low_available: = false
var _left_attempt: = false
var _corner: = Vector2.ZERO
var left_pulsed: = false
var seat_pulsed: = false

func begin(g: String, p: Vector2, speed: = 0.0, rpm: = 0.0, accel: = 0.0, gas: = 0.0, brake: = 0.0, motor = null) -> void :
	events.clear()
	events.append("grab")
	_from = g
	lever = SLOTS[g]
	target = g
	_pickup = p
	_last = p
	_peak = 0.0
	_side_run = Vector2.ZERO
	_crossing = false
	_crossbar = p
	_lane = roundi(lever.x / X)
	_turned = false
	_bias = 0
	_straight_overrev = false
	_attracted = false
	_rescue_first = false
	_motor = motor
	_low_available = g == "N" and absf(speed) <= STOPPED and p.length() <= PICKUP_RADIUS
	_left_attempt = false
	_corner = Vector2.ZERO
	left_pulsed = false
	seat_pulsed = false


	if g not in ["2", "3"] or rpm <= 0.0: return
	var lower: = "1" if g == "2" else "2"
	var upper: = "3" if g == "2" else "4"
	var low: float = motor.gear_rpm(speed, lower) if motor else Motor.rpm_at(speed, lower)
	var high: float = motor.gear_rpm(speed, upper) if motor else Motor.rpm_at(speed, upper)
	var idle: float = motor.idle if motor else Motor.IDLE
	var limit: float = motor.governor if motor else Motor.GOVERNOR
	var gaining: = accel > 0.3 or (gas > 0.15 and accel > 0.08)
	var slowing: = brake > 0.03 or accel < - 0.4
	var up: = 0
	if low > limit:

		_straight_overrev = g == "2"
		up = 1
	elif g == "2" and (rpm < idle * (2.15 if slowing else 1.65) or high < idle or (motor and motor.stutter > 0.0)):


		_rescue_first = true
		up = -1
	elif high < idle or (slowing and low < 0.75 * limit):
		up = -1
	elif not slowing and (gaining or rpm >= 0.483 * limit or low > 0.75 * limit):
		up = 1


	_bias = up if g == "2" else - up

func _show(row: int) -> void :
	target = (TOP if row < 0 else BOTTOM)[_lane + 1] if row else "N"
	lever = Vector2(_lane * X, row * Y)




func _low_gate(travel: Vector2) -> void :
	_left_attempt = true
	_lane = 0
	_show(0)
	if not _low_available: return
	var left: = - travel.x
	if left >= LEFT_STROKE and absf(travel.y) <= minf(15.0, left * 0.31):
		_corner = travel
		if not left_pulsed:
			events.append("left")
			left_pulsed = true
	if _corner.x == 0.0 or left < LEFT_STROKE * 0.8: return
	_lane = -1
	_show(0)
	var leg: = travel - _corner
	if absf(leg.y) < VERTICAL_STROKE: return
	if absf(leg.x) > maxf(11.0, absf(leg.y) * 0.38): return
	_show(-1 if leg.y < 0.0 else 1)
	if not seat_pulsed:
		events.append("seat")
		seat_pulsed = true

func move(p: Vector2) -> void :
	var step: = p - _last
	_last = p
	var travel: = p - _pickup
	_peak = maxf(_peak, travel.length())
	if _low_available and _motor != null and absf(_motor.speed) > STOPPED:
		_low_available = false
		if _left_attempt:
			_lane = 0
			_show(0)
	if _peak < TAP or step.is_zero_approx(): return
	if _from == "N" and (_left_attempt or - travel.x >= maxf(12.0, absf(travel.y) * 0.42)):
		_low_gate(travel)
		return
	if _turned and not _crossing: return
	if _from in ["G", "R"]:

		_show(0)
		return
	var origin: Vector2 = SLOTS[_from]
	var column: = roundi(origin.x / X)
	var row: = roundi(origin.y / Y)



	if absf(step.x) > absf(step.y) * (2.2 if row == 0 else 2.5):
		if _side_run.x * step.x < 0.0: _side_run = Vector2.ZERO
		_side_run += step
		var lateral: = SIDE
		if _rescue_first: lateral = 24.0 if absf(travel.y) > STROKE else 42.0
		if absf(_side_run.x) >= lateral:
			var next: = clampi(column + signi(roundi(_side_run.x)), 0, 1)
			if next != column:
				_lane = next
				_turned = true
				_crossbar = p

				_crossing = absf(_side_run.y) < 18.0
				_show(0 if _crossing else signi(roundi(_side_run.y)))
				return
	else:
		_side_run = Vector2.ZERO
	if _crossing:
		var tail: = p - _crossbar
		if absf(tail.y) < STROKE or absf(tail.y) < absf(tail.x) * 0.88: return
		_crossing = false
		_show(signi(roundi(p.y - _crossbar.y)))
		return



	var rise: = absf(travel.y)
	if rise < STROKE:
		if target == _from: _show(0)
		return
	var dx: = travel.x
	var offset: = _pickup.x - origin.x


	if offset * dx < 0.0 and absf(offset) > 29.0 and rise > Y * 0.8:
		if row == 0 and absf(p.x) < X * 0.45 and absf(p.y) < Y * 0.87:
			dx = 0.0
		elif row != 0 and absf(p.x - origin.x) < 8.0 and absf(p.y) < 22.0:
			_pickup.x = lerpf(_pickup.x, origin.x, 0.55)
			dx = p.x - _pickup.x
	var direction: = signi(roundi(travel.y))
	if row != 0 and direction == row: return
	if _rescue_first:


		var deliberate: = dx >= maxf(36.0, rise * 0.75)
		var to_third: bool = rise >= Y * 1.5 and absf(p.x - X) < X * 0.32 and dx >= 0.75 * X
		_lane = 1 if deliberate or to_third else 0
		_show(direction)
		return
	var threshold: = 0.42 if row == 0 else (0.19 if _from in ["2", "3"] else 0.31)
	if _bias < 0: threshold = 0.32
	if absf(dx) >= maxf(12.0, threshold * rise):
		_lane = clampi(column + signi(roundi(dx)), 0, 1)
		_turned = _lane != column
	elif _bias > 0:



		var across: = dx if column == 0 else - dx
		var attract: = maxf(5.0, rise * 0.065)
		if _attracted: attract = maxf(1.0, rise * 0.015)
		_attracted = across >= attract or (_straight_overrev and across >= -4.0)
		_lane = 1 - column if _attracted else column
	_show(direction)

func finish(p: Vector2) -> String:
	move(p)
	if _peak < TAP: target = "N"
	lever = SLOTS[target]
	return target
