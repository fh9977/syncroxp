extends RefCounted

const TEAL = Color("#45ffdf")
const INK = Color("#072221")
const START = [310.0, 346.0, 380.0, 409.0]
const END = [345.0, 379.0, 409.0, 438.0]
const STATIONS = [0.0, 220.0, 315.0, 350.0, 384.0, 413.0, 438.0, 488.0, 605.0]
var elapsed = 0.0
var done = false
var _instruction = ""
var _focus = ""
var _since = 0.0
var throttle_mark = 0.5
var _orbit = 0.0
var _zoom = 0.0
var started = false
const SHIFT_RPM := 2500.0
var next_gear = ""
var last_gear = "N"
var gear_age = 0.0
var tried = [false, false, false, false]
var jamming = 0.0
const STEERING_START := 488.0
const GATE_CLEARANCE := 3.0
const REAR_STOP := 590.0
const BAY := 697.0

var rear_released := false
var rolling = false
var last_stop = -1
var heat_base := -1.0
var heat_start := -1.0
var heat_alert := -1.0
const WARNING_DURATION := 5.5
var completed_gears := 0
var last_driver_state := ""
var throttle_report := false
var spotter_seen := false
var spotter_clock := -1.0
var diagonal := false
var spotter_view: Array = []
var return_since := -1.0
const DEMO_DURATION := 7.5
const DUAL_DURATION := 11.8
const KEY_OFFSET := Vector2(19, -10)
const KEY_RADIUS := 69.0

func key_target(c, p: Vector2) -> bool:
    return p.distance_to(c.KEY + KEY_OFFSET) <= KEY_RADIUS + 8.0

func _return_drive(c) -> bool:
    return c.sim.progress >= c.sim.road.GATE_START + c.sim.road.GATE_STEP and c.m.state == "running"

func permits(c, action: String) -> bool:
    var m = c.m
    if done: return false

    if action in ["orbit", "view", "pinch", "neck"]: return true
    if action == "key":
        if spotter_clock >= 0.0 and m.state == "stalled": return true
        return _focus == "key" and m.state in ["off", "stalled", "ignition", "cranking"]
    if _return_drive(c) and action in ["gear", "N", "1", "2", "3", "4"]: return true
    if action == "gear": return _focus in c.GATES
    if action in c.GATES:
        if action == "N": return _focus in c.GATES
        return action == _focus and m.state == "running"
    if m.state != "running": return _focus == "brake" and action == "brake"
    if action in ["front", "vc", "rear"]:
        return _focus == action and c.pending[["front", "vc", "rear"].find(action)] < 0.0
    if action == "hb": return _focus == "hb" and m.handbrake
    if action == "brake": return _focus == "brake" or _return_drive(c)
    if action == "wheel": return c.sim.progress >= STEERING_START and _focus in ["wheel", "left", "gas", "", "brake", "ease"] and not m.handbrake and m.gear != "N"
    if action == "gas":
        if m.gear == "N" or m.clutch: return false
        if m.handbrake: return _focus in ["gas", "hb"]

        if c.sim.progress >= STEERING_START and _focus in ["front", "rear"]: return c.owns("gas")
        return _focus in ["gas", "ease", "tach", "hb", "coolant", "left", "wheel", ""] and not _switching(c)
    return false

func _switching(c) -> bool:
    return c.pending[0] >= 0.0 or c.pending[1] >= 0.0 or c.pending[2] >= 0.0

func waiting_for_shift(c) -> bool:
    # Keep the reading at the target while the driver lifts off and shifts,
    # including a deliberate tap into N between gears.
    return (c.m.state == "running" and c.m.gear != _focus and _focus in ["2", "3", "4"]
        and c.sim.progress < 300.0 and next_gear == _focus)

func waiting_for_lock(c) -> bool:

    if c.m.state != "running": return false
    if _focus == "rear" and c.m.rear_lock and c.sim.progress >= REAR_STOP: return true
    var clear: float = c.sim.road.GATE_START + c.sim.road.GATE_STEP + GATE_CLEARANCE
    return _focus == "front" and c.m.front_lock and c.sim.progress >= clear

