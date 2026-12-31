extends RefCounted

const Hazards = preload("res://hazards.gd")
const R = 0.3592
const BASE = 2.455


const FINISH = 4920.0
var finish_at: float = FINISH
const GANTRIES = [13.0, 300.0, 1700.0, 3000.0, 3900.0, 4400.0, 4680.0, FINISH]


const HALF_TRACK = 0.785
# VW T3 Syncro 14 chassis, also used by the van on aftermarket 16-inch rims.
const TURN_DIAMETER = 10.9
const RACK_TIME = 1.0
var steering_held = true
var scene
var van: Node3D
var body: Node3D
var hubs = []
var lamps
var cam: Camera3D
var rig = preload("res://view_rig.gd").new()
var m = preload("res://motor.gd").new()
var pos = Vector2.ZERO
var yaw = 0.0
var rack = 0.0
var angle = 0.0
var grade = 0.0
var roll = 0.0
var wheel_curve = 0.0
var level = 0.0
var near_view = false
var zoom = 9.6
var hub_height = [0.0, 0.0, 0.0, 0.0]
var spin = [0.0, 0.0, 0.0, 0.0]
var grip = [1.0, 1.0, 1.0, 1.0]
var elapsed = 0.0
var moving = false
var complete = false
var blocked = 0.0
var impact = 0.0


var collision_speed = 0.0
var rail_contact = false
var spawn = 0
var forward = Vector2.UP
var across = Vector2.RIGHT
var motion = 0.0
var intro_blend = 1.0
var front_grade = 0.0
var bounce = 0.0
var cam_lift = 0.0
var cam_yaw = 0.0
var engine
var gravel
var tyre_scrub
var squeal_level = 0.0
var fx
var crank
var muted = false:
    set(value):
        muted = value
        if value and is_instance_valid(engine): silence()
var last_speed = 0.0
var road
var circuit = false
var progress = 0.0
var lateral = 0.0
var neck := false
var look := Vector2.ZERO
var head_target := Vector2.ZERO
var lead := 0.0
var head_speed := 0.0



func set_neck(on: bool):
    if on and not circuit: rig.manual()
    neck = on
    head_target = look if on else Vector2.ZERO

func head_step(rate: Vector3, dt: float):
    if not neck: return
    var t := minf(dt, 0.065)
    var v := Vector2(-rate.y, rate.x)
    if absf(v.x) < 0.019: v.x = 0.0
    if absf(v.y) < 0.019: v.y = 0.0
    head_target += v * Vector2(1.85, 1.29) * t
    if rig.cab:
        # Limit the driver's head movement while the steering wheel and
        # dashboard stay in the same place under the player's fingers.
        head_target = head_target.clamp(Vector2(-1.35, -0.60), Vector2(1.35, 0.65))
    else:
        head_target = head_target.clamp(Vector2(-2.48, -1.06), Vector2(2.48, 1.1))
    look = look.lerp(head_target, 1.0 - exp(-t * 21.0))

var orbit_yaw = 0.0
var spotter_blend := 0.0
var spotter_front := false
const LOW_PITCH = -0.36
const EYE_CLEARANCE = 0.135
var orbit_pitch = 0.0
var zoom_factor = 1.0
const RECOVERY_COST = 60.0
var damage = preload("res://damage.gd").new()
var damage_record = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var cause_record = ["", "", "", "", "", "", "", ""]
var max_speed = 0.0
var max_heat = 0.0
var recoveries = 0
var cues = {}
var effort = 0.0
var penalty = 0.0
var repaired_points := 0.0
var damage_seconds := 0
var assist = true
var bogged = false
var bog_time = 0.0
var sink = [0.0, 0.0, 0.0, 0.0]
var belly = 0.0
var water = 0.0
var ingress = 0.0
var scuff = 0.0
var recent_safe = 0.0

const Spec = preload("res://spec.gd")
var profile := Spec.stock()
var base_length := BASE
var half_track := HALF_TRACK
var steering_lock := chassis_lock(half_track, float(profile.width))
var clearance_m := 0.26
var suspension = preload("res://suspension.gd").new()
var sprung_level := 0.0
var previous_bed := 0.0
var total_travel := 0.17
var droop := 0.095
var bump := 0.075
var damping_factor := 1.0
var spring := 1.0
var tyre_scale := Vector3.ONE
var footprint := 0.92
var ground_pressure := 1.0



func configure(d: Dictionary) -> bool:
    if Spec.validate(d) != "": return false
    profile = d.duplicate()
    m.configure(profile)
    base_length = m.wheelbase
    half_track = profile.track * 0.0005
    steering_lock = chassis_lock(half_track, float(profile.width))
    clearance_m = profile.clearance * 0.001
    total_travel = profile.travel * 0.001
    bump = total_travel * (75.0 / 170.0)
    droop = total_travel - bump
    spring = profile.spring * 0.01
    damping_factor = profile.damping * 0.01
    tyre_scale = Vector3(profile.width / 195.0, m.radius / R, m.radius / R)
    footprint = maxf(0.92, half_track + 0.5 * profile.width * 0.001)
    ground_pressure = clampf(sqrt(m.mass / m.MASS / tyre_scale.x * m.pressure), 0.5, 1.7)
    _place_hubs()
    return true



func bind_van(model: Node3D) -> void:
    van = model
    body = van.get_node("Body")
    hubs.clear()
    lamps = null
    for k in ["FL", "FR", "RL", "RR"]: hubs.append(van.get_node(k))
    if body is MeshInstance3D and body.mesh:
        for i in body.mesh.get_surface_count():
            var mat = body.mesh.surface_get_material(i)
            if mat is StandardMaterial3D and mat.resource_name == "body_stops": lamps = mat
    _place_hubs()

func _place_hubs() -> void:
    suspension.layout(base_length, half_track)
    suspension.mount(self)

func init(world):
    scene = world
    configure(profile)
    bind_van(world.van)
    cam = world.camera
    road = world.road
    engine = preload("res://engine_audio.gd").new()
    scene.add_child(engine)
    crank = engine.starter
    tyre_scrub = voice(preload("res://mechanical.gd").tyre_loop())
    gravel = voice(preload("res://sound/grit.wav"))
    fx = voice(preload("res://sound/clunk.wav"))
    for kind in ["thump", "scrape", "clunk", "scrub", "break"]:
        cues[kind] = voice(preload("res://mechanical.gd").make(kind))
    restart(0)

func voice(stream):
    var a = AudioStreamPlayer.new()
    a.stream = stream
    a.volume_db = -50
    scene.add_child(a)
    return a

