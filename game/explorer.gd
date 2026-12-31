extends Control

const VIEWS = [
	["Chase", 0.42, 0.23, 9.6], ["Westfalia", -2.6, 0.14, 6.8],
	["Profile", 1.57, 0.08, 8.0], ["Wheels", - 0.69, - 0.015, 5.9], ["Ridgeline", 0.42, 0.94, 16.0]
]
const MODES = ["Performance", "Balanced", "Detail", "TV", "Native"]


const LIMITS = [1440.0, 2048.0, 2688.0, 2400.0, 0.0]
const SHADOWS = [60.0, 90.0, 130.0, 90.0, 130.0]
const AHEAD = [4, 5, 6, 6, 6]
const WHITE = Color("#faf7ec")
const HONEY = Color("#ffc36a")
const BG = Color("#0e171bed")
var scene
var cam: Camera3D
var index = 0
var quality = 1
var centre: Vector3
var yaw: float
var pitch: float
var distance: float
var fingers = {}
var presses = {}
var clean = false
var hint = true
var mark = 0
var count = 0
var fps = 0.0
var fps_ms = ""
var detail = false
var ticks = 0
var font: Font
var bold: FontVariation
var box = StyleBoxFlat.new()
var zones = {}
var scale_info = ""
var moved = false

func _ready():
	scene = get_parent()
	cam = scene.camera
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.68
	box.bg_color = BG
	box.set_corner_radius_all(22)
	box.set_border_width_all(1)
	box.border_color = Color(1, 1, 1, 0.22)
	box.shadow_color = Color(0, 0, 0, 0.27)
	box.shadow_size = 6
	var settings = ConfigFile.new()
	if settings.load("user://graphics.cfg") == OK:
		quality = clampi(settings.get_value("preview", "quality", 1), 0, MODES.size() - 1)
	get_viewport().size_changed.connect(render_size)
	select_mode(quality, false)
	goto_view(0)
	ticks = Time.get_ticks_msec()

func render_ratio(surface_width: float) -> float:
	if LIMITS[quality] <= 0.0: return 1.0
	return clampf(LIMITS[quality] / maxf(1.0, surface_width), 0.1, 1.0)

func render_size():
	var vp = get_viewport()
	var dims = DisplayServer.window_get_size()
	var ratio = render_ratio(dims.x)
	if absf(vp.scaling_3d_scale - ratio) > 0.0001: vp.scaling_3d_scale = ratio
	scale_info = "%d × %d" % [roundi(dims.x * ratio), roundi(dims.y * ratio)]
	queue_redraw()

func reset_sample():
	mark = Time.get_ticks_usec()
	fps = 0
	count = 0
	fps_ms = ""

func select_mode(q: int, save = true):
	quality = posmod(q, MODES.size())
	var vp = get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.texture_mipmap_bias = [-0.11, -0.32, -0.52, -0.45, -0.5][quality]

	scene.sun.directional_shadow_max_distance = SHADOWS[quality]
	scene.sun.directional_shadow_split_1 = clampf(22.0 / SHADOWS[quality], 0.155, 0.36)
	scene.sun.directional_shadow_fade_start = 0.8
	var alpine = scene.alpine_land if scene.alpine_land != null else scene.land
	alpine.ahead = AHEAD[quality]
	render_size()
	if save:
		var settings = ConfigFile.new()
		settings.set_value("preview", "quality", quality)
		settings.save("user://graphics.cfg")
	reset_sample()

func goto_view(i: int):
	index = posmod(i, VIEWS.size())
	var sim = scene.driving.sim if scene.driving else null
	centre = scene.van.position + Vector3.UP * 0.98 if sim else scene.road.point(0.0) + Vector3.UP
	yaw = VIEWS[index][1] - (sim.yaw if sim else 0.0)
	pitch = VIEWS[index][2]
	distance = VIEWS[index][3]
	moved = false
	pose()
	reset_sample()
	queue_redraw()

func pose():
	pitch = clampf(pitch, - 0.45, 1.46)
	distance = clampf(distance, 1.46, 24.0)
	var p = centre + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	var nearest = scene.road.locate(Vector2(p.x, p.z), scene.driving.sim.progress if scene.driving else 0.0)
	var minimum = scene.road.height(nearest.x, nearest.y) + 0.135
	var local = scene.van.to_local(p)
	if absf(local.x) < 1.23 and absf(local.z) < 2.66: minimum = maxf(minimum, scene.van.position.y + 2.73)
	p.y = maxf(minimum, p.y)
	cam.position = p
	cam.look_at(centre)

func pan(d: Vector2):
	var offset = (Vector3( - cos(yaw), 0, sin(yaw)) * d.x + Vector3( - sin(yaw), 0, - cos(yaw)) * d.y) * distance * 0.00113
	centre = scene.van.position + (centre + offset - scene.van.position).limit_length(11.0)

func drag(id: int, where: Vector2):
	if not fingers.has(id): return
	var delta = where - fingers[id]
	if fingers.size() == 1:
		yaw -= delta.x * 0.0047
		pitch -= delta.y * 0.0041
	else:
		for i in fingers:
			if i == id: continue
			var old = fingers[id].distance_to(fingers[i])
			var now = where.distance_to(fingers[i])
			if minf(now, old) > 18.0: distance *= old / now
			pan(delta * 0.5)
			break
	fingers[id] = where
	pose()
	if not moved:
		moved = true
		hint = false
		queue_redraw()

