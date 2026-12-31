extends RefCounted

# The training circuit owns its cameras independently.
var auto := true
var cab := false
var opening := true
var _line := 0.2
var _pitch := 0.0
const LINE := 0.20

func limit_height(sim, reach: float, azimuth: float, height: float, weight: float) -> float:
    # Reserve the strip occupied by the physical dash on a phone or a
    # tablet. Adjust the boom before the terrain and bridge clearance tests
    # so the tyres remain visible in hairpins without tipping the horizon.
    var viewport: Vector2 = sim.cam.get_viewport().get_visible_rect().size
    var margin := 147.0 * minf(viewport.aspect() / 1800.0, 1.0 / 810.0)
    var scale := tan(deg_to_rad(sim.cam.fov * 0.5))
    var down := atan((1.0 - LINE * 2.0) * scale) + atan(2.0 * margin * scale)
    var half: float = sim.base_length * 0.5
    var depth: float = reach - half - absf(sin(sim.yaw - azimuth)) * sim.half_track
    var limit: float = depth * tan(down) - half * sim.grade
    return lerpf(height, minf(height, maxf(1.0, limit)), weight)

func start(sim, recovery: bool):
    cab = cab and recovery and not sim.circuit
    auto = not cab
    opening = not recovery
    if cab: sim.van.hide()

func manual():
    auto = false
    opening = false

func select(sim, driver: bool):
    if sim.circuit: return
    var cut := driver != cab
    cab = driver
    auto = not cab
    opening = false
    sim.near_view = false
    sim.set_neck(false)
    sim.head_target = Vector2.ZERO
    sim.zoom_factor = 1.0
    sim.van.visible = not cab
    # Only moving through the body requires a cut. For a tap during an
    # orbit keep using the collision-tested boom as it swings home.
    if cut:
        sim.look = Vector2.ZERO
        sim.orbit_yaw = 0.0
        sim.orbit_pitch = 0.0
        sim.cam_yaw = sim.yaw
        sim.lead = 0.0
        sim.head_speed = smoothstep(5.0, 22.0, sim.m.speed)
        sim.intro_blend = 0.0
        sim.camera_step(0.0, true)

func centre(sim, dt: float):
    var remaining := exp(-dt * 7.0)
    sim.look *= remaining
    sim.orbit_yaw *= remaining
    sim.orbit_pitch *= remaining
    if sim.look.length_squared() < 0.0000001: sim.look = Vector2.ZERO
    if absf(sim.orbit_yaw) < 0.0003: sim.orbit_yaw = 0.0
    if absf(sim.orbit_pitch) < 0.0003: sim.orbit_pitch = 0.0

func stabilise(sim, view: Vector3, dt: float, snap: bool) -> Vector3:
    # Lock the horizon in screen space, so changing the lens in a bend
    # doesn't move it. Only reframe beyond the comfortable range of the
    # boom (steep climbs, overhead clearance, the opening shot).
    var scale := tan(deg_to_rad(sim.cam.fov * 0.5))
    var raw := 0.5 + 0.5 * tan(view.x) / scale
    view.z = 0.0
    if not auto:
        _line = raw
        return view
    var weight: float = sim.ease_manual() * (1.0 - sim.intro_blend) * (1.0 - smoothstep(0.0, 0.15, sim.look.length()))
    var goal := clampf(LINE, raw - 0.115, raw + 0.038)
    goal = lerpf(raw, goal, weight)
    # During a fast manual return keep the vehicle inside the frame even
    # when the boom has just cleared a gantry or a wall.
    if weight < 0.999:
        _line = clampf(_line, raw - 0.17, raw + 0.048)
    _line = goal if snap else lerpf(_line, goal, 1.0 - exp(-dt * 5.4))
    view.x = atan((_line * 2.0 - 1.0) * scale)
    return view

func driver_step(sim, dt: float, snap: bool):
    # The unsized suspension frame is in metres even for garage imports.
    # The driver sits just over the left front wheel in this cab-over van.
    var seat := Vector3(-0.55 * sim.half_track, 1.595, -0.48 * sim.base_length)
    sim.cam.position = sim.van.transform * (sim.suspension.frame * seat)
    sim.cam.fov = 61.0
    # Keep the road visible over the dash. Follow the long grade with a
    # little lag and let the driver's head absorb short suspension jolts.
    var long_grade: float = (sim.road.level(sim.progress + 5.0) - sim.road.level(sim.progress - 3.0)) / 8.0
    long_grade *= cos(sim.yaw - sim.road.heading(sim.progress))
    var target: float = atan(lerpf(long_grade, sim.grade, 0.4)) - deg_to_rad(9.0)
    _pitch = target if snap else lerpf(_pitch, target, 1.0 - exp(-dt * 6.2))
    # Look a little towards the exit of a bend when neck view is on.
    # This also works on devices without a gyro. Phone movement is added
    # to the gaze direction, leaving the seat position and horizon intact.
    var ahead := 0.0
    if sim.neck and sim.m.speed > 0.0:
        var distance := clampf(1.1 * sim.m.speed, 8.0, 23.0)
        var bend := angle_difference(sim.road.heading(sim.progress), sim.road.heading(sim.progress + distance))
        ahead = clampf(bend * 0.33, -0.25, 0.25) * smoothstep(0.0, 3.0, sim.m.speed)
    if not sim.neck: centre(sim, dt)
    sim.lead = ahead if snap else lerpf(sim.lead, ahead, 1.0 - exp(-dt * 6.0))
    if absf(sim.lead) < 0.0001: sim.lead = 0.0
    var yaw := clampf(sim.look.x + sim.lead, -1.45, 1.45)
    sim.cam.rotation = Vector3(clampf(_pitch + sim.look.y, -1.5, 1.5), -sim.yaw - yaw, 0.0)