func click(hz = 1.0):
    if not muted:
        fx.volume_db = -11
        fx.pitch_scale = hz
        fx.play()

func silence():
    squeal_level = 0.0
    for v in [engine, gravel, fx, tyre_scrub]: v.stop()
    for cue in cues.values(): cue.stop()

func incurred_points() -> int:
    # Count whole points across components and repairs. A pair of half
    # points separated by a recovery still costs one second on Hard.
    return floori(repaired_points + damage.total() + 0.000001)

func score_damage():
    var due := incurred_points() if damage.hard and not circuit else 0
    var adjustment := due - damage_seconds
    damage_seconds = due
    penalty += adjustment
    elapsed += adjustment
    if damage.fatal >= 0 and m.failure == "":
        m.failure = "mechanical"
        m._stall()
        m.rpm = 0.0

func track_condition(dt, gas, brake):
    max_speed = maxf(max_speed, absf(m.speed) * 3.6)
    max_heat = maxf(max_heat, m.temp)
    damage.step(self, dt, gas, brake)
    for i in damage.values.size():
        if damage.values[i] > damage_record[i]:
            damage_record[i] = damage.values[i]
            cause_record[i] = damage.causes[i]
    score_damage()
    if not muted and cues.has(damage.sound):
        var player = cues[damage.sound]
        player.volume_db = -6.0 if damage.sound == "break" else -10.0
        player.play()


func tyre_sound(dt):

    var slip = 0.0
    for i in 4:
        var load = smoothstep(0.015, 0.52, m.supported * m.patch_load[i])
        slip = maxf(slip, absf(m.spin[i] * m.radius - m.speed) * load)
    var hard = 1.0 - loose_surface() if circuit else (1.0 if progress < 3000.0 else road.bedrock(progress))
    var strength = smoothstep(0.38, 2.9, slip) * hard
    squeal_level = move_toward(squeal_level, strength, dt * (7.0 if strength > squeal_level else 4.0))
    if squeal_level < 0.015:
        if tyre_scrub.playing: tyre_scrub.stop()
        return
    tyre_scrub.pitch_scale = 0.78 + 0.44 * smoothstep(0.1, 8.0, slip)
    tyre_scrub.volume_db = -12.0 + linear_to_db(squeal_level)
    if not tyre_scrub.playing: tyre_scrub.play()

func loose_surface():
    if not circuit: return smoothstep(2990.0, 3010.0, progress)
    var s = fposmod(progress, road.LENGTH)
    return smoothstep(300.0, 312.0, s) * (1.0 - smoothstep(604.0, 606.0, s))

func mix_audio(gas, dt):
    if muted: return
    engine.update(m, gas, dt)
    tyre_sound(dt)
    if absf(m.speed) > 0.12:
        if not gravel.playing: gravel.play()
        gravel.pitch_scale = clampf(0.51 + absf(m.speed) * 0.15, 0.5, 2.6)
        gravel.volume_db = clampf(-30.0 + absf(m.speed) * 2, -30, -14) - (1.0 - loose_surface()) * 12.0
    else: gravel.stop()

func recovery():

    if complete: return
    score_damage()
    repaired_points += damage.total()
    var old_spawn = spawn
    var clock = elapsed + RECOVERY_COST
    var costs = penalty + RECOVERY_COST
    var tank = m.fuel
    var heat = minf(80.0, m.temp)
    var warm_km = 1.0 if m.failure == "heat" else m.warm_km
    recoveries += 1
    var target = minf(recent_safe, progress - 8.0)


    for s in road.PITS:
        if target >= s - 8.0 and target < s + 22.0: target = s - 8.0
    if target >= 2208.0 and target < 2288.0: target = 2204.0
    for centre in [road.FLOOD, road.SLIDE, road.FORD]:
        if absf(target - centre) < 24.0: target = centre - 24.0
    # Recover with enough run-up for the granite face.
    if target >= 4840.0 and target < 4904.0: target = 4834.0
    target = maxf(old_spawn, Hazards.safe(target))
    restart(target, true)
    spawn = old_spawn
    elapsed = clock
    penalty = costs
    moving = true
    m.fuel = tank
    m.temp = heat
    m.warm_km = warm_km
    m.vc_temp = 25.0

func restart(location: float = 0.0, recovering = false):
    damage.reset()
    effort = 0.0
    if not recovering:
        repaired_points = 0.0
        damage_seconds = 0
        finish_at = FINISH
        max_speed = 0.0
        max_heat = 0.0
        recoveries = 0
        damage_record.fill(0.0)
        cause_record.fill("")
    silence()
    m.reset()
    if circuit:
        road.clear_ruts(scene.land.surface_material)
        m.temp = m.NORMAL_TEMP
        m.warm_km = 1.0
    spawn = location if circuit or (location >= 0.0 and location < FINISH) else 0.0
    penalty = 0.0
    progress = spawn
    lateral = 0.0
    recent_safe = progress
    bogged = false
    bog_time = 0.0
    sink.fill(0.0)
    ingress = 0.0
    look = Vector2.ZERO
    set_neck(false)
    head_speed = 0.0
    lead = 0.0
    orbit_yaw = 0.0
    spotter_blend = 0.0
    spotter_front = false
    orbit_pitch = 0.0
    zoom_factor = 1.0
    front_grade = 0.0
    elapsed = 0.0
    moving = false
    complete = false
    blocked = 0.0
    impact = 0.0
    collision_speed = 0.0
    rail_contact = false
    wheel_curve = 0.0
    motion = 0.0
    intro_blend = 1.0 if spawn == 0 else 0.0
    near_view = false
    zoom = 9.6
    spin.fill(0.0)
    angle = 0.0
    rack = 0.0
    bounce = 0.0
    last_speed = 0.0
    pos = road.flat(fposmod(progress, road.LENGTH) if circuit else progress)
    yaw = road.heading(progress)
    cam_yaw = yaw
    align_axes()
    pose(1.0, true, 0.0)
    rig.start(self, recovering)
    camera_step(1.0, true)

func align_axes():
    forward = Vector2(sin(yaw), -cos(yaw))
    across = Vector2(-forward.y, forward.x)

func contact(p: Vector2):
    var uv: Vector2 = road.locate(p, progress)
    return road.height(uv.x, uv.y)



