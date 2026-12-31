extends RefCounted


const MASS:= 1900.0
const FINAL:= 35.0 / 6.0
const RADIUS:= 16.0 * 0.0254 / 2.0 + 0.195 * 0.8
const RATIOS:= {"R": -6.03, "G": 6.03, "N": 0.0, "1": 3.78, "2": 2.06, "3": 1.23, "4": 0.78}
const CONVERT:= 30.0 / PI
const IDLE:= 900.0
const GOVERNOR:= 6000.0
const NORMAL_TEMP:= 80.0
const WARNING_TEMP:= 100.0
const MAX_TEMP:= 120.0
const COLD_TEMP:= 20.0
const OIL_FLICKER_AT:= 10.0
const OIL_STEADY_AT:= 15.0
const SEIZE_AT:= 20.0
const HANDBRAKE_STALL_AT:= 0.5
const STOP_EPS:= 0.04


const CURVE:= [Vector2(0, 0), Vector2(500, 43), Vector2(900, 82),
    Vector2(1300, 101), Vector2(1650, 116), Vector2(2000, 129), Vector2(2500, 138),
    Vector2(3000, 135), Vector2(3500, 129), Vector2(4000, 119),
    Vector2(4500, 51000 * CONVERT / 4500), Vector2(4650, 99),
    Vector2(5200, 87), Vector2(5700, 73), Vector2(5950, 64), Vector2(GOVERNOR, 0)]
const WHEEL_I:= 1.94
const ENGINE_I:= 0.176
const PEAK_CLUTCH:= 220.0
const VC_LIMIT:= 340.0
const RELEASE_TIME:= 1.3


var idle:= IDLE
var governor:= GOVERNOR
var ratios:= RATIOS.duplicate()
var radius:= RADIUS
var final_drive:= FINAL
var mass:= MASS
var rear_share:= 0.54
var wheelbase:= 2.455
var wheel_i:= WHEEL_I
var engine_i:= ENGINE_I
var peak_clutch:= PEAK_CLUTCH
var rated_rpm:= 4500.0
var peak_torque_rpm:= 2500.0
var rated_kw:= 51.0
var peak_nm:= 138.0
var displacement_ratio:= 1.0
var cylinders:= 4.0
var stock_curve:= true
var family:= "TD"
var turbo:= "Fixed"
var onset:= 1200.0
var full_boost:= 2050.0
var low_nm:= 82.0
var mid_nm:= 117.0
var pressure:= 1.0
var resistance:= 1.0
var coupling:= 1.0
var cg:= 0.78
var air:= 0.9408
var acceleration:= 0.0
var road_factor:= 1.0
var mud_factor:= 1.0
var sand_factor:= 1.0
var ballast_factor:= 1.0
var tone:= 1.0
var braking:= 1.0
var loaded_heat:= 0.0

func configure_tuning(d: Dictionary):
    family = d.family
    if family == "Auto":
        var tag = String(d.engine).to_upper()
        family = "TDI" if "TDI" in tag or "AFN" in tag else "TD"
    turbo = d.turbo
    if turbo == "Auto":
        turbo = "Variable" if family == "TDI" else ("None" if family in ["NA diesel", "Petrol"] else "Fixed")
    var petrol = family in ["Petrol", "Turbo petrol"]
    var variable = turbo == "Variable"
    onset = d.onset if d.onset > 0 else minf(idle * (1.12 if variable else 1.333333), governor * 0.7)
    if d.boost_max > 0 and d.onset == 0: onset = minf(onset, d.boost_max * 0.7)
    full_boost = d.boost_max if d.boost_max > 0 else minf(governor, maxf(onset + 300.0, peak_torque_rpm * (0.92 if variable else 0.82)))
    low_nm = d.low_nm if d.low_nm > 0 else peak_nm * (0.43 if family == "TDI" else (0.48 if petrol else 0.59))
    mid_nm = d.mid_nm if d.mid_nm > 0 else lerpf(low_nm, peak_nm, 0.58 if variable else (0.7 if turbo == "None" else 0.42))
    stock_curve = stock_curve and family == "TD" and d.low_nm == 0 and d.mid_nm == 0
    tone = 1.18 if petrol else (0.91 if family == "TDI" else 1.0)
    braking = 1.24 if petrol else (1.1 if family == "TDI" else 1.0)
    engine_i *= 0.79 if petrol else (1.09 if family == "TDI" else 1.0)
    if d.capacity > 0: peak_clutch = d.capacity
    cg = d.cg * 0.001
    air = 0.6125 * d.cd * d.area
    coupling = {"Weak": 0.48, "Standard": 1.0, "Aggressive": 1.65}[d.vc_mode]
    pressure = d.pressure / 2.5

    var factors = {"AT": [1.0, 1.0, 1.0, 1.0, 1.0], "Road": [1.06, 0.63, 0.72, 0.83, 0.78], "MT": [0.89, 1.22, 0.91, 1.06, 1.32], "Sand": [0.84, 0.85, 1.28, 0.92, 1.19]}[d.tread]
    road_factor = factors[0] * clampf(1.0 - 0.16 * absf(pressure - 1.0), 0.78, 1.0)
    mud_factor = factors[1]
    sand_factor = factors[2]
    ballast_factor = factors[3]
    resistance = factors[4] * pow(pressure, - 0.42)