func action(key):
	match key:
		"drive": scene.driving.end_inspect()
		"previous": goto_view(index - 1)
		"next": goto_view(index + 1)
		"quality": select_mode(quality + 1)
		"stats": detail = not detail
		"hide": clean = not clean
		"reset": goto_view(index)
	hint = false
	queue_redraw()

func _input(e):
	if e is InputEventScreenTouch:
		var id = e.index
		if e.pressed:
			if clean:
				presses[id] = ["reveal", e.position]
				fingers[id] = e.position
				return
			for key in zones:
				if zones[key].grow(10).has_point(e.position):
					presses[id] = [key, e.position]
					return
			if e.double_tap and fingers.is_empty(): action("reset")
			fingers[id] = e.position
		else:
			fingers.erase(id)
			if presses.has(id):
				var item = presses[id]
				presses.erase(id)
				if not e.canceled and e.position.distance_to(item[1]) < 32.0:
					if item[0] == "reveal":
						clean = false
						queue_redraw()
					else: action(item[0])
	if e is InputEventScreenDrag:
		drag(e.index, e.position)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance *= 0.9 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9
			pose()
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		pan(e.relative)
		pose()
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_RIGHT: action("next")
			KEY_LEFT: action("previous")
			KEY_R: action("reset")
			KEY_H: action("hide")
			KEY_Q: action("quality")
			KEY_F: action("stats")
func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		fingers.clear()
		presses.clear()
		reset_sample()

func _process(_dt):
	var t = Time.get_ticks_usec()
	count += 1
	if t - mark >= 800000:
		fps = count * 1000000.0 / (t - mark)
		fps_ms = "%.1f ms" % (1000.0 / fps)
		mark = t
		count = 0
		queue_redraw()
	if hint and Time.get_ticks_msec() - ticks > 8000:
		hint = false
		queue_redraw()

func text(s: String, pos: Vector2, px: int, tint: Color = WHITE, heavy = false):
	var f = bold if heavy else font
	var w = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(f, pos + Vector2( - w / 2.0, px * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
func card(k: String, r: Rect2):
	draw_style_box(box, r)
	if k != "": zones[k] = r
func line(a, b, col = WHITE, w = 3.0): draw_line(a, b, col, w, true)
func _draw():
	zones.clear()
	if clean: return
	var side = 88 if size.aspect() > 2 else 39
	var w = size.x
	var b = size.y - 119
	var rate = ("--" if fps == 0 else ("%.1f" % fps if fps < 10 else str(roundi(fps))))
	if scene.driving != null:
		card("drive", Rect2(w * 0.5 - 97, 34, 194, 78))
		text("Drive", Vector2(w * 0.5, 73), 30, HONEY, true)
	card("stats", Rect2(side, 34, 181, 78))
	for i in 3: draw_rect(Rect2(side + 24 + i * 9, 87 - i * 8, 6, 9 + i * 8), HONEY)
	text(rate, Vector2(side + 91, 73), 33, WHITE, true)
	text("FPS", Vector2(side + 143, 75), 21, HONEY, true)
	if detail:
		card("", Rect2(side, 125, 244, 102))
		text(scale_info, Vector2(side + 122, 155), 24, WHITE, true)
		text(fps_ms + "  ·  " + RenderingServer.get_current_rendering_driver_name().capitalize(), Vector2(side + 122, 194), 20, HONEY)
	var right = w - side
	card("quality", Rect2(right - 250, 34, 250, 78))
	for i in 3:
		var h = 62 + i * 12
		line(Vector2(right - 224, h), Vector2(right - 190, h), HONEY, 2.0)
		draw_circle(Vector2(right - 215 + [15, 0, 10][i], h), 4.9, HONEY)
	text(MODES[quality], Vector2(right - 102, 73), 25, WHITE, true)
	card("", Rect2(side, b, 388, 85))
	zones["previous"] = Rect2(side, b, 83, 85)
	zones["next"] = Rect2(side + 104, b, 284, 85)
	for d in [-1, 1]:
		var p = Vector2(side + 194 + d * 151, b + 42)
		line(p + Vector2( - d * 8, -12), p + Vector2(d * 5, 0), HONEY, 4.0)
		line(p + Vector2(d * 5, 0), p + Vector2( - d * 8, 12), HONEY, 4.0)
	text(VIEWS[index][0], Vector2(side + 194, b + 35), 27, WHITE, true)
	for i in VIEWS.size():
		draw_circle(Vector2(side + 160 + i * 17, b + 65), 4.0, HONEY if index == i else Color("#6e787b"))
	card("reset", Rect2(right - 193, b, 85, 85))
	card("hide", Rect2(right - 85, b, 85, 85))
	var p = Vector2(right - 150, b + 42)
	draw_arc(p, 18.0, -2.88, 2.1, 33, WHITE, 3.6, true)
	draw_polyline(PackedVector2Array([p + Vector2(-19, -16), p + Vector2(-19, -4), p + Vector2(-7, -6)]), WHITE, 3.6, true)
	p = Vector2(right - 42, b + 42)
	for d in [-1, 1]:
		var path = PackedVector2Array()
		for i in 23: path.append(p + Vector2(i * 2 - 22, d * 14 * sin(PI * i / 22.0)))
		draw_polyline(path, WHITE, 3.0, true)
	draw_circle(p, 7.0, WHITE)
	if hint:
		var wide = 646.0
		var x = 0.5 * (side + 388 + right - 193)
		card("", Rect2(x - wide * 0.5, b + 11, wide, 63))
		text("Drag to orbit    ·    Pinch to zoom    ·    Two fingers to pan", Vector2(x, b + 42), 22)
