extends Control

const ART = {
    "hb": preload("res://hud/Lever.png"), "guide": preload("res://hud/Guide.png"),
    "key": preload("res://hud/Key.png"), "barrel": preload("res://hud/Barrel.png"),
    "dash": preload("res://hud/Dashboard.webp"), "diff": preload("res://hud/Differentials.png"),
    "steer": preload("res://hud/Steering.png"), "knob": preload("res://hud/Gearbox.png"),
    "pivot": preload("res://hud/Pivot.png"), "shaft": preload("res://hud/Stick.png"),
    "brake": preload("res://hud/Brake.png"), "gas": preload("res://hud/Accelerator.png")}
const DASH = Rect2(552, 575, 732, 223)
const DIFF = Rect2(80, 603, 244, 172)
const WHEEL = Vector2(213, 300)
const BRAKE = Rect2(1554, 549, 86, 86)
const GAS = Rect2(1677.72, 549, 62.56, 216.12)
const PAUSE = Rect2(1650, 9, 94, 66)
var cab_trim = preload("res://cab_trim.gd").new()
const N = Vector2(1550, 346)
const GRADE_POS = N + Vector2(184, 0)
var grade_filtered := 0.0
var grade_percent := 0
var grade_outline := PackedVector2Array()

const Gate = preload("res://gate.gd")
const GATES = Gate.SLOTS
const KNOB_RADIUS = 57.5
const NEUTRAL_TAP_RADIUS := 34.0
const GATE_OPACITY = 1.0
const WHITE = Color("#fffcf2")
const AMBER = Color("#ffca76")
const DARK = Color("#101718eb")
var werk = preload("res://werk_session.gd").new()
var garage
var simulator
var fleet
var parked_model: Node3D
var parked_spec: Dictionary
var book = preload("res://race_book.gd").new()
var split_points := {}
var best_van := ""
var arrival = preload("res://arrival.gd").new()
const SKIP_PARK := Rect2(1530,697,223,78)
const HIT_PX := 30
const REASON_PX := 21
var sim = preload("res://ride.gd").new()
var view_adjusted = false
var course = preload("res://route_map.gd").new()
var race_guide = preload("res://race_guide.gd").new()
var hot_reminded := false
var rejected_shift := 0.0
var cluster = preload("res://cluster.gd").new()
var m
var explorer
var font: Font
var bold: FontVariation
var unit = 1.0
var offset = Vector2.ZERO
var hands = {}
var steering = 0.0
var gas = 0.0
var brake = 0.0
var gear_drag = false
var lever = Vector2.ZERO
var target = "N"
var holding_wheel = false
var paused = false
var inspecting = false
var notice = ""
var notice_time = 0.0
var clock = 0.0
var zones = {}
var box = StyleBoxFlat.new()
var key_drive = false
const HUD_LINE = 21.0
const STATUS_AREA = Rect2(78, 0, 260, 76)
const DAMAGE_POS = Vector2(208, HUD_LINE)
const TIMER = Vector2(1530, HUD_LINE)
const PEDAL_TOP = 512.0
const PEDAL_BOTTOM = 810.0
var pedal_travel = [0.0, 0.0, 0.0]
var pedal_tap = [0.0, 0.0, 0.0]
var penalty_flights = []
var damage_flights := []
var seen_damage := []
var landed_damage := []
var damage_flash := 0.0
const LAND_AT := 1.38
const STAGGER := 1.00
var damage_views = 0
var report = preload("res://report.gd").new()
var menu_page = 0

const HB = Vector2(429, 739)
const HB_AREA = Rect2(332, 534, 205, 261)
const KEY = Vector2(1342, 695)
const KEY_AREA = Rect2(1286, 570, 126, 224)
const CLUTCH = Rect2(1426, 549, 86, 86)
var hb_motion = 1.0
var ignition_turn = 0.0
var gate = preload("res://gate.gd").new()
var pending = [-1.0, -1.0, -1.0]
var hiss
var menu_tap
var clicks = []
var pulse_gap = 0.0


signal gear_feedback(duration_ms: int)
const PICKUP_MS = 18
const LEFT_MS = 28
const SEATED_MS = 44
var brake_base = -1.0
var brake_age = 0.0
var brake_target = 0.035
var pressure_active = false
var bubble = StyleBoxFlat.new()
var preview = false
var home = true
var finish_fade := -1.0
const FADE_OUT := 0.65
const FADE_IN := 0.4
var training = false
var best = 0.0
var pb = false
var splits = {}
var split_note = ""
var split_age = 0.0
var start_at = 0.0

const POSTER = preload("res://poster.webp")
const DISPLAY = preload("res://hud/BarlowCondensed_700Bold_Italic.ttf")
const PRINT = preload("res://hud/BarlowCondensed_700Bold.ttf")
const PAPER = Color("#fff1cc")
const INK = Color("#102e2d")
const RED = Color("#de492f")
const GOLD = Color("#ffbd57")
const SAVE = "user://syncro.cfg"

func pulse(ms):
    gear_feedback.emit(ms)
    if OS.has_feature("android") and clicks.size() < 6: clicks.append(ms)

func events():
    lever = gate.lever
    target = gate.target
    for feedback in gate.events:
        match feedback:
            "grab": pulse(PICKUP_MS)
            "left": pulse(LEFT_MS)
            "seat":
                if permits(gate.target): pulse(SEATED_MS)
    gate.events.clear()

func press_brake(value):
    if value <= 0.0: return
    if brake_base < 0.0:
        brake_base = value
        return
    brake_base = minf(brake_base, value)
    if value - brake_base > 0.025: pressure_active = true
    if pressure_active:
        var rise = clampf((value - brake_base) / clampf(brake_base * 0.7, 0.08, maxf(0.08, 1.0 - brake_base)), 0.0, 1.0)
        brake_target = 0.035 + 0.965 * pow(rise, 1.35)

func flush_pulses(dt):
    pulse_gap -= dt
    if not clicks.is_empty() and pulse_gap <= 0.0:
        var ms = clicks.pop_front()
        Input.vibrate_handheld(ms)
        pulse_gap = 0.045 + ms * 0.001

func interactions(dt):
    flush_pulses(dt)
    if owns("brake"):
        brake_age += dt
        if not pressure_active: brake_target = 0.035 + 0.965 * smoothstep(0.18, 1.22, brake_age)
        brake = move_toward(brake, brake_target, dt * 6.0)
    for i in 3:
        if pending[i] < 0: continue
        pending[i] = maxf(0.0, pending[i] - dt)
        var key = ["front_lock", "coupled", "rear_lock"][i]
        var slip = absf(m.spin[0] - m.spin[1]) if i == 0 else absf(m.spin[2] - m.spin[3])
        if pending[i] == 0.0 and (i == 1 or slip < 4.0 or m.get(key)):
            m.set(key, not m.get(key))
            pending[i] = -1.0
            sim.click(0.72)
            say(["Front lock", "Front drive / VC", "Rear lock"][i] + (" on." if m.get(key) else " off."), 1.0)


    for i in 3:
        pedal_tap[i] = maxf(0.0, pedal_tap[i] - dt)
        var held = owns(["clutch", "brake", "gas"][i]) or pedal_tap[i] > 0.0
        var value = [float(m.clutch), brake, gas][i]
        var depth = (1.0 if i == 0 else 0.58 + 0.42 * value) if held or value > 0.0 else 0.0
        pedal_travel[i] = move_toward(pedal_travel[i], depth, dt * (10.0 if depth > 0.0 else 5.5))
    hb_motion = move_toward(hb_motion, 1.0 if m.handbrake else 0.0, dt * 5.0)
    var key_pos = {"ignition": 1.0, "cranking": 2.0, "running": 1.0, "stalled": 1.0}.get(m.state, 0.0)
    if m.key_held: key_pos = 2.0
    ignition_turn = move_toward(ignition_turn, key_pos, dt * 6.0)

func brake_angle() -> float:
    return -PI * 0.5 + deg_to_rad(18.0) * (1.0 - hb_motion)

func hardware():

    draw_circle(HB, 32, Color("#0e1114"), true, -1, true)
    draw_circle(HB, 26, Color("#33363a"), true, -1, true)


    var reach = 178.0
    var breadth = 56.0
    transform_ui(HB, brake_angle())
    var face = Rect2(-23.0, -0.5 * breadth, reach + 23.0, breadth)
    var shade = Rect2(face.position + Vector2(-3.0 - hb_motion * 5.0, 4.0 + hb_motion * 15.0), face.size)
    draw_texture_rect(ART["hb"], shade, false, Color(0, 0, 0, 0.42))
    draw_texture_rect(ART["hb"], face, false, Color.WHITE * (1.0 + hb_motion * 0.12))
    draw_line(Vector2(reach - 8, -8), Vector2(reach - 8, 7), Color(1, 1, 1, 0.28), 2.0, true)
    draw_line(Vector2(reach - 7, -5), Vector2(reach - 1, -5), Color(1, 1, 1, 0.54), 2.0, true)
    transform_ui()
    photo("barrel", Rect2(KEY - Vector2.ONE * 55, Vector2.ONE * 110))

    transform_ui(KEY, (-0.25 + ignition_turn * 0.25) * PI)
    draw_circle(Vector2.ZERO, 24.9, Color("#303033"), true, -1, true)
    for j in 48:
        var l = -24.0 + j
        var q = sqrt(24.0 * 24.0 - l * l)
        var value = 0.63 + 0.14 * cos(l * 0.19) + 0.12 * sin(l * 0.34) + 0.08 * cos(l * 0.61)
        draw_line(Vector2(-q, l), Vector2(q, l), Color(value, value, value * 0.95), 1.25)
    draw_rect(Rect2(-8, -16, 16, 32), Color("#101113"))
    draw_line(Vector2(-8, -16), Vector2(-8, 16), Color("#393936"), 2.0)
    photo("key", Rect2(-6, -42, 91, 84))
    transform_ui()

