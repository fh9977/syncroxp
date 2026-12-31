extends RefCounted

# The van faces local -Z. Travel is the total available wheel stroke in metres.
# These clearances are game geometry, relative to the lowest point in the garage.
const PART = preload("res://damage.gd")
const LABELS = ["Front bumper", "Front differential", "Front arms", "Crossmember",
    "Left sill", "Right sill", "Gearbox casing", "Rear differential", "Rear arms", "Oil sump", "Rear bumper"]
const PARTS = [PART.BODY, PART.FRONT_DIFF, PART.FRONT_SUSP, PART.BODY, PART.BODY, PART.BODY,
    PART.GEARBOX, PART.REAR_DIFF, PART.REAR_SUSP, PART.ENGINE, PART.BODY]
var probes: Array[Vector4] = []
var depth := PackedFloat32Array()
var prior := PackedFloat32Array()
var stroke := PackedFloat32Array([0,0,0,0])
var free_height := PackedFloat32Array([0,0,0,0])
# Frame and anchors are in metres. The body's display scale already appears
# in the garage track and wheelbase, so it must not be applied a second time.
var frame := Transform3D.IDENTITY
var anchor := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var targets := PackedFloat32Array([0,0,0,0])
var rods: MultiMeshInstance3D
const PIECES := 8
var air := PackedFloat32Array([0,0,0,0])
var prior_pos := Vector2.ZERO
var prior_axis := Vector2.RIGHT
var prior_basis := Basis.IDENTITY
var prior_origin := 0.0
var distance := 0.0
var touching := false

func layout(base: float, half_track: float) -> void:
    probes.clear()
    var a := 0.5 * base
    for x in [-0.80, -0.4, 0.0, 0.4, 0.80]:
        probes.append(Vector4(x, 0.19, -a - 0.92, 0))
        probes.append(Vector4(x, 0.165, a + 0.92, 10))
    for x in [-0.34, 0.0, 0.34]:
        probes.append(Vector4(x, 0.015, -a, 1))
        probes.append(Vector4(x, 0.0, a, 7))
        probes.append(Vector4(x, 0.036, 0.55 * a, 6))
        probes.append(Vector4(x, 0.055, a + 0.49, 9))
        for z in [-0.58, -0.29, 0.0, 0.26]:
            probes.append(Vector4(x, 0.038, z * a, 3))
    for side in [-1, 1]:
        probes.append(Vector4(half_track * 0.74 * side, 0.027, -a, 2))
        probes.append(Vector4(half_track * 0.74 * side, 0.018, a, 8))
        for z in [-0.68, -0.32, 0.0, 0.32, 0.68]:
            probes.append(Vector4(0.79 * side, 0.085, z * a, 4 if side < 0 else 5))
    depth.resize(LABELS.size())
    prior.resize(LABELS.size())
    depth.fill(0.0)
    prior.fill(0.0)

func mount(sim) -> void:
    rods = null
    stroke.fill(0.0)
    air.fill(0.0)
    var neutral: float = sim.m.radius - (0.024 + sim.clearance_m - 0.26)
    for i in 4:
        anchor[i] = Vector3(sim.half_track * (1.0 if i % 2 else -1.0), neutral,
            sim.base_length * (0.5 if i >= 2 else -0.5))
    if sim.hubs.size() != 4: return
    frame = Transform3D(sim.body.basis.orthonormalized(), sim.body.position)
    # Static imports include wheels as part of the shell. Only the stock van
    # and imports with four moving wheel groups need exposed running gear.
    if sim.hubs[0] is MeshInstance3D or sim.hubs[0].get_child_count() > 0:
        rods = sim.van.get_node_or_null("RunningGear") as MultiMeshInstance3D
        if rods == null:
            rods = MultiMeshInstance3D.new()
            rods.name = "RunningGear"
            rods.multimesh = _running_gear()
            rods.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            sim.van.add_child(rods)
        rods.transform = frame
    for i in 4:
        sim.hubs[i].position = frame * anchor[i]
        _links(i, anchor[i])

