extends Control


const Spec = preload("res://spec.gd")
const Coach = preload("res://coachwork.gd")
const Bay = preload("res://bay.gd")
const View = preload("res://garage_view.gd")
const TAP = preload("res://workshop_sound.gd")
const TITLES = {
    "family": "Engine type", "turbo": "Turbo", "tread": "Tyre preset", "vc_mode": "Viscous coupling",
    "pressure": "Tyre pressure", "spring": "Spring stiffness", "cg": "Centre of gravity", "cd": "Drag coefficient", "area": "Frontal area", "capacity": "Clutch limit",
    "onset": "Boost onset", "boost_max": "Full boost", "low_nm": "Torque at idle", "mid_nm": "Torque halfway to peak",
    "name": "Van name", "model": "Model", "engine": "Engine", "displacement": "Capacity", "cylinders": "Cylinders",
    "torque": "Peak torque", "power": "Peak power", "power_rpm": "Power at", "torque_rpm": "Torque at",
    "idle": "Idle", "redline": "Rev limit", "R": "Reverse", "G": "Crawler", "1": "First gear", "2": "Second gear",
    "3": "Third gear", "4": "Fourth gear", "direct_final": "Final drive", "crown": "Crown wheel", "pinion": "Pinion", "rim": "Rim size",
    "width": "Tyre width", "aspect": "Sidewall", "mass": "Weight", "clearance": "Clearance",
    "wheelbase": "Wheelbase", "track": "Track width", "travel": "Total wheel travel", "damping": "Damping", "rear_percent": "Rear weight"}
const UNITS = {"pressure": "bar", "spring": "%", "cg": "mm", "area": "m²", "capacity": "Nm", "onset": "rpm", "boost_max": "rpm", "low_nm": "Nm", "mid_nm": "Nm", "displacement": "cc", "power": "kW", "torque": "Nm", "idle": "rpm", "redline": "rpm",
    "power_rpm": "rpm", "torque_rpm": "rpm", "rim": "in", "aspect": "%", "width": "mm", "mass": "kg",
    "clearance": "mm", "wheelbase": "mm", "track": "mm", "travel": "mm", "damping": "%", "rear_percent": "%",
    "crown": "teeth", "pinion": "teeth"}
var ui
var fleet
var bay
var visual
var view = View.new()
var index = 0
var tab = 0
var d = {}
var previous = 0
var draft = false
var importing = false
var source = PackedByteArray()
var dialog = ""
var chosen = ""
var typed = ""
var selected_all = false
var note = ""
var note_age = 0.0
var zones = {}
var unit = 1.0
var split = 1000.0
var panel_w = 780.0
var width = 1800.0
var pad = 0.0
var finger = -1
var press = Vector2.ZERO
var start = Vector2.ZERO
var hold = ""
var dragged = false
var stamp = 0
var audio
var field = LineEdit.new()
var bridge
var chooser
var suspended = false

func setup(host):
    ui = host
    fleet = ui.fleet
    visual = Coach.new(fleet)
    mouse_filter = MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    bay = Bay.new()
    add_child(bay)
    bay.init()
    add_child(field)
    field.visible = false
    field.max_length = 30
    field.clear_button_enabled = false
    field.alignment = HORIZONTAL_ALIGNMENT_LEFT
    field.add_theme_color_override("font_color", Color.WHITE)
    field.add_theme_color_override("caret_color", Color("45ebd8"))
    field.text_submitted.connect(func(_v): if dialog == "text": apply_field())
    field.virtual_keyboard_enabled = true
    field.select_all_on_focus = true
    if ui.menu_tap == null:
        ui.menu_tap = AudioStreamPlayer.new()
        ui.add_child(ui.menu_tap)
        ui.menu_tap.stream = TAP.make()
        ui.menu_tap.volume_db = -7.0
    audio = ui.menu_tap
    resized.connect(layout)
    layout()
    browse(fleet.active)
    if fleet.warning != "": toast(fleet.warning)

func layout():
    if size.y < 1 or bay == null: return
    unit = minf(size.x / 1450.0, size.y / 810.0)
    width = size.x / unit
    pad = (size.y / unit - 810.0) * 0.5
    panel_w = clampf(width * 0.444, 730.0, 850.0)
    split = width - panel_w
    var scale_factor = minf(1.17, 1160.0 / split)
    bay.size = Vector2i(roundi(split * scale_factor), roundi(810.0 * scale_factor))
    bay.reframe()
    field.position = Vector2((width * 0.5 - 439.0) * unit, (pad + 116.0) * unit)
    field.size = Vector2(656, 82) * unit
    field.add_theme_font_size_override("font_size", roundi(35 * unit))
    queue_redraw()