func pedal_rect(i):
    var r = [CLUTCH, BRAKE, GAS][i]
    var d = pedal_travel[i]
    var inset = 5.0 * d


    r.position += Vector2(inset, (52.0 if i == 2 else 46.0) * d)
    r.size -= Vector2(inset * 2.0, (52.0 if i == 2 else 21.0) * d)
    return r

func pedals():
    for i in 3:
        var d = pedal_travel[i]
        var r = pedal_rect(i)
        var center = r.get_center().x
        if d > 0.01:
            var a = Vector2(center, 554.0)
            var b = Vector2(center, r.position.y + 4.0)
            draw_line(a, b, Color("#070b0ed9"), 16.0, true)
            draw_line(a, b, Color("#585b60"), 9.0, true)
            draw_line(a + Vector2(-3, 0), b + Vector2(-3, 0), Color("#93979b"), 2.0, true)
            var skin = Rect2(r.position - Vector2(3, 3), r.size + Vector2(6, 6))
            draw_rect(skin, Color(AMBER, d * 0.98), false, 4.0, true)
        photo("gas" if i == 2 else "brake", r, Color.WHITE.lerp(Color("#d3b98e"), d * 0.82))
        if i != 0:
            var title = "%d%%" % roundi(100 * (gas if i == 2 else brake))
            label(title, Vector2(center, 529), 27, Color.WHITE, true)

func reset_reminders():
    race_guide.reset()
    hot_reminded = false
    rejected_shift = 0.0

func reminders(dt):
    rejected_shift = maxf(0., rejected_shift - dt)
    if not hot_reminded and m.state == "running" and m.temp >= m.WARNING_TEMP:
        hot_reminded = true
        cluster.hot_since = clock
    race_guide.step(self, dt)

func guide_prompt() -> String:
    if sim.circuit:
        if werk.briefing.active and werk.briefing.disqualified: return "You've been disqualified as a driver"
        return werk.prompt(self)
    return race_guide.message if sim.assist else ""

const PORTRAIT := Rect2(1636, 80, 122, 139)
func race_balloon(lines: PackedStringArray) -> Rect2:
    var w := 0.0
    for line in lines: w = maxf(w, bold.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x)
    w += 42.
    var h := 32. * lines.size() + 22.
    return Rect2(PORTRAIT.position.x - 23. - w, 148. - h * .5, w, h)

func guide():
    if paused or not (werk.guided if sim.circuit else sim.assist): return
    var prompt = guide_prompt()
    if sim.circuit: photo("guide", PORTRAIT)
    if prompt.is_empty() or (not penalty_flights.is_empty() and penalty_flights[0] < 1.38): return
    if not sim.circuit:
        var speech: PackedStringArray = prompt.split("\n")
        photo("guide", PORTRAIT)
        draw_balloon(race_balloon(speech), speech, 25)
        return
    var px := 26 if werk.briefing.active else 25
    var lines := lesson_lines(prompt, px)
    draw_balloon(lesson_box(lines, px), lines, px)

func lesson_lines(prompt: String, px: int) -> Array:
    var tour: bool = werk.briefing.active
    var lines = [""]

    for word in prompt.split(" "):
        var next = word if lines[-1] == "" else lines[-1] + " " + word
        if bold.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > (749.0 if tour else 685.0):
            lines.append(word)
        else: lines[-1] = next
    return lines

func lesson_box(lines: Array, px: int) -> Rect2:
    var w = 0.0
    for line in lines: w = maxf(w, bold.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 42.0)
    return Rect2(900.0 - w * 0.5, 130., w, 32.0 * lines.size() + 22.0)

func draw_balloon(r: Rect2, lines, px: int):
    var w := r.size.x
    bubble.bg_color = Color("#fff9e9")
    bubble.set_corner_radius_all(24)
    bubble.shadow_color = Color(0, 0, 0, 0.36)
    bubble.shadow_size = 6
    draw_style_box(bubble, r)
    var tip = r.get_center().y
    draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 5, tip - 9), Vector2(r.end.x + 21, tip - 7), Vector2(r.end.x - 5, tip + 9)]), bubble.bg_color)
    for j in lines.size(): label(lines[j], r.position + Vector2(w * 0.5, 26.0 + 32.0 * j), px, Color("#152023"), true, 0)

func _ready():
    set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    mouse_filter = MOUSE_FILTER_IGNORE
    texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    font = ThemeDB.fallback_font
    bold = FontVariation.new()
    bold.base_font = font
    bold.variation_embolden = 0.57
    box.set_corner_radius_all(19)
    box.set_border_width_all(1)
    box.border_color = Color(1, 1, 1, 0.22)
    for corner in 3:
        var centre := [Vector2(0, -39), Vector2(41, 32), Vector2(-41, 32)][corner] as Vector2
        for i in 11:
            var theta := deg_to_rad(210.0 + 120.0 * corner + i * 12.0)
            grade_outline.append(centre + Vector2.from_angle(theta) * 6.25)
    grade_outline.append(grade_outline[0])
    sim.init(get_parent())
    arrival.install(get_parent())
    m = sim.m
    hiss = sim.voice(preload("res://sound/vacuum.wav"))
    explorer = get_parent().explorer
    resized.connect(layout)
    layout()
    get_tree().quit_on_go_back = false
    var testing = "--test" in OS.get_cmdline_user_args()
    var temp = OS.get_environment("SYNCRO_GARAGE_TEST")
    if testing and temp == "": temp = "user://test-fleet/"
    fleet = preload("res://fleet.gd").new(temp if temp != "" else "user://bay03/")
    var data = ConfigFile.new()
    if data.load(SAVE) == OK:
        book.read_config(data,fleet.rows,int(sim.FINISH))
        werk.qualified = data.get_value("training", "werk17_completed", false)
        sim.muted = data.get_value("controls", "mute", false)
        sim.assist = data.get_value("controls", "assist", true)
    if fleet.active > 0:
        var coach = preload("res://coachwork.gd").new(fleet)
        var spec = fleet.rows[fleet.active]
        if coach.prepare(spec): install_van(spec, coach.build(spec))
        else:
            fleet.active = 0
            fleet.warning = "Model unavailable. Select a van to reload it."
    refresh_best()
    sim.damage.set_hard(book.hard)
    refresh_assist()
    pause_drive(true)
    if "--drive-frame" in OS.get_cmdline_user_args(): capture()

func refresh_best():
    var held = book.record(book.group(false,0.,sim.FINISH),int(sim.FINISH))
    best = held.get("time",0.)
    best_van = held.get("van","")

func race_group() -> String:
    return book.group(training,start_at,sim.finish_at)

func change_difficulty(hard: bool):
    if sim.complete and not sim.circuit: return
    if hard!=book.hard:
        book.hard = hard
        if not sim.circuit:
            sim.damage.set_hard(hard)
            sim.score_damage()
            for gate in splits:
                splits[gate] += split_points.get(gate,0) * (1 if hard else -1)
            split_age = 0.
            reset_damage_display()
        refresh_best()
        save_settings()
    menu_page = 0

func record_finish():
    var key := race_group()
    var name_at_finish: String = sim.profile.name
    for gate in splits: book.keep(key,gate,splits[gate],name_at_finish)
    pb = book.keep(key,int(sim.finish_at),sim.elapsed,name_at_finish)
    refresh_best()
    save_settings()

func training_label() -> String:
    if not training: return "Alpine Hill Climb"
    if sim.finish_at==course.VALLEY: return "Village Run"
    if start_at==0.: return "Full route"
    return course.stage_name(start_at)

func training_van(borrow: bool):
    var world = get_parent()
    if borrow:
        if parked_model != null or fleet.active < fleet.BUILT_INS: return
        parked_model = world.van
        parked_model.visible = false
        parked_spec = sim.profile.duplicate()
        var factory = preload("res://spec.gd").stock()
        var coach = preload("res://coachwork.gd").new(fleet)
        world.van = coach.build(factory)
        world.add_child(world.van)
        sim.bind_van(world.van)
        sim.configure(factory)
    elif parked_model != null:
        world.van.hide()
        world.van.queue_free()
        world.van = parked_model
        sim.bind_van(parked_model)
        sim.configure(parked_spec)
        parked_model = null
        parked_spec = {}
        refresh_best()