func terrain_factor(soft: float, sand: float) -> float:
    return lerpf(ballast_factor, lerpf(mud_factor, sand_factor, clampf(sand, 0.0, 1.0)), clampf(soft * 2.5 + sand, 0.0, 1.0)) * clampf(1.0 + 0.15 * (1.0 - pressure), 0.85, 1.12)


func gear_rpm(v: float, g: String) -> float:
    return absf(v * ratios[g]) * final_drive * CONVERT / radius

func configure(d: Dictionary) -> void :

    idle = d.idle
    governor = d.redline
    for g in ["G", "1", "2", "3", "4"]: ratios[g] = float(d[g])
    ratios["R"] = - float(d.R)
    final_drive = preload("res://spec.gd").final_drive(d)
    mass = d.mass
    rear_share = d.rear_percent * 0.01
    wheelbase = d.wheelbase * 0.001
    radius = preload("res://spec.gd").radius(d)
    wheel_i = WHEEL_I * pow(radius / RADIUS, 2.0) * clampf(sqrt(d.width / 195.0), 0.85, 1.4)
    displacement_ratio = d.displacement / 1588.0
    cylinders = d.cylinders
    engine_i = ENGINE_I * clampf(pow(displacement_ratio, 0.8) * pow(cylinders / 4.0, 0.15), 0.55, 3.0)
    rated_rpm = d.power_rpm
    rated_kw = d.power
    peak_torque_rpm = d.torque_rpm
    peak_nm = d.torque
    peak_clutch = PEAK_CLUTCH * peak_nm / 138.0
    stock_curve = idle == IDLE and governor == GOVERNOR and rated_rpm == 4500.0 and rated_kw == 51.0 and peak_torque_rpm == 2500.0 and peak_nm == 138.0
    configure_tuning(d)

func full_torque(r: float) -> float:
    if r <= 0.0 or r >= governor: return 0.0
    if stock_curve: return jx_torque(r)

    var rated:= rated_kw * 1000.0 * CONVERT / rated_rpm
    var nm: float
    if r <= idle: nm = low_nm * r / idle
    elif r <= peak_torque_rpm:
        var t:= inverse_lerp(idle, peak_torque_rpm, r)
        nm = lerpf(low_nm, mid_nm, t * 2.0) if t < 0.5 else lerpf(mid_nm, peak_nm, 2.0 * t - 1.0)
    elif r <= rated_rpm:
        var fraction:= inverse_lerp(peak_torque_rpm, rated_rpm, r)
        nm = lerpf(peak_nm, rated, pow(fraction, 1.48 if family == "TDI" else 1.18))
    else:
        var over:= inverse_lerp(rated_rpm, governor, r)
        nm = rated * (1.0 - 0.46 * over) * (1.0 - smoothstep(0.92, 1.0, over))
    return minf(nm, minf(peak_nm, rated_kw * 1000.0 * CONVERT / r))




var patch_load:= [1.0, 1.0, 1.0, 1.0]
var supported:= 1.0
var plough:= 0.0
var fluid_drag:= 0.0
var speed:= 0.0
var rpm:= 0.0
var gear:= "N"
var state:= "off"
var handbrake:= true
var front_lock:= false
var rear_lock:= false
var coupled:= false
var vc:= 0.0
var temp:= COLD_TEMP
var warm_km:= 0.0
var failure:= ""
var key_held:= false
const GLOW_SECONDS:= 1.8
var glow_remaining:= 0.0
var cold_crank:= false
var ambient_c:= 14.0
var on_stand:= false

