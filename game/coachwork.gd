extends RefCounted


const Spec = preload("res://spec.gd")
const VAN = preload("res://van/Jagdwagen.glb")
const NAMES = ["FL", "FR", "RL", "RR"]
var problem = ""
var fleet
var geometry = []
var bounds = AABB()
var parts = {}
var has_hubs = false
var stock = true

func _init(store): fleet = store

func prepare(d, source = PackedByteArray()) -> bool:
    problem = ""
    stock = d.asset == "" and source.is_empty()
    if stock:
        geometry.clear()
        return true
    if source.is_empty():
        source = fleet.read_model(fleet.file_for(d.asset))
        if source.is_empty():
            problem = fleet.model_error
            return false
    else:
        problem = fleet.preflight(source)
        if problem != "": return false
    var loader = GLTFDocument.new()
    var state = GLTFState.new()
    if loader.append_from_buffer(source, "", state) != OK:
        problem = "This GLB could not be decoded."
        return false
    var root = loader.generate_scene(state)
    if not root:
        problem = "No renderable scene in this file."
        return false
    geometry.clear()
    parts.clear()
    collect(root, Transform3D.IDENTITY, "")
    root.free()
    if geometry.is_empty() or bounds.size.length() < 0.02 or not bounds.size.is_finite():
        problem = "This model has no visible geometry."
        return false
    has_hubs = parts.size() == 4
    for h in NAMES:
        if not parts.has(h): has_hubs = false
    if has_hubs and parts.FL.get_center().distance_to(parts.RL.get_center()) < 0.1: has_hubs = false
    return true

func collect(node, parent_xf, part):
    var xf = parent_xf
    if node is Node3D: xf = parent_xf * node.transform
    if node.name in NAMES: part = String(node.name)
    if node is MeshInstance3D and node.mesh:
        var a = xf * node.get_aabb()
        bounds = a if geometry.is_empty() else bounds.merge(a)
        geometry.append([node.mesh, xf, part])
        if part != "": parts[part] = parts[part].merge(a) if parts.has(part) else a
    for child in node.get_children(): collect(child, xf, part)

func build(d, showroom = false) -> Node3D:
    var model: Node3D
    if stock:
        # Load the green scene only when needed on phones with limited memory.
        model = load("res://van/Green.scn").instantiate() if d.get("shell", "blue") == "green" else VAN.instantiate()
    else:
        model = imported(d)
    var radius = Spec.radius(d)
    var body = model.get_node("Body")
    if stock:
        body.scale = Vector3(d.track / 1570.0, 1.0, d.wheelbase / 2455.0)


        for i in body.mesh.get_surface_count():
            var mat = body.mesh.surface_get_material(i)
            if mat.resource_name == "KiriBody":
                var finish = mat.duplicate()
                finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
                finish.metallic_specular = 0.12
                finish.albedo_color = Color(0.76, 0.76, 0.76)
                finish.emission_enabled = true
                finish.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
                finish.emission_texture = finish.albedo_texture
                finish.emission = Color.WHITE
                finish.emission_energy_multiplier = 0.39 if showroom else 0.43
                body.set_surface_override_material(i, finish)
            elif showroom and mat.resource_name == "body_stops":

                var parked = mat.duplicate()
                parked.emission_energy_multiplier = 0.38
                body.set_surface_override_material(i, parked)
    body.position.y = 0.024 + (d.clearance * 0.001 - 0.26)
    for i in 4:
        var hub = model.get_node(NAMES[i])
        hub.position = Vector3(d.track * 0.0005 * (1.0 if i % 2 else -1.0), radius, d.wheelbase * 0.0005 * (1.0 if i > 1 else -1.0))
        hub.rotation.y = PI if i % 2 else 0.0
        if stock: hub.scale = Vector3(d.width / 195.0, radius / 0.3592, radius / 0.3592)
    if stock and not showroom:
        shadow_proxy(body, preload("res://event/body.res"))
        for name in NAMES:
            shadow_proxy(model.get_node(name), preload("res://event/wheel.res"))
    return model



func shadow_proxy(part, shape):
    if not part is MeshInstance3D: return
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var shade = MeshInstance3D.new()
    shade.mesh = shape
    shade.name = "Silhouette"
    shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
    part.add_child(shade)

func imported(d):
    var model = Node3D.new()
    for part in ["Body", "FL", "FR", "RL", "RR"]:
        var pivot = Node3D.new()
        pivot.name = part
        model.add_child(pivot)
    var shell = model.get_node("Body")
    var direction = int(d.get("turn", 0)) % 4
    var rotate = Basis(Vector3.UP, direction * PI * 0.5)
    var bbox = Transform3D(rotate, Vector3.ZERO) * bounds
    var scale_factor = d.wheelbase * 0.0018 / maxf(0.01, bbox.size.z)
    var centre = bbox.get_center()
    centre.y = bbox.position.y
    if has_hubs:
        centre = Vector3.ZERO
        for h in NAMES: centre += rotate * parts[h].get_center() * 0.25
        scale_factor = d.wheelbase * 0.001 / parts.FL.get_center().distance_to(parts.RL.get_center())
    var envelope = AABB()
    var first = true
    for item in geometry:
        var shape = MeshInstance3D.new()
        shape.mesh = item[0]
        var xf = Transform3D(rotate, Vector3.ZERO) * item[1]
        if has_hubs and item[2] != "":
            var side = rotate * parts[item[2]].get_center()
            var target = ("F" if side.z < centre.z else "R") + ("L" if side.x < centre.x else "R")
            xf.origin -= side
            var wheel_diameter = maxf(0.001, parts[item[2]].size.y)
            xf = xf.scaled(Vector3.ONE * Spec.radius(d) * 2.0 / wheel_diameter)
            if target.ends_with("R"): xf = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * xf
            model.get_node(target).add_child(shape)
        else:
            xf.origin -= centre
            xf = xf.scaled(Vector3.ONE * scale_factor)
            xf.origin.y += Spec.radius(d) if has_hubs else - 0.024 - (d.clearance * 0.001 - 0.26)
            shell.add_child(shape)
            var a = xf * shape.get_aabb()
            envelope = a if first else envelope.merge(a)
            first = false
        shape.transform = xf
    shell.set_meta("envelope", envelope)
    return model