func install_van(spec, next):
    if not sim.configure(spec):
        next.free()
        return
    if parked_model != null:
        parked_model.queue_free()
        parked_model = null
        parked_spec = {}
    var level = get_parent()
    var old = level.van
    level.remove_child(old)
    old.queue_free()
    level.van = next
    level.add_child(next)
    sim.bind_van(next)
    next.visible = false
    sim.restart(0.0)
    reset_damage_display()
    refresh_best()

func open_simulator():
    if not home or garage != null or simulator != null: return
    pause_drive(true)
    hide()
    simulator = load("res://simulator.gd").new()
    get_parent().add_child(simulator)
    simulator.setup(self)

func close_simulator():
    if simulator == null: return
    simulator.stop()
    simulator.hide()
    simulator.queue_free()
    simulator = null
    show()
    pause_drive(true)
    queue_redraw()

func open_garage():
    if garage != null: return
    pause_drive(true)
    hide()
    get_parent().land.visible = false
    get_parent().van.visible = false
    garage = load("res://garage.gd").new()
    get_parent().add_child(garage)
    garage.setup(self)
    if not sim.muted: menu_tap.play()

func close_garage():
    if garage == null: return
    garage.hide()
    garage.queue_free()
    garage = null
    show()
    pause_drive(true)
    queue_redraw()

func save_settings():
    if preview or "--test" in OS.get_cmdline_user_args(): return
    var data = ConfigFile.new()
    data.load(SAVE)
    book.write_config(data)
    data.set_value("training", "werk17_completed", werk.qualified)
    data.set_value("controls", "mute", sim.muted)
    data.set_value("controls", "assist", sim.assist)
    if data.save(SAVE) != OK: push_warning("Could not save settings")

func refresh_assist():
    var tree = get_tree()
    tree.set_group("assist_signs", "visible", sim.assist)
    tree.set_group("practice_setup", "visible", false)
    if not tree.node_added.is_connected(on_sign_added):
        tree.node_added.connect(on_sign_added)

func on_sign_added(node):
    if node.is_in_group("assist_signs"): node.visible = sim.assist
    if node.is_in_group("practice_setup"): node.visible = false

func start_werk(guided: bool):
    get_parent().set_course(true, guided)
    training_van(guided)
    begin_drive(0.0, false)
    werk.start(self, guided)
    refresh_assist()
    if guided and not werk.briefing.active: werk.guide.update(self, 0.0)

func restart_current():
    if sim.circuit: start_werk(werk.guided and not werk.summary)
    else: start_run(start_at, training,sim.finish_at)

func start_run(station: float, practice: bool, end_at: float = -1.):
    if sim.circuit:
        if werk.briefing.active: werk.briefing.skip(self)
        training_van(false)
        get_parent().set_course(false)
    begin_drive(station if station >= 0.0 and station < sim.FINISH else 0.0, practice)
    if practice and start_at==0. and end_at==course.VALLEY: sim.finish_at = course.VALLEY

func begin_drive(station: float, practice: bool):
    arrival.clear(self)
    home = false
    view_adjusted = false
    start_at = station
    training = practice
    splits.clear()
    split_points.clear()
    split_age = 0.0
    pb = false
    notice_time = 0.0
    pending.fill(-1.0)
    hb_motion = 1.0
    ignition_turn = 0.0
    sim.restart(station)
    sim.damage.set_hard(book.hard and not sim.circuit)
    reset_gradient()
    reset_reminders()
    get_parent().land.focus(station)
    pause_drive(false)
    penalty_flights.clear()
    reset_damage_display()
    report.selected = -1

func capture():
    var vi = OS.get_cmdline_user_args()
    var which = vi[-1]
    if which != "home": start_run(float(which) if which.is_valid_float() else 0.0, false)
    if which == "practice":
        home = true
        pause_drive(true)
        menu_page = 2
    get_parent().land.focus(sim.progress, true)
    preview = true
    sim.muted = true

    if which == "ignition":
        down(4, KEY)
        for i in 20: _physics_process(1.0 / 60.0)
    if which in ["grid", "released", "gear"]:
        down(4, KEY)
        down(4, KEY)
        for i in 140: _physics_process(1.0 / 60.0)
        if which == "grid":
            down(6, BRAKE.get_center())
            for i in 53: _physics_process(1.0 / 60.0)
            down(4, HB)
            for i in 16: _physics_process(1.0 / 60.0)
        notice_time = 0.0
        down(0, N)
        drag(0, N + Vector2(-90, 0))
        drag(0, N + Vector2(-90, 100))
        if which != "grid":
            up(0, N + Vector2(-90, 100), false)
            down(2, Vector2(1706, 622))
            for i in 20: _physics_process(1.0 / 60.0)
            down(4, HB)
            for i in 15: _physics_process(1.0 / 60.0)
    set_physics_process(false)
    if which == "menu": pause_drive(true)
    if which == "clean" or OS.get_environment("CLEAN") == "1": visible = false
    if which.is_valid_float() and which != "0":
        m.state = "running"
        m.charged = true
        m.rpm = 900.0
        m.warm_km = minf(1.0, sim.progress * 0.001)
        m.temp = 80.0 * m.warm_km
        ignition_turn = 1.0
        if OS.get_environment("DRIVING") == "1":
            m.handbrake = false
            hb_motion = 0.0
            m.gear = "G" if sim.progress > 4000.0 else "1"
            m.rear_lock = sim.progress >= 4150.0 or absf(sim.progress - sim.road.SLIDE) < 25.0
            m.front_lock = (sim.progress >= 4330.0 and sim.progress < 4680.0) or sim.progress >= 4830.0
        if OS.get_environment("FAILURE_PREVIEW") == "ford" and absf(sim.progress - sim.road.FORD) < 5.0:
            m.rear_lock = false
            for i in 240:
                sim.terrain_step(1.0 / 60.0)
                if m.failure != "": break
            sim.track_condition(1.0 / 60.0, 0.0, 0.0)
            notice_time = 0.0
        reminders(0.)
        sim.camera_step(0.1, true)
    get_parent().test_frame()

func layout():
    unit = minf(size.x / 1800.0, size.y / 810.0)
    offset = (size - Vector2(1800, 810) * unit) * 0.5
    queue_redraw()