func glowing() -> bool:
    return glow_remaining > 1e-06 and state in ["ignition", "cranking"]
var attempts:= 0
var blackout:= false
var weakness:= 0.0
var guided_training:= false
var critical_seconds:= 0.0
var oil_warning:= 0
var _full_throttle_hold:= 0.0
var fuel:= 0.83
var charged:= false
var spin:= [0.0, 0.0, 0.0, 0.0]
var phase_time:= 0.0
var stutter:= 0.0
var smoke:= 0.0
var shaft_rpm:= 0.0
var vc_temp:= 25.0
var shift_error:= ""


var rut_load:= 0.0
var pedal_down:= 0.0
var clutch:= false:
    set(held):
        if held == clutch: return
        clutch = held
        if held: pedal_down = 1.0
        _prepare()

var _lug_time:= 0.0
var _assisted_bite:= false
var _crawl_stop:= 0.0
var _boost:= 0.0
var _launch:= false
var _launch_t:= 0.0
var _clutch_t:= 0.0
var _contact:= [0.0, 0.0, 0.0, 0.0]
var _limit:= [0.0, 0.0, 0.0, 0.0]
var _hold:= [0.0, 0.0, 0.0, 0.0]
var _shoe:= [0.0, 0.0, 0.0, 0.0]
var _braked:= [0.0, 0.0, 0.0, 0.0]

func reset() -> void :
    rut_load = 0.0
    acceleration = 0.0
    loaded_heat = 0.0
    clutch = false
    pedal_down = 0.0
    speed = 0.0
    patch_load.fill(1.0)
    supported = 1.0
    plough = 0.0
    fluid_drag = 0.0
    state = "off"
    gear = "N"
    rpm = 0.0
    phase_time = 0.0
    handbrake = true
    front_lock = false
    rear_lock = false
    coupled = false
    vc = 0.0
    temp = COLD_TEMP
    warm_km = 0.0
    failure = ""
    key_held = false
    glow_remaining = 0.0
    cold_crank = false
    ambient_c = 14.0
    on_stand = false
    attempts = 0
    blackout = false
    weakness = 0.0
    guided_training = false
    critical_seconds = 0.0
    oil_warning = 0
    _full_throttle_hold = 0.0
    fuel = 0.83
    charged = false
    spin.fill(0.0)
    _contact.fill(0.0)
    smoke = 0.0
    shaft_rpm = 0.0
    vc_temp = 25.0
    shift_error = ""
    _boost = 0.0
    _prepare()

func _prepare() -> void :
    _lug_time = 0.0
    _crawl_stop = 0.0
    stutter = 0.0
    _launch = gear in ["1", "R", "G"] and absf(speed) < 0.38
    _assisted_bite = pedal_down > 0.0 and gear in ["1", "R"]
    _launch_t = 0.0
    _clutch_t = 0.0

func start(rearm_stall:= false) -> bool:
    if not failure.is_empty():
        return false
    if state == "stalled":


        state = "ignition" if rearm_stall else "off"
        gear = "N"
        handbrake = true
    elif state == "off" and gear == "N":
        state = "ignition"
    elif state == "ignition" and gear == "N":
        return key_down()
    else:
        return false
    glow_remaining = GLOW_SECONDS if state == "ignition" else 0.0
    rpm = 0.0
    charged = false
    phase_time = 0.0
    _prepare()
    return true

func _stall() -> void :
    _full_throttle_hold = 0.0
    state = "stalled"
    phase_time = 0.0
    stutter = 0.0
    charged = false

func drown() -> void :
    if not failure.is_empty(): return
    failure = "ford"
    _stall()



func key_down() -> bool:
    if state == "running" or key_held or (absf(speed) > 0.14 and not on_stand): return false
    if failure.is_empty():
        if state != "ignition" or gear != "N": return false

        cold_crank = glowing()
        key_held = true
        state = "cranking"
        phase_time = 0.0
        rpm = 0.0
        _prepare()
        return true
    key_held = true
    blackout = attempts >= 2
    if not blackout: attempts += 1
    state = "ignition" if blackout else "cranking"
    phase_time = 0.0
    rpm = 0.0
    weakness = 0.0
    return true

