extends RefCounted

# Isolated road-load tests. Time in seconds, distance in metres, motor speed
# in m/s. Trace and summary speeds are km/h, independent of tyre slip.
const Motor = preload("res://motor.gd")
const DT := 1.0 / 60.0
const QUARTER := 1609.344 / 4.0
const GEARS := ["1", "2", "3", "4"]
const TARGETS := [30, 50, 80, 100]
const PULLS := [["3", 40, 80], ["3", 60, 100], ["4", 40, 80], ["4", 60, 100]]
const SHIFT_FRAMES := 14

var m = Motor.new()
var done := true
var time := 0.
var distance := 0.
var gas := 0.
var status := ""
var result: Dictionary = {}
var traces: Array = []
var series := 0
var mode := ""
var _grip := []
var _frames := 0
var _shift := 0
var _next := ""
var _interval_speed := 0.
var _steady := 0
var _next_pull := false
var _valid := 0
var _last_gain := 0.
var _gain_speed := 0.

func start(spec: Dictionary, test: String) -> void:
    m = Motor.new()
    m.configure(spec)
    var mu: float = 0.94 * m.road_factor
    _grip = [mu, mu, mu, mu]
    result = {
        "splits": {"30": -1., "50": -1., "80": -1., "100": -1.},
        "rolling": {"3_40": -1., "3_60": -1., "4_40": -1., "4_60": -1.},
        "time": -1., "speed": 0., "gear": "N", "rpm": 0., "ok": false, "limit": ""}
    traces = []
    mode = test
    done = false
    _valid = 0
    series = 0
    _begin()

func _begin() -> void:
    m.reset()
    m.temp = m.NORMAL_TEMP
    m.warm_km = 1.
    m.rpm = m.idle
    m.state = "running"
    m.handbrake = false
    m.charged = true
    gas = 1.
    _frames = 0
    _shift = 0
    _next = ""
    _next_pull = false
    time = 0.
    distance = 0.
    _last_gain = 0.
    _steady = 0
    if mode == "rolling":
        var pull: Array = PULLS[series]
        var v: float = pull[1] / 3.6
        var start_rpm: float = m.gear_rpm(v, pull[0])
        # A rolling pull starts in gear with the clutch fully engaged and
        # the rollers at the initial road speed. No launch or gear changes.
        if start_rpm < m.idle * 0.8 or start_rpm >= m.governor:
            _end_pull(false)
            return
        m.speed = v
        m.spin.fill(v / m.radius)
        m.rpm = start_rpm
        m.shaft_rpm = start_rpm
        m.shift(pull[0])
        m._clutch_t = 1.
        status = "Gear %s   ·   %d–%d km/h" % pull
    else:
        m.shift("1")
        status = "Standing start"
    _gain_speed = m.speed
    _interval_speed = m.speed
    _sample()

func _sample() -> void:
    if not traces.is_empty() and traces[-1][3] == series and time - traces[-1][0] < 0.1 - 0.000001:
        traces.pop_back()
    traces.append([time, 3.6 * m.speed, m.gear, series])

func _finish(ok: bool, note: String) -> void:
    result.ok = ok
    result.speed = m.speed * 3.6
    result.time = time if ok else -1.
    result.rpm = m.rpm
    result.gear = m.gear
    if mode == "top":
        if m.state != "running": result.limit = "Stalled"
        elif m.spin.max() * m.radius - m.speed > maxf(1., 0.08 * m.speed): result.limit = "Grip limited"
        elif m.rpm - m.shaft_rpm > 150. and m.peak_clutch < m.peak_nm: result.limit = "Clutch limited"
        elif not ok: result.limit = "No steady speed"
        elif m.rpm >= .97 * m.governor: result.limit = "Rev limited"
        else: result.limit = "Power limited"
    status = note
    gas = 0.
    done = true

func _end_pull(success: bool) -> void:
    if success:
        var pull: Array = PULLS[series]
        result.rolling["%s_%d" % [pull[0], pull[1]]] = time
        _valid += 1
    if series == 3:
        _finish(_valid > 0, "Complete" if _valid == 4 else "%d of 4 reached target" % _valid)
    else:
        _next_pull = true

func _force(g: String) -> float:
    # Gear selection compares available wheel force at the current road
    # speed. Only motor.step produces accelerations and timed measurements.
    var r: float = m.gear_rpm(m.speed, g)
    if r < m.idle * 0.9 or r >= m.governor: return 0.
    return minf(m.peak_clutch, m.full_torque(r)) * m.final_drive * m.ratios[g] * 0.875 / m.radius

