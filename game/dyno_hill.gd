extends RefCounted

# Uniform, matched rollers. Unlike the trail there is no cross-axle twist.
# Velocity is in m/s internally. Grade is rise/run.
const Motor = preload("res://motor.gd")
const GEARS = ["G","1","2","3","4"]
const START_GEARS = ["1","G"]
const STALL_SECONDS = 180
const DRY_GRIP = .94
const DT = 1.0 / 60.0
const GRAV = 9.80665
var m = Motor.new()
var grade := 0.
var grip := []
var gas := 1.
var result := {}
var done := false
var time := 0.
var status := ""
var stage := -1
var gear := ""
var launch := false
var testing_stall := false
var samples := []
var first_limit := {}
var slipping := 0
var spinning := 0
var rolling_back := 0
var previous_speed := 0.
var lo := -1
var hi := 101
var stride := 1
var trial := 0
var ticks := 0
var distance := 0.
var initial := 0.
var recent := 0.

func start(spec: Dictionary):
    m.configure(spec)
    var mu: float = DRY_GRIP*m.road_factor
    grip = [mu,mu,mu,mu]
    # Surface zero keeps saved runs compatible with the dry-road results.
    result = {"ok":false,"standing":-1,"start_gear":"","launch":{},"starts":{},"surface":0,"sweeps":{}}
    stage = -1
    time = 0.
    done = false
    next_stage()

# Estimate just the first load to try in this gear. Both sides of the
# measured boundary are then tested with the full drivetrain model.
func first_grade() -> int:
    var speed: float = m.peak_torque_rpm / m.gear_rpm(1.,gear)
    var mu := clampf(grip[0],0.,1.)
    var rr: float = .014*m.resistance + .038*maxf(0.,.85-mu)
    var drive: float = minf(m.peak_clutch,m.full_torque(m.peak_torque_rpm)) * m.ratios[gear] * m.final_drive * .85 / m.radius
    var drag: float = speed*speed*m.air
    var a := 0.
    var b := 1.
    for i in 14:
        var slope := 0. if i == 0 else (a+b)*.5
        var normal: float = m.mass*GRAV / sqrt(1.+slope*slope)
        var rear := clampf(m.rear_share+slope*m.cg/m.wheelbase,.15,.85)
        var friction := normal*mu*rear + minf(normal*mu*(1.-rear),m.VC_LIMIT*m.final_drive/m.radius)
        if normal*slope + drag <= minf(drive-normal*rr,friction): a = slope
        elif i == 0: return 0
        else: b = slope
    return mini(100,floori(a*100.)+1)

func next_stage():
    stage += 1
    launch = stage < START_GEARS.size()
    done = stage >= START_GEARS.size()+GEARS.size()
    testing_stall = not launch and not done
    if done:
        gas = 0.
        result.ok = true
        status = "Road stall test complete"
        return
    if launch:
        gear = START_GEARS[stage]
        # Clutch engagement can succeed on a steeper grade after a weaker
        # launch failed. Search down from the tyre friction ceiling so we
        # cannot skip an isolated successful start.
        begin_trial(clampi(ceili(100. * grip[0]),0,100))
    else:
        gear = GEARS[stage-START_GEARS.size()]
        first_limit = {}
        lo = -1
        hi = 101
        stride = 1
        begin_trial(first_grade())

func begin_trial(n: int):
    trial = n
    grade = trial * .01
    m.reset()
    m.state = "running"
    m.temp = m.NORMAL_TEMP
    m.charged = true
    m.warm_km = 1.
    m.coupled = true
    m.rpm = m.idle
    m.shift(gear)
    # Match the free rollers before applying the test load. No force
    # holds the vehicle at this speed during the sampling window.
    if not launch:
        m.handbrake = false
        m._launch = false
        m._clutch_t = 1.5
        m._boost = 1.
        m.speed = m.peak_torque_rpm / m.gear_rpm(1.,gear)
        m.spin.fill(m.speed/m.radius)
        m.rpm = m.gear_rpm(m.speed,gear)
    initial = m.speed
    recent = initial
    gas = .84 if launch else 1.
    ticks = 0
    distance = 0.
    status = ("1   Hill start" if launch else "2   Road stall") + "   /   %s   /   %d%%" % [gear,n]
    samples = [[0.,m.rpm]]
    if testing_stall:
        slipping = 0
        spinning = 0
        rolling_back = 0
        previous_speed = initial