func key_up() -> void :
    if not key_held: return
    key_held = false
    cold_crank = false
    if state == "running": return
    blackout = false
    weakness = 0.0
    state = "ignition"
    phase_time = 0.0
    rpm = 0.0

func _temperature(dt: float, gas: float = 0.0, load: float = 0.0, airflow: float = 0.0) -> void :
    if not failure.is_empty(): return
    var initial:= temp
    warm_km = minf(1.0, warm_km + absf(speed) * dt * 0.001)
    if rpm > rated_rpm * (4000.0 / 4500.0):
        temp += dt
    elif temp >= NORMAL_TEMP:


        var cooling:= rpm <= rated_rpm * (3000.0 / 4500.0) and (rpm >= rated_rpm * (1000.0 / 4500.0) or gas < 0.05)
        var net:= -0.2 * (NORMAL_TEMP - ambient_c) / (NORMAL_TEMP - 14.0) if cooling else 0.0
        if gear != "N" and not clutch:
            net += 0.34 * loaded_heat * smoothstep(0.42, 0.88, gas)
            net -= 0.12 * airflow * (1.0 - load) * smoothstep(80.0, 85.0, temp)
        temp = maxf(NORMAL_TEMP, temp + net * dt)
    temp = clampf(temp, lerpf(COLD_TEMP, NORMAL_TEMP, warm_km), MAX_TEMP)


    if guided_training or temp < MAX_TEMP:
        critical_seconds = 0.0
        oil_warning = 0
        return
    if initial >= MAX_TEMP: critical_seconds += dt
    if critical_seconds >= OIL_STEADY_AT - 1e-08: oil_warning = 2
    elif critical_seconds >= OIL_FLICKER_AT - 1e-08: oil_warning = 1
    if critical_seconds >= SEIZE_AT - 1e-08:
        failure = "heat"
        _stall()

static func rpm_at(v: float, g: String) -> float:
    return absf(v * RATIOS[g]) * FINAL * CONVERT / RADIUS

func shift(g: String) -> bool:
    shift_error = ""
    if not ratios.has(g):
        return false
    if gear == g:
        return true
    if state == "cranking":
        shift_error = "Wait for the starter"
    elif g != "N" and gear != "N" and (gear in ["R", "G"] or g in ["R", "G"]):
        shift_error = "Select neutral first"
    elif g in ["R", "G"] and absf(speed) > STOP_EPS:
        shift_error = "Stop to select " + g
    elif (absf(speed) > 0.16 and speed * ratios[g] < 0) or gear_rpm(speed, g) > governor:
        shift_error = "Brake before shifting"
    if not shift_error.is_empty():
        return false
    gear = g
    _prepare()
    return true

func _ignition(dt: float, gas: float, brake: float) -> void :
    phase_time += dt
    glow_remaining = maxf(0.0, glow_remaining - dt)
    if state == "cranking":
        if not key_held:
            state = "ignition"
            rpm = 0.0
            return
        if cold_crank:
            rpm = lerpf(92.0, 234.0, minf(phase_time, 1.0)) + 13.0 * sin(phase_time * 19.0)
            return
        if not failure.is_empty():
            weakness = smoothstep(3.0, 6.0, phase_time)
            var rate:= lerpf(90.0, 235.0, minf(phase_time, 1.0)) * (1.0 - 0.72 * weakness)
            rpm = rate + 20.0 * sin(phase_time * 18.0)
            return
        if phase_time < 2.0 - 1e-08:
            rpm = 88.0 + 96.0 * phase_time + 18.0 * sin(phase_time * (16.0 + 6.0 * phase_time))
            return
        state = "running"
        key_held = false
        phase_time = 0.0
        rpm = idle
    if state != "running":
        rpm = move_toward(rpm, 0.0, dt * 2600.0)
        return


    _full_throttle_hold = _full_throttle_hold + dt if handbrake and gear!="N" and not clutch and gas >= 0.9999 else 0.0
    if _full_throttle_hold >= HANDBRAKE_STALL_AT - 1e-08:
        _stall()
        return
    charged = charged or gas > 0.001
    if clutch:
        _crawl_stop = 0.0
        _lug_time = 0.0
        stutter = 0.0
    elif _parked() and (gas > 0.001 or guided_training):
        _crawl_stop = 0.0
        _lug_time = 0.0
        stutter = 0.0
    elif rut_load > 0.5 and gear != "N":

        _lug_time = _lug_time + dt if rpm < idle * 0.72 else 0.0
        stutter = clampf(_lug_time * 4.0, 0.0, 1.0)
    elif gear == "G":
        # Brake pressure alone cannot stall an engine turning at road speed.
        var loaded_stop := absf(speed)<0.3 or rpm < idle*0.8
        var braking_now := brake>0.04 or (handbrake and gas<0.3)
        _crawl_stop = _crawl_stop+dt if braking_now and loaded_stop else 0.0
        stutter = clampf((_crawl_stop - 1.4) / 0.6, 0.0, 1.0)
    elif gear != "N" and not _launch and not _assisted_bite and _clutch_t > 0.3:
        var deficit:= clampf((idle * 0.8 - rpm) / (idle * (350.0 / 900.0)), 0.0, 1.0)
        _lug_time = _lug_time + dt * (0.25 + 0.75 * deficit) if deficit > 0.02 else maxf(0.0, _lug_time - 3.0 * dt)
        stutter = minf(1.0, _lug_time * 8.0) * sqrt(deficit)
    if _crawl_stop > 2.0 + 1e-08 or _lug_time > 0.56 or fuel <= 0.0:
        _stall()