func patch(i: int, uv: Vector2, y: float, dt: float) -> float:
    var s = uv.x
    var x = uv.y
    var mu = 0.94 * m.road_factor
    var soft = 0.0
    var drag = 0.0
    if circuit:


        drag = road.drag(s, x)
        m.fluid_drag += 0.25 * road.spray(s, x)
        soft = clampf(drag / 0.136, 0.0, 1.0)
        var slip = maxf(0.0, absf(m.spin[i] * m.radius - m.speed) - 0.16)
        var rut = soft * ground_pressure * (0.012 + 0.043 * smoothstep(0.3, 2.5, slip))
        sink[i] = lerpf(sink[i], rut, 1.0 - exp(-dt * 4.0))
        var local_s := fposmod(s, road.LENGTH)
        var sand = smoothstep(481.0, 488.0, local_s) * (1.0 - smoothstep(604.0, 606.0, local_s))
        mu = road.grip(s, x) * lerpf(m.road_factor, m.terrain_factor(soft, sand), smoothstep(0.0, 0.025, drag))
        mu *= 1.0 - sink[i]
        drag *= lerpf(1.0, ground_pressure, soft)
        scuff = maxf(scuff, slip)
    elif s >= 3000.0:
        var pit: float = road.soft(s, x)
        var scree: float = road.rock_fan(s, x)
        var depth: float = road.water_depth(s, x)
        var mud = smoothstep(3890.0, 3910.0, s) * (1.0 - smoothstep(4390.0, 4410.0, s))
        var slide: float = clampf(road.slide_height(s, x) * 3.0, 0.0, 1.0) if absf(s - road.SLIDE) < 19.0 else 0.0


        var broken = smoothstep(0.03, 0.32, road.level(s) - y)
        var ballast = smoothstep(3500.0, 3530.0, s) * (1.0 - smoothstep(3730.0, 3770.0, s))
        var uneven: float = 0.5 + 0.5 * sin(1.63 * x + 0.59 * s) * cos(0.73 * x - 0.31 * s)
        mu = lerpf(0.68, 0.81, smoothstep(4390.0, 4410.0, s))

        var fines = 1.0 - smoothstep(0.21, 0.72, absf(x - 0.82 - 0.27 * sin(0.28 * s)))
        mu = lerpf(mu, 0.51 - 0.07 * uneven - 0.31 * fines, ballast)
        mu = lerpf(mu, 0.59 - 0.29 * broken - 0.11 * uneven, mud)
        mu = lerpf(mu, 0.63 - 0.49 * (1.0 - smoothstep(0.32, 0.7, absf(x - 0.78 - 0.16 * sin(0.62 * s)))), slide)
        mu = lerpf(mu, 0.24, pit)
        if s > 4836.0 and s < 4918.0:


            var granite = lerpf(0.96, 0.659 - 0.009 * uneven, road.exposed_face(s))
            mu = lerpf(mu, granite, road.bedrock(s))
        soft = maxf(pit, maxf(0.51 * slide, mud * (0.34 + 0.52 * broken)))
        drag = ballast * 0.012 + mud * (0.023 + 0.034 * broken) + 0.036 * slide + 0.055 * pit
        if scree > 0.0:
            # On the saddle each tyre has an independent grip limit. The
            # suspension unloads opposite corners as the van climbs the ribs.
            # Deeper rubble off line gives way under load, even at the edges.
            var shoulder_rubble := smoothstep(0.98, 1.94, absf(x))
            var stone_mu: float = 0.421 - 0.082 * uneven - 0.152 * shoulder_rubble
            mu = lerpf(mu, stone_mu, scree)
            drag += scree * (0.112 + 0.124 * shoulder_rubble + 0.026 * uneven)
            soft = maxf(soft, scree * (0.028 + 0.24 * shoulder_rubble))
        if absf(s - road.SLIDE) < 23.0:

            var fan = 1.0 - smoothstep(9.0, 18.0, absf(s - road.SLIDE + 1.07 * x))
            mu = lerpf(mu, 0.416 - 0.028 * uneven, fan)
            drag += 0.045 * fan

            m.fluid_drag += 0.25 * 166.0 * fan


        var clay = 1.0 - smoothstep(8.0, 15.0, absf(s - road.PITS[1] - 10.0 + x))
        drag += 0.056 * clay
        if depth > 0.0:

            var silt = 1.0 - smoothstep(0.34, 0.75, absf(x - 0.8 - 0.19 * sin(s * 0.85)))
            var wet = smoothstep(0.0, 0.18, depth)
            mu = lerpf(mu, 0.58 - silt * (0.31 + 0.19 * smoothstep(0.3, 0.72, depth)), wet)
            soft = wet * (0.21 + 0.6 * silt)
            drag = 0.043 * wet
            if s < 3900.0:


                mu = lerpf(0.68, 0.398 - 0.028 * silt, wet)
                soft = wet * (0.36 + 0.1 * silt)
                drag = 0.194 * wet * (1.0 - 0.42 * smoothstep(7.0, 13.0, absf(s - road.FLOOD)))
            water += depth * 0.25


        if s > 4904.0:
            var snow: float = road.summit(s)
            var loose: float = (1.0 - road.packed_snow(s, x)) * (1.0 - smoothstep(4980.0, 5005.0, s))
            var stripe := sin(2.0 * x + 0.19 * s + 0.2 * cos(s * 0.31))
            var crust := smoothstep(-0.42, 0.42, stripe)
            var pair_x: float = x - 2.0 * suspension.anchor[i].x
            var shoulder: float = road.packed_snow(s, pair_x)
            var bite := lerpf(0.045 + 0.605 * crust, 0.119, shoulder) * sqrt(m.mud_factor)
            mu = lerpf(mu, lerpf(0.344, bite, loose), snow)
            soft = snow * (0.055 + loose * 0.22)
            drag = snow * (0.046 + loose * (0.05 - 0.044 * shoulder))
        var slip = maxf(0.0, absf(m.spin[i] * m.radius - m.speed) - 0.16)
        var trench = soft * ground_pressure * (0.022 + 0.126 * smoothstep(0.0, 1.5, slip))
        var dig = 0.8 + minf(slip * 1.45, 4.0) if trench > sink[i] else 0.21 + absf(m.speed) * 2.8
        sink[i] = lerpf(sink[i], trench, 1.0 - exp(-dt * dig))
        mu *= 1.0 - 1.33 * sink[i]
        if s < 4400.0: mu *= m.terrain_factor(soft, 0.0)
        else: mu *= sqrt(m.road_factor)
        drag *= lerpf(1.0, ground_pressure, clampf(soft, 0.0, 1.0))
        scuff = maxf(scuff, slip)
    else: sink[i] = 0.0
    grip[i] = mu
    m.plough += m.mass * 9.80665 * 0.25 * (drag + 0.72 * sink[i])
    return y - sink[i]

