extends RefCounted

# Race and stage practice. The training circuit has its own instructor.
const VC := 1
const REAR := 2
const FRONT := 4
const LOW := 8
const BACK_OUT := 16
const BOTH := REAR | FRONT
# Fewest changes first. Where two combinations work, favour the VC and
# keep steering free. Never connect a front lock to an undriven axle.
const OPTIONS := [
    VC, REAR, FRONT, LOW,
    VC | REAR, VC | LOW, REAR | LOW, VC | FRONT, BOTH, FRONT | LOW,
    VC | REAR | LOW, VC | BOTH, VC | FRONT | LOW, BOTH | LOW,
    VC | BOTH | LOW
]
const HOLD_SECONDS := 0.9
const HOLD_DISTANCE := 0.11
const PARTS := ["Engine", "Gearbox", "Front diff", "Rear diff", "VC", "Front suspension", "Rear suspension", "Underbody"]
var message := ""
var _duration := 0.0
var _cooldown := 0.0
var _reported := [0,0,0,0,0,0,0,0]
var _priority := 0
var _oil := false
var _failure := false
var _actions := 0
var _held := 0.0
var _anchor := Vector2.ZERO
var _attempt := ""
var _advised := ""
var _advised_at := Vector2.ZERO
var _sync := false

func reset():
    _reported.fill(0)
    _failure = false
    _oil = false
    _held = 0.
    _attempt = ""
    _advised = ""
    _cooldown = 0.
    _hide()

func _hide():
    message = ""
    _duration = 0.
    _actions = 0
    _priority = 0

func _damage(sim, enabled: bool):
    var m = sim.m
    var damage = sim.damage
    if _failure: return
    var level := 0
    var text := ""
    if damage.fatal >= 0 or m.failure != "":
        _failure = true
        level = 4
        if m.failure == "ford": text = "Engine flooded."
        elif m.failure == "heat": text = "Engine overheated."
        elif damage.fatal >= 0 and damage.hard and damage.peak()<100: text = "Total damage limit. Recover."
        elif damage.fatal >= 0: text = PARTS[damage.fatal] + " failed."
        else: text = "Engine failed."
    else:
        var worst := 0.0
        for i in _reported.size():
            var amount: float = damage.values[i]
            var band := 2 if amount >= 90. else (1 if amount >= 50. else 0)
            if band <= _reported[i]: continue
            _reported[i] = band
            if amount > worst:
                worst = amount
                level = band
                text = PARTS[i] + (" critical." if band == 2 else " damaged.")
        if m.oil_warning == 0: _oil = false
        if m.oil_warning == 2 and m.state == "running" and not _oil:
            _oil = true
            level = 3
            text = "Oil pressure critical."
    if enabled and level > 0 and level >= _priority:
        _actions = 0
        message = text
        _priority = level
        _duration = 4.0 if level == 4 else 3.2
        _cooldown = _duration + 0.55

func _missing(ui) -> int:
    var m = ui.m
    var mask := 0
    if not m.coupled and ui.pending[1] < 0.: mask |= VC
    if not m.rear_lock and ui.pending[2] < 0.: mask |= REAR
    if not m.front_lock and ui.pending[0] < 0.: mask |= FRONT
    if m.gear != "G" and not (ui.gear_drag and ui.target == "G"): mask |= LOW
    return mask

func _spinning(m) -> bool:
    # Only driven tyres slipping in the direction of drive. A locked wheel
    # skidding under braking, a stalled motor and a hanging belly don't count.
    var direction := -1.0 if m.gear == "R" else 1.0
    for i in range(0 if m.coupled else 2, 4):
        if direction * (m.spin[i] * m.radius - m.speed) > 0.72: return true
    return false

func _traction(mask: int, limits: Array, vc_max: float) -> float:
    # An open differential delivers equal torque to both wheels. With a
    # lock, the tyre still on the ground can take the rest of the load.
    var rear: float = limits[2] + limits[3] if mask & REAR else 2.0 * minf(limits[2], limits[3])
    if not (mask & VC): return rear
    var front: float = limits[0] + limits[1] if mask & FRONT else 2.0 * minf(limits[0], limits[1])
    return rear + minf(front, vc_max)

func _minimum(sim, missing: int) -> int:
    var m = sim.m
    var fitted: int = (VC if m.coupled else 0) | (REAR if m.rear_lock else 0) | (FRONT if m.front_lock else 0)
    if sim.water > 0.03 or m.gear == "R": missing &= ~LOW
    # Static breakaway force in N, using the same contact loads, rolling
    # resistance and torque limits as motor._step at negligible speed.
    var normal: float = m.mass * 9.80665 / sqrt(1.0 + sim.grade * sim.grade)
    var rear := clampf(m.rear_share + sim.grade * m.cg / m.wheelbase, 0.15, 0.85)
    var required: float = m.plough + normal * sim.grade * (-1.0 if m.gear == "R" else 1.0)
    var limits := []
    for i in 4:
        var load_n: float = normal * m.supported * 0.5 * (rear if i >= 2 else 1.0 - rear) * m.patch_load[i]
        var mu := clampf(sim.grip[i], 0.0, 1.0)
        var rr: float = 0.014 * m.resistance + 0.038 * maxf(0.0, 0.85 - mu) if mu > 0.0 else 0.0
        required += load_n * rr
        limits.append(load_n * (mu + rr))
    var vc_max: float = m.VC_LIMIT * m.final_drive / m.radius
    var available := _traction(fitted, limits, vc_max)
    # Use launch torque, since a free-spinning wheel can take the engine
    # to its governor. A lower ratio alone cannot improve tyre adhesion.
    # Estimate the force at this pedal position when choosing a ratio.
    # When a shift is unavailable, compare traction at a strong relaunch.
    var throttle: float = sim.effort if missing & LOW else maxf(0.78, sim.effort)
    var torque: float = minf(m.peak_clutch, throttle * m.full_torque(m.idle + 1160.0 * throttle))
    var drive: float = torque * m.final_drive / m.radius
    for change in OPTIONS:
        if (change & missing) != change: continue
        var setup: int = fitted | change
        if change & FRONT and not (setup & VC): continue
        var grip := _traction(setup, limits, vc_max)
        if grip < required or (change & (VC | BOTH) and grip <= available + 1.0): continue
        var force: float = drive * (0.85 if setup & VC else 0.875)
        if change & LOW and force * absf(m.ratios[m.gear]) >= required: continue
        var ratio := absf(m.ratios["G" if change & LOW else m.gear])
        if force * ratio < required: continue
        return change
    return 0