func tick():
    if done: return
    ticks += 1
    time += DT
    if launch and ticks == 30:
        m.handbrake = false
        gas = 1.
    # The shop fan holds the engine at operating temperature during long pulls.
    if testing_stall: m.temp = m.NORMAL_TEMP
    m.step(DT,gas,0.,grade,grip)
    distance += m.speed*DT
    if launch and ticks % 3 == 0: samples.append([ticks*DT,m.rpm])
    if testing_stall:
        observe_stall()
        return
    if m.state != "running" or distance < -.45 or m.speed < -1.2:
        finish_start(false)
        return
    if ticks == 210: recent = m.speed
    if ticks >= 270:
        finish_start(distance >= 2.5 and m.speed > .65 and m.speed >= recent - .07)

func finish_start(ok: bool):
    if not ok and trial>0:
        begin_trial(trial-1)
        return
    result.launch[gear] = trial if ok else -1
    # Keep only the best launch for each starting gear. Earlier saves
    # contain limits only and must never be shown as measured curves.
    if ok: result.starts[gear] = {"grade":trial,"points":samples}
    if ok and trial > result.standing:
        result.standing = trial
        result.start_gear = gear
    next_stage()

# Test fixed inclines independently. A continuous ramp gives the taller
# gears a momentum advantage and can produce an artificially high result.
func observe_stall():
    if ticks % 15 == 0: samples.append([ticks*DT,m.rpm])
    if m.state == "stalled" and m.failure.is_empty() and m.fuel > 0.:
        finish_pull("Stall")
        return
    if m.state != "running":
        finish_pull("Cut-out")
        return
    # Ignore bite transients and let the real low-rpm timer complete even
    # when the van has started rolling back before the engine cuts out.
    spinning = spinning+1 if m.spin.max()*m.radius-m.speed > 1. else 0
    slipping = slipping+1 if m.rpm-m.shaft_rpm > 250. else 0
    rolling_back = rolling_back+1 if m.speed < -.02 else 0
    if m.rpm >= .8*m.idle and m.speed < initial-.04 and m.acceleration < .005:
        if spinning >= 60:
            finish_pull("Wheelspin")
            return
        if slipping >= 60:
            finish_pull("Clutch slip")
            return
    if rolling_back >= 90:
        finish_pull("Rollback")
        return
    if ticks % 60 == 0:
        var delta: float = m.speed-previous_speed
        previous_speed = m.speed
        if ticks >= 240 and delta >= -.0005 and m.rpm > m.idle and m.speed > .35:
            finish_pull("")
            return
    if ticks >= STALL_SECONDS*60: finish_pull("")

func finish_pull(outcome: String):
    if ticks % 15 != 0: samples.append([ticks*DT,m.rpm])
    if not outcome.is_empty() or trial==100:
        hi = trial
        first_limit = {"cause":outcome if outcome!="" else "No stall",
            "grade":trial,"points":samples,"rpm":m.rpm,"seconds":ticks*DT}
    else:
        lo = trial
    if hi-lo <= 1 or (trial==100 and outcome.is_empty()):
        result.sweeps[gear] = first_limit
        samples = []
        next_stage()
    # Search outwards quickly for heavily modified vans, then narrow the
    # interval to adjacent whole percentages.
    elif lo < 0:
        begin_trial(maxi(0,hi-stride))
        stride *= 2
    elif hi == 101:
        begin_trial(mini(100,lo+stride))
        stride *= 2
    else:
        begin_trial(floori((hi+lo)*.5))