func climb(c):

    var road = c.sim.road
    var m = c.m
    var s: float = c.sim.progress
    if m.state != "running" or m.handbrake or m.speed <= 0.0 or m.clutch: return
    if not (m.coupled and m.front_lock and m.rear_lock and m.gear == "G"): return
    if heat_base < 0.0:
        heat_base = m.temp
        heat_start = minf(s, END[3])
    var fraction := clampf((s - heat_start) / (road.RAMP - heat_start), 0.0, 1.0)
    m.temp = maxf(m.temp, lerpf(heat_base, m.WARNING_TEMP, fraction))
    if s >= road.RAMP:
        m.temp = maxf(m.temp, m.WARNING_TEMP)
        heat_alert = elapsed
        c.cluster.hot_since = c.clock

func reset(c):
    elapsed = 0.0
    heat_alert = -1.0
    completed_gears = 0
    last_driver_state = ""
    throttle_report = false
    done = false
    _since = 0.0
    _instruction = ""
    _focus = ""
    _orbit = 0.0
    _zoom = 0.0
    started = false
    gear_age = 0.0
    last_gear = "N"
    next_gear = ""
    tried.fill(false)
    last_stop = -1
    recover(c)
    rear_released = false
    rolling = false
    spotter_seen = false
    spotter_clock = -1.0
    spotter_view.clear()
    return_since = -1.0

func recover(c):
    if spotter_clock >= 0.0: _end_demo(c.sim, true)
    next_gear = ""
    if c.sim.progress < 1.0: completed_gears = 0
    diagonal = false
    c.sim.spotter_blend = 0.0
    c.sim.spotter_front = false
    jamming = 0.0
    c.m.rut_load = 0.0
    if c.sim.progress < c.sim.road.CREST:
        heat_alert = -1.0
        heat_base = -1.0
        heat_start = -1.0

func _begin_demo(sim, both: bool):
    diagonal = both
    sim.spotter_front = false
    spotter_seen = true
    spotter_clock = 0.0
    spotter_view = [sim.orbit_yaw, sim.orbit_pitch, sim.zoom_factor, sim.look, sim.neck, sim.near_view]
    sim.set_neck(false)
    sim.near_view = false

func _end_demo(sim, restore: bool):
    sim.spotter_blend = 0.0
    sim.spotter_front = false
    if restore and not spotter_view.is_empty():
        sim.orbit_yaw = spotter_view[0]
        sim.orbit_pitch = spotter_view[1]
        sim.zoom_factor = spotter_view[2]
        sim.near_view = spotter_view[5]
        sim.look = spotter_view[3]
        sim.set_neck(spotter_view[4])
    spotter_clock = -1.0
    spotter_view.clear()

func _spotter(c, dt: float):

    var sim = c.sim
    if spotter_clock < 0.0: return
    if c.m.state != "stalled":
        _end_demo(sim, true)
        return
    if c.owns("orbit") or sim.neck:
        _end_demo(sim, false)
        return
    spotter_clock += dt
    if diagonal:
        # Rotate outside the van before closing in. Reverse the move before
        # changing wheels, with a pause directly behind the van each time.
        if spotter_clock >= DUAL_DURATION:
            _end_demo(sim, false)
            return
        var front := spotter_clock >= DUAL_DURATION * 0.5
        var t := spotter_clock - (DUAL_DURATION * 0.5 if front else 0.0)
        var sweep := smoothstep(0.5, 1.95, t) * (1.0 - smoothstep(3.85, 5.4, t))
        var zoom := smoothstep(1.35, 2.5, t) * (1.0 - smoothstep(3.55, 4.55, t))
        var settle := 1.0 if front else smoothstep(0.0, 0.7, t)
        sim.orbit_yaw = lerp_angle(spotter_view[0], 0.0, settle) + (1.78 if front else -1.21) * sweep
        sim.orbit_pitch = lerpf(spotter_view[1], 0.0, settle) - 0.13 * sweep
        sim.look = spotter_view[3].lerp(Vector2.ZERO, settle)
        sim.zoom_factor = lerpf(spotter_view[2], 1.0, settle) - 0.275 * zoom
        sim.spotter_front = front
        sim.spotter_blend = zoom
    elif spotter_clock >= DEMO_DURATION:
        _end_demo(sim, true)
    else:
        var move := smoothstep(0.5, 2.8, spotter_clock) * (1.0 - smoothstep(5.65, DEMO_DURATION, spotter_clock))
        sim.orbit_yaw = lerp_angle(spotter_view[0], -1.26, move)
        sim.orbit_pitch = lerpf(spotter_view[1], -0.13, move)
        sim.zoom_factor = lerpf(spotter_view[2], 0.685, move)
        sim.look = spotter_view[3].lerp(Vector2.ZERO, move)
        sim.spotter_blend = smoothstep(0.36, 1.0, move)