func pose(dt: float, snap: bool, brake: float):
    var centre = 0.0
    var crossed: bool = circuit and road.ruts_active()
    var unloaded := Vector2.ZERO
    if crossed: road.settle_ruts(dt, progress, scene.land.surface_material)
    m.plough = 0.0
    m.fluid_drag = 0.0
    water = 0.0
    scuff = 0.0
    for i in 4:
        # Stable reference patches estimate attitude. The tilted tyre
        # contacts are then resolved without feeding last frame's pose back.
        var mount: Vector3 = suspension.anchor[i]
        var p = pos + across * mount.x - forward * mount.z
        var uv: Vector2 = road.locate(p, progress)
        var y: float = road.height(uv.x, uv.y)
        if (not circuit and progress >= 3000.0) or (circuit and absf(fposmod(progress, road.LENGTH) - 392.0) < 85.0):


            for offset in [-0.18, 0.18]:
                y = maxf(y, contact(p + offset * tyre_scale.y * forward) - 0.048 * tyre_scale.y)
        y = patch(i, uv, y, dt)
        if crossed and (i == 0 or i == 3):
            var weight: float = road.rut_weight(uv.x, uv.y)
            var gap: float = road.wheel_gap(i)
            if weight > 0.0:
                var ground: float = road.height(uv.x, uv.y)


                if gap > 0.0:
                    y = maxf(y, ground + gap * weight)
                    if i == 0: unloaded.x = weight
                    else: unloaded.y = weight
                else:
                    y = lerpf(y, ground + gap, weight)
        hub_height[i] = y + m.radius
        centre += y * 0.25



    var twist = (hub_height[0] + hub_height[3] - hub_height[1] - hub_height[2]) * 0.25
    var split = signf(twist) * smoothstep(0.012, 0.5 * total_travel, absf(twist) * sqrt(spring))
    m.patch_load[0] = 1.0 + split
    m.patch_load[1] = 1.0 - split
    m.patch_load[2] = 1.0 - split
    m.patch_load[3] = 1.0 + split
    if crossed:

        m.patch_load[0] *= 1.0 - unloaded.x
        m.patch_load[3] *= 1.0 - unloaded.y
        m.patch_load[1] = 2.0 - m.patch_load[0]
        m.patch_load[2] = 2.0 - m.patch_load[3]

        grip[1] = lerpf(grip[1], 0.72 * m.road_factor, unloaded.x)
        grip[2] = lerpf(grip[2], 0.72 * m.road_factor, unloaded.y)


    m.fluid_drag += 0.5 * 1000.0 * 0.68 * 1.68 * water
    var pitch_target = (hub_height[0] + hub_height[1] - hub_height[2] - hub_height[3]) / (2.0 * base_length)
    var side = (hub_height[1] + hub_height[3] - hub_height[0] - hub_height[2]) / (4.0 * half_track)
    var k = 1.0 if snap else 1.0 - exp(-dt * 10.0)
    grade = lerpf(grade, clampf(pitch_target, -0.71, 0.71), k)
    roll = lerpf(roll, clampf(side, -0.51, 0.51), k)
    # Follow the long grade separately. Climbing a constant ramp must not
    # use up bump travel, and reversing down it must not float the tyres.
    var bed: float = road._bed(fposmod(progress, road.LENGTH)) if circuit else road.level(progress)
    if snap:
        sprung_level = centre
        bounce = 0.0
    else:
        sprung_level += bed - previous_bed
        # Stable implicit spring and damper, even with a light custom van.
        var stiffness: float = 163.0 * spring * 1900.0 / m.mass
        bounce = (bounce + dt * stiffness * (centre - sprung_level)) / (1.0 + dt * (19.0 * damping_factor + dt * stiffness))
        sprung_level = clampf(sprung_level + bounce * dt, centre - bump, centre + droop)
    previous_bed = bed
    level = sprung_level
    var accel = clampf((m.speed - last_speed) / maxf(dt, 0.001), -7.0, 5.0)
    last_speed = m.speed
    front_grade = lerpf(front_grade, accel * 0.004, k)
    var lean = clampf(m.speed * m.speed * tan(angle) / base_length * 0.007, -0.05, 0.05)
    van.rotation.y = -yaw
    body.rotation = Vector3(atan(grade) + front_grade, 0.0, atan(roll) + lean)
    body.position.y = 0.024 + (clearance_m - 0.26) + 0.009 * m.stutter * sin(m.phase_time * 48.0)
    suspension.resolve(self, snap)
    van.position = Vector3(pos.x, level, pos.y)
    for i in 4:
        var w = hubs[i]
        spin[i] = wrapf(spin[i] - m.spin[i] * dt, -PI, PI)
        var steer = atan(tan(angle) * base_length / (base_length - suspension.anchor[i].x * tan(angle))) if i < 2 else 0.0
        w.basis = suspension.frame.basis * Basis(Vector3.UP, -steer) * Basis(Vector3.RIGHT, spin[i]) * Basis(Vector3.UP, PI if i % 2 else 0.0)
        if w is MeshInstance3D and tyre_scale != Vector3.ONE: w.basis = w.basis.scaled_local(tyre_scale)
    if lamps != null: lamps.emission_energy_multiplier = 0.38 + 5.8 * brake
    if scene.land.surface_material != null:
        scene.land.surface_material.set_shader_parameter("vehicle", Vector4(pos.x, pos.y, across.x, across.y))



const RIM_SCALE := 2.56
const QUARTER_RACK := 0.5 * PI / RIM_SCALE
# A horizontal swipe from the wheel centre has only 213 px to the left.
# Keep the first quarter turn linear and both end stops within 201 px.
const OUTER_WEIGHT := 0.75
const FAST_RACK_DAMPING := 5.0

func wheel_arc(input_rack: float) -> float:
    var outer := maxf(0.0, absf(input_rack) - QUARTER_RACK)
    return input_rack + signf(input_rack) * OUTER_WEIGHT * outer * outer

func wheel_drag(previous: float, delta: float) -> float:
    var arc := wheel_arc(previous) + delta
    var excess := absf(arc) - QUARTER_RACK
    if excess <= 0.0: return arc

    var x := 2.0 * excess / (1.0 + sqrt(1.0 + 4.0 * OUTER_WEIGHT * excess))
    return signf(arc) * minf(1.0, QUARTER_RACK + x)