func _driver() -> void:
    if _shift > 0:
        _shift -= 1
        if _shift == 0:
            m.shift(_next)
            _steady = 0
            gas = 1.
        else: return
    if m.gear == "N": return
    status = "Measuring top speed" if mode == "top" else ("Quarter mile" if mode == "drag" else "Accelerating")
    if m.gear == "4" or m._clutch_t < 0.45 or m._launch: return
    var rpm: float = m.gear_rpm(m.speed, m.gear)
    if rpm < m.peak_torque_rpm: return
    var current := _force(m.gear)
    var best := current
    var selected: String = m.gear
    # Avoid shifting into an overdrive that cannot pull this road speed.
    # A custom van can make its top speed in any of the road gears.
    var rr: float = 0.014 * m.resistance + 0.038 * maxf(0., 0.85 - _grip[0])
    var resistance: float = m.mass * 9.80665 * rr + m.air * m.speed * m.speed
    for index in range(int(m.gear), GEARS.size()):
        var g: String = GEARS[index]
        var available := _force(g)
        if available <= resistance or available <= best: continue
        best = available
        selected = g
    if selected == m.gear: return
    _next = selected
    _shift = SHIFT_FRAMES
    m.shift("N")
    gas = 0.
    status = "Shifting to " + _next

func _cross(v0: float, rpm0: float, fraction: float, finish_speed: float) -> void:
    var portion := clampf(fraction, 0., 1.)
    time = (_frames - 1 + portion) * DT
    distance += 0.5 * (v0 + finish_speed) * DT * portion
    m.speed = finish_speed
    m.rpm = lerpf(rpm0, m.rpm, portion)
    _sample()

func tick() -> void:
    if done: return
    if _next_pull:
        series += 1
        _begin()
        if done or _next_pull: return
    if mode != "rolling": _driver()
    var v0: float = m.speed
    var rpm0: float = m.rpm
    # Keep a warm, fan-cooled test engine. No race wear or heat failure.
    m.temp = m.NORMAL_TEMP
    m.step(DT, gas, 0., 0., _grip)
    _frames += 1
    time = _frames * DT
    var v: float = m.speed
    var dx := 0.5 * (v0 + v) * DT
    if mode == "sprint" or mode == "drag":
        for threshold in TARGETS:
            var target: float = threshold / 3.6
            if v0 < target and target <= v and result.splits[str(threshold)] < 0.:
                var fraction := (target - v0) / (v - v0)
                result.splits[str(threshold)] = (_frames - 1 + fraction) * DT
                if mode == "sprint" and threshold == 100:
                    _cross(v0, rpm0, fraction, target)
                    _finish(true, "Complete")
                    return
    if mode == "drag" and distance + dx >= QUARTER:
        # Integrate acceleration within the last physics frame. The finish
        # speed is the instantaneous road speed at 402.336 m.
        var remain := QUARTER - distance
        var vf := sqrt(maxf(0., v0 * v0 + 2. * (v - v0) * remain / DT))
        _cross(v0, rpm0, 2. * remain / (DT * (vf + v0)), vf)
        distance = QUARTER
        _finish(true, "Complete")
        return
    if mode == "rolling":
        var end_v: float = PULLS[series][2] / 3.6
        if v0 < end_v and end_v <= v:
            _cross(v0, rpm0, (end_v - v0) / (v - v0), end_v)
            _end_pull(true)
            return
    distance += dx
    if _frames % 6 == 0: _sample()
    if v > _gain_speed + 0.025:
        _last_gain = time
        _gain_speed = v
    if _frames % 60 == 0:
        _steady = _steady + 1 if absf(v - _interval_speed) < 0.004 and m.gear != "N" else 0
        _interval_speed = v
    if mode == "top" and _steady >= 3 and v > 0.5 and m.state == "running":
        _sample()
        _finish(true, "Top speed held")
        return
    var timeout := time >= (240. if mode == "top" else (120. if mode == "drag" else 90.))
    var stuck := time - _last_gain > 6. and (mode not in ["drag", "top"] or v < 0.5)
    if m.state != "running" or timeout or stuck:
        _sample()
        if mode == "rolling": _end_pull(false)
        else: _finish(false, "Stalled" if m.state != "running" else "Target not reached")
