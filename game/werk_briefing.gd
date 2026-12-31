extends RefCounted

const BACK:= Rect2(1054, 294, 158, 85)
const PREV:= BACK
const NEXT:= Rect2(1222, 294, 162, 85)
const SKIP:= Rect2(495, 4, 164, 82)
const MINT:= Color("#4effd6")
const PALE:= Color("#edfff7")
const INK:= Color("#072521")
const SOURCE:= Vector2(1697, 157)
const FLIGHT:= 0.92

const STEPS:= [
    ["hello", "Hi, I am Seb. I will be your Syncro driving instructor. Press NEXT, let’s take a look at the controls of the car.", 3.3],
    ["handbrake", "This is the handbrake. Tap to apply or release.", 3.8],
    ["lamp", "This is the handbrake light.", 3.1],
    ["speed", "The speedometer shows km/h.", 3.1],
    ["rpm", "This is the rev counter. Aim for green.", 3.8],
    ["heat", "High revs overheat the engine.", 4.2],
    ["temperature", "Coolant gauge. If the engine is too hot, a light will flash.", 4.7],
    ["key", "Tap once for ignition ON. Wait for the glow plug light to go out. Tap and hold to start the engine.", 6.0],
    ["gas", "Slide up to accelerate. Slide down to ease off.", 4.2],
    ["brake", "The brake pedal is pressure sensitive. Press harder to brake harder.", 4.1],
    ["clutch", "The clutch is automatic. Press if you need to fully disengage.", 4.1],
    ["gears", "To change gears, tap a gear number or drag and drop the gear knob. For neutral, tap the knob or N.", 5.1],
    ["crawler", "Gelände is for extreme terrain. Stop, tap for neutral, then drag left and down.", 5.2],
    ["reverse", "For reverse, stop, tap for neutral, then drag left and up.", 5.2],
    ["steer", "Turn the wheel from the bottom or top. Find your preferred position for each situation.", 4.8],
    ["panel", "These are your four-wheel drive controls.", 3.5],
    ["vc", "The centre knob is the decoupler. It switches on the Syncro’s viscous coupling, sending power to the front wheels when the rear wheels lose traction. A green light means 4WD is ON.", 7.5],
    ["rear", "The right knob locks the rear differential.", 3.8],
    ["front", "The left knob locks the front differential.", 3.8],
    ["lock", "Front lock stiffens steering. Avoid sharp turns.", 4.2],
    ["damage", "Tap here for a damage report. Drive too hard and you may need recovery.", 3.5],
    ["map", "The HUD shows a map and other important information.", 3.2],
    ["time", "Your time.", 3.1],
    ["pause", "Pause for the menu or recovery.", 4.0],
    ["drive", "Before we drive, let’s adjust the driver’s view.", 1.9],
    ["view", "Drag from the van to rotate the view. Try it now, then press NEXT.", 4.3],
    ["pinch", "Pinch to zoom. Adjust the view as often as you like before pressing NEXT.", 4.8],
    ["incline", "The Instant Road Inclination Sign shows the current gradient. The slope points uphill or downhill.", 4.0],
    ["neck", "Tapping the sign unlocks the driver view. Move your phone to look around.", 4.8],
    ["lock_view", "Blue means the view is unlocked. Tap again to lock the view. Press NEXT to drive.", 3.0],
]
const HANDS_ON:= ["handbrake", "key", "gas", "brake", "gears", "crawler",
    "reverse", "steer", "vc", "rear", "front", "lock", "damage", "pause",
    "view", "pinch", "neck", "lock_view"]
var active:= false
var disqualified:= false
var index:= 0
var seconds:= 0.0
var _saved: Array = []
var _box:= StyleBoxFlat.new()
var _hands_on:= false

func start(c):
    clear(c)
    index = 0
    disqualified = false
    active = true
    c.m.guided_training = false

func next(c):
    if not active or disqualified: return
    if index == STEPS.size() - 1:
        skip(c)
        return
    clear(c)
    index += 1

func prev(c):
    if not active or disqualified: return
    clear(c)
    index = maxi(0, index - 1)

