extends Node3D


const Forest = preload("res://forest.gd")
const Y = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
const IVORY = Color("#fbf6e6")
const TIN = Color("#adb9ba")
const FRAME = Color("#243136")
const NAVY = Color("#112b42")
const SAFETY = Color("#ffb12e")
const VERMILION = Color("#df4424")
const CERULEAN = Color("#28639c")
const OCEAN = Color("#06716e")
const SMOKE = Color("#304e59")
const LETTER = preload("res://hud/BarlowCondensed_700Bold.ttf")
var road
var p = preload("res://props.gd").new()

func box(x, y, z, sx, sy, sz, c, rot = Basis.IDENTITY):
	p._box(Vector3(x, y, z), Vector3(sx, sy, sz), c, rot)

func line(a, b, size, color):
	p._stick(a, b, size, size, color)

func sign_text(word: String, x, y, z, h, w, c = IVORY):
	if not p.letter_cache.has(word):
		var txt = TextMesh.new()
		txt.text = word
		txt.font_size = 40
		txt.font = LETTER
		txt.depth = 0.0
		txt.curve_step = 2.0
		p.letter_cache[word] = [txt.get_faces(), txt.get_aabb()]
	p._word(word, Vector3(x, y, z), h, w, c)

func at(s: float, x: float = 0.0, rot: float = 0.0):
	p.origin = road.point(s, x)
	p.axes = Basis(Y, - road.heading(s) + rot)

func on_pad(x, z, turn = 0.0):
	p.origin = Vector3(x, 0, z)
	p.axes = Basis(Y, turn)

func portal():
	at(13)
	var span = road.width(13.0) + 1.0
	for side in [-1.0, 1.0]:
		var r = side * span
		box(r, 0.45, 0, 0.65, 1.35, 1.17, FRAME)
		for e in [ - 0.33, 0.33]:
			box(r, 3.27, e, 0.21, 5.77, 0.21, TIN)
			box(r, 0.66, e, 0.29, 1.38, 0.27, NAVY)
		for i in 6:
			line(Vector3(r, 1.0 + i * 0.72, - 0.33), Vector3(r, 1.72 + i * 0.72, 0.33), 0.07, TIN)
		line(Vector3(r, 3.31, 0.1), Vector3(r - 1.46 * side, 4.9, 0.1), 0.15, FRAME)
		for i in 3:
			box(r, 0.35 + 0.23 * i, 0.59, 0.53, 0.13, 0.03, SAFETY)
	box(0, 5.49, 0, span * 2 + 0.42, 1.62, 1.06, NAVY)
	box(0, 6.34, 0, span * 2 + 0.55, 0.095, 1.12, TIN)
	box(0, 4.72, 0.537, span * 2 + 0.4, 0.065, 0.026, OCEAN)
	for side in [-1.0, 1.0]:
		for i in 4:
			for j in 6:
				box(side * (span + 0.025 - j * 0.36), 4.992 + i * 0.36, 0.546, 0.358, 0.358, 0.037, IVORY if (i + j) % 2 else FRAME)
		for i in 3:
			box(side * (span - 2.2 - i * 0.31), 5.5, 0.557, 0.22, 1.28, 0.03, [VERMILION, SAFETY, OCEAN][i], Basis(Z, - 0.27))
	sign_text("SYNCRO", -2.285, 5.68, 0.55, 0.84, 3.06)
	sign_text("EXPERIENCE", 1.66, 5.68, 0.55, 0.84, 4.26, SAFETY)
	sign_text("P R Ü F S T R E C K E", 0, 4.956, 0.55, 0.22, 4.22, TIN)
	box(0, 4.31, 0, 1.98, 0.79, 0.54, FRAME)
	for i in range(-1, 2):
		var a = Vector3(i * 0.607, 4.3, 0.285)
		box(a.x, 4.62, 0.36, 0.55, 0.05, 0.26, FRAME)
		for j in 12:
			var b = Vector3(cos(j * TAU / 12.0), sin(j * TAU / 12.0), 0.0)
			var c = Vector3(cos((j + 1) * TAU / 12.0), sin((j + 1) * TAU / 12.0), 0.0)
			p._tri(a, a + b * 0.24, a + c * 0.24, Color("#46ff9e"))
	p.axes = Basis(Y, PI)
	sign_text("SYNCRO EXPERIENCE", 0, 5.48, 0.55, 0.81, 7.0)