func toast(s):
    note = s
    note_age = 4.2
    queue_redraw()

func browse(i):
    index = posmod(i, fleet.rows.size())
    previous = index
    d = fleet.rows[index].duplicate()
    draft = false
    dialog = ""
    source.clear()
    visual = Coach.new(fleet)
    if not visual.prepare(d):
        toast("Model unavailable. Edit this van to reload its GLB.")
        visual.prepare(Spec.stock())
    refresh()
func refresh():
    bay.show_van(visual.build(d, true))
    queue_redraw()

func edit(copy):
    draft = true
    if copy:
        index = -1
        d = fleet.clone_stock(previous)
        source.clear()
        visual = Coach.new(fleet)
        visual.prepare(d)
        tab = 0
        refresh()
    else: d = d.duplicate()
    dialog = ""
    note_age = 0.0
    queue_redraw()

func save(confirmed = false):
    var active_edit = index >= fleet.BUILT_INS and index == fleet.active
    if active_edit and not ui.home and not confirmed:
        var invalid = Spec.validate(d)
        if invalid != "":
            toast(invalid)
            return
        dialog = "save_restart"
        return
    dialog = ""
    var msg = fleet.store(d, index, source)
    if msg != "":
        toast(msg)
        return
    index = index if index >= fleet.BUILT_INS else fleet.rows.size() - 1
    d = fleet.rows[index].duplicate()
    previous = index
    draft = false
    source.clear()
    if active_edit: switch_to()
    else: toast("Saved. Select this van when you’re ready to drive.")

func switch_to():
    var next = visual.build(d)
    if d.asset != "" and visual.stock:
        next.free()
        toast("Edit this van and reload its GLB first.")
        return
    if not fleet.select(index):
        next.free()
        toast("Could not save the selection.")
        return
    ui.install_van(d, next)
    if ui.home:
        toast("Active for the next drive.")
        dialog = ""
    else:
        ui.close_garage()
        if ui.sim.circuit: ui.start_werk(false)
        else: ui.restart_current()

func load_glb():
    if not draft or importing: return
    if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime") and Engine.has_singleton("JavaClassWrapper"):
        bridge = Engine.get_singleton("JavaClassWrapper").wrap("uk.syncro.garage.ModelPicker")
        if bridge:
            importing = true
            bridge.choose(Engine.get_singleton("AndroidRuntime").getActivity())
            return
    if chooser == null:
        chooser = FileDialog.new()
        chooser.access = FileDialog.ACCESS_FILESYSTEM
        chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
        chooser.use_native_dialog = OS.has_feature("android")
        chooser.filters = PackedStringArray(["*.glb ; Binary glTF model"])
        chooser.title = "Choose a van model"
        add_child(chooser)
        chooser.file_selected.connect(import_model)
        chooser.canceled.connect(func(): importing = false)
    importing = true
    chooser.popup_centered_ratio(0.87)

func import_model(path: String):
    importing = false
    var data = fleet.read_model(path)
    if data.is_empty():
        toast(fleet.model_error)
        return
    var candidate = Coach.new(fleet)
    if not candidate.prepare(d, data):
        toast(candidate.problem)
        return
    visual = candidate
    source = data
    d.asset = ""
    d.turn = 0
    if not visual.has_hubs and visual.bounds.size.x > visual.bounds.size.z: d.turn = 1
    refresh()
    toast("Model loaded. Check the wheel settings." if visual.has_hubs else "Body loaded. This GLB has static wheels.")

func pick(k):
    chosen = k
    if k in ["name", "model", "engine"]:
        dialog = "text"
        field.max_length = 32 if k == "model" else 22
        field.text = d[k]
        field.show()
        field.grab_focus()
        field.select_all()
        if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
            DisplayServer.virtual_keyboard_show(field.text, field.get_global_rect(), DisplayServer.KEYBOARD_TYPE_DEFAULT, field.max_length, 0, field.text.length())
    else:
        dialog = "number"
        typed = view.number(d[k])
        selected_all = true
    note_age = 0.0
    queue_redraw()

func dismiss():
    if dialog == "text":
        field.release_focus()
        field.hide()
        if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()
    dialog = ""
    note_age = 0.0

func apply_field():
    if dialog == "text":
        var label = field.text.strip_edges()
        if label.is_empty():
            toast("Enter a value.")
            return
        d[chosen] = label
    elif dialog == "number":
        var limits = Spec.bounds(chosen)
        var v = typed.to_float()
        if not typed.is_valid_float() or not is_finite(v) or v < limits.x or v > limits.y or (chosen in Spec.INTEGER and v != roundf(v)):
            toast("Check the range and units.")
            return
        d[chosen] = v
        if chosen in ["width", "rim", "aspect", "clearance", "track", "wheelbase"]: refresh()
    dismiss()