func skip(c):
    if not active: return
    clear(c)
    active = false
    if disqualified: return

    var sim = c.sim
    var view = [sim.orbit_yaw, sim.orbit_pitch, sim.zoom_factor, sim.near_view, sim.look, sim.neck]
    c.clear_input()
    c.pending.fill(-1.0)
    c.hb_motion = 1.0
    c.ignition_turn = 0.0
    c.notice_time = 0.0
    sim.restart(0.0)
    sim.orbit_yaw = view[0]
    sim.orbit_pitch = view[1]
    sim.zoom_factor = view[2]
    sim.near_view = view[3]
    sim.look = view[4]
    sim.set_neck(view[5])
    sim.camera_step(0.0, true)
    c.m.guided_training = true
    c.werk.guide.reset(c)
    c.werk.guide.update(c, 0.0)

func clear(c):
    after_hud(c)
    seconds = 0.0
    _hands_on = false

func panel_overview() -> bool:
    return active and STEPS[index][0] == "panel"

func touched():
    if active:
        _hands_on = true
        seconds = STEPS[index][2]

func tick(c, dt):
    if not active: return
    if not c.hands.is_empty(): touched()
    seconds = minf(seconds + dt, STEPS[index][2])

func prompt() -> String:
    if disqualified: return "You've been disqualified as a driver"
    return STEPS[index][1] if active else ""

func _phase() -> float:
    return clampf((seconds - FLIGHT) / (STEPS[index][2] - FLIGHT - 0.16), 0.0, 1.0)

func _stroke(t: float) -> float:
    return smoothstep(0.03, 0.45, t) * (1.0 - smoothstep(0.68, 0.98, t))

func _pose(obj, key: String, value):
    _saved.append([obj, key, obj.get(key)])
    obj.set(key, value)

func before_hud(c):


    if not active or c.paused or _hands_on or disqualified: return
    if seconds >= STEPS[index][2] or c.m.state != "off": return
    var t:= _phase()
    var a:= _stroke(t)
    var m = c.m
    var topic: String = STEPS[index][0]
    match topic:
        "handbrake":
            var on: float = 1.0 - smoothstep(0.02, 0.22, t) + smoothstep(0.52, 0.74, t)
            _pose(c, "hb_motion", on)
            _pose(m, "handbrake", on > 0.5)
        "lamp":
            _pose(m, "handbrake", a < 0.5)
            _pose(c, "hb_motion", 1.0 - a)
        "speed": _pose(m, "speed", 25.0 * a)
        "rpm": _pose(m, "rpm", 3000.0 * a)
        "temperature", "heat":
            if a > 0.0:
                _pose(m, "state", "running")
                _pose(m, "charged", true)
                _pose(m, "temp", 80.0 + 31.0 * a)
                var demo_rpm:= 1600.0
                if topic == "heat":
                    demo_rpm = 2200.0 + 2850.0 * smoothstep(0.02, 0.3, t) * (1.0 - smoothstep(0.53, 0.7, t))
                _pose(m, "rpm", demo_rpm)
                _pose(c.cluster, "hot_since", c.clock - fposmod((t - 0.45) * 3.0, 0.8))
        "key":
            var turn:= smoothstep(0.03, 0.15, t) + smoothstep(0.39, 0.51, t) - smoothstep(0.6, 0.68, t) - smoothstep(0.84, 0.97, t)
            _pose(c, "ignition_turn", turn)
            if turn > 0.3:
                _pose(m, "state", "ignition" if t < 0.45 else ("cranking" if t < 0.62 else "running"))
                _pose(m, "charged", t > 0.62)
                _pose(m, "glow_remaining", maxf(0.0, (0.4 - t) * 5.0))
                _pose(m, "rpm", 900.0 * smoothstep(0.53, 0.65, t) * (1.0 - smoothstep(0.84, 0.97, t)))
        "gas", "brake", "clutch":
            var which:= ["clutch", "brake", "gas"].find(topic)
            var travel: Array = c.pedal_travel.duplicate()
            travel[which] = a
            _pose(c, "pedal_travel", travel)
            if topic == "gas": _pose(c, "gas", a * 0.76)
            if topic == "brake": _pose(c, "brake", a * 0.93)
        "gears", "crawler", "reverse":
            var path:= _lever_delta(c, t, topic)
            if path.length() > 0.0:
                var g: String = "R" if topic == "reverse" else "G"
                if topic == "gears": g = "1" if path.y < 0.0 else "2"
                _pose(c, "gear_drag", true)
                _pose(c, "target", g if absf(path.y) > 39.0 else "N")
                _pose(c, "lever", path)
        "steer", "lock":
            var angle:= _turn(t, topic == "lock")
            _pose(c.sim, "wheel_curve", angle / 3.67)
            _pose(c, "holding_wheel", a > 0.0)
            if topic == "lock": _pose(m, "front_lock", a > 0.0)
        "vc", "rear", "front":
            var on:= a > 0.2
            if topic == "vc": on = t > 0.17
            if topic == "vc": _pose(m, "coupled", on)
            if topic == "rear": _pose(m, "rear_lock", on)
            if topic == "front": _pose(m, "front_lock", on)
        "damage":
            var values: Array = c.sim.damage.values.duplicate()
            values[0] = a * 32.0
            _pose(c.sim.damage, "values", values)
        "map": _pose(c.sim, "progress", 570.0 * smoothstep(0.02, 0.98, t))
        "time": _pose(c.sim, "elapsed", maxf(0.0, seconds - FLIGHT))