func base_pad(x, z, sx, sz):
	on_pad(x, z)
	box(0, - 0.22, 0, sx, 0.52, sz, Color("#868984"))
	for side in [-1.0, 1.0]: box(side * (sx * 0.5 - 0.14), 0.05, 0, 0.16, 0.04, sz, TIN)

func workshop():

	base_pad(-19, -32, 22, 67)
	on_pad(-21.8, -32, PI * 0.5)
	box(0, 3.22, 0, 58.0, 6.95, 12.5, Color("#a8a39a"))
	box(0, 0.59, 0, 58.2, 1.14, 12.63, Color("#686e70"))
	box(0, 6.69, 0, 58.57, 0.38, 13.0, FRAME)
	box(0, 6.96, 0, 58.7, 0.16, 13.11, TIN)
	box(0, 5.64, 0, 58.24, 1.58, 12.73, CERULEAN)
	box(0, 4.973, 0, 58.26, 0.13, 12.78, SAFETY)
	for i in 9:
		var x = (i - 4) * 6.37
		box(x, 2.32, 6.28, 5.51, 4.43, 0.23, FRAME)
		box(x, 2.22, 6.407, 5.16, 4.2, 0.075, TIN)
		for j in 8:
			box(x, 0.47 + j * 0.51, 6.45, 5.15, 0.047, 0.045, Color("#6e858c"))
		for j in 5:
			box(x + (0.98 * j - 1.96), 2.275, 6.458, 0.83, 0.39, 0.054, SMOKE)
		box(x - 2.94, 2.47, 6.39, 0.31, 4.72, 0.28, Color("#dbd9c9"))
		box(x, 4.68, 6.55, 5.74, 0.096, 1.38, FRAME)
		box(x, 4.61, 7.23, 5.76, 0.09, 0.055, TIN)
		box(x, 4.594, 6.62, 1.1, 0.084, 0.25, IVORY)
		for dx in [-2.82, 2.82]:
			box(x + dx, 0.53, 7.26, 0.15, 1.0, 0.15, SAFETY)
			box(x + dx, 0.78, 7.26, 0.157, 0.16, 0.157, FRAME)
		sign_text("0" + str(i + 1), x, 5.75, 6.4, 0.79, 2.2)
		box(x + 2.95, 0.053, 9.9, 0.09, 0.014, 6.0, IVORY)
		box(x, 7.39, -1.5, 3.8, 0.7, 1.9, Color("#819496"))
		box(x, 7.38, - 0.53, 3.65, 0.53, 0.065, SMOKE)
	p.axes = Basis.IDENTITY
	box(0, 4.1, 29.17, 11.0, 3.88, 0.22, NAVY)
	sign_text("SYNCRO EXPERIENCE", 0, 4.81, 29.31, 1.76, 9.55)
	sign_text("FAHRZEUGVERSUCH", 0, 3.02, 29.31, 0.64, 9.4, SAFETY)
	for z in [-23.0, -17.0]:
		box(-4.0, 10.0, z, 1.38, 20.0, 1.38, Color("#8b8179"))
		for i in 4:
			box(-4.0, 14.0 + i * 1.78, z, 1.48, 0.83, 1.48, VERMILION)
			box(-4.0, 14.88 + i * 1.78, z, 1.48, 0.91, 1.48, IVORY)
		box(-4.0, 20.84, z, 1.57, 0.31, 1.57, FRAME)