func steering_response(input_rack: float, speed: float) -> float:
    var travel := maxf(0.0, (absf(input_rack) - 0.028) / 0.972)
    # Retain the fine centre control at speed. Blend towards a linear rack
    # in hairpins, with the same dead band and the same physical end stops.
    var precise := travel * (0.21 + travel * (0.54 + 0.25 * travel))
    var gain := 0.5 * (1.0 - smoothstep(5.0, 18.0, absf(speed)))
    return signf(input_rack) * lerpf(precise, travel, gain)

static func chassis_lock(front_half_track: float, tyre_mm: float) -> float:
    # The kerb circle is swept by the outer edge of the front tyre.
    # Solve back to the rear axle midpoint used by advance_chassis().
    # Retain the rack stops if the player lengthens the stock wheelbase.
    var outer_hub := TURN_DIAMETER * 0.5 - tyre_mm * 0.0005
    var rear_path := sqrt(outer_hub * outer_hub - BASE * BASE) - front_half_track
    return atan(BASE / rear_path)

func steering_limit(speed: float) -> float:

    var excess = maxf(0.0, absf(speed) - 2.5)
    var lock = steering_lock / (1.0 + 0.006 * excess * excess)

    var lateral_limit = atan(minf(8.3 * m.road_factor, 9.81 * half_track / m.cg) * base_length / maxf(1.0, speed * speed))
    return minf(lock, lateral_limit)

# The connected front axle pulls on the rack when rolling. A loaded
# coupling strengthens the effect. Unloaded tyres cannot steer the rack.
func vc_centring() -> float:
    if not m.coupled: return 0.0
    var rolling := smoothstep(0.02, 1.1, absf(m.speed))
    var transfer := smoothstep(0.02, 0.45, m.vc)
    var bite := clampf(0.5 * m.supported * (grip[0] * m.patch_load[0] + grip[1] * m.patch_load[1]), 0., 1.)
    return sqrt(bite * m.coupling) * (rolling + 0.45 * transfer)

func steer_step(dt: float, steer: float):
    var spring_back := vc_centring()
    if steering_held:
        # A steady hand feels the restoring force. Blend it out near the
        # physical stops so a deliberate full turn still reaches full lock.
        steer *= 1.0 - 0.16 * spring_back * (1.0 - smoothstep(0.56, 1.0, absf(steer)))

        var seconds = 1.25 if m.rear_lock else RACK_TIME
        if m.front_lock:
            var rolling = smoothstep(0.05, 1.05, absf(m.speed))
            var friction_factor = clampf((grip[0] + grip[1]) * 0.5, 0.12, 1.0)
            seconds = lerpf(5.0, 3.0, rolling) + (0.95 if m.rear_lock else 0.0)
            seconds *= 0.84 + 0.16 * friction_factor + 0.12 * effort

            seconds *= lerpf(1.38, 0.85, smoothstep(0.0, 0.54, absf(rack)))

            if circuit and m.guided_training and progress >= 488.0 and m.rear_lock:
                # Both axles stay locked through the slalom. Keep the slow
                # steering, but give the player enough lock to clear both gates.
                seconds *= 1.1
                steer = clampf(steer, -0.405, 0.405)


        if absf(rack) > QUARTER_RACK and signf(steer) == signf(rack) and absf(steer) > absf(rack):
            var outer := absf(rack) - QUARTER_RACK
            seconds *= 1.0 + FAST_RACK_DAMPING * outer * smoothstep(3.0, 10.0, absf(m.speed))
        if (steer - rack) * rack < 0.0:
            seconds /= 1.0 + 0.38 * spring_back * (0.28 if m.front_lock else 1.0)
        rack = move_toward(rack, clampf(steer, -1.0, 1.0), dt / seconds)
    else:

        var speed = absf(m.speed)
        var rate = smoothstep(0.02, 1.0, speed) * lerpf(1.0 / 2.8, 1.0 / 0.65, smoothstep(2.0, 12.0, speed))
        rate *= 1.0 + 0.88 * spring_back
        if m.front_lock: rate *= 0.46
        rack = move_toward(rack, 0.0, rate * dt)
    wheel_curve = steering_response(rack, m.speed)
    angle = wheel_curve * steering_limit(m.speed)
    if road != null and assist:

        var dir = -1.0 if m.speed < 0.0 else 1.0
        var look = clampf(absf(m.speed) * 0.65, 3.0, 19.0)
        var delta = angle_difference(yaw, road.heading(progress + look * 0.4 * dir))
        var centre = lateral
        if not circuit:
            if progress > 4904.0: centre -= road.snow_line(progress + look * dir)
            elif (progress >= 4680.0 and progress <= 4830.0) or (progress > 3325.0 and progress < 3392.0) or (progress > 4504.0 and progress < 4572.0):
                centre -= Hazards.line(progress + look * dir)
        var correction = atan(base_length * (delta * dir / look - centre * 0.35 / (look * look)))
        var strength = lerpf(0.9, 0.15, smoothstep(0.05, 0.8, absf(rack)))
        # Full lock belongs to the driver even when lane guidance is on.
        strength *= 1.0 - smoothstep(0.8, 1.0, absf(rack))
        if not circuit and absf(progress - 4634.0) < 12.0:


            strength *= (1.0 - smoothstep(0.85, 1.65, lateral)) * (1.0 - smoothstep(0.1, 0.52, rack))
        var lock = steering_limit(m.speed)
        angle = clampf(angle + correction * strength, -lock, lock)