func after_hud(_c):
    for item in _saved: item[0].set(item[1], item[2])
    _saved.clear()

func _turn(t: float, locked: bool) -> float:
    if locked: return - 0.23 * _stroke(t)
    return 0.78 * (smoothstep(0.02, 0.17, t) - smoothstep(0.24, 0.39, t) - smoothstep(0.59, 0.75, t) + smoothstep(0.82, 0.98, t))

func _frame(c, rect: Rect2, tint: Color, line: int = 0, radius: int = 13):
    _box.bg_color = Color(tint, 0.0) if line else tint
    _box.border_color = tint
    _box.set_border_width_all(line)
    _box.set_corner_radius_all(radius)
    c.draw_style_box(_box, rect)

func _controls(c):
    var plate:= Color("#082723f5")
    _frame(c, Rect2(346, 7, 313, 74), plate)
    c.draw_line(Vector2(494, 17), Vector2(494, 71), Color("#42645e"), 2.0, true)
    c.type_at(c.PRINT, "%d / %d" % [index + 1, STEPS.size()], 420, 36, 31, PALE)
    c.type_at(c.PRINT, "SKIP TOUR", SKIP.get_center().x, 43, 29, MINT)
    var start:= Vector2(368, 63)
    c.draw_line(start, start + Vector2(104, 0), Color("#38665f"), 5.0, true)
    c.draw_line(start, start + Vector2(104.0 * (index + 1) / STEPS.size(), 0), MINT, 5.0, true)
    for forward in [false, true]:
        var r: Rect2 = NEXT if forward else PREV
        var dir:= 1.0 if forward else -1.0
        var ink:= INK if forward else (PALE if index > 0 else Color("#87a39e"))
        var text:= "BACK"
        if forward: text = "NEXT"
        _frame(c, r, INK, 0, 21)
        _frame(c, r.grow(-3.0), MINT if forward else plate, 0, 18)
        if not forward: _frame(c, r.grow(-3.0), Color(ink, 0.52), 2, 18)
        var p:= r.get_center()
        c.type_at(c.PRINT, text, p.x - dir * 21.0, p.y - 1.0, 35, ink)
        var q:= p + Vector2(dir * 46.0, 0)
        c.draw_line(q - Vector2(dir * 16.0, 0), q + Vector2(dir * 13.0, 0), ink, 6.0, true)
        c.draw_polyline(PackedVector2Array([q + Vector2( - dir, -15), q + Vector2(dir * 15.0, 0), q + Vector2( - dir, 15)]), ink, 6.0, true)

func _ring(c, p: Vector2, r: float, a: float):
    c.draw_arc(p, r, 0.0, TAU, 64, Color(INK, a * 0.85), 9.0, true)
    c.draw_arc(p, r, 0.0, TAU, 64, Color(MINT, a), 4.0, true)

func _rect(c, r: Rect2, a: float):
    _frame(c, r.grow(3.0), Color(INK, a * 0.83), 9, 16)
    _frame(c, r, Color(MINT, a), 4)