func view_input(pinch: bool, pixels: float):
    if pinch: _zoom += pixels
    else: _orbit += pixels

func obstacle(s: float) -> int:
    for i in 4:
        if s >= START[i] and s < END[i]: return i
    return -1

func pedals(c, gas: float, brake: float, dt: float) -> Vector2:
    var m = c.m
    var s: float = c.sim.progress
    var i = obstacle(s)

    var feeding = m.state == "running" and m.gear not in ["N", "R"] and not m.clutch and not m.handbrake and brake < 0.06
    var slip: float = c.sim.scuff

    var crawl_limit = 0.12 + 0.3 * smoothstep(1.3, 3.8, slip)
    if m.rut_load > 0.03: crawl_limit = 0.42
    var trapped = feeding and i >= 0 and absf(m.speed) < crawl_limit and m.plough > 500.0 and gas > 0.13
    if trapped and (slip > 1.0 or m.rut_load > 0.02 or (gear_age > 2.2 and absf(m.speed) < 0.035 and m.acceleration < 0.05)):
        jamming += dt
    else: jamming = maxf(0.0, jamming - 3.0 * dt)
    m.rut_load = smoothstep(0.45, 1.3, jamming) if feeding else 0.0
    if m.state != "running" and (i >= 0 or s >= 438.0): return Vector2(0.0, 0.98)
    if m.handbrake and absf(m.speed) < 0.2:
        return Vector2(gas, 0.98)
    if s >= 310.0 and s < 438.0 and not m.handbrake and m.coupled:

        gas = minf(gas, 0.79)
    if i >= 0 and absf(m.speed) < 0.22:
        if m.gear == "N" or (gas < 0.1 and m.gear in ["G", "1"]):
            return Vector2(0.0, 0.98)

    return Vector2(gas, brake)