func control_tower():
	base_pad(18.6, -28, 20.3, 39.0)
	on_pad(17.55, -23)
	box(0, 4.71, 0, 6.2, 9.8, 6.6, Color("#cfccc1"))
	box(0, 2.45, 0, 6.33, 5.0, 6.73, Color("#717779"))
	box(1.0, 5.2, 3.43, 2.76, 10.5, 0.42, NAVY)
	sign_text("4×4", 1.0, 6.93, 3.66, 2.13, 2.36, SAFETY)
	for j in 4:
		box(-1.92, 1.82 + j * 2.02, 3.338, 1.28, 1.41, 0.18, SMOKE)
		box(-1.92, 1.12 + j * 2.02, 3.35, 1.42, 0.092, 0.26, IVORY)
	box(0, 9.15, 0, 10.65, 0.73, 10.48, FRAME)
	box(0, 9.65, 0, 10.84, 0.43, 10.67, IVORY)
	box(0, 11.38, 0, 9.2, 3.11, 9.2, SMOKE)
	box(0, 13.06, 0, 10.31, 0.25, 10.31, VERMILION)
	box(0, 13.43, 0, 10.43, 0.5, 10.43, NAVY)
	box(0, 13.72, 0, 10.57, 0.11, 10.57, TIN)
	for j in 4:
		p.axes = Basis(Y, j * PI * 0.5)
		if j == 2:
			box(0, 6.93, 3.37, 6.33, 3.43, 0.22, NAVY)
			sign_text("SYNCRO EXPERIENCE", 0, 7.26, 3.52, 1.18, 5.21)
			sign_text("PRÜFSTRECKE", 0, 6.04, 3.52, 0.52, 4.41, SAFETY)
		if j % 2:
			for n in 4:
				box(0, 1.58 + n * 1.97, 3.16, 5.2, 1.13, 0.13, SMOKE)
				box(0, 1.06 + n * 1.97, 3.23, 5.41, 0.09, 0.21, IVORY)
				for col in range(-1, 2):
					box(col * 1.28, 1.58 + n * 1.97, 3.23, 0.08, 1.16, 0.12, TIN)
		for k in 8:
			var x = -4.48 + k * 1.28
			box(x, 11.38, 4.67, 0.099, 3.02, 0.23, TIN)
			box(x, 10.4, 5.13, 0.04, 1.09, 0.04, FRAME)
		box(0, 12.23, 4.69, 9.23, 0.07, 0.19, FRAME)
		box(0, 10.93, 5.13, 10.32, 0.065, 0.065, TIN)
		box(0, 10.42, 5.13, 10.32, 0.055, 0.055, TIN)
		sign_text("PRÜFLEITUNG", 0, 9.64, 5.37, 0.33, 7.9, NAVY)
	box(0, 16.8, 0, 0.16, 6.23, 0.16, TIN)
	for i in 5: box(0, 17.34 + i * 0.53, 0, 2.11 - 0.28 * i, 0.052, 0.1, FRAME)
	box(0, 19.99, 0, 0.29, 0.38, 0.29, VERMILION)

func board(s: float, side: float, caption: String, wide = 1.6, h = 1.0, color = NAVY, ink = IVORY):
	at(s, side * (road.width(s) + wide * 0.5 + 0.71), - side * 0.14)
	box(0, 0.8, 0, 0.12, 2.78, 0.12, FRAME)
	box(0, 1.81, 0, wide, h, 0.1, ink)
	box(0, 1.81, 0.057, wide - 0.088, h - 0.088, 0.029, color)
	sign_text(caption, 0, 1.81, 0.08, h * 0.68, wide - 0.24, ink)


func station(s: float, n: int, caption: String):
	at(s, road.width(s) + 2.61, -0.14)
	for side in [-1, 1]:
		box(side * 1.36, 0.7, 0, 0.105, 2.72, 0.114, FRAME)
		box(side * 1.36, 0.83, 0.064, 0.11, 0.26, 0.014, IVORY)
	box(0, 1.92, 0, 3.84, 1.1, 0.12, TIN)
	box(0, 1.92, 0.064, 3.76, 1.035, 0.035, NAVY)
	box(-1.395, 1.92, 0.084, 0.97, 1.032, 0.039, SAFETY)
	box(0.485, 1.518, 0.084, 2.786, 0.132, 0.034, OCEAN)
	sign_text("%02d" % n, -1.395, 1.92, 0.108, 0.6, 0.77, FRAME)
	sign_text(caption, 0.485, 1.998, 0.107, 0.575, 2.58)

func direction_board(s: float, direction: float):
	p._arrow(s, int(direction))