func draw(c):
    if not active or c.paused: return
    _controls(c)
    var topic: String = STEPS[index][0]
    if topic in ["hello", "drive"]: return
    var waiting: bool = seconds >= STEPS[index][2]
    if waiting and topic not in HANDS_ON: return
    var t:= _phase()
    var a:= _stroke(t)
    var pulse:= smoothstep(0.28, 0.66, seconds) * (1.0 - smoothstep(STEPS[index][2] - 0.3, STEPS[index][2], seconds))
    var alpha:= pulse * (0.87 + 0.13 * cos(6.9 * seconds))
    if waiting: alpha = 0.72 + 0.2 * cos(c.clock * 4.5)
    var center:= Vector2.ZERO
    var dest:= Vector2.ZERO
    var radius:= 0.0
    var rect:= Rect2()
    var angle:= 0.55
    match topic:
        "handbrake":
            var on: float = 1.0 - smoothstep(0.02, 0.22, t) + smoothstep(0.52, 0.74, t)
            if waiting: on = c.hb_motion
            center = c.HB + Vector2.from_angle(deg_to_rad(-90.0 + 18.0 * (1.0 - on))) * 133.0
            radius = 53.0
        "lamp":
            center = Vector2(621, 695)
            radius = 35.0
        "speed":
            center = Vector2(776, 672)
            radius = 69.0
        "rpm", "heat":
            center = Vector2(1063, 671)
            radius = 69.0
            if topic == "heat":
                center += Vector2(41, -5)
                radius = 32.0
                _ring(c, Vector2(1025, 708), 24.0, alpha * a)
        "temperature":
            center = Vector2(1028, 704)
            radius = 29.0
        "key":
            center = Vector2(1355, 686)
            radius = 74.0
        "gas", "brake", "clutch":
            var which:= ["clutch", "brake", "gas"].find(topic)
            rect = c.pedal_rect(which).grow(8.0)
            if which < 2: rect.size.y += 26.0
            dest = rect.get_center()
            if topic == "gas":
                dest.y = c.GAS.end.y - 14.0 - a * 152.0
                angle = 1.22
            else: dest.y += 24.0 * a
        "gears", "crawler", "reverse":
            rect = Rect2(1429, 218, 244, 256)
            var path:= _lever_delta(c, t, topic)
            if topic == "gears":
                if t < 0.2:
                    path = c.GATES["1"]
                    _ring(c, c.N + path, 30.0, alpha)
                elif t > 0.82:
                    _ring(c, c.N, 30.0, alpha)
            dest = c.N + path + Vector2(-22, 5)
            angle = 1.3
        "steer", "lock":
            center = c.WHEEL
            radius = 209.0
            var locked:= topic == "lock"
            var base:= PI * 0.5 + (PI * smoothstep(0.4, 0.58, t) if not locked else 0.0)
            dest = center + Vector2.from_angle(base + _turn(t, locked)) * 189.0
            if locked: _ring(c, Vector2(141, 711), 35.0, alpha)
            angle = -1.3
        "panel":
            rect = c.DIFF.grow(8.0)
        "vc", "rear", "front":
            var i:= 0 if topic == "front" else (2 if topic == "rear" else 1)
            center = Vector2(141.0 + 61.0 * i, 711)
            radius = 34.0
            var led: Vector2 = c.DIFF.position + c.DIFF.size * Vector2([0.382, 0.531, 0.62][i], 0.172)
            _ring(c, led, 15.0, alpha)
            c.draw_dashed_line(center + Vector2.UP * 38.0, led + Vector2.DOWN * 18.0, Color(MINT, alpha), 2.5, 5.0, true, true)
            dest = center + Vector2(0.0, 8.0 * a)
            angle = 1.22 if i < 2 else -1.15
        "view", "pinch":


            var body = c.sim.body
            var p: Vector2 = (c.sim.cam.unproject_position(body.global_position + Vector3.UP * 1.1) - c.offset) / c.unit
            p = p.clamp(Vector2(590, 290), Vector2(1140, 460))
            center = p
            radius = 105.0
            if topic == "view":
                dest = p + Vector2(115.0 * sin(TAU * t), 0.0)
            else:
                var span:= 55.0 + 51.0 * a
                for side in [-1.0, 1.0]:
                    _ring(c, p + Vector2(span * side, 0), 20.0, alpha)
                dest = p + Vector2(span, 0.0)
            angle = -0.5
        "incline", "neck", "lock_view":
            center = c.GRADE_POS
            radius = 68.0
            dest = center + Vector2(-10.0, 49.0)
            angle = 0.64
        "damage": rect = Rect2(100, 2, 216, 53)
        "map": rect = Rect2(672, 5, 456, 110)
        "time": rect = Rect2(1433, 2, 194, 44)
        "pause":
            rect = c.PAUSE.grow(5.0)
            if a > 0.02: _frame(c, c.PAUSE, Color(MINT, a * 0.35))
    if rect.has_area():
        _rect(c, rect, alpha)
        center = rect.get_center()
    if radius > 0.0: _ring(c, center, radius, alpha)
    if dest == Vector2.ZERO:
        if center.y < 200.0:
            dest = Vector2(center.x, rect.end.y + 4.0)
            angle = - 0.62 if center.x < 400.0 else 0.56
            if topic == "time":
                dest = Vector2(rect.position.x - 5.0, 30.0)
                angle = 1.67
            if topic == "pause":
                dest = Vector2(rect.position.x - 2.0, 58.0)
                angle = 1.7
        else:
            dest = center + Vector2.UP * (radius if radius else rect.size.y * 0.5)
            angle = -2.69 if center.x < 830 else 2.68

    if waiting:
        pulse = 0.61 + 0.22 * sin(c.clock * 5.0)
        if topic in ["gears", "crawler", "reverse"]:
            dest = c.N + c.GATES[c.m.gear] + Vector2(-54.0, 14.0)
            angle = 1.11
        if topic in ["view", "pinch"]:
            dest = center + Vector2(88.0, 23.0)
            angle = - 0.55
        if topic == "steer":
            angle = -1.32
        if topic == "gas":
            dest.y = c.GAS.get_center().y + 33.0
        dest += Vector2.DOWN.rotated(angle) * (5.0 + 4.0 * sin(5.0 * c.clock))
    _pointer(c, dest, angle, pulse)
    if topic in HANDS_ON and seconds > FLIGHT:
        _invitation(c, dest, topic, smoothstep(FLIGHT, FLIGHT + 0.34, seconds))