func _instruction(mask: int, m) -> String:
    if mask == BACK_OUT:
        if absf(m.speed) > m.STOP_EPS: return "Stop, then reverse out of the rut."
        return ("Select R." if m.gear == "N" else "Select N, then R.") + "\nBack up and try another line."
    var first := ""
    if mask & LOW:
        if absf(m.speed) > m.STOP_EPS: first = "Stop to select G."
        elif m.gear != "N": first = "Select N, then G."
        else: first = "Select G."
    var last := ""
    match mask & BOTH:
        BOTH: last = "Lock both diffs."
        REAR: last = "Lock rear diff."
        FRONT: last = "Lock front diff."
    if last and _sync and not (mask & LOW):
        first = "Brake." if m.gear == "G" else "Clutch and brake."
    if mask & VC:
        if last: last = "Engage VC. " + last
        else: first += (" " if first else "") + "Engage VC."
    return first + ("\n" if first and last else "") + last

func step(ui, dt: float):
    var sim = ui.sim
    var m = ui.m
    var enabled: bool = sim.assist and not sim.circuit and not sim.complete
    _duration -= dt
    _cooldown -= dt
    if _duration <= 0. or not enabled: _hide()
    _damage(sim, enabled)
    if not enabled or _priority > 0 or _failure:
        _held = 0.
        return
    if not _advised.is_empty() and sim.pos.distance_to(_advised_at) > 1.0: _advised = ""
    if m.state != "running" or sim.impact > 0. or sim.blocked > 0. or sim.rail_contact or absf(m.speed) > 0.5:
        _held = 0.
        _hide()
        return
    var missing := _missing(ui)
    # Let the driver release the accelerator or pass through neutral to
    # carry out a request. Drop selected and pending controls immediately.
    if _actions:
        if _actions == BACK_OUT:
            if m.gear not in ["G","N"] or sim.water > 0.01 or sim.pos.distance_to(_advised_at) > 0.26: _hide()
            else: message = _instruction(BACK_OUT, m)
        elif (m.gear == "N" and not (_actions & LOW)) or (m.gear == "R") != _advised.begins_with("R/") or sim.pos.distance_to(_advised_at) > 0.26:
            _hide()
        else:
            _actions &= missing
            if m.gear == "R" or sim.water > 0.03: _actions &= ~LOW
            if not _actions: _hide()
            else: message = _instruction(_actions, m)
    if (_actions or _cooldown > 0. or dt <= 0. or m.gear == "N" or m.handbrake
            or m.clutch or m.pedal_down > 0.20 or ui.brake > 0.01 or ui.gear_drag
            or sim.effort < 0.15 or ui.pending.max() >= 0. or not _spinning(m)):
        _held = 0.
        return
    # Confirm a real failed attempt before speaking. A crawling van still
    # making ground continually moves out of this small footprint.
    var attempt: String = m.gear + "/" + str(missing)
    if attempt == _advised:
        _held = 0.
        return
    if _held <= 0. or _attempt != attempt or sim.pos.distance_to(_anchor) > HOLD_DISTANCE:
        _anchor = sim.pos
        _attempt = attempt
        _held = 0.
    _held += dt
    if _held < HOLD_SECONDS: return
    var request := _minimum(sim, missing)
    # Don't ask for another lock if even that tyre has no purchase.
    # Confirm deep ruts for longer before suggesting a reverse manoeuvre.
    if (not request and m.gear == "G" and m.coupled and m.rear_lock
            and sim.water <= 0.01 and 0.0 <= sim.grade and sim.grade < 0.30
            and sim.sink.max() > 0.075 and sim.effort >= 0.45):
        if _held < 2.1: return
        request = BACK_OUT
    _held = 0.
    if request == 0: return
    _actions = request
    _advised = attempt
    _advised_at = sim.pos
    # The dashboard only engages a lock once axle speeds are within 4 rad/s.
    # On a lifted wheel, releasing the accelerator alone may never achieve it.
    _sync = (request & REAR and absf(m.spin[2] - m.spin[3]) >= 4.0) or (request & FRONT and absf(m.spin[0] - m.spin[1]) >= 4.0)
    message = _instruction(request, m)
    _duration = 5.2 if request & LOW else 4.0