func signs():

	p._warning(187.0, "!", "SAND AHEAD")
	for i in [100, 75, 50, 25]:
		board(300.0 - i, 1.0, str(i), 1.7, 1.32, IVORY, FRAME)
		box(0, 2.5, 0, 1.7, 0.14, 0.12, VERMILION)
	p._warning(295.0, "!", "SAND")
	p._warning(330.0, "!", "MUD")
	p._warning(365.0, "uneven", "DEEP RUTS")
	p._warning(394.0, "uneven", "RUTTED SLOPE")
	p._warning(426.0, "53%", "SLIPPERY CLIMB")
	p._emit(self)


	for setup in [[285, "1 · VC"], [335, "G · VC"], [370, "G · VC · REAR"],
			[399, "G · VC · REAR · FRONT"], [430, "G · VC · REAR · FRONT"]]:
		p._warning(setup[0], "!", setup[1], "", 1, 1.5)
	var boards = Node3D.new()
	boards.name = "Practice setup signs"
	add_child(boards)
	p._emit(boards)
	for item in boards.get_children(): item.add_to_group("practice_setup")
	station(313.0, 1, "SANDBANK")
	station(348.0, 2, "SCHLAMM")
	station(381.0, 3, "SPURRINNEN")
	station(410.0, 4, "STEILRAMPE")
	station(438.0, 5, "STEILHANG")
	station(488.0, 6, "LENKPROBE")
	direction_board(road.GATE_START - 6.0, -1.0)
	direction_board(road.GATE_START + road.GATE_STEP - 6.0, 1.0)
	p._warning(585.0, "!", "ASPHALT")
	board(688.0, 1.0, "ZIEL", 1.94, 0.93, OCEAN)



func aggregate():
	var rng = RandomNumberGenerator.new()
	rng.seed = 171919
	p.axes = Basis.IDENTITY
	p.origin = Vector3.ZERO
	for i in 680:
		var s = rng.randf_range(304.0, 603.0)
		var side = -1.0 if i % 2 == 0 else 1.0
		var x = side * (road.width(s) + rng.randf_range( - 0.19, 0.75))
		if i % 3 == 0:
			s = rng.randf_range(346.0, 378.0)
			x = rng.randf_range(-2.29, 2.29)
		var size = rng.randf_range(0.036, 0.149) if i % 3 else rng.randf_range(0.029, 0.088)
		var tint = Color("#775740") if road.mud(s, x) > 0.4 else Color("#bca888")
		if s < 343.0 or s >= 485.0: tint = Color("#eed19d")
		if s >= 445.0 and s < 475.0: tint = Color("#785444")
		tint = tint.darkened(rng.randf_range(0.11, 0.55))
		var center = road.point(s, x)
		var peak = center + Y * size * rng.randf_range(0.48, 1.05)
		var axis = Vector3.RIGHT.rotated(Y, rng.randf() * TAU) * size

		if s >= 377.0 and s < 441.0: continue
		var a = center + axis - Y * 0.53 * size
		var b = center + axis.rotated(Y, 2.16) - Y * 0.53 * size
		var c = center + axis.rotated(Y, 4.03) - Y * 0.53 * size
		p._tri(a, b, peak, tint)
		p._tri(b, c, peak, tint)
		p._tri(c, a, peak, tint)

func lamps():

	for s in range(29, int(road.LENGTH), 30):
		var side = 1.0 if posmod(s, 60) == 29 else -1.0
		at(s, side * (road.width(s) + 2.36))
		box(0, 3.66, 0, 0.139, 8.44, 0.139, TIN)
		box(0, 0.64, 0, 0.28, 2.15, 0.28, FRAME)
		line(Y * 7.69, Y * 8.16 - X * side * 1.91, 0.11, TIN)
		box( - side * 2.16, 8.18, 0, 1.1, 0.22, 0.57, FRAME)
		box( - side * 2.16, 8.062, 0, 1.06, 0.084, 0.42, IVORY)

