extends RefCounted

var selected = -1
var from_drive = false
const INK = Color("#102829")
const BACK = Color("#102323")
const RULE = Color("#48605c")
const LIGHT = Color("#c3d1bd")
const PAPER = Color("#fff1cc")
const WHITE = Color("#fffcf2")
const GOLD = Color("#ffbd57")

func colour(value):
    if value >= 75.0: return Color("#ff795c")
    if value >= 50.0: return GOLD
    return Color("#72dab0")

func plan(c, values, part):


    var edge = Color("#b4c3ad")
    var hull = PackedVector2Array([Vector2(347, 317), Vector2(369, 291), Vector2(718, 291), Vector2(740, 308), Vector2(740, 464), Vector2(718, 481), Vector2(369, 481), Vector2(347, 455), Vector2(347, 317)])
    c.draw_polyline(hull, WHITE if part == 7 else (colour(values[7]) if values[7] > 0.0 else RULE), 4.0, true)
    for y in [336, 436]:
        c.draw_line(Vector2(373, y), Vector2(710, y), RULE, 6.0, true)
        c.draw_line(Vector2(486, y - 8), Vector2(569, y - 8), RULE, 2.0)
        c.draw_line(Vector2(486, y + 8), Vector2(569, y + 8), RULE, 2.0)
    c.draw_line(Vector2(419, 386), Vector2(701, 386), edge, 6.0, true)
    for a in 2:
        var x = 420 + 227 * a
        c.draw_line(Vector2(x, 308), Vector2(x, 466), edge, 5.0, true)
        for s in [-1, 1]:
            var y = 386 + s * 77
            c.draw_rect(Rect2(x - 39, y - 15, 78, 30), INK)
            c.draw_rect(Rect2(x - 39, y - 15, 78, 30), edge, false, 3.0)
            for j in range(-30, 36, 10): c.draw_line(Vector2(x + j - 3, y - 12), Vector2(x + j + 3, y + 12), RULE, 2.0)
            var axle = Vector2(x, 386 + s * 40)
            c.draw_circle(axle, 14.0, colour(values[a + 5]), true, -1, true)
            c.draw_circle(axle, 7.0, INK, true, -1, true)
            if part == a + 5: c.draw_arc(axle, 19.0, 0, TAU, 36, WHITE, 3.0, true)
    var locations = [Vector2(698, 386), Vector2(587, 386), Vector2(420, 386), Vector2(647, 386), Vector2(473, 386)]
    for i in locations.size():
        var p = locations[i]
        var tint = colour(values[i])
        if i in [2, 3]:
            c.draw_circle(p, 19.0, tint, true, -1, true)
            c.draw_circle(p, 10.0, INK, true, -1, true)
            c.draw_circle(p, 5.0, tint, true, -1, true)
        else:
            var r = [Vector2(37, 66), Vector2(47, 40), null, null, Vector2(38, 28)][i]
            c.draw_rect(Rect2(p - r * 0.5, r), tint)
            for j in [-1, 0, 1]:
                var d = Vector2(j * 8, 0)
                c.draw_line(p + d - Vector2(0, r.y * 0.35), p + d + Vector2(0, r.y * 0.35), INK, 3.0)
        if i == part: c.draw_arc(p, 42.0 if i == 0 else 29.0, 0, TAU, 56, WHITE, 3.0, true)
    c.type_at(c.PRINT, "FRONT", 383, 508, 21, LIGHT)
    c.type_at(c.PRINT, "REAR", 706, 508, 21, LIGHT)


    var van_name = c.sim.profile.name.to_upper()
    var width = c.DISPLAY.get_string_size(van_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
    var px = mini(24, floori(212.0 * 24.0 / maxf(1.0, width)))
    c.type_at(c.DISPLAY, van_name if px >= 16 else "SYNCRO", 545, 508, px if px >= 16 else 24, PAPER)

func draw(c):
    var sim = c.sim
    var damage = sim.damage
    var finish = sim.complete
    var now = damage.values
    var record = sim.damage_record
    var values = record if finish else now
    var chosen = values.find(values.max()) if selected < 0 else selected
    c.panel(Rect2(284, 26, 1232, 758), BACK)
    c.draw_rect(Rect2(307, 128, 1186, 3), GOLD)
    if finish: c.flag(327, 63, 10, 8)
    var title := "DAMAGE REPORT"
    if finish: title = "PRACTICE RESULT" if c.training else "RACE RESULT"
    c.type_at(c.DISPLAY,title,427 if finish else 328,80,54,PAPER,true)
    var activity = "TUTORIAL" if sim.circuit else c.training_label().to_upper()
    var failed = sim.circuit and c.werk.briefing.active and c.werk.briefing.disqualified
    if not failed:
        var line = activity if sim.circuit else activity+"    /    "+c.book.name_for_mode().to_upper()
        c.fitted(line,1001,64,395,25,LIGHT,false)
        var detail := "Paused"
        if finish:
            detail = "New practice best" if c.training else "New race record"
            if not c.pb:
                var entry: Dictionary = c.book.record(c.race_group(),int(sim.finish_at))
                detail = "Best    "+c.formatted(entry.time)+"    /    "+entry.van if not entry.is_empty() else "Finished"
        elif damage.fatal>=0: detail = "Recovery required"
        c.fitted(detail,1001,99,395,26,WHITE,false)
    c.fitted(c.formatted(sim.elapsed),1347,77,258,56,GOLD,false)
    var info = [
        ["DRIVING TIME", c.formatted(maxf(0.0, sim.elapsed - sim.penalty))],
        ["RECOVERY   ×%d"%sim.recoveries, "+%d s"%roundi(sim.RECOVERY_COST*sim.recoveries)],
        ["DAMAGE   %d%%"%sim.incurred_points(), "+%d s"%sim.damage_seconds],
        ["TOTAL PENALTY", "+%d s"%roundi(sim.penalty)],
        ["TOP SPEED", "%d km/h"%roundi(sim.max_speed)],
        ["COOLANT", "CRITICAL" if sim.max_heat>=120 else ("HOT" if sim.max_heat>=100 else "NORMAL")]]
    for i in info.size():
        var x = 406+197*i
        c.fitted(info[i][0],x,154,181,22,LIGHT,false)
        c.fitted(info[i][1],x,189,183,33,GOLD if i==3 else WHITE,false)
        if i>0: c.draw_line(Vector2(x-98,145),Vector2(x-98,205),RULE,2.)
    c.draw_rect(Rect2(307, 220, 1186, 2), RULE)
    c.type_at(c.PRINT, "DAMAGE REPORT" if finish else "UNDERCARRIAGE", 544, 250, 28, PAPER)
    plan(c, values, chosen)
    c.type_at(c.PRINT, "SELECT A COMPONENT", 800, 249, 22, LIGHT, true)
    c.type_at(c.PRINT, "FINISH" if finish else "NOW", 1322, 249, 22, LIGHT)
    c.type_at(c.PRINT, "PEAK", 1436, 249, 22, LIGHT)
    for i in damage.names.size():
        var y = 288 + 39 * i
        var row = Rect2(778, y - 19, 708, 38)
        c.zones["part%d" % i] = row
        if chosen == i:
            c.draw_rect(row, Color("#294745"))
            c.draw_rect(Rect2(778, y - 19, 5, 38), GOLD)
        else: c.draw_line(Vector2(778, y + 19), Vector2(1486, y + 19), Color("#203a39"), 1.0)
        c.type_at(c.PRINT, damage.names[i], 800, y, 26, WHITE, true)
        var tint = colour(values[i])
        c.draw_rect(Rect2(1048, y - 6, 198, 12), Color("#465955"))
        if values[i] > 0.0: c.draw_rect(Rect2(1048, y - 6, 1.98 * values[i], 12), tint)
        for tick in [1, 2, 3]: c.draw_rect(Rect2(1048 + 49.5 * tick, y - 6, 2, 12), BACK)
        c.type_at(c.PRINT, "<1%" if 0.0 < now[i] and now[i] < 1.0 else "%d%%" % floori(now[i]), 1322, y, 26, colour(now[i]))
        c.type_at(c.PRINT, "<1%" if 0.0 < record[i] and record[i] < 1.0 else "%d%%" % floori(record[i]), 1436, y, 26, colour(record[i]))
    c.draw_rect(Rect2(307, 587, 1186, 2), RULE)
    var cause = sim.cause_record[chosen] if finish else damage.causes[chosen]
    if cause == "": cause = "No damage"
    c.type_at(c.PRINT, damage.names[chosen].to_upper() + "    /    " + cause.to_upper(), 334, 617, 25, colour(values[chosen]), true)
    c.type_at(c.PRINT, damage.tips[chosen], 334, 650, 25, WHITE, true)
    c.type_at(c.PRINT,"Damage and peak values",1321,619,22,LIGHT)
    c.type_at(c.PRINT,"include earlier repairs.",1321,647,22,LIGHT)
    if finish:
        c.button("home", "Main Menu", 318, 684, 370)
        c.button("splits", "Split times", 715, 684, 370)
        c.button("restart", "Run again", 1112, 684, 370, true)
    else:
        if not sim.circuit and damage.fatal>=0: c.button("recover","Recovery",436,684,438,true)
        else: c.button("resume","Resume",436,684,438,true)
        c.button("back","Back to pause",926,684,438)
        if failed:
            c.photo("guide", Rect2(1636, 79, 122, 139))
            var r = Rect2(774, 38, 470, 78)
            c.panel(r, Color("#fff9e9"))
            c.label("You've been disqualified as a driver", r.get_center(), 23, Color("#152023"), true, 0)
