extends RefCounted


enum {ENGINE, GEARBOX, FRONT_DIFF, REAR_DIFF, VC, FRONT_SUSP, REAR_SUSP, BODY}
const names = ["Engine", "Gearbox", "Front differential", "Rear differential", "Viscous coupling", "Front suspension", "Rear suspension", "Underbody"]
const tips = [
    "Keep the revs down and watch the temperature.",
    "Match your revs and ease off before shifting.",
    "Unlock the front on firm ground.",
    "Unlock the rear on firm ground.",
    "Ease off wheelspin and let it cool.",
    "Slow down before rocks and holes.",
    "Let the back wheels clear bumps before speeding up.",
    "Change line to keep high rocks away from the sills."
]
var values = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var causes = ["", "", "", "", "", "", "", ""]
var recent_causes := ["", "", "", "", "", "", "", ""]
var hard := false
var _sources = [{}, {}, {}, {}, {}, {}, {}, {}]
var fatal := -1
var warning := ""
var sound := ""

const ALERTS = [25.0, 50.0, 75.0, 90.0]
var _advice_time := 0.0
var _cue_time := 0.0
var _primed := false
var _rpm := 0.0
var _gear := "N"
var _clutch := false
var _speed := 0.0
var _spin = [0.0, 0.0, 0.0, 0.0]
var _travel = [0.0, 0.0, 0.0, 0.0]
var _compression = [0.0, 0.0, 0.0, 0.0]
var _strike = [0.0, 0.0, 0.0, 0.0]
var _shock_wait = [0.0, 0.0]

func reset() -> void:
    values.fill(0.0)
    causes.fill("")
    recent_causes.fill("")
    for source in _sources: source.clear()
    fatal = -1
    warning = ""
    sound = ""
    _advice_time = 0.0
    _cue_time = 0.0
    _primed = false
    _compression.fill(0.0)
    _strike.fill(0.0)
    _shock_wait.fill(0.0)

func peak() -> int:
    return floori(values[worst()])

func total() -> float:
    var sum := 0.
    for v in values: sum += v
    return sum

func set_hard(on: bool):
    hard = on
    if hard and total() >= 99.999999 and fatal < 0:
        fatal = worst()
        warning = "Total damage limit. Call recovery."
        sound = "break"

func recent_reason(i: int) -> String:
    var reason: String = recent_causes[i]
    match reason:
        "Locked turn on firm ground": return "Locked diff turn"
        "Wheelspin then grip": return "Sudden grip"
        "High-rev hill start": return "High-rev hill start"
        "Sustained high revs": return "Sustained high revs"
        "Front bumper", "Rear bumper", "Crossmember", "Oil sump", "Gearbox casing":
            return reason + " strike"
        "Left sill", "Right sill", "Front arms", "Rear arms": return reason + " scrape"
        "Front differential", "Rear differential": return "Diff housing strike"
        "": return "Impact"
    return " ".join(reason.split(" ",false).slice(0,4))

func worst() -> int:
    return values.find(values.max())

func condition(i: int) -> String:
    var v: float = values[i]
    if v >= 100.0: return "Failed"
    if v >= 90.0: return "Critical"
    if v >= 75.0: return "Severe"
    if v >= 50.0: return "Worn"
    if v >= 25.0: return "Moderate"
    if v >= 1.0: return "Minor"
    return "Good"