func depot():
	base_pad(27.0, -146.0, 24.0, 67.0)
	on_pad(26.0, -149.0, - PI * 0.5)
	box(0, 2.41, 0, 37.0, 5.23, 17.96, Color("#87908e"))
	box(0, 4.87, 0, 37.32, 0.85, 18.36, NAVY)
	box(0, 5.37, 0, 37.6, 0.16, 18.56, IVORY)
	box(0, 2.52, 9.01, 35.74, 1.79, 0.13, SMOKE)
	for j in 25:
		box(-17.71 + j * 1.48, 2.52, 9.14, 0.11, 1.8, 0.13, TIN)
	box(0, 2.93, 9.12, 36, 0.08, 0.065, FRAME)
	box(0, 2.47, -9.02, 34.0, 1.87, 0.14, CERULEAN)
	sign_text("GELÄNDEPRÜFUNG", 0, 4.89, 9.21, 0.53, 6.9)
	for i in 4:
		box(14.0 - i * 9.0, 5.88, -1.22, 4.8, 1.27, 5.12, TIN)
		box(14.0 - i * 9.0, 5.97, 1.36, 4.19, 0.78, 0.026, FRAME)
	for j in 2:
		on_pad(22 + j * 5.0, -123.0)
		box(0, 1.42, 0, 3.6, 2.77, 9.38, [VERMILION, OCEAN][j])
		for side in [-1.0, 1.0]:
			box(0, 1.42, side * 4.75, 3.53, 2.64, 0.13, FRAME)
			for k in 4: box(-1.37 + 0.91 * k, 1.44, side * 4.85, 0.064, 2.52, 0.08, TIN)
			for k in 13: box(side * 1.82, 1.43, -4.33 + k * 0.73, 0.064, 2.67, 0.17, [VERMILION, OCEAN][j].darkened(0.15))

	on_pad(26.0, -149.0, PI * 0.5)
	sign_text("S Y N C R O    E X P E R I E N C E", 0, 2.47, 9.16, 1.17, 30.88)



func verge_spot(batch: Array, spot: Array, s: float):
	batch[clampi(floori(s / 100.0), 0, 6)].append(spot)

func rows() -> Array:
	return [[], [], [], [], [], [], []]

func firs():
	var f = Forest.new()
	add_child(f)
	f.rng.seed = 177013
	var far = [rows(), rows()]
	var near = rows()
	var tufts = rows()
	for side in [-1.0, 1.0]:
		for row in 5:
			for j in 150:
				var s = road.LENGTH * (j + f.pick(0.08, 0.92)) / 150.0

				var clear = 11.0
				if s < 70.0 or s > 690.0: clear = 34.0
				elif side > 0.0 and s > 105.0 and s < 185.0: clear = 43.0
				var dist = 13.0 + row * 6.8 + f.pick(-1.45, 2.7) + 2.1 * sin(0.051 * s + side)
				if dist < clear: continue
				var pt = road.point(s, side * dist)
				var scale_y = f.pick(0.62, 1.41) + row * 0.045
				var tint = f.pick(0.71, 1.0)
				var size3 = Vector3(f.pick(0.8, 1.26), scale_y, f.pick(0.8, 1.26))
				if row == 0 and j % 3 == 0:
					verge_spot(near, f.spot(pt.x, pt.y, pt.z, size3 * 0.88, Color(tint, tint, tint * 0.95)), s)
				elif j % 2 == 0 or row > 0:
					verge_spot(far[j % 2], f.spot(pt.x, pt.y, pt.z, size3, Color(tint, tint, tint * 0.94)), s)
		for j in 900:
			var s = f.pick(70.0, 688.0)
			var pt = road.point(s, side * (road.width(s) + f.pick(0.92, 5.98)))
			var size3 = Vector3.ONE * f.pick(0.36, 1.15)
			verge_spot(tufts, f.spot(pt.x, pt.y, pt.z, size3, Color(0.87, 0.9, 0.74)), s)
	var herb = f.herb(1)
	var trunk = f.trunk()
	var crown = f.crown(1.6)
	var backdrop = [f.far_tree(0), f.far_tree(1)]
	for j in near.size():
		f.place(herb, tufts[j], "Verge" + str(j), false)
		f.place(trunk, near[j], "SpruceTrunks" + str(j))
		f.place(crown, near[j], "Spruce" + str(j))
		for i in 2: f.place(backdrop[i], far[i][j], "Firs%d_%d" % [i, j], false)

func setup(track):
	road = track
	p.road = track
	var start = Node3D.new()
	start.name = "Startplatz"
	add_child(start)
	portal()
	control_tower()
	workshop()
	board(55.0, 1.0, "SCHNELLBAHN", 3.6, 0.83)
	p._emit(start)
	depot()
	p._emit(self)
	lamps()
	p._emit(self)
	signs()
	aggregate()
	p._emit(self)
	firs()
	p = null
