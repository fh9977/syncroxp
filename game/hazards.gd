extends RefCounted

const ROCK = 0
const TREE = 1
const COLLAPSE = 2
const GULLY = 3
const ROCK_SLIDE = 4
const CRATERS = 5
const NAMES = ["Rockfall", "Fallen tree", "Road collapse", "Washout", "Rock slide", "Deep holes"]
const BLOCKS = [
    Vector4(3090.0, 1.0, 0.2, TREE),
    Vector4(4550.0, 1.0, 0.45, ROCK)]


const RELIEF = [
    Vector4(4750.0, -1.0, 0.45, COLLAPSE),
    Vector4(3370.0, -1.0, 0.2, GULLY),
    Vector4(3810.0, 0.0, 0.0, ROCK_SLIDE),
    Vector4(4210.0, -1.0, 0.45, CRATERS)]
const ALL = BLOCKS + RELIEF
const HALF_DEPTH = 1.46
const OUTER = 4.55
const VAN_HALF_LENGTH = 2.29
const VAN_HALF_WIDTH = 0.93

# Station, lateral position, diameter and exposed height in metres. The
# first stone of each group intrudes into the road. The others sit uphill
# against the shoulder. All use the same positions for drawing and impact.
const BLOCK_GROUPS = [
    [Vector4(4699.8, -1.48, 1.89, 1.21), Vector4(4701.03, -2.63, 1.51, 0.83)],
    [Vector4(4723.0, 1.35, 1.49, 0.98), Vector4(4722.55, 2.73, 1.94, 1.4),
        Vector4(4724.3, 2.11, 1.23, 0.77)],
    [Vector4(4779.2, 1.54, 2.16, 1.52), Vector4(4780.81, 2.66, 1.78, 1.14)],
    [Vector4(4811.7, -1.27, 1.53, 1.01), Vector4(4810.42, -2.45, 2.08, 1.42),
        Vector4(4812.98, -2.54, 1.42, 0.86)]
]

static func hits_stone(s: float, x: float, yaw_error: float) -> bool:
    # Closest point on the rotated body to each rounded footprint. A glancing
    # approach can clear a corner without hitting an invisible square edge.
    for group in BLOCK_GROUPS:
        if absf(group[0].x - s) > 6.0: continue
        for stone in group:
            var local := Vector2(stone.x - s, stone.y - x).rotated(-yaw_error).abs()
            var ds := maxf(0.0, local.x - VAN_HALF_LENGTH)
            var dx := maxf(0.0, local.y - VAN_HALF_WIDTH)
            var radius: float = stone.z * 0.49
            if ds * ds + dx * dx < radius * radius: return true
    return false



const BAY_START = 4631.0
const BAY_SIDE = 3.0
const BAY_ANGLE = 0.643501109
const BAY_LENGTH = 8.4
const BAY_HALF_WIDTH = 1.7
const PARKED_S = 5022.0
const PARKED_X = -7.4
const PARKED_TURN = -0.69

static func bay_uv(s: float, x: float) -> Vector2:
    var d := s - BAY_START
    var a := x - BAY_SIDE
    return Vector2(0.8 * d + 0.6 * a, -0.6 * d + 0.8 * a)

static func bay_pos(u: float, v: float) -> Vector2:
    return Vector2(BAY_START + 0.8 * u - 0.6 * v, BAY_SIDE + 0.6 * u + 0.8 * v)

static func bay_width(u: float) -> float:
    return BAY_HALF_WIDTH + 0.53 * (1.0 - smoothstep(0.0, 4.0, u))

static func bay_wall(s: float, x: float, yaw_error: float) -> bool:
    var t := sin(yaw_error)
    var r := cos(yaw_error)


    for a in [-VAN_HALF_LENGTH, 0.0, VAN_HALF_LENGTH]:
        for b in [-VAN_HALF_WIDTH, VAN_HALF_WIDTH]:
            var l: float = x + a * t + b * r
            if l <= 3.3: continue
            var uv := bay_uv(s + a * r - b * t, l)
            if uv.x >= BAY_LENGTH or absf(uv.y) > bay_width(uv.x): return true
    return false

static func _overlap(ds: float, dx: float, yaw_error: float, half_len: float, half_w: float) -> bool:
    var t := sin(yaw_error)
    var r := cos(yaw_error)
    var a := absf(t)
    var c := absf(r)
    if absf(ds) > half_len + c * VAN_HALF_LENGTH + a * VAN_HALF_WIDTH: return false
    if absf(dx) > half_w + a * VAN_HALF_LENGTH + c * VAN_HALF_WIDTH: return false
    if absf(ds * r + dx * t) > VAN_HALF_LENGTH + half_len * c + half_w * a: return false
    if absf(dx * r - ds * t) > VAN_HALF_WIDTH + half_w * c + half_len * a: return false
    return true

static func hit(s: float, x: float, yaw_error: float = 0.0) -> bool:
    if s > 4680.0 and s < 4830.0: return hits_stone(s, x, yaw_error)
    if s >= 5016.0 and x < -2.0:
        var d := Vector2(s - PARKED_S, x - PARKED_X).rotated(-PARKED_TURN)
        return _overlap(d.x, d.y, yaw_error - PARKED_TURN, VAN_HALF_LENGTH, VAN_HALF_WIDTH)
    if s > 4623.0 and s < 4645.0 and x > 0.8: return bay_wall(s, x, yaw_error)
    if s < 3084.0 or s > 4556.0: return false
    for b in BLOCKS:
        var ds = s - b.x
        if absf(ds) > 4.0: continue
        var dx = x + b.y * (OUTER + b.z) * 0.5
        if _overlap(ds, dx, yaw_error, HALF_DEPTH, (OUTER - b.z) * 0.5): return true
    return false

static func safe(s: float) -> float:
    for group in BLOCK_GROUPS:
        var centre: float = group[0].x
        if s > centre - 13.0 and s < centre + 6.0: return centre - 13.0
    for b in ALL:
        var margin = 15.0 if b.w >= COLLAPSE else 5.0
        if s > b.x - 19.0 and s < b.x + margin: return b.x - 19.0
    return s

static func warning_distance(b: Vector4) -> float:
    if b.x == 4550.0: return 39.0
    return 70.0 if b.x == 3810.0 else (45.0 if b.x < 3900.0 else 22.0)

const ROCK_LINE = [
    Vector2(4680., 0.), Vector2(4695., 1.17), Vector2(4704., 1.17),
    Vector2(4719., -1.15), Vector2(4728., -1.15), Vector2(4743., -1.65),
    Vector2(4757., -1.65), Vector2(4774., -1.19), Vector2(4784., -1.19),
    Vector2(4807., 1.19), Vector2(4816., 1.19), Vector2(4830., 0.)]

static func line(s: float) -> float:
    if s >= 4680.0 and s <= 4830.0:
        for i in range(1, ROCK_LINE.size()):
            var a: Vector2 = ROCK_LINE[i - 1]
            var b: Vector2 = ROCK_LINE[i]
            if s <= b.x: return lerpf(a.y, b.y, smoothstep(a.x, b.x, s))
    for b in ALL:
        var t = s - b.x
        var span = warning_distance(b)
        if t < -span or t > 22.0: continue
        return b.y * 1.65 * smoothstep(-span, -10.0, t) * (1.0 - smoothstep(9.0, 22.0, t))
    return 0.0