func _parked() -> bool:
    return handbrake and absf(speed) < 0.3

static func jx_torque(r: float) -> float:
    for i in range(1, CURVE.size()):
        var b: Vector2 = CURVE[i]
        if r <= b.x:
            var a: Vector2 = CURVE[i - 1]
            return lerpf(a.y, b.y, (r - a.x) / (b.x - a.x))
    return 0.0

func _engine(dt: float, gas: float) -> float:
    var spool:= smoothstep(onset, full_boost, rpm) if turbo != "None" else 0.0
    var response:= 5.8 if turbo == "Variable" else 3.3
    _boost = lerpf(_boost, spool * minf(1.0, gas * 1.35), 1.0 - exp( - dt * (response if gas > 0.4 else 5.4)))
    var torque:= full_torque(rpm) * (1.0 - (0.34 if family == "TDI" else 0.18) * maxf(0.0, spool - _boost))
    var firing:= 1.0 - stutter * (0.48 - 0.4 * sin(phase_time * 39.0))
    var idle_torque:= clampf((idle - rpm) * 0.31, 0.0, minf(37.0, rpm * 0.24))
    var drag:= braking * (12.0 + 0.006 * rpm) * clampf((rpm - idle) / 420.0, 0.0, 1.0) * sqrt(displacement_ratio)
    var free:= _parked() or clutch or gear == "N" or gear == "G" or _clutch_t < 0.1


    var target:= lerpf(governor * (4850.0 / 6000.0), governor + 250.0, smoothstep(0.65, 1.0, gas))
    var demand:= gas * clampf((idle + gas * (target - idle) - rpm) / 250.0, 0.0, 1.0) if free else gas
    var loss:= (1.0 - demand) * drag
    if not _parked() and not clutch and (gear == "G" or _assisted_bite):


        var crawl_rpm:= idle + 1230.0 * gas
        idle_torque = clampf((crawl_rpm - rpm) * 0.86 + loss, 0.0, minf(21.0 + 39.0 * gas + loss, torque))
    return maxf(idle_torque, demand * torque) * firing - loss - 0.46 * maxf(0.0, rpm - governor)