func _wear(i: int, points: float, cause: String, cue: String = "") -> void:
    if points <= 0.0 or fatal >= 0: return
    var old: float = values[i]
    var remaining := 100.0-total() if hard else 100.0-old
    points = clampf(points,0.0,maxf(0.0,remaining))
    values[i] = minf(100.0,old+points)
    recent_causes[i] = cause
    var sources: Dictionary = _sources[i]
    sources[cause] = sources.get(cause, 0.0) + points
    if sources[cause] >= sources.get(causes[i], 0.0) or values[i] >= 100.0:
        causes[i] = cause
    if values[i] >= 100.0 or (hard and total() >= 99.999999):
        fatal = i
        if cause=="Road collapse": causes[i] = cause
        warning = names[i] + " failed. Call recovery." if values[i]>=100. else "Total damage limit. Call recovery."
        sound = "break"
        return
    if cue != "" and _cue_time <= 0.0:
        sound = cue
        _cue_time = 1.4

    for threshold in ALERTS:
        if old < threshold and values[i] >= threshold and (_advice_time <= 0.0 or threshold >= 75.0):
            var tip: String = tips[i]
            if cause == "Wheelspin then grip": tip = "Lift off when the tyres spin."
            warning = "%s %d%%. %s" % [names[i], floori(values[i]), tip]
            _advice_time = 4.0

func _powertrain(sim, dt: float, gas: float, brake: float) -> void:
    var m = sim.m


    var hot := clampf((m.vc_temp - 95.0) / 50.0, 0.0, 2.0)
    _wear(VC, dt * hot * hot * 1.3, "Coupling overheated")
    if m.state != "running" or m.failure != "": return


    if not m.guided_training:
        var revs := maxf(0.0, (m.rpm - m.rated_rpm) / (m.governor - m.rated_rpm))
        var heat := maxf(0.0, (m.temp - m.WARNING_TEMP) / (m.MAX_TEMP - m.WARNING_TEMP))
        _wear(ENGINE, minf(99.9 - values[ENGINE], dt * 1.1 * revs * revs), "Sustained high revs")
        _wear(ENGINE, minf(99.9 - values[ENGINE], dt * 0.6 * heat * heat), "Coolant overheating")
    if not _primed or m.clutch or m.gear == "N": return


    if _gear != m.gear or _clutch:
        var target: float = m.gear_rpm(m.speed, m.gear)
        var hard_start: bool = absf(m.speed) < 1.0 and absf(sim.grade) > 0.08 and _rpm > m.rated_rpm * (3500.0 / 4500.0) and gas > 0.75
        if target > m.rated_rpm * (4300.0 / 4500.0) or hard_start:
            var mismatch: float = (target - _rpm) / m.CONVERT
            var work: float = 0.5 * m.engine_i * maxf(0.0, mismatch * mismatch - pow(1800.0 / m.CONVERT, 2.0))
            _wear(GEARBOX, work / 1050.0, "High-rev hill start" if hard_start else "Mismatched downshift", "clunk")
    if gas < 0.35 or brake > 0.05 or m.handbrake or sim.impact > 0.0: return
    for axle in 2:
        if axle == 0 and not m.coupled: continue
        if _shock_wait[axle] > 0.0: continue


        var work := 0.0
        for j in 2:
            var i := axle * 2 + j
            var prior := absf(_spin[i] - _speed / m.radius)
            var now := absf(m.spin[i] - m.speed / m.radius)
            if prior > 20.0 and (prior - now) / dt > 220.0 and sim.grip[i] > 0.35:
                work += 0.5 * m.wheel_i * (prior * prior - now * now)
        if work > 0.0:
            _wear(FRONT_DIFF + axle, work / 480.0, "Wheelspin then grip", "clunk")
            _wear(GEARBOX, work / 995.0, "Wheelspin then grip", "clunk")
            _shock_wait[axle] = 0.45

func _locks(sim, dt: float) -> void:
    var m = sim.m
    if not m.front_lock and not m.rear_lock: return


    var travel := absf(m.speed) * dt
    var strain := maxf(0.0, absf(tan(sim.angle)) * 2.0 * sim.half_track / sim.base_length - 0.018)
    for axle in 2:
        if not (m.front_lock if axle == 0 else m.rear_lock): continue
        var mu := minf(sim.grip[2 * axle], sim.grip[2 * axle + 1])
        var load: float = minf(m.patch_load[2 * axle], m.patch_load[2 * axle + 1]) * m.supported
        var stress := travel * strain * smoothstep(0.54, 0.94, mu) * load
        if m.front_lock and m.rear_lock: stress *= 1.16
        _wear(FRONT_DIFF + axle, stress * (2.2 if axle == 0 else 1.8), "Locked turn on firm ground",
            "scrub" if stress > 0.2 * dt else "")