func _running_gear() -> MultiMesh:
    # All four moving half-shafts, boots and control arms in one draw.
    var finish := StandardMaterial3D.new()
    finish.vertex_color_use_as_albedo = true
    finish.metallic = 0.32
    finish.roughness = 0.64
    var tube := CylinderMesh.new()
    tube.radial_segments = 10
    tube.rings = 1
    tube.top_radius = 0.5
    tube.bottom_radius = 0.5
    tube.height = 1.0
    tube.material = finish
    var batch := MultiMesh.new()
    batch.transform_format = MultiMesh.TRANSFORM_3D
    batch.use_colors = true
    batch.mesh = tube
    batch.instance_count = 4 * PIECES
    var palette := [Color("#545a59"), Color("#343938"), Color("#373c3a"),
        Color("#363934"), Color("#202423"), Color("#292d2a"), Color("#242724"), Color("#868987")]
    for i in batch.instance_count:
        batch.set_instance_color(i, palette[i % PIECES])
    return batch

func _rod(index: int, a: Vector3, b: Vector3, diameter: float) -> void:
    var shaft := b - a
    var axis := shaft.normalized()
    var side := axis.cross(Vector3.BACK).normalized()
    var crossbar := side.cross(axis)
    var axes := Basis(side * diameter, shaft, crossbar * diameter)
    rods.multimesh.set_instance_transform(index, Transform3D(axes, (a + b) * 0.5))

func _links(i: int, hub: Vector3) -> void:
    if rods == null: return
    var pin := anchor[i]
    var root := Vector3(pin.x * 0.13, 0.332, pin.z)
    var foot := Vector3(pin.x * 0.48, 0.295, pin.z)
    var joint := hub + Vector3(-0.058 * signf(pin.x), -0.046, 0.0)
    var j := i * PIECES
    _rod(j, root, hub, 0.046)
    _rod(j + 1, foot - Vector3.BACK * (0.20 if i < 2 else 0.36), joint, 0.062)
    _rod(j + 2, foot + Vector3.BACK * 0.13, joint, 0.052)
    _rod(j + 3, root, root.lerp(hub, 0.19), 0.119)
    _rod(j + 4, root.lerp(hub, 0.72), root.lerp(hub, 0.79), 0.078)
    _rod(j + 5, root.lerp(hub, 0.79), root.lerp(hub, 0.86), 0.099)
    _rod(j + 6, root.lerp(hub, 0.86), hub, 0.123)
    _rod(j + 7, root.lerp(hub, 0.84), root.lerp(hub, 0.86), 0.114)

func _support(sim, i: int, rest: Vector3, detailed: bool) -> float:
    # The tread and arch share the tilted frame. On a 60 percent grade the
    # lower pole is appreciably closer to the van centre than the flat track.
    var radius: float = sim.m.radius
    var bottom := rest - frame.basis.y * radius
    var point: Vector2 = sim.pos + sim.across * bottom.x - sim.forward * bottom.z
    var floor_y: float = sim.contact(point)
    if detailed:
        var tread: Vector3 = frame.basis.z * (0.18 * sim.tyre_scale.y)
        var arc: Vector3 = frame.basis.y * (0.048 * sim.tyre_scale.y)
        var off: Vector2 = sim.across * tread.x - sim.forward * tread.z
        point += sim.across * arc.x - sim.forward * arc.z
        floor_y = maxf(floor_y, sim.contact(point + off) - tread.y - arc.y)
        floor_y = maxf(floor_y, sim.contact(point - off) + tread.y - arc.y)
    return floor_y - sim.sink[i] + radius * frame.basis.y.y