func _clutch(dt: float, gas: float, brake: float, torque: float) -> float:


    if _parked() and (gas > 0.001 or guided_training):
        _clutch_t = 0.0
        _launch_t = 0.0
        _launch = gear in ["1", "R", "G"]
        return 0.0
    if clutch or gear == "N":
        return 0.0
    _clutch_t += dt
    var t:= _clutch_t - 0.095
    if t <= 0.0:
        return 0.0


    if _assisted_bite and pedal_down == 0.0 and shaft_rpm > idle + 100.0:
        _assisted_bite = false
        _launch = false
    if rut_load > 0.5:
        return peak_clutch * minf(1.0, t / 0.3)
    if gear == "G" or _assisted_bite:
        var target:= idle - 48.0 + 1230.0 * gas
        var cap:= torque + 0.62 * (rpm - target)
        if rpm > target + 180.0 and shaft_rpm > target:
            cap = peak_clutch
        return clampf(cap, 0.0, peak_clutch) * minf(1.0, t / 0.3)
    if _launch:
        var target:= idle + 1160.0 * gas
        if gas > 0.01:
            _launch_t += dt
            if (handbrake or brake > 0.12) and absf(speed) < 0.1:
                _launch_t = minf(0.38, _launch_t)
        elif absf(speed) < 0.08:
            _launch_t = 0.0



        var grace:= 3.6 * smoothstep(0.25, 1.0, absf(speed)) * gas
        if shaft_rpm >= target - 25.0 or (shaft_rpm > 140.0 and gas < 0.01) or _launch_t > 3.1 + grace:
            _launch = false
        else:
            var allowed:= maxf(0.0, torque + 0.25 * (rpm - target))
            var forced:= clampf((_launch_t - 2.15 - grace) / 0.95, 0.0, 1.0)
            return minf(peak_clutch, minf(1.0, _launch_t / 0.3) * allowed + forced * peak_clutch)
    return peak_clutch * minf(1.0, t / 0.115)

func step(dt: float, gas: float, brake: float, grade: float, grip: Array) -> void :
    if dt <= 0.0:
        return

    var n:= maxi(1, ceili(dt * 120.0 - 1e-06))
    for k in n:
        _step(dt / n, clampf(gas, 0.0, 1.0), clampf(brake, 0.0, 1.0), grade, grip)

