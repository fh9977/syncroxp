extends SubViewport

var spin = Node3D.new()
var cam = Camera3D.new()
var vehicle
var wheel = Node3D.new()
var model_yaw = 2.39
var turn_speed = 0.0
var idle = 2.0
var footprint = 1.0
var shadow: MeshInstance3D
var halo: MeshInstance3D
var light: DirectionalLight3D

func init():
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = Viewport.MSAA_2X
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c2d4ee")
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.tonemap_white = 4.0
	var world = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	add_child(spin)
	spin.add_child(wheel)
	var base = MeshInstance3D.new()
	var disc = CylinderMesh.new()
	disc.top_radius = 3.12
	disc.bottom_radius = 3.12
	disc.height = 0.23
	disc.radial_segments = 144
	base.mesh = disc
	var shader = ShaderMaterial.new()
	shader.shader = preload("res://turntable.gdshader")
	base.material_override = shader
	base.position.y = - 0.115
	wheel.add_child(base)
	shadow = shade(wheel, Vector2(3.6, 6.45), 0.003, 0.96)
	halo = shade(self, Vector2(8.5, 8.25), - 0.24, 0.92)
	add_child(cam)
	cam.fov = 26.0
	cam.near = 0.04
	cam.far = 38.0
	light = sun(Vector3(2.6, 5.0, 3.0), Color("#fff3df"), 1.78)
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 15
	light.shadow_bias = 0.032
	sun(Vector3(-4.0, 1.0, 1.0), Color("#5ac9ed"), 1.08)
	sun(Vector3(2.0, 1.4, -4.0), Color("#ff5537"), 1.78)
	sun(Vector3( - 0.4, 2.0, -3.0), Color("#95dafa"), 1.05)
	spin.rotation.y = model_yaw
	reframe()
func sun(p, c, e):
	var l = DirectionalLight3D.new()
	add_child(l)
	l.light_color = c
	l.light_energy = e
	l.position = p
	l.look_at(Vector3.ZERO)
	return l
func shade(parent, dims, y, alpha):
	var mesh = PlaneMesh.new()
	mesh.size = dims
	var obj = MeshInstance3D.new()
	obj.mesh = mesh
	obj.position.y = y
	var falloff = GradientTexture2D.new()
	var curve = Gradient.new()
	curve.colors = PackedColorArray([Color(0, 0, 0, alpha), Color(0, 0, 0, alpha * 0.85), Color(0, 0, 0, 0)])
	curve.offsets = PackedFloat32Array([0.0, 0.64, 1.0])
	falloff.gradient = curve
	falloff.width = 128
	falloff.height = 128
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1.0, 0.5)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = falloff
	obj.material_override = mat
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(obj)
	return obj
func show_van(model):
	if vehicle != null:
		spin.remove_child(vehicle)
		vehicle.free()
	vehicle = model
	spin.add_child(model)
	var box = AABB()
	var empty = true
	for piece in vehicle.find_children("*", "MeshInstance3D", true, false):
		var xf = spin.global_transform.affine_inverse() * piece.global_transform
		var b = xf * piece.get_aabb()
		box = b if empty else box.merge(b)
		empty = false
	var radius = Vector2(box.size.x, box.size.z).length() * 0.5
	footprint = maxf(1.0, maxf(radius / 2.87, box.size.y / 2.65))
	vehicle.scale = Vector3.ONE / footprint
	vehicle.position = - Vector3(box.get_center().x, box.position.y, box.get_center().z) / footprint
	reframe()
func reframe():
	var aspect = float(size.x) / maxf(1.0, size.y)
	var z = maxf(9.05, 14.58 / aspect)
	cam.position = Vector3(0, 2.26, z)
	cam.look_at(Vector3(0, 1.0, 0))
func drag(angle, seconds):
	idle = 2.6
	model_yaw += angle
	turn_speed = clampf(0.45 * angle / maxf(0.012, seconds), -2.5, 2.5)
	spin.rotation.y = model_yaw
func update_turn(dt, held):
	if held: return
	idle -= dt
	turn_speed = move_toward(turn_speed, 0.0, dt * 3.0)
	model_yaw += dt * (turn_speed + smoothstep(0.0, 1.0, - idle) * 0.145)
	spin.rotation.y = model_yaw