func advance_chassis(distance: float):
    collision_speed = 0.0
    var turn = distance * tan(angle) / base_length
    if m.front_lock: turn *= 0.85
    if m.rear_lock: turn *= 0.94
    var next_yaw = yaw + turn
    var new_dir = Vector2(sin(next_yaw), -cos(next_yaw))

    var half = turn * 0.5
    var chord = distance * sin(half) / half if absf(half) > 1e-05 else distance
    var next = pos + forward.rotated(half) * chord + (new_dir - forward) * base_length * 0.5
    if road != null:
        var uv: Vector2 = road.locate(next, progress)
        var station = uv.x if circuit else clampf(uv.x, -12.0, 5019.8)
        var margin: float = maxf(0.15, road.width(station) - footprint)
        if not circuit and uv.y > 0.0 and station >= 4624.0 and station < 4644.0:
            margin = lerpf(margin, 11.0, smoothstep(4624.0, 4628.0, station) * (1.0 - smoothstep(4640.0, 4644.0, station)))
        var cross_track = clampf(uv.y, -margin, margin)
        var tangent: float = road.heading(station)
        var diff = angle_difference(tangent, next_yaw)


        var hit = not circuit and Hazards.hit(station, cross_track, diff)
        if hit:
            if impact <= 0.0 and absf(m.speed) > 1.2: click(0.55)
            impact = 1.5
            collision_speed = m.speed
            m.speed = 0.0
            m.spin.fill(0.0)
            return
        progress = station
        lateral = cross_track
        var side = signf(lateral)

        if absf(uv.y) > margin:
            if diff * side * distance > 0.0:
                # Only a physical hit removes the normal speed component.
                # A shallow scrape then loses speed in proportion to the
                # lateral slip, not the entire distance travelled along a rail.
                var normal_fraction := absf(sin(diff))
                if not rail_contact:
                    collision_speed = m.speed * normal_fraction
                    m.speed *= maxf(0.0, cos(diff) - 0.16 * normal_fraction)
                else:
                    m.speed *= exp(-0.3 * absf(distance) * normal_fraction)
            rail_contact = true
        elif absf(uv.y) < margin - 0.08:
            rail_contact = false
        var dist = absf(distance)


        var push = smoothstep(margin - 0.65, margin, absf(lateral))
        if push > 0.0 and (assist or rail_contact) and diff * side * distance > 0.0:
            diff = move_toward(diff, 0.0, dist * push * 0.53)
        if uv.x != progress:
            m.speed = 0.0
            m.spin.fill(0.0)
        if uv.y != lateral or uv.x != progress:
            next = road.flat(progress, lateral)
            if absf(uv.y) > margin:
                blocked = 0.45
                if diff * side * distance > 0.0: diff *= 0.68
        next_yaw = tangent + clampf(diff, -1.13, 1.13)
        if absf(progress - 4750.0) > 13.0 and absf(progress - 3370.0) > 14.0 and absf(progress - 3810.0) > 13.0 and water < 0.02 and belly < 0.02 and not bogged and absf(grade) < 0.23 and progress > recent_safe:
            recent_safe = progress
        if circuit:

            next = road.flat(fposmod(progress, road.LENGTH), lateral)
    pos = next
    yaw = next_yaw
    align_axes()
    motion += absf(distance)
    if motion > 0.1: moving = true

func terrain_step(dt: float):


    if not circuit and (absf(progress - 4750.0) < 11.0 or absf(progress - 3370.0) < 10.0) and damage.fatal < 0:
        var lost := 0
        var skew: float = yaw - road.heading(progress)
        for i in 4:
            var tyre_station: float = progress - cos(skew) * suspension.anchor[i].z - sin(skew) * suspension.anchor[i].x
            if road.level(tyre_station) - hub_height[i] + m.radius > 0.78: lost += 1
        if lost >= 2 or (lost > 0 and belly > 0.45 and absf(roll) >= 0.47):
            damage._wear(damage.FRONT_SUSP, 100.0, "Road collapse", "break")
            m.speed = 0.0
            m.spin.fill(0.0)
            m.handbrake = true
    var bow = minf(0.27, 0.0075 * m.speed * m.speed + 0.007 * scuff)
    var head = water + bow
    if water > 0.56 and m.state == "running":
        var splash = smoothstep(0.91, 1.11, head)
        var stranded = smoothstep(0.72, 0.86, water) * (1.0 - smoothstep(0.3, 1.28, absf(m.speed)))
        ingress += dt * (splash * 1.34 + stranded * 0.35)
        if ingress >= 1.0: m.drown()
    else: ingress = maxf(0.0, ingress - 2.0 * dt)
    var stuck = absf(m.speed) < 0.9 and (scuff > 0.72 or belly > 0.18 or m.stutter > 0.18)
    bog_time = clampf(bog_time + (dt if stuck else -2.0 * dt), 0.0, 1.0)
    bogged = bog_time > 0.36

func stand_step(dt, gas, brake, steer):
    m.on_stand = true
    steer_step(dt, steer)
    effort = gas
    m.step(dt, gas, brake, 0.0, grip)
    pose(dt, false, brake)
    track_condition(dt, gas, brake)
    mix_audio(gas, dt)

func step(dt, gas, brake, steer):
    if complete: return
    if damage.fatal >= 0 and not circuit:
        m.step(dt, 0.0, 1.0, 0.0, grip)
        m.speed = 0.0
        m.spin.fill(0.0)
        mix_audio(0.0, dt)
        elapsed += dt
        return
    if not circuit: m.ambient_c = road.ambient_c(progress)
    blocked = maxf(0.0, blocked - dt)
    impact = maxf(0.0, impact - dt)
    effort = gas
    steer_step(dt, steer)
    m.step(dt, gas, brake, grade, grip)
    terrain_step(dt)
    var before = progress
    advance_chassis(m.speed * dt / sqrt(1.0 + grade * grade))


    var timed_dt = dt
    if not circuit and before < finish_at and progress >= finish_at:
        timed_dt *= inverse_lerp(before, progress, finish_at)
        progress = finish_at
        pos = road.flat(finish_at, lateral)
        complete = true
    if moving: elapsed += timed_dt
    pose(dt, false, brake)
    if circuit:

        m.fuel = maxf(0.25, m.fuel)
        track_condition(dt, gas, brake)
        mix_audio(gas, dt)
        return


    track_condition(dt, gas, brake)
    if damage.fatal >= 0:
        complete = false
        m.speed = 0.0
        m.spin.fill(0.0)
    if complete:
        silence()
        return
    mix_audio(gas, dt)