func _step(dt: float, gas: float, brake: float, grade: float, grip: Array) -> void :
    if not clutch: pedal_down = move_toward(pedal_down, 0.0, dt / RELEASE_TIME)
    _ignition(dt, gas, brake)
    var running:= state == "running"
    gas = gas * (1.0 if _parked() or clutch else 1.0 - brake) if running else 0.0
    var ratio: float = ratios[gear] * final_drive
    shaft_rpm = (spin[2] + spin[3]) * 0.5 * ratio * CONVERT
    var torque:= _engine(dt, gas) if running else 0.0
    var capacity:= _clutch(dt, gas, brake, torque) if running else 0.0

    var bite:= smoothstep(0.15, 1.22, (1.0 - pedal_down) * RELEASE_TIME)
    capacity *= bite
    var crank:= rpm / CONVERT
    var normal:= mass * 9.80665 / sqrt(1.0 + grade * grade)
    var rear:= clampf(rear_share + (grade + acceleration * smoothstep(1.0, 5.0, absf(speed)) / 9.80665) * cg / wheelbase, 0.15, 0.85)
    var old_speed:= speed
    var gravity:= normal * grade
    var n:= maxi(1, ceili(dt * 480.0 - 1e-06))
    var h:= dt / n
    var efficiency:= 0.85 if coupled else 0.875
    var braking_capacity:= 0.0
    for i in 4:
        var load_n: float = normal * supported * 0.5 * (rear if i >= 2 else 1.0 - rear) * patch_load[i]
        var mu:= clampf(grip[i], 0.0, 1.0)
        _limit[i] = load_n * mu
        var shoes:= (1280.0 if i >= 2 else 1920.0) * brake + (2200.0 if handbrake and i >= 2 else 0.0)
        var rr:= 0.014 * resistance + 0.038 * maxf(0.0, 0.85 - mu) if mu > 0.0 else 0.0
        _shoe[i] = (shoes + load_n * radius * rr + rut_load * mass * radius * 4.2) * h
        _hold[i] = minf(_limit[i], shoes / radius)
        braking_capacity += _hold[i]
    var vc_sum:= 0.0
    var heating:= 0.0
    for j in n:

        if coupled:
            var diff: float = (spin[2] + spin[3] - spin[0] - spin[1]) * 0.5 * final_drive
            var thermal:= clampf(1.0 + (vc_temp - 25.0) * 0.003, 0.8, 1.24)
            var visc:= VC_LIMIT * tanh(diff * (4.8 + 0.56 * absf(diff)) * thermal * coupling / VC_LIMIT)
            var j_vc:= signf(diff) * minf(absf(visc * h), absf(diff) * wheel_i / (final_drive * final_drive))
            var dw:= j_vc * final_drive / (2.0 * wheel_i)
            spin[0] += dw
            spin[1] += dw
            spin[2] -= dw
            spin[3] -= dw
            vc_sum += j_vc
            heating += j_vc * (diff - dw * final_drive)


        var net:= - gravity - (air + fluid_drag) * speed * absf(speed)
        for i in 4:
            var belt: float = spin[i] * radius
            var rate:= absf(belt) / 0.32
            var slip: float = (belt - speed - rate * _contact[i]) / (1.0 + h * rate)
            var cap: float = _limit[i]
            _contact[i] = clampf(_contact[i] + h * slip, - cap / 292000.0, cap / 292000.0)
            var fx:= clampf(292000.0 * _contact[i] + 1770.0 * slip, - cap, cap)
            net += fx
            spin[i] -= fx * radius * h / wheel_i
            _braked[i] = 0.0


        speed = move_toward(speed + net * h / mass, 0.0, plough * h / mass)
        crank += torque * h / engine_i
        var transmitted:= 0.0

        for sweep in 4:
            if capacity > 0.0:
                var shaft: float = (spin[2] + spin[3]) * 0.5 * ratio
                var delta:= crank - shaft
                var gain:= efficiency if delta * shaft >= 0.0 else 1.0 / efficiency
                var inv:= 1.0 / engine_i + ratio * ratio * gain / (2.0 * wheel_i)
                var imp:= clampf(transmitted + delta / inv, - capacity * h, capacity * h) - transmitted
                var dw:= imp * ratio * gain / (2.0 * wheel_i)
                transmitted += imp
                crank -= imp / engine_i
                spin[2] += dw
                spin[3] += dw
            elif not running and ratio != 0.0 and sweep == 0 and bite > 0.0:
                var mean: float = (spin[2] + spin[3]) * 0.5
                var dw:= move_toward(mean, 0.0, bite * 40.0 * absf(ratio) * h / (2.0 * wheel_i)) - mean
                spin[2] += dw
                spin[3] += dw
            for i in 4:
                var imp: float = clampf(_braked[i] - wheel_i * spin[i], - _shoe[i], _shoe[i]) - _braked[i]
                _braked[i] += imp
                spin[i] += imp / wheel_i
            if front_lock:
                spin[0] = (spin[0] + spin[1]) * 0.5
                spin[1] = spin[0]
            if rear_lock:
                spin[2] = (spin[2] + spin[3]) * 0.5
                spin[3] = spin[2]


    if (handbrake or brake > 0.03) and braking_capacity > absf(gravity) and absf(speed) < 0.04 and absf(spin[2]) + absf(spin[3]) < 0.3:
        speed = 0.0
        for i in 4:
            _contact[i] = gravity * _hold[i] / braking_capacity / 292000.0
            spin[i] = 0.0
    acceleration = lerpf(acceleration, clampf((speed - old_speed) / dt, -9.0, 6.0), 1.0 - exp( - dt * 7.0))
    vc_temp += heating / 14500.0 - (vc_temp - 25.0) * dt / 180.0
    var fraction:= absf(vc_sum) / (dt * VC_LIMIT)
    vc = lerpf(vc, fraction, 1.0 - exp( - dt * (12.0 if fraction > vc else 4.0))) if coupled else 0.0
    if running:
        rpm = clampf(crank * CONVERT, 0.0, governor)

        var load:= maxf(0.0, torque) / peak_nm
        var airflow:= smoothstep(1.0, 18.0, absf(speed))
        loaded_heat = lerpf(loaded_heat, smoothstep(0.66, 1.0, load) * (1.0 - airflow), 1.0 - exp( - dt / 6.0))
        _temperature(dt, gas, load, airflow)
    shaft_rpm = (spin[2] + spin[3]) * 0.5 * ratio * CONVERT
    var exhaust:= clampf((rpm - governor * 0.72) / (governor * (485.0 / 6000.0)), 0.0, 1.0) if running else 0.0
    smoke = lerpf(smoke, exhaust, 1.0 - exp( - dt * (6.0 if exhaust > smoke else 1.75)))
    if running:
        var kw:= maxf(0.0, torque) * rpm * PI / 30000.0
        fuel = maxf(0.0, fuel - (0.72 * displacement_ratio + kw * 0.27 / 0.835) * dt / (3600.0 * 70.0))