func _notification(what):
    if not is_node_ready() or finish_fade >= 0.0: return
    if simulator != null:
        if what == NOTIFICATION_WM_GO_BACK_REQUEST: simulator.back()
        return
    if garage != null:
        if what == NOTIFICATION_WM_GO_BACK_REQUEST: garage.go_back()
        return
    if arrival.active and what in [NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
        skip_parking()
        return
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
        if not home: pause_drive(true)
    elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
        if inspecting: end_inspect()
        elif menu_page == 3 and report.from_drive and not sim.complete: pause_drive(false)
        elif menu_page != 0: menu_page = 0
        elif home: get_tree().quit()
        elif sim.complete or (sim.circuit and werk.summary): menu_choice("home")
        else: pause_drive(not paused)

func _exit_tree():
    if is_instance_valid(sim.engine): sim.silence()

func fade_to_stages():
    clear_input()
    sim.silence()
    finish_fade = 0.0

func _physics_process(dt):
    if finish_fade >= 0.0:
        finish_fade += dt
        if finish_fade >= FADE_OUT and not home: menu_choice("home")
        if finish_fade >= FADE_OUT + FADE_IN: finish_fade = -1.0
        queue_redraw()
        return
    if paused or inspecting or sim.complete: return
    update_gradient(dt)
    if sim.circuit and werk.briefing.active:
        interactions(dt)
        sim.steering_held = holding_wheel
        sim.stand_step(dt, gas, brake, steering)
        if m.failure != "" or sim.damage.fatal >= 0:
            werk.briefing.disqualified = true
            pause_drive(true)
            menu_choice("report")
            return
        werk.briefing.tick(self, dt)
        if not werk.briefing.active: werk.guide.update(self, 0.0)
        return
    if key_drive:
        if not holding_wheel: steering = Input.get_axis("ui_left", "ui_right") if permits("wheel") else 0.0
        if not owns("gas"): gas = 1.0 if permits("gas") and Input.is_key_pressed(KEY_UP) else 0.0
        if not owns("brake"): brake = 1.0 if permits("brake") and Input.is_key_pressed(KEY_DOWN) else 0.0
    sim.steering_held = holding_wheel or (key_drive and steering != 0.0)
    interactions(dt)
    if sim.circuit:
        if werk.guided:

            for id in hands.keys():
                var action = hands[id].k
                if action != "key" and not permits(action): up(id, hands[id].prev, true)
            if werk.guide.waiting_for_shift(self) or werk.guide.waiting_for_lock(self):
                werk.guide.update(self, dt)
                return
        var low_rev = minf(m.rpm, m.gear_rpm(m.speed, m.gear)) < m.idle * 1.15
        var inputs = werk.pedals(self, gas, brake, dt)
        var auto_stop = werk.guided and not m.handbrake and not m.clutch and m.gear != "N" and low_rev and inputs.y > 0.04 and inputs.x < 0.05
        if auto_stop: m.clutch = true
        var previous_temp = m.temp
        sim.step(dt, inputs.x, inputs.y, steering)
        if werk.guided and werk.guide.heat_alert < 0.0 and m.temp > previous_temp:


            var headroom = maxf(0.0, m.WARNING_TEMP - previous_temp)
            m.temp = previous_temp + (m.temp - previous_temp) * headroom * 0.0125
        if auto_stop: m.clutch = false
        werk.tick(self, dt)
        return
    var before = sim.progress
    sim.step(dt, gas, brake, steering)
    reminders(dt)
    for gate in course.SPLITS:
        if gate>=sim.finish_at: break
        if gate > start_at and before < gate and sim.progress >= gate and not splits.has(gate):
            var fraction = inverse_lerp(before,sim.progress,gate)
            splits[gate] = sim.elapsed - dt * (1.0-fraction)
            split_points[gate] = sim.incurred_points()
            split_note = "%d M    /    %s" % [gate,formatted(splits[gate])]
            var prior = book.record(race_group(),gate)
            if not prior.is_empty(): split_note += "    •    BEST  "+formatted(prior.time)+"  /  "+prior.van
            split_age = 2.8
    if sim.complete: finish_run()

func finish_run():
    report.selected = -1
    report.from_drive = false
    clear_input()
    record_finish()
    if sim.finish_at==sim.FINISH:
        arrival.start(self)
        if arrival.active: return
    pause_drive(true)

func skip_parking():
    if arrival.active:
        arrival.skip(self)
        pause_drive(true)

func _process(dt):
    if inspecting or garage != null or simulator != null: return
    if arrival.active:
        if arrival.tick(self,dt): pause_drive(true)
        queue_redraw()
        return
    if not paused:
        split_age = maxf(0.0, split_age - dt)
        clock += dt
        if not preview:
            advance_penalties(dt)
            advance_damage(dt)
        notice_time = maxf(0, notice_time - dt)
        sim.camera_step(dt)
    queue_redraw()

func say(s, t = 1.7):
    notice = s
    notice_time = t

func clear_input():
    if werk.briefing.active: werk.briefing.clear(self)
    release_key()
    hands.clear()
    pedal_travel.fill(0.0)
    pedal_tap.fill(0.0)
    m.clutch = false
    clicks.clear()
    pulse_gap = 0.0
    hiss.stop()
    holding_wheel = false
    gear_drag = false
    gas = 0.0
    brake = 0.0
    steering = 0.0
    key_drive = false

func pause_drive(value):
    clear_input()
    menu_page = 0
    paused = value or sim.complete

    get_parent().land.visible = not home
    get_parent().van.visible = not home and not sim.rig.cab
    zones.clear()
    if paused: sim.silence()

func inspect():
    sim.van.show()
    inspecting = true
    visible = false
    explorer.visible = true
    explorer.process_mode = Node.PROCESS_MODE_INHERIT
    explorer.clean = false
    explorer.goto_view(0)
    explorer.centre = sim.van.position + Vector3.UP * 1.15
    explorer.pose()
    explorer.queue_redraw()
func end_inspect():
    explorer.process_mode = Node.PROCESS_MODE_DISABLED
    explorer.visible = false
    explorer.fingers.clear()
    explorer.presses.clear()
    inspecting = false
    visible = true
    sim.camera_step(1.0, true)
    pause_drive(false)

func menu_choice(action):
    match action:
        "simulator": open_simulator()
        "garage": open_garage()
        "resume":
            if sim.circuit and werk.briefing.active and werk.briefing.disqualified: start_werk(true)
            else: pause_drive(false)
        "tutorial": start_werk(true)
        "again": start_werk(false)
        "resume_werk":
            werk.summary = false
            pause_drive(false)
        "home":
            arrival.clear(self)
            if sim.circuit:
                if werk.briefing.active: werk.briefing.skip(self)
                werk.summary = false
                training_van(false)
                get_parent().set_course(false)
                sim.restart()
            home = true
            pause_drive(true)
        "start": start_run(0.0, false)
        "restart": restart_current()
        "practice":
            if home: menu_page = 2
        "full": start_run(0., true)
        "village": start_run(0., true,course.VALLEY)
        "difficulty": menu_page = 5
        "easy": change_difficulty(false)
        "hard": change_difficulty(true)
        "valley": start_run(course.VALLEY, true)
        "switchbacks": start_run(course.CLIMB, true)
        "forest": start_run(course.FOREST, true)
        "mud": start_run(course.MUD, true)
        "rock": start_run(course.ROCK, true)
        "axle": start_run(course.AXLE, true)
        "report":
            menu_page = 3
            report.selected = -1
            report.from_drive = false
        "splits": menu_page = 4
        "recover":
            if sim.circuit:
                if werk.briefing.active:
                    start_werk(true)
                    return
                werk.recover(self)
                reset_damage_display()
                reset_gradient()
                pause_drive(false)
                return
            if sim.complete: return
            pending.fill(-1.0)
            sim.recovery()
            reset_damage_display()
            reset_gradient()
            reset_reminders()
            get_parent().land.focus(sim.progress)
            pause_drive(false)
            penalty_flights.append(0.0 if penalty_flights.is_empty() else minf(0.0, penalty_flights.back() - 0.52))
            hb_motion = 1.0
            ignition_turn = 0.0
            split_age = 0.0
        "assist":
            sim.assist = not sim.assist
            if not sim.assist: race_guide.step(self, 0.)
            refresh_assist()
            save_settings()
        "quality": explorer.select_mode(explorer.quality + 1)
        "audio":
            sim.muted = not sim.muted
            save_settings()
        "camera":
            if paused and not home: switch_camera()
        "back": menu_page = 0
        _:
            if action.begins_with("part"): report.selected = int(action.trim_prefix("part"))
    zones.clear()

func _input(e):
    if arrival.active:
        if e is InputEventKey and e.pressed and e.keycode in [KEY_SPACE,KEY_ENTER,KEY_ESCAPE]: skip_parking()
        elif (e is InputEventScreenTouch or e is InputEventMouseButton) and e.pressed and SKIP_PARK.has_point((e.position-offset)/unit): skip_parking()
        return
    if garage != null or simulator != null or finish_fade >= 0.0: return
    if inspecting:
        if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE: end_inspect()
        return
    if e is InputEventMouseButton and e.pressed and not paused and not sim.rig.cab and permits("pinch"):
        if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
            view_adjusted = true
            if not sim.circuit: sim.rig.manual()
            if sim.circuit and werk.guided and not werk.briefing.active: werk.guide.view_input(true, 20.0)
            sim.zoom_factor = clampf(sim.zoom_factor * (0.91 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.55, 1.7)
    if e is InputEventScreenTouch:
        var point = (e.position - offset) / unit
        if e.pressed: down(e.index, point)
        else: up(e.index, point, e.canceled)
    elif e is InputEventScreenDrag:
        drag(e.index, (e.position - offset) / unit)
        if hands.has(e.index) and hands[e.index].k == "brake": press_brake(e.pressure)
    elif e is InputEventKey and not e.pressed and e.keycode == KEY_ENTER:
        if not owns("key"): release_key()
    elif e is InputEventKey and e.pressed and not e.echo:
        if e.keycode == KEY_ESCAPE: _notification(NOTIFICATION_WM_GO_BACK_REQUEST)
        elif e.keycode == KEY_ENTER and home: start_run(0.0, false)
        elif sim.circuit and werk.briefing.active and not paused:
            match e.keycode:
                KEY_LEFT: werk.briefing.prev(self)
                KEY_RIGHT, KEY_ENTER: werk.briefing.next(self)
                KEY_SPACE: werk.briefing.skip(self)
        elif not paused:
            match e.keycode:
                KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT: key_drive = true
                KEY_SPACE: toggle_handbrake()
                KEY_ENTER: ignite()
                KEY_1, KEY_2, KEY_3, KEY_4, KEY_N: engage(OS.get_keycode_string(e.keycode))
                KEY_F: toggle_diff(0)
                KEY_C: toggle_diff(1)
                KEY_B: toggle_diff(2)
                KEY_V: switch_camera()

func permits(action: String) -> bool:
    if not sim.circuit or not werk.guided: return true
    if werk.briefing.active:
        if werk.briefing.panel_overview() and action in ["front", "vc", "rear"]: return false
        return not werk.briefing.disqualified
    return werk.guide.permits(self, action)

func owns(k):
    for h in hands.values():
        if h.k == k: return true
    return false

func release_key():
    if m.key_held:
        m.key_up()
        sim.engine.stop_crank()

func ignite():
    if not permits("key") or (absf(m.speed) > 0.14 and not m.on_stand) or m.state == "cranking": return
    view_adjusted = true
    for id in hands.keys():
        if hands[id].k == "gear": hands.erase(id)
    gear_drag = false
    lever = Vector2.ZERO
    target = "N"
    m.shift("N")
    if m.state == "ignition" or m.failure != "":
        if m.key_down():
            notice_time = 0.0
        return
    if m.state == "running":
        m.state = "off"
        m.charged = false
        m.rpm = 0.0
        m.phase_time = 0.0
        if not sim.muted: sim.engine.turn_key(false)
        return
    if m.start(sim.circuit and werk.guided and not werk.briefing.active):
        if not sim.muted: sim.engine.turn_key(m.state == "ignition")
        notice_time = 0.0

func engage(g):
    if not permits(g): return
    if g == m.gear: return
    if m.shift(g):
        rejected_shift = 0.
        if not sim.muted: sim.engine.shift(g == "N")
        if g not in ["N", "G", "R"]: pulse(SEATED_MS)
        notice_time = 0.0
    else:
        if sim.circuit: say(m.shift_error)
        else: rejected_shift = 0.54

func toggle_handbrake():
    if not permits("hb"): return
    m.handbrake = not m.handbrake
    sim.click(0.76)
    say("Handbrake set." if m.handbrake else "Handbrake released.", 1.0)

func toggle_diff(i):
    if not permits(["front", "vc", "rear"][i]): return
    sim.click(1.06)
    if not sim.muted:
        hiss.pitch_scale = [1.07, 0.92, 1.16][i]
        hiss.volume_db = -12.0
        hiss.play()
    if pending[i] >= 0:
        pending[i] = -1.0
        say("Selection cancelled.", 1.0)
    else:
        pending[i] = 0.52
        say(["Switching front lock…", "Switching front drive…", "Switching rear lock…"][i], 1.2)



func switch_camera():
    if sim.circuit or sim.complete: return
    # Release any camera gestures without interrupting steering or pedals.
    for id in hands.keys():
        if hands[id].k == "orbit": hands.erase(id)
    view_adjusted = true
    sim.rig.select(sim, not sim.rig.cab)
    sim.click(0.92 if sim.rig.cab else 0.78)
    queue_redraw()

func near_van(p: Vector2) -> bool:
    if sim.rig.cab: return false
    if sim.circuit and (p.y > 566.0 or p.y < 87.0 or p.x < 537.0 or p.x > 1344.0): return false
    if not sim.circuit and (DASH.has_point(p) or (p.y < 105.0 and p.x > 525 and p.x < 1220)): return false
    var box: AABB = sim.body.get_aabb() if sim.body is MeshInstance3D else sim.body.get_meta("envelope", AABB(Vector3(-1, 0, -2), Vector3(2, 2.5, 4)))
    box.position.y -= 0.24
    box.size.y += 0.24
    var bounds = Rect2()
    for i in 8:
        var corner = sim.body.to_global(box.get_endpoint(i))
        if sim.cam.is_position_behind(corner): continue
        var pt = (sim.cam.unproject_position(corner) - offset) / unit
        if bounds == Rect2(): bounds = Rect2(pt, Vector2.ZERO)
        else: bounds = bounds.expand(pt)
    return bounds.has_area() and bounds.grow(41.0).has_point(p)

func down(id, p):
    if arrival.active:
        if SKIP_PARK.has_point(p): skip_parking()
        return
    if finish_fade >= 0.0: return
    if paused:
        for action in zones:
            if zones[action].has_point(p):
                menu_choice(action)
                return
        return
    var k = ""
    if PAUSE.grow(12).has_point(p):
        pause_drive(true)
        return
    if sim.circuit and not werk.briefing.active and werk.BUTTON.grow(6).has_point(p):
        if werk.guided: werk.show_leave_menu(self)
        else:
            werk.recover(self)
            reset_damage_display()
        return
    if STATUS_AREA.has_point(p):
        pause_drive(true)
        menu_choice("report")
        report.from_drive = true
        damage_views += 1
        return
    if sim.circuit and werk.briefing.active:
        var b = werk.briefing
        if b.panel_overview() and DIFF.grow(13).has_point(p): return
        if b.SKIP.has_point(p) or b.NEXT.has_point(p) or b.BACK.has_point(p):
            clear_input()
            if b.SKIP.has_point(p): b.skip(self)
            elif b.NEXT.has_point(p): b.next(self)
            else: b.prev(self)
            if not b.active: werk.guide.update(self, 0.0)
            return
        b.touched()
    if p.distance_to(GRADE_POS) < 68.0:
        if permits("neck"):
            if not sim.circuit and not sim.rig.cab and sim.neck: sim.rig.select(sim, false)
            else: sim.set_neck(not sim.neck)
            view_adjusted = true
            sim.click(0.9 if sim.neck else 0.75)
        return
    # Always let the driver grab the knob in neutral, including the
    # left-then-up/down motion for reverse and G. In gear N is a tap target.
    var slot := Gate.tap_slot(p - N, m.gear)
    if m.gear != "N" and p.distance_to(N) <= NEUTRAL_TAP_RADIUS: slot = "N"
    var key_cue = sim.circuit and werk.guided and not werk.briefing.active and permits("key")
    if KEY_AREA.has_point(p) or (key_cue and werk.guide.key_target(self, p)):
        if not permits("key") or owns("key") or m.key_held or (absf(m.speed) > 0.14 and not m.on_stand): return
        hands[id] = {"k": "key", "p": p, "prev": p, "peak": 0.0}
        ignite()
        return
    elif p.x >= 1416 and p.x < 1800 and p.y >= PEDAL_TOP and p.y <= PEDAL_BOTTOM:
        k = "gas" if p.x >= 1641 else ("brake" if p.x >= 1528 else "clutch")
    elif slot != "" or p.distance_to(N + GATES[m.gear]) <= 115.0:
        k = "gear"
    elif p.distance_to(WHEEL) <= 218.0:
        k = "wheel"
    elif HB_AREA.has_point(p):
        toggle_handbrake()
        return
    elif DIFF.grow(13).has_point(p):
        toggle_diff(clampi(int((p.x - DIFF.position.x) / 81.33), 0, 2))
        return
    elif sim.rig.cab: return
    else: k = "orbit"
    if not permits(k): return
    if k != "orbit" and owns(k): return
    if k == "gear" and slot != "" and not permits(slot): return
    var h = {"k": k, "p": p, "prev": p, "from": GATES[m.gear], "peak": 0.0, "arc": 0.0, "rotary": false, "left_slot": false}
    hands[id] = h
    if k == "orbit":
        h.armed = near_van(p) or (sim.circuit and werk.briefing.active and p.x > 450.0 and p.x < 1435.0 and p.y < 570.0)


        for j in hands:
            if j != id and hands[j].k == "orbit":
                h.armed = false
                hands[j].armed = false
    if k == "gear":


        h.slot = slot
        if slot == "":
            gear_drag = true
            gate.begin(m.gear, p - N, m.speed, m.rpm, m.acceleration, gas, brake, m)
            events()
    if k in ["clutch", "brake", "gas"]: pedal_tap[["clutch", "brake", "gas"].find(k)] = 0.105
    if k == "clutch":
        m.clutch = true
    if k == "brake":
        brake_age = 0.0
        brake = 0.035
        brake_base = -1.0
        pressure_active = false
        brake_target = 0.035
    if k == "wheel":
        holding_wheel = true
        h.rotary = p.distance_to(WHEEL) > 111.0 and absf(p.y - WHEEL.y) > 51.0
        h.edge = p.distance_to(WHEEL) > 111.0 and not h.rotary
        h.arc = sim.rack
        steering = h.arc
    drag(id, p)

func drag(id, p):
    if not hands.has(id): return
    var h = hands[id]
    var delta = p - h.p
    h.peak = maxf(h.peak, delta.length())
    match h.k:
        "orbit":
            var pinch = false
            for j in hands:
                if j != id and hands[j].k == "orbit":
                    var anchor = hands[j].prev
                    var before = anchor.distance_to(h.prev)
                    var after = anchor.distance_to(p)
                    if minf(before, after) > 30.0 and permits("pinch"):
                        if absf(after - before) > 0.1:
                            view_adjusted = true
                            if not sim.circuit: sim.rig.manual()
                            if sim.circuit and werk.guided and not werk.briefing.active: werk.guide.view_input(true, absf(after - before))
                        sim.zoom_factor = clampf(sim.zoom_factor * before / after, 0.55, 1.7)
                    h.peak = 1000.0
                    hands[j].peak = 1000.0
                    pinch = true
                    break
            if not pinch and h.armed and h.peak > 14.0 and permits("view"):
                view_adjusted = true
                if not sim.circuit: sim.rig.manual()
                if sim.circuit and werk.guided and not werk.briefing.active: werk.guide.view_input(false, (p - h.prev).length())
                sim.orbit_yaw = wrapf(sim.orbit_yaw + (p.x - h.prev.x) * 0.0065, -PI, PI)
                sim.orbit_pitch = clampf(sim.orbit_pitch - (p.y - h.prev.y) * 0.003, sim.LOW_PITCH, 1.0)
        "gas":
            var v = clampf((GAS.end.y - p.y) / GAS.size.y, 0.0, 1.0)
            gas = 1.0 if v >= 0.98 else (0.0 if v <= 0.04 else v)
        "gear":
            if h.slot == "":
                gate.move(p - N)
                events()
        "wheel":
            var prev = h.prev - WHEEL
            var here = p - WHEEL

            if h.edge and h.peak > 7.0:
                h.rotary = absf(delta.y) > 0.8 * absf(delta.x)
                h.edge = false
            var change = (p.x - h.prev.x) / 180.0
            if h.rotary and minf(prev.length(), here.length()) > 66.0:
                change = prev.angle_to(here) / sim.RIM_SCALE
            h.arc = sim.wheel_drag(h.arc, change)
            steering = h.arc
    h.prev = p

func up(id, p, cancelled):
    if not hands.has(id): return
    var h = hands[id]
    if not cancelled: drag(id, p)
    hands.erase(id)
    match h.k:
        "orbit":
            if not cancelled and h.armed and h.peak <= 14.0:
                view_adjusted = true
                if not sim.circuit:
                    sim.rig.select(sim, false)
                    return
                if absf(sim.orbit_yaw) + absf(sim.orbit_pitch) + absf(sim.zoom_factor - 1.0) < 0.001: sim.near_view = not sim.near_view
                sim.look = Vector2.ZERO
                sim.set_neck(false)
                sim.orbit_yaw = 0.0
                sim.orbit_pitch = 0.0
                sim.zoom_factor = 1.0
        "key": release_key()
        "gas": gas = 0.0
        "brake": brake = 0.0
        "clutch": m.clutch = false
        "wheel":
            holding_wheel = false
            steering = 0.0
        "gear":
            gear_drag = false
            if cancelled: return
            if h.slot != "":
                if h.peak <= 18.0 and h.slot in ["N", "1", "2", "3", "4"]:
                    engage(h.slot)
            else:
                var g = gate.finish(p - N)
                events()
                engage(g)

func transform_ui(at = Vector2.ZERO, rad = 0.0):
    draw_set_transform(offset + at * unit, rad, Vector2.ONE * unit)

func label(s: String, p: Vector2, px: int, color = WHITE, heavy = false, outline = 5):
    var f = bold if heavy else font
    var origin = p + Vector2(-f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, (f.get_ascent(px) - f.get_descent(px)) * 0.5)

    if outline > 0:
        draw_string_outline(f, origin, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6 if outline == 5 else outline, Color(Color("#05090d"), .97 * color.a))
    draw_string(f, origin, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func panel(r: Rect2, tint = DARK):
    box.bg_color = tint
    draw_style_box(box, r)

func photo(k, r, tint = Color.WHITE):
    draw_texture_rect(ART[k], Rect2(r.position + Vector2(0, 5), r.size), false, Color(0.0, 0.0, 0.0, 0.4 * tint.a))
    draw_texture_rect(ART[k], r, false, tint)

func knob():
    var d = lever if gear_drag else GATES[m.gear]
    var p = N + d
    if d.length() > 39:
        transform_ui(N, d.angle())
        photo("shaft", Rect2(0, -9, d.length(), 18))
        transform_ui()
        photo("pivot", Rect2(N - Vector2.ONE * 19, Vector2.ONE * 38))
    photo("knob", Rect2(p - Vector2.ONE * KNOB_RADIUS, Vector2.ONE * KNOB_RADIUS * 2.0))

    draw_circle(p, 38.0, Color("#191a1b"), true, -1, true)
    draw_circle(p, 35.0, Color("#101113"), true, -1, true)
    gate_diagram()
    if rejected_shift > 0.0 and not sim.circuit:
        var glow := smoothstep(0.0, 0.34, rejected_shift)
        draw_arc(p, KNOB_RADIUS + 3., 0., TAU, 64, Color(AMBER, glow), 5., true)

func gate_diagram():
    for x in [-Gate.X, 0.0, Gate.X]:
        for side in [-1, 1]:
            wire(N + Vector2(x, 0.0 if x else 27.0 * side), N + Vector2(x, (Gate.Y - 26.0) * side))
    for side in [-1, 1]: wire(N + Vector2(27 * side, 0), N + Vector2(Gate.X * side, 0))
    var selected = target if gear_drag else m.gear
    for g in GATES:
        var dest = N + GATES[g]
        if g == selected:
            draw_arc(dest, 26.0, 0, TAU, 56, Color("#111216c8"), 8.0, true)
            draw_arc(dest, 26.0, 0, TAU, 56, AMBER if gear_drag else Color.WHITE, 4.0, true)
        label(g, dest, 27, Color.WHITE, true)

func wire(a, b):
    draw_line(a, b, Color("#05090de6"), 6.0, true)
    draw_line(a, b, Color(Color.WHITE, GATE_OPACITY), 2.5, true)

func differential():
    photo("diff", DIFF)
    for i in 3:
        var on = [m.front_lock, m.coupled, m.rear_lock][i]
        var led = DIFF.position + DIFF.size * Vector2([0.382, 0.531, 0.62][i], 0.172)
        draw_circle(led, 5.6, Color("#16332a"), true, -1, true)
        if pending[i] >= 0.0: on = fmod(clock, 0.28) < 0.14
        if on and not m.blackout:
            draw_circle(led, 10.0, Color(0.1, 1, 0.51, 0.24), true, -1, true)
            draw_circle(led, 5.3, Color("#86ffb0"), true, -1, true)
            draw_circle(led, 3.2, Color("#daffe9"), true, -1, true)

func reset_gradient():
    grade_filtered = sim.grade * 100.0
    grade_percent = roundi(grade_filtered)

func update_gradient(dt: float):


    grade_filtered = lerpf(grade_filtered, sim.grade * 100.0, 1.0 - exp(-dt * 6.0))
    if absf(grade_filtered - grade_percent) >= 0.64:
        grade_percent = roundi(grade_filtered)

func gradient_sign():

    transform_ui(GRADE_POS)
    draw_polyline(grade_outline, Color("#10192295"), 16.0, true)
    draw_colored_polygon(grade_outline.slice(0, -1), Color.WHITE)
    draw_polyline(grade_outline, Color.WHITE, 13.0, true)
    draw_polyline(grade_outline, Color("#0065aa") if sim.neck else Color("#c31120"), 9.5, true)
    var direction := signi(grade_percent)
    var grade_text := "%d%%" % absi(grade_percent)
    var ink := Color("#090c0d")
    if direction == 0:
        draw_rect(Rect2(-33, 24, 66, 7), ink)
        type_at(PRINT, grade_text, 0, 6, 30, ink)
    else:
        var rise := lerpf(13.0, 19.0, smoothstep(0.0, 55.0, absf(grade_filtered)))
        var right := Vector2(direction * (35.0 - 0.6 * rise), 31.0 - rise)
        var left := Vector2(-direction * 35.0, 31.0)
        var wedge := PackedVector2Array([left, right, Vector2(35.0 * direction, 31.0)])
        draw_colored_polygon(wedge, ink)
        draw_line(left, right, ink, 1.0, true)
        transform_ui(GRADE_POS + Vector2(-direction * 2.0, 6.0), -direction * atan(rise / absf(right.x - left.x)))
        type_at(PRINT, grade_text, 0, 0, 25 if absi(grade_percent) >= 10 else 29, ink)
    transform_ui()

func controller():
    if sim.rig.cab: cab_trim.draw(self)
    var touring = sim.circuit and werk.briefing.active and not paused
    if touring: werk.briefing.before_hud(self)
    # Keep the wheel marker with the player's hand as speed changes.
    transform_ui(WHEEL, sim.wheel_curve * 3.67 if touring else sim.wheel_arc(sim.rack) * sim.RIM_SCALE)
    photo("steer", Rect2(-201, -208.5, 402, 417))
    if holding_wheel:
        draw_arc(Vector2.ZERO, 209.0, 0, TAU, 96, Color(AMBER, 0.73), 4, true)
    draw_circle(Vector2(0, -191), 11.0, Color("#181b1e"), true, -1, true)
    draw_circle(Vector2(0, -191), 8.0, AMBER if holding_wheel else WHITE, true, -1, true)
    transform_ui()
    photo("dash", DASH)
    cluster.display(self, DASH, m, clock, brake)
    differential()
    hardware()
    pedals()
    knob()
    panel(PAUSE)
    for side in [-1, 1]: draw_rect(Rect2(PAUSE.get_center() + Vector2(side * 12 - 4, -20), Vector2(8, 40)), WHITE)
    gradient_sign()
    label(damage_text(), DAMAGE_POS, 24, GOLD if damage_flash > 0.0 and not paused else WHITE, true, 5)
    if sim.circuit:
        werk.draw(self)
    elif not sim.complete:
        label(timer_text(), TIMER, 24, WHITE, true, 5)
        hud_stage()
    guide()
    if touring:
        werk.briefing.draw(self)
        werk.briefing.after_hud(self)
    if not paused:
        draw_penalties()
        draw_damage()

# The mechanical model and report update immediately. Only the on-screen
# readout waits for a hit to land, just as the timer waits for recovery.
func reset_damage_display():
    damage_flights.clear()
    seen_damage = sim.damage.values.duplicate()
    landed_damage = seen_damage.duplicate()
    damage_flash = 0.0

func advance_damage(dt: float):
    var values: Array = sim.damage.values
    if seen_damage.size()!=values.size():
        reset_damage_display()
        return
    for i in values.size():
        if values[i]<seen_damage[i]:
            reset_damage_display()
            return
    damage_flash = maxf(0.,damage_flash-dt)
    for i in range(damage_flights.size()-1,-1,-1):
        var item = damage_flights[i]
        item.age += dt
        if item.age >= LAND_AT:
            landed_damage[item.part] = maxf(landed_damage[item.part],item.amount)
            damage_flights.remove_at(i)
            damage_flash = .34
    # Report the first trace of wear, then whole percentage changes. Merge
    # rapid hits before take-off and stagger separate parts from one impact.
    for i in values.size():
        var old: float = seen_damage[i]
        var amount: float = values[i]
        if amount<=old: continue
        if old>0. and floori(amount)==floori(old):
            # Sub-percent increments of different parts still add up on Hard.
            if sim.damage.hard:
                var airborne := false
                for event in damage_flights:
                    if event.part==i:
                        airborne = true
                        if floori(event.amount)==floori(amount): event.amount = amount
                if not airborne: landed_damage[i] = amount
                seen_damage[i] = amount
            continue
        seen_damage[i] = amount
        var merged := false
        for item in damage_flights:
            if item.part==i and item.age<.53:
                item.amount = amount
                item.reason = sim.damage.recent_reason(i)
                merged = true
                break
        if merged: continue
        var age := 0. if damage_flights.is_empty() else minf(0.,damage_flights.back().age-STAGGER)
        damage_flights.append({"part":i, "before":old, "amount":amount, "age":age, "reason":sim.damage.recent_reason(i)})

func damage_text() -> String:
    var live: bool = paused or preview or werk.briefing.active or landed_damage.is_empty()
    var visible_values: Array = sim.damage.values if live else landed_damage
    var peak: float = visible_values.max()
    if sim.damage.hard:
        peak = 0.
        for v in visible_values: peak += v
        if peak>0.: peak += .000001
    return "Damage: <1%" if peak>0. and peak<1. else "Damage: %d%%" % floori(peak)

func damage_caption(item: Dictionary) -> String:
    var points := floori(item.amount)-floori(item.before)
    return sim.damage.names[item.part] + ("   +%d%%" % points if points>0 else "   <1%")

func draw_damage():
    for item in damage_flights:
        var age: float = item.age
        if age<0.: continue
        var t := smoothstep(.53,LAND_AT,age)
        var pos := Vector2(659,200-age*38.).lerp(DAMAGE_POS,t)
        pos.y += sin(t*PI)*24.
        var tint := GOLD if item.amount<75. else Color("#ff8365")
        var alpha := 1.-smoothstep(1.15,LAND_AT,age)
        label(damage_caption(item),pos,HIT_PX,Color(tint,alpha),true,6)
        label(item.reason,pos+Vector2(0.,32.),REASON_PX,Color(WHITE,alpha),true,5)

func advance_penalties(dt):
    for i in range(penalty_flights.size() - 1, -1, -1):
        penalty_flights[i] += dt
        if penalty_flights[i] >= 1.72: penalty_flights.remove_at(i)

func draw_penalties():
    for age in penalty_flights:
        if age < 0.0: continue
        var t = smoothstep(0.53, 1.38, age)
        var size = lerpf(26.0, 48.0, smoothstep(0.0, 0.15, age)) - t * 25.0
        var pos = Vector2(900, 285 - age * 53.0).lerp(TIMER, t)
        pos.y += sin(t * PI) * 32.0
        if age < 1.38:
            label("+ %d secs" % int(sim.RECOVERY_COST), pos, roundi(size), Color(GOLD, 1.0 - smoothstep(1.25, 1.38, age)), true, 7)
        else:
            label(timer_text(), TIMER, 24, GOLD, true, 5)

func timer_text():
    var total = sim.elapsed
    if not paused:
        for age in penalty_flights:
            if age < 1.38: total -= sim.RECOVERY_COST
    return formatted(maxf(0.0, total))

func formatted(seconds: float):
    var time = int(seconds * 100.0)
    return "%02d:%02d.%02d" % [floori(time / 6000.0), floori(time / 100.0) % 60, time % 100]

func button(k, s, x, y, w, active = false):
    var r = Rect2(x, y, w, 62 if menu_page == 2 else 78)
    zones[k] = r
    panel(r, AMBER if active else Color("#29363b"))
    if k == "quality":
        label(s, r.get_center() - Vector2(0, 13), 26, WHITE, true, 0)
        label(explorer.scale_info, r.get_center() + Vector2(0, 16), 19, Color("#a5d8db"), false, 0)
    else:
        label(s, r.get_center(), 27, DARK if active else WHITE, true, 0)

func menu():
    zones.clear()
    if menu_page == 0 and home:
        title_screen()
        return
    draw_rect(Rect2(-1000, -1000, 3800, 2810), Color(0, 0, 0, 0.37))
    if sim.circuit and werk.summary:
        werk.result(self)
        return
    if menu_page == 3 or (not home and sim.complete and menu_page != 4):
        report.draw(self)
        return
    if menu_page == 5:
        difficulty_menu()
        return
    if menu_page == 2:
        practice_menu()
        return
    panel(Rect2(384, 46, 1032, 718), Color("#10191df9"))
    if sim.complete:
        finish_card()
        return
    type_at(DISPLAY, "TUTORIAL" if sim.circuit else "ALPINE HILL CLIMB", 900, 122, 66, PAPER)
    var section = sim.road.NAMES[sim.road.section(sim.progress)] if sim.circuit else course.stage_name(sim.progress)
    if not sim.circuit and sim.finish_at==course.VALLEY: section = "Village Run"
    label(("Practice" if training else "Paused") + "     /     " + section + "     /     " + (sim.profile.name if sim.circuit and werk.guided else timer_text()), Vector2(900, 193), 30, AMBER, true, 0)
    button("quality", explorer.MODES[explorer.quality], 450, 251, 286)
    button("audio", "Sound off" if sim.muted else "Sound on", 757, 251, 286)
    if not sim.circuit:
        var camera_box := Rect2(1064, 251, 286, 78)
        zones.camera = camera_box
        panel(camera_box, Color("#29363b"))
        label("Camera view", camera_box.get_center() - Vector2(0, 14), 26, WHITE, true, 0)
        var mode := "Cabin" if sim.rig.cab else ("Auto" if sim.rig.auto else "External")
        type_at(PRINT, "‹     " + mode.to_upper() + "     ›", 1207, 307, 24, Color("#83e9d7"))
    else:
        button("recover", "Reset van", 1064, 251, 286, m.failure != "")
    if sim.circuit and werk.guided:
        panel(Rect2(450, 354, 286, 78), Color("#192c2f"))
        type_at(PRINT, "GUIDED TUTORIAL", 593, 393, 26, AMBER)
    else:
        button("assist", "Assist on" if sim.assist else "Assist off", 450, 354, 286)
    if sim.circuit:
        button("report", "Damage report", 757, 354, 593)
    else:
        button("report", "Damage report", 757, 354, 286)
        button("recover", "Recovery", 1064, 354, 286, m.failure != "")
    button("home", "Main Menu", 450, 457, 286)
    var gr := Rect2(757,457,286,78)
    zones.difficulty = gr
    panel(gr,Color("#37dfce"))
    label("Difficulty",gr.get_center()-Vector2(0,14),26,DARK,true,0)
    type_at(PRINT,book.name_for_mode().to_upper(),900,513,24,DARK)
    if m.failure!="" and not sim.circuit:
        var warning := "Recovery required"
        if sim.damage.fatal>=0: warning += "    /    " + ("Total damage limit" if sim.damage.hard and sim.damage.peak()<100 else "Component failure")
        type_at(PRINT,warning,900,572,28,AMBER)
    button("restart", "Restart", 1064, 457, 286)
    button("resume", "Resume", 450, 607, 900, m.failure == "")

func difficulty_menu():
    panel(Rect2(311,71,1178,668),Color("#10191dfc"))
    type_at(DISPLAY,"DIFFICULTY",900,143,59,PAPER)
    type_at(PRINT,"Each recovery adds 60 seconds and repairs the van.",900,213,30,WHITE)
    for i in 2:
        var selected: bool = book.hard==(i==1)
        var r := Rect2(358+555*i,269,529,240)
        zones["hard" if i else "easy"] = r
        panel(r,Color("#204445") if selected else Color("#222f35"))
        if selected: draw_rect(Rect2(r.position.x+32,r.position.y,r.size.x-64.,5),Color("#37dfce"))
        var x := r.get_center().x
        var title := "HARD" if i else "EASY"
        type_at(DISPLAY,title+("    •    SELECTED" if selected else ""),x,321,42,Color("#6de9d8") if selected else PAPER)
        type_at(PRINT,"Recover at 100% total damage" if i else "Recover when one part reaches 100%",x,387,29,WHITE)
        type_at(PRINT,"+1 second per 1% of damage" if i else "No time penalty for damage",x,435,29,AMBER)
        type_at(PRINT,"HUD shows total damage" if i else "HUD shows the most damaged part",x,476,24,Color("#bdd1d2"))
    var note := "Changing difficulty recalculates time for the whole run."
    if sim.circuit: note = "This setting applies to races and practice. The tutorial stays the same."
    elif sim.damage.fatal>=0: note = "You still need to recover before driving again."
    elif not book.hard and sim.damage.total()>=100.: note = "Switching to Hard will require recovery now."
    type_at(PRINT,note,900,560,26,PAPER)
    button("back","Back",693,609,414)

func practice_menu():
    panel(Rect2(463,13,874,784), Color("#10191dfc"))
    type_at(DISPLAY,"PRACTICE",900,69,52,PAPER)
    type_at(PRINT,"START AT",562,119,23,AMBER,true)
    type_at(PRINT,"DISTANCE TO FINISH",1149,119,23,AMBER)
    var starts := [0,0,course.VALLEY,course.CLIMB,course.FOREST,course.MUD,course.AXLE,course.ROCK]
    var keys := ["full","village","valley","switchbacks","forest","mud","axle","rock"]
    for i in starts.size():
        var station: int = starts[i]
        var row := Rect2(527,143+i*68,746,60)
        zones[keys[i]] = row
        panel(row,Color("#29363b"))
        var y := row.get_center().y
        var title: String = "Full route" if i==0 else ("Village Run" if i==1 else course.stage_name(station))
        type_at(PRINT,title,562,y,32,WHITE,true)
        var distance := "%d m" % (course.VALLEY if i==1 else int(sim.FINISH)-station)
        var x := 1202.0 - PRINT.get_string_size(distance,HORIZONTAL_ALIGNMENT_LEFT,-1,29).x
        type_at(PRINT,distance,x,y,29,Color("#b8d6d0"),true)
        draw_line(Vector2(1233,y-9),Vector2(1242,y),GOLD,3.5,true)
        draw_line(Vector2(1242,y),Vector2(1233,y+9),GOLD,3.5,true)
    button("back","Back",687,704,426)

func fitted(s: String,x: float,y: float,width: float,px: int,tint,left:=true):
    var size_px := mini(px,floori(width*px/maxf(1.,PRINT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)))
    if size_px<18:
        size_px = 18
        while s.length()>1 and PRINT.get_string_size(s+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x>width: s = s.left(-1)
        s+="…"
    type_at(PRINT,s,x,y,size_px,tint,left)

func type_at(f: Font, s: String, x: float, y: float, px: int, tint: Color, left = false):
    var width = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
    var p = Vector2(x if left else x - width * 0.5, y + (f.get_ascent(px) - f.get_descent(px)) * 0.5)
    draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

func flag(x, y, sz, columns):
    for i in columns:
        for j in 3:
            if (i + j) % 2 == 0: draw_rect(Rect2(x + i * sz, y + j * sz, sz, sz), PAPER)

func title_screen():
    draw_rect(Rect2(-1000, -1000, 3800, 2810), INK)
    var h = maxf(810.0, size.y / unit)
    var edge = 1800.0 + offset.x / unit
    var side = maxf(h, edge - 982.0)
    draw_texture_rect(POSTER, Rect2(982, (810.0 - side) * 0.5, side, side), false)
    draw_rect(Rect2(953, -500, 24, 1810), RED)
    draw_rect(Rect2(972, -500, 14, 1810), PAPER)
    draw_rect(Rect2(939, -500, 7, 1810), GOLD)
    flag(111, 77, 13, 7)
    var vehicle = sim.profile.name.to_upper() + "   /   " + sim.profile.engine
    type_at(PRINT, vehicle, 227, 94, mini(32, int(640.0 / maxf(1.0, PRINT.get_string_size(vehicle, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x) * 32.0)), PAPER, true)
    var title_px := floori(746.0 * 100 / DISPLAY.get_string_size("THE SYNCRO EXPERIENCE", HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x)
    var second := 104 + DISPLAY.get_string_size("THE SYNCRO ", HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
    type_at(DISPLAY, "THE SYNCRO", 104, 219, title_px, PAPER, true)
    type_at(DISPLAY, "EXPERIENCE", second, 219, title_px, GOLD, true)
    draw_rect(Rect2(110, 326, 744, 2), Color(PAPER, 0.35))
    draw_circle(Vector2(164, 436), 56.0, RED, true, -1, true)
    draw_arc(Vector2(164, 436), 49.0, 0.0, TAU, 72, PAPER, 2.0, true)
    type_at(DISPLAY, "01", 164, 433, 60, PAPER)
    type_at(PRINT, "ALPINE HILL CLIMB", 251, 404, 74, PAPER, true)
    type_at(PRINT,"%d m    /    Time trial    /    %s"%[int(sim.FINISH),book.name_for_mode()],253,477,36,GOLD,true)
    type_at(PRINT,"v1.34",812,764,23,Color(PAPER,0.72))
    type_at(PRINT,"RACE RECORD",253,548,25,Color("#b8d6d0"),true)
    if best>0.:
        type_at(PRINT,formatted(best),410,547,34,PAPER,true)
        fitted(best_van,560,547,298,30,PAPER)
    else:
        type_at(PRINT,"—",410,547,32,PAPER,true)
    for i in 5:
        var r = Rect2([110, 283, 417, 573, 717][i], 625, [162, 123, 145, 133, 139][i], 94)
        zones[["start", "garage", "simulator", "practice", "tutorial"][i]] = r
        draw_rect(r, [RED, Color("#37dfce"), PAPER, GOLD, Color(PAPER, 0.08)][i])
        if i > 0: draw_rect(r, Color(PAPER, 0.6), false, 2.0)
        var word: String = ["START RACE", "GARAGE", "SIMULATOR", "PRACTICE", "TUTORIAL"][i]
        var sz := mini(31, floori((r.size.x - 14.) * 31 / PRINT.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,31).x))
        type_at(PRINT, word, r.get_center().x, 668, sz, DARK if i in [1,2,3] else WHITE)

func hud_stage():
    var s = clampf(sim.progress, 0.0, sim.FINISH)
    var info = course.stage_name(s).to_upper() + "    /    %d M" % floori(s)
    if sim.finish_at==course.VALLEY: info = "VILLAGE RUN   /   %d OF %d M"%[floori(s),course.VALLEY]
    if split_age > 0.0: info = split_note
    if training: info = "PRACTICE    •    " + info
    var width := bold.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
    var px := mini(24, floori(1050.0 * 24.0 / maxf(1.0, width)))
    label(info, Vector2(900, HUD_LINE), px, WHITE, true, 5)
    course.draw(self, s)

func finish_card():
    var tag := "PRACTICE" if training else "RACE"
    type_at(DISPLAY,"SPLIT TIMES",444,111,54,PAPER,true)
    type_at(DISPLAY,formatted(sim.elapsed),1356-DISPLAY.get_string_size(formatted(sim.elapsed),HORIZONTAL_ALIGNMENT_LEFT,-1,54).x,111,54,GOLD,true)
    fitted(tag+"   /   "+book.name_for_mode().to_upper()+"   /   "+training_label().to_upper(),446,166,425,25,Color("#b8d6d0"))
    fitted(sim.profile.name,1136,166,412,27,WHITE,false)
    var x := [447,842,1018,1120]
    for j in 4:
        type_at(PRINT,["SPLIT","YOUR TIME","BEST TIME","RECORD VAN"][j],x[j],223,23,AMBER,j==0 or j==3)
    var gates := []
    for gate in course.SPLITS:
        if gate<sim.finish_at and splits.has(gate): gates.append(gate)
    gates.append(int(sim.finish_at))
    var gap := minf(54.,360./gates.size())
    for i in gates.size():
        var gate: int = gates[i]
        var last := i==gates.size()-1
        var y := 250.+(i+.5)*gap
        if last or i%2==0: draw_rect(Rect2(432,y-gap*.5,936,gap-1.),Color("#204445") if last else Color("#1a282e"))
        var name_for_gate = "Village Run" if gate==course.VALLEY else course.stage_name(gate-1.)
        var prior = book.record(race_group(),gate)
        var time: float = sim.elapsed if last else splits[gate]
        var tint = GOLD if last else WHITE
        fitted("%s   /   %d m"%[name_for_gate,gate],x[0],y,312,26,tint)
        type_at(PRINT,formatted(time),x[1],y,27,tint)
        type_at(PRINT,formatted(prior.time) if not prior.is_empty() else "—",x[2],y,27,Color("#75e5d8"))
        fitted(prior.get("van","—"),x[3],y,232,25,PAPER)
    button("home","Main Menu",450,642,274)
    button("report","Damage report",763,642,274)
    button("restart","Run again",1076,642,274,true)

func _draw():
    if not is_node_ready(): return
    transform_ui()
    if arrival.active:
        panel(SKIP_PARK,Color("#10191de8"))
        type_at(PRINT,"SKIP   ›",SKIP_PARK.get_center().x,SKIP_PARK.get_center().y,30,PAPER)
        label(formatted(sim.elapsed),TIMER,24,GOLD,true,5)
        return
    if not home and not sim.complete: controller()
    elif home and menu_page != 0:
        title_screen()
        if menu_page == 2: draw_rect(Rect2(-1000, -1000, 3800, 2810), Color(INK, 0.70))
    if paused: menu()
    if finish_fade >= 0.0:
        var opacity = smoothstep(0.0, FADE_OUT, finish_fade) if not home else 1.0 - smoothstep(FADE_OUT, FADE_OUT + FADE_IN, finish_fade)
        draw_set_transform(Vector2.ZERO)
        draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.035, 0.044, opacity))
