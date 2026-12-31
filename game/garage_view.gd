extends RefCounted


const BG = preload("res://hud/Bay03.png")
const DISPLAY = preload("res://hud/BarlowCondensed_700Bold_Italic.ttf")
const PRINT = preload("res://hud/BarlowCondensed_700Bold.ttf")
const Spec = preload("res://spec.gd")
const IVORY = Color("#fff6df")
const WHITE = Color("#f1f5f6")
const MUTED = Color("#a4b5bb")
const TEAL = Color("#36dfcf")
const INK = Color("#03211f")
const HAIR = Color("#425259")
const TILE = Color("#17272d")
const PANEL = Color("#0c161b")
const DARK = Color("#071013")
const FIELDS = [
    [],
    ["engine", "displacement", "cylinders", "idle", "torque", "torque_rpm", "power", "power_rpm", "redline"],
    [],
    ["mass", "rear_percent", "wheelbase", "track", "clearance", "travel", "rim", "damping", "width", "aspect"],
    ["family", "turbo", "tread", "vc_mode", "pressure", "spring", "cg", "cd", "area", "capacity"],
    ["onset", "boost_max", "low_nm", "mid_nm"]]
var u
var origin = 0.0
var sx = 1.0
var bold
var regular
var d
var w
func number(v):
    if v is String: return v
    return str(int(v)) if float(v) == floorf(v) else ("%.3f" % v).rstrip("0").rstrip(".")
func thousands(v):
    var whole = number(v)
    return whole.left(-3) + "," + whole.right(3) if v >= 1000 and v == int(v) else whole
func transform(x = 0.0, scale_x = 1.0):
    origin = x
    sx = scale_x
    u.draw_set_transform(Vector2(x, u.pad) * u.unit, 0.0, Vector2(sx, 1.0) * u.unit)
func hit(id, r):
    if id != "": u.zones[id] = Rect2(origin + r.position.x * sx, r.position.y, r.size.x * sx, r.size.y)
func rect(x, y, width, height, tint): u.draw_rect(Rect2(x, y, width, height), tint)
func line(a, b, c, sz = 2.0): u.draw_line(a, b, c, sz, true)
func stroke(points, color, sz): u.draw_polyline(PackedVector2Array(points), color, sz, true)
func txt(s, x, y, size, tint = WHITE, f = null, align = 0, max_width = 0.0, shade = false):
    if f == null: f = bold
    var dx = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
    if max_width > 0 and dx > max_width:
        size = maxi(16, floori(size * max_width / dx))
        dx = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
    var p = Vector2(x - dx * align, y + (f.get_ascent(size) - f.get_descent(size)) * 0.5)
    if shade: u.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, 0.72))
    u.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)
func frame(r, fill, border = HAIR, k = 11.0):
    var a = r.position
    var b = r.end
    var p = PackedVector2Array([a + Vector2(k, 0), Vector2(b.x - k, a.y), Vector2(b.x, a.y + k), b - Vector2(0, k), b - Vector2(k, 0), Vector2(a.x + k, b.y), Vector2(a.x, b.y - k), a + Vector2(0, k)])
    u.draw_colored_polygon(p, fill)
    p.append(p[0])
    u.draw_polyline(p, border, 1.7, true)
func button(id, title, x, y, width, h = 75.0, primary = false):
    var r = Rect2(x, y, width, h)
    hit(id, r)
    var fill = TEAL if primary else Color("#163436")
    if u.hold == id: fill = fill.lightened(0.23)
    rect(x + 7, y + h - 3, width - 14, 8, Color(0, 0, 0, 0.33))
    frame(r, fill, Color("#74fff0") if primary else Color("#528888"))
    txt(title, r.get_center().x, y + h * 0.49, 36 if primary else 33, INK if primary else WHITE, PRINT, 0.5, width - 22.0)
func arrow(x, y, dir):
    stroke([Vector2(x - dir * 8, y - 13), Vector2(x + dir * 5, y), Vector2(x - dir * 8, y + 13)], IVORY, 5.0)