func _invitation(c, dest: Vector2, topic: String, a: float):
    var p: Vector2
    match topic:
        "key": p = Vector2(1162, 499)
        "gear", "gears", "crawler", "reverse": p = Vector2(1267, 411)
        "gas": p = Vector2(1590.0, 483.0)
        "brake", "clutch": p = Vector2(minf(dest.x - 114.0, 1451.0), 475.0)
        "handbrake": p = Vector2(589.0, 433.0)
        "steer", "lock": p = Vector2(495, 335)
        "front", "rear", "vc": p = Vector2(243.0, 546.0)
        "damage": p = Vector2(361.0, 132.0)
        "pause": p = Vector2(1485.0, 133.0)
        "view", "pinch": p = Vector2(1169.0, 452.0)
        "neck", "lock_view": p = Vector2(1538.0, 462.0)
        _: p = dest + Vector2(98, -40)
    var phase: float = fposmod(c.clock * 0.88, 1.0)
    var fill:= smoothstep(0.0, 0.52, phase) * (1.0 - smoothstep(0.55, 0.95, phase))
    for i in 28:
        var t:= fposmod(phase + float(i) * 0.38196600000000003, 1.0)
        var angle: float = float(i) * 2.39996 + c.clock * 0.12
        var d:= Vector2.from_angle(angle)
        var r:= 1.0 - t
        var pos:= p + d * Vector2(49.0 + fill * 10.0, 14.0 + fill * 5.0) + d * t * (23.0 + float(i % 7) * 4.0)
        var opacity:= a * smoothstep(0.0, 0.21, t) * r * (0.69 + fill * 0.39)
        if i % 3 == 0:
            c.draw_circle(pos, 3.8 * r, Color(MINT, opacity), true, -1, true)
        else:
            _star(c, pos, 2.0 + 4.8 * r, opacity)
    var px:= 37.0
    var width: float = c.bold.get_string_size("TRY IT", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
    var y: float = (c.bold.get_ascent(px) - c.bold.get_descent(px)) * 0.5
    var scale:= Vector2(0.92 + 0.15 * fill, 0.91 + 0.23 * fill)
    c.draw_set_transform(c.offset + p * c.unit, 0.0, scale * c.unit)
    var baseline:= Vector2( - 0.5 * width, y)
    c.draw_string_outline(c.bold, baseline, "TRY IT", HORIZONTAL_ALIGNMENT_LEFT, -1, px, 11, Color(0.03, 0.045, 0.049, a))
    c.draw_string(c.bold, baseline, "TRY IT", HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1, 1, 1, a))
    c.transform_ui()

func _lever_delta(c, t: float, topic: String) -> Vector2:
    if topic == "gears":

        if t < 0.14 or t >= 0.88: return Vector2.ZERO
        return Vector2(0.0, c.Gate.Y * (-1.0 + 2.0 * smoothstep(0.38, 0.65, t)))

    var left:= smoothstep(0.03, 0.27, t) - smoothstep(0.86, 0.99, t)
    var leg:= smoothstep(0.35, 0.57, t) - smoothstep(0.71, 0.84, t)
    return Vector2( - c.Gate.X * left, c.Gate.Y * leg * (-1.0 if topic == "reverse" else 1.0))

