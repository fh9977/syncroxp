extends RefCounted

const INK = Color("#101b20ed")
const PAPER = Color("#fff9e7")
const DONE = Color("#ffba4d")
const CAR = Color("#ee4027")
const SKIPPED = Color("#829499")
const VALLEY = 300
const CLIMB = 1700
const FOREST = 3000
const MUD = 3900
const AXLE = 4400
const ROCK = 4680
const SPLITS = [VALLEY, 1000, CLIMB, 2400, FOREST, MUD, AXLE, ROCK]
const SAMPLE = 5
const MAP = Rect2(596, 55, 608, 50)
var path := PackedVector2Array()
var mapped_finish := -1.0

func stage_name(s: float) -> String:
    if s >= ROCK: return "Rock Crawl"
    if s >= AXLE: return "Axle trail"
    if s >= MUD: return "Mud & water"
    if s >= FOREST: return "Forest road"
    if s >= CLIMB: return "Switchbacks"
    return "Village" if s < VALLEY else "Valley Sprint"

func build(road, finish: float):
    path.clear()
    mapped_finish = finish
    # Rotate the mountain section along the bisector of the two approach
    # headings. This keeps the switchbacks legible in a shallow HUD strip.
    var join: Vector2 = road.flat(CLIMB if finish > VALLEY else 0)
    var angle := 0.5 * angle_difference(road.heading(CLIMB), road.heading(1910.0))
    var uphill := Vector2(sin(angle), -cos(angle))
    var across := Vector2(cos(angle), sin(angle))
    var crest: Vector2 = road.flat(FOREST)
    var join_to_crest := crest - join
    var forest_start := Vector2(join_to_crest.dot(uphill), -join_to_crest.dot(across))
    var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
    for station in range(0, int(finish) + 1, SAMPLE):
        var d: Vector2 = road.flat(float(station)) - join
        var p := Vector2(-d.y * 0.26, d.x * 1.45)
        if station >= FOREST:
            # The forest runs north again. Keep its bends and the six
            # hairpins visible in the same shallow strip.
            d -= join_to_crest
            p = forest_start + Vector2(-d.y * 0.36, d.x * 1.75 + d.y * 0.094)
        elif station >= CLIMB:
            p = Vector2(d.dot(uphill), -d.dot(across))
        bounds = bounds.expand(p)
        path.append(p)
    var scale_x := MAP.size.x / maxf(bounds.size.x, 1.0)
    var scale_y := minf(2.0 * scale_x, MAP.size.y / maxf(bounds.size.y, 1.0))
    for i in path.size():
        path[i] = MAP.get_center() + (path[i] - bounds.get_center()) * Vector2(scale_x, scale_y)

func draw(hud: Control, s: float):
    var finish: float = hud.sim.finish_at
    if path.is_empty() or finish != mapped_finish: build(hud.sim.road, finish)
    s = clampf(s, 0., finish)
    var index := clampi(floori(s / SAMPLE), 0, path.size() - 2)
    var p := path[index].lerp(path[index + 1], s / SAMPLE - index)
    var first := clampi(floori(hud.start_at / SAMPLE), 0, path.size() - 1)
    hud.draw_polyline(path, INK, 10.0, true)
    hud.draw_polyline(path, PAPER, 4.8, true)
    if first > 0:
        hud.draw_polyline(path.slice(0, first + 1), SKIPPED, 4.8, true)
    if index >= first:
        var driven := path.slice(first, index + 1)
        if driven[-1] != p: driven.append(p)
        if driven.size() > 1: hud.draw_polyline(driven, DONE, 5.0, true)
    hud.draw_circle(path[0], 7.0, INK, true, -1, true)
    hud.draw_circle(path[0], 4.5, SKIPPED if first > 0 else DONE, true, -1, true)
    for gate in SPLITS:
        if gate >= finish: break
        var c := path[floori(float(gate) / SAMPLE)]
        var tint := SKIPPED if gate < hud.start_at else (DONE if s >= gate else PAPER)
        hud.draw_circle(c, 8.5, INK, true, -1, true)
        hud.draw_circle(c, 5.5, tint, true, -1, true)
    var end := path[-1]
    # Keep the flag clear of the last uphill leg.
    var flag_base := end + Vector2.RIGHT * 17.0
    hud.draw_line(end, flag_base, INK, 5.0, true)
    hud.draw_line(flag_base, flag_base + Vector2.UP * 32.0, INK, 5.0, true)
    hud.draw_rect(Rect2(flag_base + Vector2(-2, -34), Vector2(29, 20)), INK)
    hud.flag(flag_base.x, flag_base.y - 32, 5.0, 5)
    hud.draw_circle(p, 13.5, INK, true, -1, true)
    hud.draw_circle(p, 10.8, PAPER, true, -1, true)
    hud.draw_circle(p, 7.5, CAR, true, -1, true)