func paint(control):
    u = control
    bold = u.ui.bold
    regular = u.ui.font
    d = u.d
    w = u.split
    u.zones.clear()
    transform()
    rect(0, -u.pad, u.width, 810 + u.pad * 2, DARK)
    var sc = maxf(w / BG.get_width(), (810.0 + 2 * u.pad) / BG.get_height())
    var img = BG.get_size() * sc
    u.draw_texture_rect(BG, Rect2((Vector2(w, 810) - img) * 0.5, img), false, Color(0.86, 0.9, 0.91))
    for i in 20:
        rect(0, -u.pad + i * 8, w, 8, Color(0, 0, 0, 0.52 * (1 - i * 0.05)))
        rect(0, 810 + u.pad - 10 * (i + 1), w, 10, Color(0, 0, 0, 0.79 * (1 - i * 0.05)))
    u.draw_texture_rect(u.bay.get_texture(), Rect2(0, 0, w, 810), false)
    arrow(61, 68, -1)
    var title = "GARAGE" if not u.draft else ("NEW VAN" if u.index < 0 else "EDIT VAN")
    txt(title, 95, 65, 76, IVORY, DISPLAY, 0, w - 430, true)
    hit("back", Rect2(0, 0, 355, 122))
    if not u.draft and u.fleet.rows.size() > 1:
        frame(Rect2(w - 292, 29, 258, 78), Color("#071318e6"), Color("#638688"))
        for i in 2:
            arrow(w - 251 + i * 177, 68, 2 * i - 1)
            hit("next" if i else "prev", Rect2(w - 302 + 139 * i, 17, 138, 106))
        txt("%02d  /  %02d" % [u.index + 1, u.fleet.rows.size()], w - 163, 67, 31, WHITE, PRINT, 0.5)
    elif u.draft and not u.visual.stock:
        button("turn", "Turn model 90°", w - 256, 31, 226, 67)
    var y = 752
    if u.draft:
        txt("Drag to rotate", w * 0.255, y, 32, WHITE, DISPLAY, 0.5, w * 0.34, true)
        rect(w * 0.48, y - 18, 2, 36, Color(WHITE, 0.61))
        txt("Tap van to load GLB", w * 0.716, y, 32, TEAL, DISPLAY, 0.5, w * 0.38, true)
        hit("model", Rect2(w * 0.48, 710, w * 0.52, 100))
    else:
        txt("Drag to rotate", w * 0.5, y, 34, WHITE, DISPLAY, 0.5, 0, true)
        for i in [-1.0, 1.0]:
            var p = Vector2(w * 0.5 + i * 134, y + 2.0)
            line(p - Vector2(i * 32, 0), p, IVORY, 3)
            stroke([p + Vector2(-i * 10, -8), p, p + Vector2(-i * 10, 8)], IVORY, 3.0)
    hit("rotate", Rect2(0, 0, w, 810))
    transform(w, u.panel_w / 780.0)
    rect(0, -u.pad, 780, 810 + u.pad * 2, PANEL)
    rect(0, -u.pad, 3, 810 + u.pad * 2, Color("#557075"))
    for i in 20: rect(3, 4 * i, 770, 4, Color(0.32, 0.69, 0.69, 0.08 * (1 - i * 0.05)))
    heading()
    match u.tab:
        0: overview()
        2: gearing()
        _: fields()
    footer()
    transform()
    if u.dialog != "":
        u.zones.clear()
        modal()
    if u.note_age > 0.0:
        var span = w - 100
        var yy = 630.0 if u.dialog == "" else 725.0
        var x = 50.0 if u.dialog == "" else (u.width - span) * 0.5
        frame(Rect2(x, yy, span, 68), Color("#071419f8"), TEAL)
        txt(u.note, x + span * 0.5, yy + 33, 26, WHITE, bold, 0.5, span - 36)
    if u.importing and u.bridge:
        u.zones.clear()
        frame(Rect2(u.width * 0.5 - 250.0, 338, 500, 108), DARK, TEAL)
        txt("Opening your GLB…", u.width * 0.5, 392, 34, WHITE, bold, 0.5)
    u = null

func heading():
    var active = not u.draft and d == u.ui.sim.profile
    var editable = u.draft
    txt(d.name if editable else d.name.to_upper(), 39, 63, 73, IVORY, DISPLAY, 0, 530 if active else 618)
    if editable:
        hit("set_name", Rect2(18, 5, 738, 101))
        var a = Vector2(691, 79)
        line(a, a + Vector2(32, -32), TEAL, 12)
        line(a + Vector2(36, -36), a + Vector2(42, -42), TEAL, 12)
        u.draw_colored_polygon(PackedVector2Array([a + Vector2(-9, 9), a - Vector2(5, 5), a + Vector2(5, 5)]), TEAL)
    elif active:
        stroke([Vector2(604, 58), Vector2(615, 70), Vector2(641, 43)], TEAL, 6.0)
        txt("Active", 742, 56, 36, TEAL, DISPLAY, 1)
    txt(d.model, 41, 127, 29, WHITE, bold, 0, 687 if editable else 697)
    if editable:
        hit("set_model", Rect2(18, 106, 738, 57))
        txt("›", 733, 125, 40, TEAL, PRINT, 1)
    rect(36, 218, 704, 2, HAIR)
    for i in 6:
        var x = 37 + 117 * i
        txt(["Van", "Engine", "Gears", "Body", "Setup", "Tune"][i], x + 58, 186, 28, WHITE if i == u.tab else MUTED, PRINT, 0.5, 112)
        hit("tab_" + str(i), Rect2(x, 158, 117, 73))
        if i == u.tab: rect(x + 8, 215, 100, 7, TEAL)