func _suspension(sim, dt: float) -> void:
    var speed := absf(sim.m.speed)


    var closing: float = sim.collision_speed
    if absf(closing) > 0.35:
        var absorbed: float = 0.5 * sim.m.mass * (closing * closing - 0.35 * 0.35)
        _wear(FRONT_SUSP if closing > 0.0 else REAR_SUSP, absorbed / 760.0, "Hard collision", "thump")


    var severity := smoothstep(2.1, 5.25, speed)
    for axle in 2:
        var impulse := 0.0
        var axle_share: float = sim.m.rear_share / 0.54 if axle == 1 else (1.0 - sim.m.rear_share) / (1.0 - 0.54)
        for j in 2:
            var i := 2 * axle + j

            var y: float = sim.suspension.stroke[i]
            if _primed:
                var rate: float = (y - _travel[i]) / dt
                _compression[i] = lerpf(_compression[i], rate, 1.0 - exp(-dt / 0.035))
                var v: float = maxf(0.0, _compression[i])


                var threshold: float = 0.82 * sqrt(sim.total_travel / 0.17)
                var energy: float = 0.5 * 320.0 * axle_share * (sim.m.mass / sim.m.MASS) * maxf(0.0, v * v - threshold * threshold)

                var damping := lerpf(1.0, 0.6, smoothstep(0.001, 0.02, sim.sink[i]))
                impulse += maxf(0.0, energy - _strike[i]) * damping
                _strike[i] = energy
            _travel[i] = y
        _wear(FRONT_SUSP + axle, impulse * severity / 95.0, "Heavy compression", "thump")
    # Use real displacement to prevent wear while the van is stationary.
    # Charge only the strongest hit per component, independent of probe count.
    var under = sim.suspension
    if not under.touching or under.distance < 0.00001: return
    var points := PackedFloat32Array()
    var zones := PackedInt32Array()
    points.resize(values.size())
    points.fill(0.0)
    zones.resize(values.size())
    for j in under.depth.size():
        var depth: float = under.depth[j]
        if depth <= 0.0: continue
        var part: int = under.PARTS[j]
        var pressure := minf(1.0, depth / 0.12)
        var closing_depth := maxf(0.0, depth - under.prior[j])
        var scrape: float = under.distance * (0.23 + pressure * 3.6)
        var strike := closing_depth * (2.0 + minf(155.0, 1.9 * speed * speed))
        var loss := (scrape + strike) * (1.32 if part == ENGINE else 1.0)
        if loss > points[part]:
            points[part] = loss
            zones[part] = j
    for part in points.size():
        if points[part] > 0.0:
            _wear(part, points[part], under.LABELS[zones[part]], "thump" if points[part] > 0.6 else "scrape")

func step(sim, dt: float, gas: float, brake: float) -> void:
    sound = ""
    if fatal >= 0 or dt <= 0.0: return
    _advice_time -= dt
    _cue_time -= dt
    if _advice_time <= 0.0: warning = ""
    var m = sim.m
    if m.failure in ["heat", "ford"] and m.state != "running":
        _wear(ENGINE, 100.0, "Overheated" if m.failure == "heat" else "Water ingestion")
        return
    for axle in 2: _shock_wait[axle] -= dt
    _powertrain(sim, dt, gas, brake)
    _locks(sim, dt)
    _suspension(sim, dt)
    _gear = m.gear
    _clutch = m.clutch
    _rpm = m.rpm
    _speed = m.speed
    for i in 4: _spin[i] = m.spin[i]
    _primed = true