func update(c, dt):
    if done: return
    elapsed += dt
    var sim = c.sim
    var m = c.m
    var s: float = sim.progress
    var i = obstacle(s)
    if m.state == "running": started = true
    if m.state != last_driver_state:
        if m.state == "stalled":
            throttle_report = m.handbrake
            c.clear_input()
        last_driver_state = m.state
    if s < 310.0 and m.gear in ["1", "2", "3", "4"]:
        completed_gears = maxi(completed_gears, int(m.gear))
    if s >= 298.0 and completed_gears < 4:

        c.werk.recover(c)
        c.werk.notice = "Try all four gears again."
        c.werk.notice_age = 2.5
        return
    if s >= START[3] and s < STEERING_START and heat_alert < 0.0: climb(c)
    elif heat_alert >= 0.0 and elapsed - heat_alert < 1.0 and m.state == "running":

        m.temp = minf(m.MAX_TEMP, m.temp + 0.96 * dt)
    if s > 2.0: rolling = true
    if last_gear != m.gear:
        last_gear = m.gear
        gear_age = 0.0
        if m.gear != "N": next_gear = ""
    gear_age += dt
    if m.state == "stalled":
        if i >= 0 and not throttle_report:
            if i >= 2 and ( not tried[i] or not sim.road.ruts_active()):
                sim.road.open_ruts(sim, i == 3)
                if i == 3 and not tried[i]: _begin_demo(sim, true)
            tried[i] = true
            last_stop = i
            if i == 2 and not spotter_seen: _begin_demo(sim, false)
        else: last_stop = -1
    if spotter_clock >= 0.0: _spotter(c, dt)
    # Wait for a genuine pull to 2,500 rpm, not a free rev at launch.
    if s < 300.0 and completed_gears < 4 and m.state == "running" and not m.handbrake:
        if m.gear in ["1","2","3"] and m.rpm >= SHIFT_RPM and m.gear_rpm(m.speed, m.gear) > SHIFT_RPM * 0.85:
            next_gear = str(int(m.gear) + 1)
    done = rolling and s >= BAY and not m.front_lock and not m.rear_lock
    var last = _focus
    throttle_mark = 0.75 if s >= 310.0 and s < 438.0 else (0.18 if m.gear == "1" else 0.48)
    _choose(c, m, s, i)
    if _focus != last: _since = elapsed

func prompt(c) -> String:
    if c.gear_drag and c.target == _focus and c.target != c.m.gear: return "Release for " + ("neutral" if c.target == "N" else c.target) + "."
    return _instruction

func _cue(control: String, words: String):
    _focus = control
    _instruction = words

func _gear(m, goal: String, words: String):
    if m.gear != "N" and (goal == "G" or m.gear in ["R", "G"] or (goal == "1" and m.gear != "2")):
        _cue("N", "Tap the gear knob or N for neutral.")
    elif goal == "G" and absf(m.speed) > m.STOP_EPS: _cue("brake", "Stop for G.")
    else: _cue(goal, words)

func _lock(c, index: int, words: String):
    if c.pending[index] < 0.0: _cue(["front", "vc", "rear"][index], words)
    elif c.pending[index] == 0.0: _cue("brake", "Lift off and brake to settle the wheels.")
    else: _cue("", "")

func _choose(c, m, s: float, i: int):
    var kmh: float = absf(m.speed) * 3.6
    var g: String = m.gear
    if spotter_clock >= 0.0:
        if diagonal:
            _cue("", "Use zoom and rotate to see where you are losing traction.")
        elif spotter_clock < 3.7:
            _cue("", "In some circumstances you may need the rear differential to get unstuck.")
        else:
            _cue("", "Rotate and zoom are always available. Use them to check your line.")
        return
    if m.state == "stalled":
        if absf(m.speed) > 0.14:
            _cue("brake", "Stop before turning the key.")
        elif last_stop == 1:
            _cue("key", "When you need more traction, engage the Gelände gear. Tap the key.")
        else:
            _cue("key", "Handbrake stall. Tap the key for ignition." if throttle_report else "Stalled. Tap the key for ignition.")
        return
    if m.state != "running":
        if m.state == "cranking":
            _cue("key", "Release the key and try again." if m.cold_crank else "Keep holding the key.")
        elif m.state == "ignition":
            if c.owns("key"): _cue("key", "Release the key. Wait for the glow light to go out." if m.glowing() else "Release the key, then hold it to start.")
            else: _cue("key", "Wait for the glow plug light to go out." if m.glowing() else "Hold the key for 2 seconds to start.")
        else: _cue("key", "Tap the key for ignition.")
        return
    if g == "R" or m.speed < - 0.65:
        if absf(m.speed) > 0.15: _cue("brake", "Brake to a stop.")
        else: _cue("N", "Tap the gear knob or N for neutral.")
        return
    if s < 310.0: _road(c, m, s, kmh)
    elif s < 438.0: _soil(c, m, s, i)
    elif s < STEERING_START: _heat(c, m, s)
    else: _steering(c, m, s)