func overview():
    var tyre = "%s%s R%s" % [number(d.width), "" if d.aspect == 80 else "/" + number(d.aspect), number(d.rim)]
    if Spec.has_ko2(d): tyre = "KO2  ·  LT215/70R16  100/97R  C"
    var output = "%s kW  /  %s Nm" % [number(d.power), number(d.torque)]
    if d.has("factory_ps") and d.power == 80.9 and d.engine == "1.9 TDI AFN":
        output = "110 PS  ·  " + output
    var items = [["Engine", d.engine], ["Power / Torque", output], ["Tyres", tyre], ["Weight", "%s kg" % thousands(d.mass)], ["Ground clearance", "%s mm" % number(d.clearance)], ["4th at 4,500 rpm", "%.1f km/h" % Spec.speed4500(d)]]
    for i in items.size():
        var y = 267 + 68 * i
        txt(items[i][0], 40, y, 27, MUTED, bold, 0, 284)
        txt(items[i][1], 739, y, 31, TEAL if i == 5 else WHITE, bold, 1, 392)
        rect(40, y + 34, 700, 1.3, HAIR)
        if u.draft: hit(["tab_1", "tab_1", "tab_3", "set_mass", "set_clearance", "tab_2"][i], Rect2(40, y - 33, 700, 66))

func fields():
    var items = FIELDS[u.tab]
    for i in items.size():
        var k = items[i]
        var x = 39 + 358 * (i % 2)
        var r = Rect2(x, 238 + 86 * floori(i / 2.0), 344, 78)
        frame(r, Color("#1b3036") if u.draft else TILE, Color("#456467") if u.draft else Color("#2c3a40"), 7)
        txt(u.TITLES[k], x + 16, r.position.y + 19, 22, MUTED)
        var unit = u.UNITS.get(k, "")
        var value = thousands(d[k]) if k in ["mass", "displacement", "torque_rpm", "power_rpm", "redline", "wheelbase", "track"] else number(d[k])
        value += (" " + unit if unit != "" else "")
        if k in Spec.EXTRA and k not in Spec.MODES and d[k] == 0.0: value = "Auto"
        txt(value, x + 16, r.position.y + 51, 32, WHITE, PRINT, 0, 286)
        if u.draft:
            txt("›", x + 324, r.position.y + 40, 32, TEAL, PRINT, 1)
            hit(k if k in Spec.MODES else "set_" + k, r)
    if u.tab == 5:
        txt("Zero uses automatic tuning. Midpoint is between idle and peak torque RPM.", 390, 444, 23, MUTED, PRINT, 0.5, 690)
        txt("Engine presets replace engine and tune values only.", 390, 505, 28, WHITE, PRINT, 0.5, 690)
        if u.draft:
            button("jx", "1.6 TD  /  JX", 39, 552, 340, 85, true)
            button("afn", "1.9 TDI  /  AFN", 396, 552, 340, 85, true)
        else: txt("Edit a van to apply a preset.", 390, 591, 32, TEAL, PRINT, 0.5)
    if u.tab == 1:
        txt("4th at 4,500 rpm", 569, 601, 22, MUTED, bold, 0.5)
        txt("%.1f km/h" % Spec.speed4500(d), 569, 636, 32, TEAL, PRINT, 0.5)

func gearing():
    var layout = ["R", "1", "3", "G", "2", "4"]
    for i in 6:
        var k = layout[i]
        var r = Rect2(40 + 239 * (i % 3), 253 + 108 * floori(i / 3.0), 222, 88)
        frame(r, TILE, Color("#648586") if u.draft else HAIR)
        txt(k, r.position.x + 28, r.position.y + 43, 48, TEAL, DISPLAY)
        txt("%.2f" % d[k], r.end.x - 27, r.position.y + 43, 43, WHITE, PRINT, 1)
        if u.draft: hit(k if k in Spec.MODES else "set_" + k, r)
    rect(40, 479, 700, 1.4, HAIR)
    txt("Final drive", 40, 519, 27, MUTED)
    if d.has("direct_final"):
        if u.draft:
            var r = Rect2(512, 486, 226, 69)
            frame(r, TILE, HAIR, 7)
            hit("set_direct_final", r)
            txt("›", 719, 519, 32, TEAL, PRINT, 1)
        elif d["3"] == 1.14 and d["4"] == 0.73:
            txt("Weddle HD  ·  3rd & 4th", 396, 519, 25, MUTED, PRINT, 0.5)
        txt(number(Spec.final_drive(d)) + " : 1", 683 if u.draft else 736, 519, 34, WHITE, PRINT, 1)
    else:
        for i in 2:
            var k = "crown" if i == 0 else "pinion"
            var x = 267 + 144 * i
            var r = Rect2(x, 486, 107, 69)
            if u.draft:
                frame(r, TILE, Color("#648586"), 7)
                hit(k if k in Spec.MODES else "set_" + k, r)
            txt(number(d[k]), r.get_center().x, 519, 35, WHITE, PRINT, 0.5)
        txt("/", 392, 520, 30, MUTED, PRINT, 0.5)
        txt("%.3f" % (d.crown / d.pinion), 736, 519, 31, WHITE, bold, 1)
    rect(40, 562, 700, 1.5, HAIR)
    if Spec.has_ko2(d):
        var rpm = 65.0 * float(d.revs_mile) * d["4"] * Spec.final_drive(d) / 60.0
        txt("4th at 65 mph", 40, 602, 28, MUTED)
        txt(thousands(roundi(rpm)) + " rpm", 736, 602, 35, TEAL, bold, 1)
    else:
        txt("4th at 4,500 rpm", 40, 602, 28, MUTED)
        txt("%.1f km/h" % Spec.speed4500(d), 736, 602, 35, TEAL, bold, 1)
    rect(40, 644, 700, 1.5, HAIR)