func resolve(sim, snap: bool) -> void:
    frame = Transform3D(sim.body.basis.orthonormalized(), sim.body.position)
    if rods != null: rods.transform = frame
    var basis := frame.basis
    var up := basis.y.y
    var centre: float = sim.level
    var trim: float = sim.body.position.y
    var min_height := -INF
    var lesson: bool = sim.circuit and sim.road.ruts_active()
    var detailed: bool = (not sim.circuit and sim.progress >= 3000.0) or (sim.circuit and absf(fposmod(sim.progress, sim.road.LENGTH) - 392.0) < 85.0)
    for i in 4:
        var rest := frame * anchor[i]
        free_height[i] = rest.y
        # The training ruts prescribe their own wheel contacts. Elsewhere
        # re-sample the projected tyre without repeating grip or sink effects.
        targets[i] = sim.hub_height[i] if lesson else _support(sim, i, rest, detailed)
        min_height = maxf(min_height, targets[i] - rest.y - sim.bump / up)
    # A bump stop redirects excess movement to the sprung mass.
    if centre < min_height:
        centre = min_height
        sim.bounce = maxf(0.0, sim.bounce)

    var origin := centre + trim
    var pos: Vector2 = sim.pos
    var axis: Vector2 = sim.across
    if sim.circuit and not snap:
        prior_pos.y += roundf((pos.y - prior_pos.y) / sim.road.LENGTH) * sim.road.LENGTH
    if snap or pos.distance_squared_to(prior_pos) > 16.0:
        prior_pos = pos
        prior_axis = axis
        prior_origin = origin
        prior_basis = basis
        snap = true
    distance = pos.distance_to(prior_pos)
    prior = depth.duplicate()
    depth.fill(0.0)
    # Sweep through thin ridges between successive poses on the broken road.
    var count := 1
    if sim.circuit or sim.progress > 2996.0:
        count = clampi(ceili(distance / 0.19), 1, 8)
    touching = false
    var lift := 0.0
    for n in range(1, count + 1):
        var t := float(n) / count
        var centre_xz := prior_pos.lerp(pos, t)
        var right := prior_axis.lerp(axis, t)
        var back := Vector2(-right.y, right.x)
        var rot := basis if n == count else prior_basis.slerp(basis, t)
        var height := lerpf(prior_origin, origin, t)
        for p in probes:
            var offset := rot * Vector3(p.x, p.y + 0.236, p.z)
            var terrain: float = sim.contact(centre_xz + right * offset.x + back * offset.z)
            var intrusion := terrain - height - offset.y
            if intrusion <= 0.0: continue
            touching = true
            var zone := int(p.w)
            depth[zone] = maxf(depth[zone], intrusion)
            if n == count: lift = maxf(lift, intrusion)
    if snap: prior = depth.duplicate()
    prior_pos = pos
    prior_axis = axis
    prior_basis = basis
    prior_origin = origin
    # Recalculate contact pressure from the unconstrained pose, without feeding
    # last tick's skid plate correction back into the spring integrator.
    sim.belly = 0.76 * smoothstep(0.0, 0.185, lift)
    sim.level = centre + lift
    sim.m.plough += sim.m.mass * 9.80665 * sim.belly * 0.33
    var normal := 0.0
    for i in 4:
        # Project vertical separation onto the suspension axis. The stroke
        # limits apply in vehicle space, even on a compound slope.
        var demand: float = (targets[i] - sim.level - free_height[i]) * up
        stroke[i] = clampf(demand, -sim.droop, sim.bump)
        air[i] = maxf(0.0, stroke[i] - demand)
        var local_hub := anchor[i] + Vector3.UP * stroke[i]
        sim.hubs[i].position = frame * local_hub
        _links(i, local_hub)
        if air[i] > 0.0005: sim.m.patch_load[i] = 0.0
        else:
            sim.m.patch_load[i] *= smoothstep(-sim.droop, -0.63 * sim.droop, stroke[i])
            normal += sim.m.patch_load[i]
    if normal > 0.0001:
        for i in 4: sim.m.patch_load[i] *= minf(2.0, 4.0 / normal)
    sim.m.supported = clampf(1.0 - sim.belly - 0.18 * smoothstep(0.22, 0.9, sim.water), 0.0, 1.0)