func _move(c, m, gas: float):
    throttle_mark = gas
    if c.brake > 0.08: _cue("brake", "Release the brake.")
    elif c.gas < gas * 0.87:
        _cue("gas", "Gently accelerate to bring revs up." if gas == 0.8 else "Apply %d%% throttle." % roundi(gas * 100.0))
    elif m.handbrake: _cue("hb", "Hold the throttle. Release the handbrake.")
    else: _cue("", "")

func _road(c, m, s, kmh):
    var g = m.gear
    if next_gear != "":
        var name = {"2": "2nd", "3": "3rd", "4": "4th"}[next_gear]
        _cue(next_gear, "Lift off. Select %s." % name)
    elif g in ["G", "N"] or (kmh < 5.0 and g != "1" and completed_gears < 4):
        _gear(m, "1", "Tap 1 for first gear.")
    elif m.handbrake: _move(c, m, 0.2)
    elif completed_gears < 4:
        throttle_mark = 0.65
        if c.gas < 0.56: _cue("gas", "Accelerate to 2,500 rpm.")
        else: _cue("tach", "")
    else:
        _cue("gas" if c.gas < 0.1 else "", "")

func _soil(c, m, s, i):
    var g = m.gear
    if not tried.has(true) and g == "4":
        _cue("gas" if c.gas < 0.1 else "", "")
    elif not m.coupled and (tried[0] or s >= 345.0): _lock(c, 1, "Connect the VC. Centre knob.")
    elif s < 346.0 and tried[0] and g != "1": _gear(m, "1", "Tap 1.")
    elif s >= 380.0 and not m.rear_lock and (tried[2] or s >= 409.0): _lock(c, 2, "Tap the right knob to lock the rear diff.")
    elif tried[3] and not m.front_lock: _lock(c, 0, "Lock the front diff. Left knob.")
    elif s >= 346.0 and (tried[1] or s >= 379.0) and g != "G": _gear(m, "G", "Left and down for G gear.")
    elif g == "N": _gear(m, "1", "Tap 1 for first gear.")
    elif m.handbrake: _move(c, m, 0.8)
    elif c.brake > 0.08: _cue("brake", "Release the brake.")
    elif c.gas < 0.7: _cue("gas", "")
    else: _cue("", "")

func _heat(c, m, s):
    if not m.coupled: _lock(c, 1, "Connect the VC.")
    elif not m.rear_lock: _lock(c, 2, "Lock the rear diff.")
    elif not m.front_lock: _lock(c, 0, "Lock the front diff.")
    elif m.gear != "G": _gear(m, "G", "Left and down for G gear.")
    elif m.handbrake: _move(c, m, 0.65)
    elif heat_alert >= 0.0 and elapsed - heat_alert < WARNING_DURATION and s < c.sim.road.CREST:
        throttle_mark = 1.0
        _cue("coolant", "Coolant light flashing. Hold full power uphill. Ease off at the crest.")
    elif s < c.sim.road.CREST:
        throttle_mark = 1.0
        if c.gas < 0.98: _cue("gas", "Slippery climb. Full power.")
        else: _cue("", "")
    elif c.gas < 0.1 or c.gas > 0.7:
        throttle_mark = 0.3
        _cue("gas", "")
    else: _cue("", "")

func _steering(c, m, s):
    var first: float = c.sim.road.GATE_START
    var second: float = first + c.sim.road.GATE_STEP
    if m.gear == "N": _gear(m, "1", "Tap 1.")
    elif m.handbrake: _move(c, m, 0.32)
    elif m.front_lock:
        # Keep the steering heavy until the rear of the van clears gate two.
        if s < second + GATE_CLEARANCE:
            _cue("left" if s < first else "wheel", "Steer between the cones and feel how hard steering is with the front diff locked.")
        else:
            _cue("front", "Unlock the front diff.")
    elif s < REAR_STOP:
        throttle_mark = 0.32
        _cue("gas" if c.gas < 0.08 else "", "")
    elif m.rear_lock:
        _cue("rear", "Asphalt ahead. Unlock the rear diff.")
    else:
        if not rear_released:
            rear_released = true
            return_since = elapsed
        throttle_mark = 0.32
        _cue("gas" if c.gas < 0.08 else "", "Now let’s pick up some speed and take the car back." if elapsed - return_since < 5.8 else "")