var boom := 1.0
func camera_step(dt, snap = false):
    # Both camera paths use the same handset axes and filtering.
    if neck and not snap: head_step(Input.get_gyroscope(), dt)
    if not circuit:
        if rig.cab:
            rig.driver_step(self, dt, snap)
            return
        if rig.auto: rig.centre(self, dt)
    var mix = 1.0 if snap else 1.0 - exp(-dt * 5.0)
    var intro_target = 1.0 - smoothstep(0.0, 3.4 if circuit else 13.0, motion) if spawn == 0 and not near_view else 0.0
    if not circuit and not rig.opening: intro_target = 0.0
    if absf(orbit_yaw) + absf(orbit_pitch) + absf(zoom_factor - 1.0) > 0.001: intro_target = 0.0
    intro_blend = lerpf(intro_blend, intro_target, mix)



    var establish = 0.0 if circuit else intro_blend
    var intro = intro_blend if circuit else 0.0
    var ramp = (0.0 if circuit else road.bedrock(progress)) * (1.0 - smoothstep(0.04, 0.8, absf(orbit_yaw) + 2.0 * absf(orbit_pitch)))
    var face = ramp * smoothstep(4848.0, 4868.0, progress) * (1.0 - smoothstep(4884.0, 4900.0, progress))
    cam.fov = 42.0 + ramp * 7.5
    var track_lift = 1.45 * smoothstep(0.12, 0.42, grade) * (1.0 - smoothstep(0.1, 0.8, absf(orbit_yaw))) if circuit else 0.0
    var manual := ease_manual()
    var shelf := 0.0
    var vista := 0.0

    var fast = 0.0 if circuit else smoothstep(5.0, 22.0, m.speed) * manual
    head_speed = lerpf(head_speed, fast, 1.0 - exp(-dt * 1.8))
    # Let the horizon open up in the valley and keep the van in the lower
    # part of the frame. Manual camera movement fades the effect away.
    var valley_view := 0.0 if circuit else smoothstep(315.0, 440.0, progress) * manual
    var hairpin := 0.0
    var pitch_rise := 0.0
    if not circuit and progress >= 1700.0 and progress <= FINISH:
        # Read the curve ahead in metres. This also works at crawling speeds.
        var sweep := angle_difference(road.heading(progress - 6.0), road.heading(progress + 14.0))
        hairpin = smoothstep(0.03, 1.06, absf(sweep)) * manual
        # Ruts and water rock the chassis. Let the lens follow the average
        # road grade there, so every bump doesn't pump the field of view.
        var road_pitch: float = 0.5 * (grade + road.gradient(progress + 5.0))
        if progress > 2980.0:
            var slope: float = (road.level(progress + 12.0) - road.level(progress - 7.0)) / 19.0
            road_pitch = lerpf(road_pitch, slope, smoothstep(2980.0, 2995.0, progress))
        pitch_rise = smoothstep(0.075, 0.305, road_pitch) * manual
    cam.fov += 3.2 * head_speed * valley_view + 8.0 * hairpin + 6.0 * pitch_rise
    if not circuit:
        shelf = smoothstep(4680.0, 4730.0, progress) * (1.0 - smoothstep(4890.0, 4910.0, progress)) * manual
        vista = smoothstep(4898.0, 4924.0, progress) * manual
        var lead_angle := angle_difference(yaw, road.heading(progress + clampf(m.speed * 1.42, 5.0, 34.0)))
        var lead_target: float = clampf(lead_angle, -0.24, 0.24) * 0.34 * fast
        if hairpin > 0.0 and m.speed > 0.0:
            var apex := angle_difference(yaw, road.heading(progress + 10.0))
            lead_target = lerpf(lead_target, clampf(apex * 0.29, -0.21, 0.21), hairpin * smoothstep(0.0, 3.0, m.speed))
        lead = lerpf(lead, lead_target, 1.0 - exp(-dt * (2.2 + 1.8 * hairpin)))
    track_lift += 0.67 * shelf + 0.75 * head_speed - 1.83 * hairpin
    zoom = lerpf(zoom, ((11.8 if near_view else (9.6 if circuit else 10.8)) + 1.3 * ramp + track_lift) * clampf(zoom_factor, 0.55, 1.7), mix)
    cam_yaw = lerp_angle(cam_yaw, yaw, mix)
    var azimuth = cam_yaw + orbit_yaw + intro * 0.418



    var low = smoothstep(0.125, -LOW_PITCH, -orbit_pitch)
    var elevation = clampf(orbit_pitch + 0.265 - (0.05 * manual if not circuit else 0.0), 0.0, 1.32)
    var dir = Vector2(sin(azimuth), -cos(azimuth))
    var turnout := 0.0
    var min_orbit := 3.05
    var reach: float = zoom * cos(elevation)
    if not circuit: reach = maxf(reach, min_orbit)
    var arm: float = zoom
    var eye_floor := 0.0
    if not circuit and absf(progress - Hazards.BAY_START) < 15.0:
        # The overlook projects beyond the normal verge. Orbit in a smooth
        # oval bounded by the cut wall, parking sign, river and next viaduct.
        # Limit the ray before sampling the terrain behind those bounds.
        var along: float = progress - Hazards.BAY_START
        turnout = smoothstep(-6.0, -1.0, along) * (1.0 - smoothstep(8.0, 14.0, along)) * smoothstep(0.8, 2.9, lateral)
        var bearing: float = azimuth - road.heading(progress)
        var transverse := sin(bearing) / (maxf(3.0, lateral + 4.72) if sin(bearing) > 0.0 else 12.0)
        var uphill := -cos(bearing)
        var longitudinal := uphill / (10.4 if uphill > 0.0 else maxf(4.8, along + 4.85))
        var room := 1.0 / sqrt(transverse * transverse + longitudinal * longitudinal)
        arm *= lerpf(1.0, minf(1.0, room / maxf(reach, 0.01)), turnout)
        reach *= arm / zoom
        # The rails and viewing telescope are props, absent from road.height.
        eye_floor = 0.94 + reach * (0.2 + 0.25 * smoothstep(0.0, 0.8, uphill))
    var back = pos - dir * reach
    var aim = Vector3(pos.x, level + 0.72 - grade * 0.82, pos.y)
    aim += Vector3(1.6, -0.32, -0.84) * intro
    if circuit:

        aim.y += 0.4 * intro
    var lift = lerpf(0.8 + arm * sin(elevation) + maxf(0.0, -grade) * 3.4, 2.0, intro)
    aim.y += valley_view * (0.34 + 0.16 * head_speed) + 0.41 * hairpin + 0.62 * pitch_rise
    lift += 1.12 * hairpin - 0.55 * pitch_rise
    aim.y += 0.39 * ramp + 0.24 * face - 0.24 * shelf + 0.1 * vista
    lift += 0.68 * head_speed - 1.09 * vista * zoom / 9.6
    lift -= (zoom / 10.9) * (1.54 * ramp + 1.04 * face)
    if not circuit and rig.auto:
        lift = rig.limit_height(self, reach, azimuth, lift, manual)
    var minimum = 0.45
    var sight_height = 1.3
    var clearance = 0.58
    var samples = 10
    if low > 0.0:
        var road_y = contact(back) - level


        aim.y = lerpf(aim.y, level + clampf(zoom * 0.073, 0.4, 0.85), low)
        lift = lerpf(lift, road_y + EYE_CLEARANCE, low)
        minimum = lerpf(minimum, road_y + EYE_CLEARANCE, low)
        sight_height = lerpf(1.3, 0.31, low)
        clearance = lerpf(0.58, EYE_CLEARANCE, low)
        samples = 20
    for j in range(2, samples + 1):
        var t = float(j) / samples
        var pt = pos.lerp(back, t)
        minimum = maxf(minimum, sight_height + (contact(pt) + clearance - level - sight_height) / t)
    cam_lift = maxf(minimum, lift if snap else lerpf(cam_lift, lift, mix))
    cam.position = Vector3(back.x, level + cam_lift, back.y)
    if spotter_blend > 0.0 and circuit:
        var hub: Vector3 = hubs[0 if spotter_front else 3].global_position
        var side := -1.0 if spotter_front else 1.0
        var outside: Vector3 = van.global_basis * Vector3(2.72 * side, 0.42 if spotter_front else 0.25, 0.92 * side)
        cam.position = cam.position.lerp(hub + outside, spotter_blend)
        aim = aim.lerp(hub - Vector3.UP * 0.4 * m.radius, spotter_blend)
    if establish > 0.0001:
        cam.position = cam.position.lerp(Vector3(pos.x - 2.3, level + 1.95, pos.y + 14.2), establish)
    cam.look_at(aim)

    if not circuit:
        var target := Vector3(pos.x, level + 0.94, pos.y)
        var end: Vector2 = road.locate(Vector2(cam.position.x, cam.position.z), progress)
        var lo := minf(progress, end.x)
        var hi := maxf(progress, end.x)
        var side_limit := 4.77 + 0.88 * smoothstep(165.0, 185.0, lo) + 1.25 * smoothstep(225.0, 256.0, lo) + 9.0 * smoothstep(257.0, 282.0, lo)
        side_limit = lerpf(side_limit, 6.75, smoothstep(366.0, 400.0, lo))
        side_limit = lerpf(side_limit, 5.4, smoothstep(1660.0, 1694.0, lo))
        # Use the direction from the van to the lens. The sign of the final
        # position would flip the boom as the lens crossed the centre line.
        var toward := signf(end.y - lateral)
        if toward > 0.0: side_limit += 15.0 * turnout
        var offset: float = toward * lateral
        var span := maxf(0.01, absf(end.y - lateral))
        var allowed := clampf((side_limit - offset) / span, 0.05, 1.0)
        # Leave the wheel travel visible as the van nears the two viaducts.
        # The lens follows the local road height through the low opening.
        if hi >= 4480.0 and lo <= 4678.0:
            for deck in [4510.0, 4653.0]:
                var separation := maxf(lo - deck, deck - hi)
                if separation >= 22.0: continue
                var overhead: float = road.level(end.x) + 4.16
                if cam.position.y > overhead:
                    cam.position.y = lerpf(cam.position.y, overhead, 1.0 - smoothstep(4.0, 22.0, separation))
                    cam.look_at(aim)
        if turnout > 0.0:
            cam.position.y = lerpf(cam.position.y, maxf(cam.position.y, level + eye_floor), turnout)
            aim.y = lerpf(aim.y, level + 1.05, turnout)
            cam.look_at(aim)
        # A sideways view while entering or reversing out can pass through
        # the parking sign. Ease above its top edge before it fills the lens.
        var sign_station: float = Hazards.BAY_START - 6.0
        if turnout < 1.0 and absf(progress - sign_station) < 26.0:
            var marker: Vector2 = road.flat(sign_station, 4.36) - pos
            var depth: float = -marker.dot(dir)
            var across_ray := absf(marker.cross(dir))
            var overlap := (1.0 - smoothstep(1.76, 3.22, across_ray)) * smoothstep(0.0, 1.1, depth)
            overlap *= smoothstep(-3.0, -1.72, reach - depth) * (1.0 - turnout)
            if overlap > 0.0:
                var top: float = road.level(sign_station) + 3.72
                var above: float = target.y + (top - target.y) * reach / maxf(1.5, depth - 1.72)
                cam.position.y = lerpf(cam.position.y, maxf(cam.position.y, above), overlap)
                cam.look_at(aim)
        # Approach with the full chase distance and focal length. Dip the
        # camera under the beam while the sight line straddles it, then let
        # it rise once the rear camera itself has cleared the arch. Measuring
        # from the deck below the camera also works on uphill exits.
        for gate in GANTRIES:
            var gap := maxf(lo - gate, gate - hi)
            if gap >= 32.0: continue
            var weight := 1.0 - smoothstep(2.0, 32.0, gap)
            var headroom := 2.88 if gate == 13.0 or gate == FINISH else 3.42
            var ceiling: float = road.level(end.x) + headroom
            if cam.position.y > ceiling:
                cam.position.y = lerpf(cam.position.y, ceiling, weight)
                cam.look_at(aim)
            # When orbiting sideways, blend the permitted boom lengths
            # directly, so even a distant verge doesn't delay the easing.
            var gate_room := minf(4.05, road.width(gate) - 0.08) - offset
            allowed = lerpf(allowed, clampf(gate_room / span, 0.05, allowed), weight)
            break
        # Only the side posts and roadside scenery need to shorten the boom.
        var sight := cam.position - target
        boom = allowed if snap or allowed < boom else lerpf(boom, allowed, 1.0 - exp(-dt * 6.0))
        # Hold outside the bounding sphere even when dragging and pinching
        # together, including the frames where the boom is still extending.
        boom = maxf(boom, minf(1.0, min_orbit / maxf(0.01, sight.length())))
        if boom < 0.999:
            cam.position = target + sight * boom
            cam.look_at(aim.lerp(target, 0.65 * (1.0 - smoothstep(0.35, 0.88, boom))))
        # A high, diagonal orbit needs room for the full length of the roof.
        var frame_distance := lerpf(5.94, 8.36, turnout)
        var fit: float = minf(boom * arm / zoom, (cam.position - target).length() / frame_distance)
        if fit < 0.999:
            cam.fov = minf(72.0, rad_to_deg(2.0 * atan(tan(deg_to_rad(cam.fov) * 0.5) / maxf(0.05, fit))))
    var view := cam.rotation
    if establish > 0.0001:
        view.x = lerp_angle(view.x, deg_to_rad(-2.45), establish)
        view.y = lerp_angle(view.y, deg_to_rad(-5.3), establish)
    if not circuit and progress > 4434.0 and progress < 4502.0:
        # Ease the gaze towards the paired arches as they come into view.
        view.y -= 0.095 * smoothstep(4434.0, 4466.0, progress) * (1.0 - smoothstep(4481.0, 4502.0, progress)) * manual
    view.y -= (look.x + lead) * (1.0 - spotter_blend)
    view.x = clampf(view.x + look.y * (1.0 - spotter_blend), -1.545, 1.545)
    cam.rotation = view if circuit else rig.stabilise(self, view, dt, snap)

func ease_manual() -> float:
    return 1.0 - smoothstep(0.04, 0.8, absf(orbit_yaw) + 2.0 * absf(orbit_pitch))