func _star(c, p: Vector2, r: float, a: float):
    if r < 1.0 or a < 0.03: return
    c.draw_circle(p, r * 1.35, Color(MINT, a * 0.17), true, -1, true)
    var points:= PackedVector2Array()
    for j in 8: points.append(p + Vector2.from_angle(j * PI * 0.25) * r * (0.26 if j % 2 else 1.0))
    c.draw_colored_polygon(points, Color(PALE, a))

func _pointer(c, dest: Vector2, angle: float, pulse: float):
    var topic: String = STEPS[index][0]
    var u:= clampf(seconds / FLIGHT, 0.0, 1.0)
    var fade:= smoothstep(0.0, 0.1, seconds)
    if topic not in HANDS_ON: fade *= 1.0 - smoothstep(STEPS[index][2] - 0.26, STEPS[index][2], seconds)
    var start:= SOURCE
    var bend:= Vector2(1250, 468)
    if dest.y < 200.0 and topic in ["time", "pause", "map", "damage"]:
        start = Vector2(1680, 108)
        bend = Vector2((dest.x + start.x) * 0.5, 15.0)
    elif dest.x > 1360.0:
        bend = Vector2(1255, 354.0)
    var at:= _arc(start, bend, dest, u)
    var tail:= seconds - FLIGHT
    if tail < 0.52:
        var prev:= at
        for j in range(1, 33):
            var life:= float(j) / 33.0
            var q: float = (seconds - 0.52 * life) / FLIGHT
            if q < 0.0 or q > 1.0: continue
            var b:= _arc(start, bend, dest, q)
            var a: float = fade * (1.0 - life)
            c.draw_line(prev, b, Color(MINT, a * 0.32), 11.0 * (1.0 - life), true)
            c.draw_line(prev, b, Color(MINT, a * 0.9), 3.0, true)
            var glint:= b + Vector2(sin(j * 47.0), cos(j * 13.0)) * life * 53.0
            if j % 3 == 1: _star(c, glint, 3.0 + 5.0 * absf(cos(j * 1.1 + seconds * 7.0)), a)
            else: c.draw_circle(glint, 2.7, Color(MINT, a), true, -1, true)
            prev = b
    if pulse > 0.1:
        var phase:= fposmod(tail + 0.92, 0.92) / 0.92
        c.draw_arc(at, 14.0 + phase * 21.0, 0.0, TAU, 30, Color(MINT, pulse * (1.0 - phase)), 3.0, true)
        if tail >= 0.0 and tail < 0.48:
            for i in 7:
                var v:= tail / 0.48
                _star(c, at + Vector2.from_angle(i * 0.898) * lerpf(13.0, 48.0, v), 7.0 * (1.0 - v), 1.0 - v)
    var roll:= lerp_angle( - 0.85, angle, smoothstep(0.02, 0.94, u))
    c.transform_ui(at, roll)
    _hand(c, fade)
    c.transform_ui()

func _arc(a: Vector2, b: Vector2, d: Vector2, t: float) -> Vector2:
    var k:= smoothstep(0.0, 1.0, t)
    return a.lerp(b, k).lerp(b.lerp(d, k), k)

func _hand(c, fade: float):

    var outline:= Color(INK, fade)
    for edge in [true, false]:
        var ink:= outline if edge else Color(PALE, fade)
        var margin:= 3.6 if edge else 0.0
        for i in 4:
            var start:= Vector2(i * 13.0, [9.0, 37.0, 40.0, 45.0][i])
            var end:= Vector2(i * 13.0, 62.0)
            var r:= 7.6 + margin
            c.draw_line(start, end, ink, r * 2.0, true)
            c.draw_circle(start, r, ink, true, -1, true)
            c.draw_circle(end, r, ink, true, -1, true)
        c.draw_line(Vector2(-16, 47), Vector2(4, 71), ink, 16.0 + margin * 2.0, true)
        c.draw_circle(Vector2(-16, 47), 8.0 + margin, ink, true, -1, true)
        c.draw_circle(Vector2(19, 63), 24.0 + margin, ink, true, -1, true)
    for i in 3:
        var x:= i * 13.0 + 6.5
        c.draw_line(Vector2(x, 36.0 + i * 4.0), Vector2(x, 48.0 + i * 3.0), Color(INK, fade * 0.75), 2.4, true)
    c.draw_rect(Rect2(-2, 78, 44, 17), outline)
    c.draw_rect(Rect2(1, 81, 38, 11), Color(MINT, fade))
    c.draw_circle(Vector2(33, 86), 2.4, outline, true, -1, true)