func _xy(s: float) -> Vector2:
    return Vector2(717.0 + 366.0 * s / 700.0, 74.0)

func draw(c):
    var s: float = clampf(c.sim.progress, 0.0, 700.0)
    c.panel(Rect2(688, 11, 424, 86), Color(INK, 0.86))
    var start = _xy(0.0)
    var finish = _xy(700.0)
    var here = _xy(s)
    c.draw_line(start, finish, Color("#fff9e7"), 5.0, true)
    if s > 1.0: c.draw_line(start, here, TEAL, 5.0, true)
    var phase = 0
    for j in STATIONS.size():
        var station: float = STATIONS[j]
        if s >= station: phase = j
        var p = _xy(station)
        c.draw_circle(p, 8.0, INK, true, -1, true)
        c.draw_circle(p, 5.0, TEAL if s >= station else c.GOLD, true, -1, true)
    c.flag(finish.x - 7.0, finish.y - 10.0, 5, 4)
    c.draw_circle(here, 13.0, INK, true, -1, true)
    c.draw_circle(here, 10.0, c.WHITE, true, -1, true)
    c.draw_circle(here, 7.0, Color("#ee5122"), true, -1, true)
    var area = ["STRAIGHT", "BRAKING", "SAND", "MUD", "RUTS", "SLOPE", "CLIMB", "STEERING", "RETURN"][phase]
    c.type_at(c.PRINT, "SYNCRO EXPERIENCE   /   " + area, 900, 37, 26, c.WHITE)
    c.label(c.formatted(c.sim.elapsed), c.TIMER, 25, c.WHITE, true, 5)
    if c.sim.spotter_blend > 0.9 and not c.paused:
        var i := 0 if c.sim.spotter_front else 3
        var hub: Vector3 = c.sim.hubs[i].global_position
        var gap: Vector3 = hub - Vector3.UP * (c.m.radius + c.sim.road.wheel_gap(i) * 0.5)
        var pos = (c.sim.cam.unproject_position(gap) - c.offset) / c.unit
        var alpha := smoothstep(0.9, 1.0, c.sim.spotter_blend)
        c.werk.briefing._ring(c, pos, 32.0 + 3.0 * sin(elapsed * 5.0), alpha)
        var caption := "NO CONTACT"
        if diagonal: caption = "LEFT FRONT" if i == 0 else "RIGHT REAR"
        c.label(caption, pos + Vector2(133, -16.0), 22, Color(TEAL, alpha), true, 4)
    if not c.paused and not done and not c.werk.briefing.active and _focus != "": _highlight(c)