func digit(s):
    if s == "del":
        typed = "" if selected_all else typed.left(maxi(typed.length() - 1, 0))
    elif s == "." and chosen in Spec.INTEGER: return
    else:
        if selected_all: typed = ""
        if s == "." and typed.contains("."): return
        if s == "." and typed.is_empty(): typed = "0"
        if typed.length() < 9: typed += s
    selected_all = false

func go_back():
    if importing: return
    if dialog != "": dismiss()
    elif draft: dialog = "discard"
    else: ui.close_garage()

func action(k):
    if not ui.sim.muted and (k != "rotate" or draft): audio.play()
    if k.begins_with("tab_"): tab = k.right(1).to_int()
    elif draft and k in ["jx", "afn"]:
        Spec.preset(d, k == "afn")
        toast("Engine loaded. Review Engine before saving.")
    elif draft and k in Spec.MODES:
        var choices = Spec.MODES[k]
        d[k] = choices[(choices.find(d[k]) + 1) % choices.size()]
        if k == "tread": refresh()
    elif k.begins_with("set_"): pick(k.trim_prefix("set_"))
    elif k.begins_with("digit_"): digit(k.trim_prefix("digit_"))
    else:
        match k:
            "back": go_back()
            "prev": browse(index - 1)
            "next": browse(index + 1)
            "new": edit(true)
            "edit": edit(false)
            "cancel": dialog = "discard"
            "discard": browse(previous)
            "save": save()
            "apply": apply_field()
            "close": dismiss()
            "choose":
                if ui.home: switch_to()
                else: dialog = "switch"
            "confirm": switch_to()
            "commit": save(true)
            "turn":
                d.turn = (int(d.get("turn", 0)) + 1) % 4
                refresh()
            "model": load_glb()
            "rotate":
                if draft: load_glb()
                else: bay.turn_speed = 0.0
    zones.clear()
    queue_redraw()

func touch(i, pt):
    if finger != -1 or importing: return
    for k in zones:
        if zones[k].has_point(pt):
            hold = k
            finger = i
            press = pt
            start = pt
            dragged = false
            stamp = Time.get_ticks_msec()
            if k == "rotate": bay.turn_speed = 0.0
            return
func motion(i, pt):
    if i != finger: return
    if pt.distance_to(start) > 11: dragged = true
    if hold == "rotate" and dragged:
        var now = Time.get_ticks_msec()
        bay.drag((pt.x - press.x) * 0.008, (now - stamp) * 0.001)
        stamp = now
    press = pt
func release(i, pt, canceled = false):
    if i != finger: return
    var k = hold
    finger = -1
    hold = ""
    if canceled or not zones.has(k): return
    if k == "rotate" and (dragged or pt.distance_to(start) > 11.0): return
    if zones[k].grow(8.0).has_point(pt): action(k)

func _input(e):
    if not visible or ui == null or importing: return
    if e is InputEventScreenTouch or e is InputEventScreenDrag:
        var p = e.position / unit - Vector2(0, pad)
        if e is InputEventScreenDrag: motion(e.index, p)
        elif e.pressed: touch(e.index, p)
        else: release(e.index, p, e.canceled)
    elif e is InputEventKey and e.pressed:
        if e.keycode == KEY_ESCAPE: go_back()
        elif dialog == "number":
            if e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER: apply_field()
            elif e.keycode == KEY_BACKSPACE: digit("del")
            elif e.unicode >= 48 and e.unicode <= 57: digit(char(e.unicode))
            elif e.unicode in [44, 46]: digit(".")
        elif dialog == "text": return
        else: return
    else: return
    get_viewport().set_input_as_handled()

func _notification(what):
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
        finger = -1
        hold = ""
        suspended = true
        if is_instance_valid(audio): audio.stream_paused = true
    elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
        suspended = false
        if is_instance_valid(audio): audio.stream_paused = false

func _process(dt):
    if ui == null or not visible: return
    note_age = maxf(0.0, note_age - dt)
    if not suspended and dialog == "" and not importing: bay.update_turn(dt, hold == "rotate")
    if bridge and importing:
        var result = bridge.result()
        if result not in ["pending", "copying", ""]:
            importing = false
            if result.begins_with("/"):
                import_model(result)
                DirAccess.remove_absolute(result)
            elif result != "cancel": toast(result)
    queue_redraw()

func _draw():
    if is_instance_valid(bay) and ui != null: view.paint(self)