func footer():
    if u.draft:
        button("cancel", "Cancel", 40, 682, 254, 89)
        button("save", "Save Van", 313, 682, 427, 89, true)
        return
    var active = d == u.ui.sim.profile
    if u.index < u.fleet.BUILT_INS and active:
        button("new", "+   Create New Van", 40, 682, 700, 89, true)
    elif u.index < u.fleet.BUILT_INS:
        button("new", "+  Create New Van", 40, 682, 351, 89)
        button("choose", "Use " + d.name, 408, 682, 332, 89, true)
    else:
        button("new", "+  Create New Van", 40, 682, 263, 89, active)
        button("edit", "Edit", 319, 682, 137 if not active else 421, 89)
        if not active: button("choose", "Use Van", 473, 682, 267, 89, true)

func modal():
    rect(0, -u.pad, u.width, 810 + 2 * u.pad, Color(0, 0, 0, 0.69))
    var mid = u.width * 0.5
    if u.dialog == "number":
        frame(Rect2(mid - 341, 55, 682, 653), PANEL, Color("#5b8889"), 16)
        var limits = Spec.bounds(u.chosen)
        txt(u.TITLES[u.chosen], mid - 300, 103, 43, IVORY, DISPLAY, 0, 324)
        txt("%s – %s %s" % [number(limits.x), number(limits.y), u.UNITS.get(u.chosen, "")], mid + 298, 104, 25, MUTED, bold, 1, 280)
        frame(Rect2(mid - 300, 151, 600, 89), TILE, TEAL)
        txt(u.typed, mid, 194, 57, TEAL if u.selected_all else WHITE, PRINT, 0.5)
        if u.chosen == "travel" and u.typed.is_valid_float():
            var total := roundi(float(u.typed))
            var bump := roundi(total * 75.0 / 170.0)
            txt("%d mm bump   /   %d mm droop" % [bump, total - bump], mid, 744, 26, IVORY, PRINT, 0.5)
        for i in 12:
            var key = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "del"][i]
            button("digit_" + key, "Del" if key == "del" else key, mid - 300 + (i % 3) * 204, 260 + floori(i / 3.0) * 84, 192, 72)
        button("close", "Cancel", mid - 300, 610, 218)
        button("apply", "Apply", mid - 68, 610, 368, 75, true)
    elif u.dialog == "text":
        frame(Rect2(mid - 482, 20, 964, 215), PANEL, Color("#5b8889"), 15)
        txt(u.TITLES[u.chosen], mid - 438, 68, 43, IVORY, DISPLAY)
        button("close", "Cancel", mid + 252, 38, 187, 59)
        button("apply", "Apply", mid + 252, 117, 187, 77, true)
    else:
        var commit = u.dialog == "save_restart"
        var reset = u.dialog == "switch" or commit
        frame(Rect2(mid - 407, 230, 814, 350), PANEL, TEAL)
        txt("Save and restart?" if commit else ("Change van?" if reset else "Discard changes?"), mid, 296, 54, IVORY, DISPLAY, 0.5)
        txt((("Start free practice with " if u.ui.sim.circuit else "This restarts the current drive with ") + d.name + ".") if reset else "Your saved vans will stay as they are.", mid, 380, 28, WHITE, bold, 0.5, 745)
        button("close", "Cancel" if reset else "Keep editing", mid - 357, 456, 338)
        button("commit" if commit else ("confirm" if reset else "discard"), "Save and restart" if commit else ("Restart drive" if reset else "Discard"), mid + 15, 456, 342, 75, true)