func _highlight(c):
    var p := Vector2.ZERO
    var move := Vector2.ZERO
    var radius := 60.0
    var r := Rect2()
    var t: float = elapsed - _since
    var fade := 0.77 + 0.23 * sin(t * 5.0)
    var color := Color(TEAL, fade)
    if _focus in c.GATES:
        p = c.N + (c.lever if c.gear_drag else c.GATES[c.m.gear])
        radius = c.KNOB_RADIUS + 6.0
        if _focus == "N":
            c.draw_arc(c.N, 26.0, 0.0, TAU, 48, color, 4.0, true)
        else:
            move = c.N + c.GATES[_focus] - p
            c.draw_arc(p + move, 26.0, 0.0, TAU, 48, color, 4.0, true)
    elif _focus == "damage":
        r = Rect2(93, 1, 230, 48)
        p = r.get_center()
    elif _focus in ["view", "pinch"]:
        var body = c.sim.body
        p = (c.sim.cam.unproject_position(body.global_position + Vector3.UP * 1.1) - c.offset) / c.unit
        p = p.clamp(Vector2(625, 238), Vector2(1190, 451))
        if _focus == "pinch":
            var span = 72.0 + 42.0 * sin(3.2 * t)
            for side in [-1.0, 1.0]:
                var finger = p + Vector2(span * side, 0.0)
                c.draw_circle(finger, 21.0, Color(INK, 0.72), true, -1, true)
                c.draw_circle(finger, 15.0, color, true, -1, true)
            return
        move.x = 130.0
        radius = 110.0
    elif _focus == "coolant":
        p = Vector2(1025, 708)
        radius = 29.0
    elif _focus == "tach":
        p = Vector2(1062, 675)
        radius = 68.0
    elif _focus == "key":
        p = c.KEY + KEY_OFFSET
        radius = KEY_RADIUS
    elif _focus == "hb":
        p = c.HB + Vector2.from_angle(c.brake_angle()) * 131.0
        radius = 52.0
    elif _focus in ["wheel", "left"]:
        p = c.WHEEL
        move.x = -102.0 if _focus == "left" else 102.0
        radius = 207.0
    elif _focus in ["vc", "rear", "front"]:
        p = c.DIFF.position + Vector2(42 + ["front", "vc", "rear"].find(_focus) * 80, 109)
        radius = 33.0
    else:
        var i := 0 if _focus == "clutch" else (1 if _focus == "brake" else 2)
        r = c.pedal_rect(i).grow(7)
        p = r.get_center()
        if _focus in ["gas", "ease"]:
            var goal = throttle_mark if _focus == "gas" else 0.2
            var at_y = c.GAS.end.y - c.GAS.size.y * goal
            p.y = c.GAS.end.y - c.GAS.size.y * (0.05 if _focus == "gas" else 0.86)
            move.y = at_y - p.y
            r = c.GAS.grow(7.0)
            var edge = Vector2(r.position.x - 6.0, at_y)
            c.draw_colored_polygon(PackedVector2Array([edge, edge + Vector2(-20, -11), edge + Vector2(-20, 11)]), color)
            c.draw_line(edge + Vector2(7, 0), edge + Vector2(69, 0), Color(INK, 0.83), 7.0, true)
            c.draw_line(edge + Vector2(7, 0), edge + Vector2(69, 0), color, 3.0, true)
    if r.has_area():
        c.draw_rect(r, Color(INK, 0.7), false, 9.0, true)
        c.draw_rect(r, color, false, 5.0, true)
    else:
        c.draw_arc(p, radius, 0.0, TAU, 80, Color(INK, 0.6), 9.0, true)
        c.draw_arc(p, radius, 0.0, TAU, 80, color, 5.0, true)
    if rear_released or t < 1.65 or c.gear_drag or c.holding_wheel or c.owns(_focus): return
    var phase := fmod(t - 1.65, 1.6) / 1.6
    var at := p + move * smoothstep(0.2, 0.72, phase)
    var alpha := smoothstep(0.0, 0.14, phase) * (1.0 - smoothstep(0.72, 1.0, phase))
    if _focus == "G" and c.m.gear == "N":
        var turn = p + Vector2(move.x, 0)
        var mid = p.lerp(turn, smoothstep(0.16, 0.47, phase))
        at = mid.lerp(p + move, smoothstep(0.49, 0.82, phase))
        c.draw_polyline(PackedVector2Array([p, mid, at]), Color(TEAL, alpha * 0.86), 6.0, true)
    elif move.length() > 4.0:
        c.draw_line(p, at, Color(TEAL, alpha * 0.7), 7.0, true)
    c.draw_arc(at, 13.0 + phase * 23.0, 0.0, TAU, 44, Color(TEAL, alpha), 3.0, true)
    var angle = 0.62 if at.x > 1300.0 else - 0.54
    if at.y > 620.0: angle = 2.4 if at.x > 1300.0 else -2.35
    c.transform_ui(at, angle)
    c.werk.briefing._hand(c, alpha * 0.89)
    c.transform_ui()
