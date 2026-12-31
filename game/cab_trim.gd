extends RefCounted

# The aperture follows the physical screen edges. The dash stays registered
# with the existing instruments and touch targets in 1800 x 810 HUD space.
var _mesh: ArrayMesh
var _margin := Vector2.ZERO
var _shell := ""
var _points := PackedVector2Array()
var _colours := PackedColorArray()
var _faces := PackedInt32Array()

func draw(ui) -> void:
    if ui.unit <= 0.0: return
    var margin: Vector2 = ui.offset / ui.unit
    var shell: String = ui.sim.profile.get("shell", "")
    if _mesh == null or shell != _shell or not margin.is_equal_approx(_margin):
        _shell = shell
        _margin = margin
        _build()
    ui.draw_mesh(_mesh, null)

# One indexed canvas mesh, built only on a size or van change. A-B and D-C
# are the two constant-colour edges of each bevel.
func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, near: Color, far: Color) -> void:
    var i := _points.size()
    _points.append_array(PackedVector2Array([a, b, c, d]))
    _colours.append_array(PackedColorArray([near, near, far, far]))
    _faces.append_array(PackedInt32Array([i, i+1, i+2, i, i+2, i+3]))

func _band(x0: float, x1: float, y0: float, y1: float, top: Color, bottom: Color) -> void:
    _quad(Vector2(x0,y0), Vector2(x1,y0), Vector2(x1,y1), Vector2(x0,y1), top, bottom)

func _edge(a: Vector2, b: Vector2, width: float, col: Color) -> void:
    var normal := (b - a).orthogonal().normalized()
    var r := normal * (width * 0.5)
    var outer := r + normal * 1.1
    var fade := Color(col, 0.0)
    _quad(a - outer, b - outer, b - r, a - r, fade, col)
    _quad(a - r, b - r, b + r, a + r, col, col)
    _quad(a + r, b + r, b + outer, a + outer, col, fade)

func _pillar(x: float, y: float, side: float, width: float, paint: Color) -> void:
    # Folded painted steel, windscreen rubber and the reflection in the glass.
    var a := Vector2(x, y)
    var b := Vector2(x, 575.0)
    var top := Vector2(side * width, 0)
    var foot := Vector2(side * width * .43, 0)
    var spans := [0., .33, .42, .58, .61, .74, .77, .83, .97, 1., 1.022, 1.14]
    var shades := [Color("#111416"), Color("#292e30"), Color("#454b4c"), Color("#181b1b"),
        paint.lightened(.2), paint, paint.darkened(.48), Color("#090c0e"), Color("#151a1b"),
        Color("#080b0c"), Color("#0c1517a0"), Color("#202d3000")]
    for i in spans.size() - 1:
        var u: float = spans[i]
        var v: float = spans[i+1]
        _quad(a + top*u, b + foot*u, b + foot*v, a + top*v, shades[i], shades[i+1])
    # A radiused corner where the upright rubber turns onto the top seal.
    var corner := a + top + Vector2(59 * side, 35)
    var start := corner
    var dx := (foot - top) / (b.y - a.y)
    var radius := 59. + absf(dx.x) * 102.
    var join := a + top * .97 + dx * 35. + Vector2(0, 35)
    for i in 8:
        var t := PI * (i + 1) / 16.
        var end := corner + Vector2(-radius * side * sin(t), 67. - 67. * cos(t))
        var below := join + (Vector2.DOWN + dx) * (end.y - start.y)
        _quad(join, below, end, start, Color("#14181a"), Color("#090c0d"))
        _edge(start, end, 3., Color("#0a0e0f"))
        start = end
        join = below

func _wiper(pivot: Vector2, span: float, rise: float) -> void:
    var joint := pivot + Vector2(span * .56, -rise)
    var elbow := pivot + Vector2(89., -4.)
    # Tapered stamped arm and the spindle boot just above the scuttle.
    _edge(elbow, joint, 7., Color("#101415"))
    _edge(elbow + Vector2(0,-2), joint + Vector2(0,-2), 1.1, Color("#576064"))
    _edge(pivot, elbow, 11., Color("#101314"))
    _edge(pivot + Vector2(0,-4), elbow + Vector2(0,-4), 1.2, Color("#565f60"))
    _quad(pivot+Vector2(-18,7), pivot+Vector2(20,7), pivot+Vector2(12,-8),
        pivot+Vector2(-11,-8), Color("#090b0c"), Color("#343b3c"))
    _edge(pivot + Vector2(-10,-8), pivot + Vector2(12,-8), 2., Color("#111516"))
    # A gently bowed blade, two spring bridges and their central clip.
    var mid := joint - Vector2(0, 6)
    var half := span * .355
    var last := mid + Vector2(-half, 8.)
    for i in 8:
        var t := (i + 1) * .25 - 1.
        var next := mid + Vector2(t * half, 8.*t*t - 2.*(t+1.))
        _edge(last, next, 4.6, Color("#080b0c"))
        _edge(last + Vector2(0,-2), next + Vector2(0,-2), .8, Color("#505659"))
        last = next
    for side in [-1., 1.]:
        var hinge := joint + Vector2(half * side * .48, 1)
        _edge(joint, hinge, 3.5, Color("#141718"))
        _edge(hinge, mid + Vector2(half * side * .75, 2.), 2.6, Color("#141718"))
        _edge(hinge, mid + Vector2(half * side * .25, -1.), 2.6, Color("#141718"))
    _band(joint.x-21., joint.x+21., joint.y-8., joint.y+5., Color("#393f40"), Color("#0b0e0f"))
    _band(joint.x-17., joint.x+14., joint.y-8., joint.y-6., Color("#626767"), Color("#272e2f"))

func _demister(x: float, side: float) -> void:
    # Recessed screen vents. The vanishing point is over the instrument pod.
    var near := Vector2(x, 573)
    var far := near + Vector2(side * 12., 19.)
    var length := Vector2(side * 265., 0)
    _quad(near, near + length, far + length, far, Color("#272d2f"), Color("#4e5659"))
    _edge(far, far + length, 1., Color("#707578"))
    for i in 14:
        var slot := near + Vector2(side * (i * 18.5 + 7.), 3.)
        var tip := slot + Vector2(side * 7.5, 12.)
        var width := Vector2(side * 13., 0)
        _quad(slot, slot + width, tip + width, tip, Color("#090c0e"), Color("#1e2527"))

func _build() -> void:
    var left := -_margin.x - 2.
    var right := 1800. - left
    var top := -_margin.y - 2.
    var paint := Color("#345a73") if _shell == "blue" else (Color("#546143") if _shell == "green" else Color("#454e52"))
    _band(left, right, top, top+29., Color("#101214"), Color("#292e30"))
    _band(left, right, top+29., top+36., Color("#0a0d0e"), Color("#15191a"))
    _band(left, right, top+36., top+91., Color("#10242636"), Color("#10242600"))
    _pillar(left, top, 1., 121., paint)
    _pillar(right, top, -1., 91., paint)

    _band(left, right, 507., 562., Color("#15212300"), Color("#15212343"))
    _wiper(Vector2(108, 562), 806., 18.)
    _wiper(Vector2(908, 562), 816., 16.)
    _band(left, right, 559., 565., Color("#101416"), Color("#202527"))
    _band(left, right, 565., 600., Color("#373d40"), Color("#555b5d"))
    _demister(489., -1.)
    _demister(1330., 1.)
    _band(left, right, 600., 612., Color("#505557"), Color("#25292b"))
    _band(left, right, 612., 622., Color("#090c0d"), Color("#1f2325"))
    _band(left, right, 622., 749., Color("#2f3436"), Color("#161a1b"))
    _band(left, right, 749., 756., Color("#101213"), Color("#282d2e"))
    _band(left, right, 756., 812. + _margin.y, Color("#15181a"), Color("#080a0b"))
    # The existing live cluster sits in a broad moulded binnacle.
    _quad(Vector2(555,565), Vector2(1281,565), Vector2(1336,814), Vector2(500,814),
        Color("#24282b"), Color("#0c0f11"))
    _quad(Vector2(560,566), Vector2(1276,566), Vector2(1308,604), Vector2(528,604),
        Color("#45494c"), Color("#151819"))
    _edge(Vector2(560,565), Vector2(1276,565), 1.1, Color("#62686a"))

    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = _points
    arrays[Mesh.ARRAY_COLOR] = _colours
    arrays[Mesh.ARRAY_INDEX] = _faces
    _mesh = ArrayMesh.new()
    _mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    _points.clear()
    _colours.clear()
    _faces.clear()
