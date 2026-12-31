extends SubViewport

# The workshop lives in its own world. Only the instruments and the shop
# motor share inputs with this visualisation. All dimensions are metres.
const Coach = preload("res://coachwork.gd")
const Spec = preload("res://spec.gd")
const DRUM = 0.207
const DECK = 0.785
const INK = Color("#152126")
const BLACK = Color("#0b1317")
const TEAL = Color("#1d6c6b")
const JADE = Color("#359c95")
const LIGHT = Color("#a8babc")
const METAL = Color("#58696e")
const RUBY = Color("#af3528")
const GOLD = Color("#efad47")
const IVORY = Color("#efe5c8")
const SIDE = Vector3.RIGHT
const UP = Vector3.UP
const BACK = Vector3.BACK

# Batch geometry by moving part. A strip of tread plate, tools and fasteners
# can all share one surface instead of hundreds of individual draw calls.
class Parts:
    var st = SurfaceTool.new()
    func _init():
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
    func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color):
        st.set_normal((c-a).cross(b-a).normalized())
        st.set_color(tint)
        st.add_vertex(a)
        st.add_vertex(b)
        st.add_vertex(c)
        st.add_vertex(a)
        st.add_vertex(c)
        st.add_vertex(d)
    func face(p: Vector3, u: Vector3, v: Vector3, tint: Color):
        quad(p-u-v,p-u+v,p+u+v,p+u-v,tint)
    func box(p: Vector3, dims: Vector3, tint: Color, axes := Basis.IDENTITY):
        var x := axes.x * (0.5*dims.x)
        var y := axes.y * (0.5*dims.y)
        var z := axes.z * (0.5*dims.z)
        face(p+x,y,z,tint)
        face(p-x,z,y,tint)
        face(p+y,z,x,tint)
        face(p-y,x,z,tint)
        face(p+z,x,y,tint)
        face(p-z,y,x,tint)
    func rod(a: Vector3, b: Vector3, r: float, tint: Color, steps:=12):
        var axis := (b-a).normalized()
        var u := axis.cross(Vector3.UP if absf(axis.y)<0.94 else Vector3.BACK).normalized()*r
        var v := axis.cross(u)
        var p := u
        for i in steps:
            var theta := TAU * (i+1) / steps
            var q := u*cos(theta) + v*sin(theta)
            quad(a+p,b+p,b+q,a+q,tint)
            st.set_normal(-axis)
            st.add_vertex(a)
            st.add_vertex(a+p)
            st.add_vertex(a+q)
            st.set_normal(axis)
            st.add_vertex(b)
            st.add_vertex(b+q)
            st.add_vertex(b+p)
            p = q
    func mesh(glow:=false, alloy:=false):
        var mat := StandardMaterial3D.new()
        mat.vertex_color_use_as_albedo = true
        mat.vertex_color_is_srgb = true
        mat.roughness = 0.47 if alloy else 0.81
        mat.metallic = 0.28 if alloy else 0.05
        if glow: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        st.set_material(mat)
        return st.commit()

var camera := Camera3D.new()
var platform := Node3D.new()
var vehicle: Node3D
var rollers := []
var hubs := []
var rams := []
var _hub_basis := []
var _angles := PackedFloat32Array([0.,0.,0.,0.])
var _drum_angles := PackedFloat32Array([0.,0.,0.,0.])
var _bench_bounds := PackedVector3Array()
var _ground_bounds := PackedVector3Array()
var _pivot := Vector3.ZERO
var _pin := Vector3.ZERO
var _radius := 0.0
var _length := 0.0
var _width := 0.0
var _track := 0.0
var _halfbase := 0.0
var _angle := 0.0
var _last_frame := -1.0
var _last_size := Vector2i.ZERO
var _shadow: MeshInstance3D

func _put(parent: Node, shape: Mesh, tag: String, at := Vector3.ZERO) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.mesh = shape
    item.name = tag
    item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    item.position = at
    parent.add_child(item)
    return item

func setup(spec: Dictionary, fleet):
    own_world_3d = true
    size = Vector2i(900,500)
    render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
    msaa_3d = Viewport.MSAA_DISABLED
    handle_input_locally = false
    var coach = Coach.new(fleet)
    if not coach.prepare(spec):
        # A vanished custom GLB must not block its stored mechanical setup.
        coach.prepare(Spec.stock())
    platform.name = "TiltingBed"
    add_child(platform)
    vehicle = coach.build(spec,true)
    platform.add_child(vehicle)
    var body = vehicle.get_node("Body")
    var raw: AABB = body.get_aabb() if body is MeshInstance3D else body.get_meta("envelope")
    var shell: AABB = body.transform * raw
    _halfbase = float(spec.wheelbase)*0.0005
    _track = float(spec.track)*0.0005
    _radius = Spec.radius(spec)
    _length = maxf(maxf(absf(shell.position.z), shell.end.z)+0.29,_halfbase+_radius+0.48)
    _width = maxf(_track + float(spec.width)*0.0005 + 0.29, maxf(absf(shell.position.x),shell.end.x)+0.09)
    _pivot = Vector3(0,-0.37,_length-0.24)
    _pin = _pivot + UP*DECK
    _lighting()
    _room()
    _frame()
    _pistons()
    var drum_mesh = _drum()
    for i in 4:
        var hub = vehicle.get_node(Coach.NAMES[i])
        hubs.append(hub)
        _hub_basis.append(hub.basis)
        rollers.append(_put(platform,drum_mesh,"Roller"+Coach.NAMES[i],Vector3(hub.position.x,-DRUM,hub.position.z)))
    var aabb := AABB(Vector3(-_width,-.46,-_length),Vector3(2*_width,.46,2*_length))
    for i in 8:
        _bench_bounds.append(aabb.get_endpoint(i))
        _bench_bounds.append(shell.get_endpoint(i))
    for sign_x in [-1.,1.]:
        for sign_z in [-1.,1.]:
            _ground_bounds.append(Vector3(sign_x*_width,0,sign_z*_length))
    add_child(camera)
    camera.fov = 26.0
    camera.near = 0.16
    camera.far = 55.
    camera.current = true
    pose(0.,0.,[0.,0.,0.,0.])

func _lighting():
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#455860")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#d6e6ee")
    env.ambient_light_energy = 0.7
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.tonemap_white = 5.0
    env.tonemap_exposure = 1.02
    env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
    var world := WorldEnvironment.new()
    world.environment = env
    add_child(world)
    for key in [true,false]:
        var lamp := DirectionalLight3D.new()
        lamp.light_color = Color("#fff1d9") if key else Color("#ceeaff")
        lamp.light_energy = 1.94 if key else 1.12
        lamp.shadow_enabled = false
        add_child(lamp)
        lamp.look_at(Vector3(-.86,-1.,.62) if key else Vector3(.65,-.54,-.68))

func _room():
    var shell := Parts.new()
    var bulbs := Parts.new()
    # Two-tone poured concrete, steel pillars and a high strip of glazing.
    var wall := -4.1
    shell.box(Vector3(0,-.07,0),Vector3(13,.14,32),Color("#727c7e"))
    shell.box(Vector3(wall-.08,4,0),Vector3(.15,8,32),Color("#92968e"))
    shell.box(Vector3(wall,.69,0),Vector3(.06,1.38,32),Color("#2d5558"))
    shell.box(Vector3(wall+.035,1.43,0),Vector3(.015,.076,32),Color("#ce9445"))
    shell.box(Vector3(wall+.04,.086,0),Vector3(.04,.17,32),INK)
    for k in range(-6,7):
        shell.face(Vector3(.6,.001,2*k), BACK*.007,SIDE*4.55,METAL)
        shell.face(Vector3(2*k,.001,0), SIDE*.007,-BACK*11,METAL)
    # Fixture locations across the far wall are offset to centre a bay
    # behind the van when looking from the front three-quarter angle.
    for k in range(-4,5):
        var z := 1.53 + 3.2*k
        shell.box(Vector3(wall+.085,3.65,z+1.6),Vector3(.16,7.3,.14),Color("#394950"))
        shell.box(Vector3(wall+.18,3.65,z+1.6),Vector3(.04,7.3,.24),METAL)
        shell.box(Vector3(wall+.20,.55,z+1.6),Vector3(.055,1.08,.26),GOLD)
        shell.box(Vector3(wall+.04,3.68,z),Vector3(.06,1.62,3.02),INK)
        for i in 5:
            for j in 2:
                var tint := Color("#d8e9e6") if j>0 else Color("#9bb7bc")
                bulbs.face(Vector3(wall+.081,3.29+j*.77,z+(i-2.)*.59),UP*.363,BACK*.28,tint)
        shell.box(Vector3(wall+.07,2.84,z),Vector3(.2,.06,3.),LIGHT)
        shell.box(Vector3(wall+.065,4.71,z),Vector3(.13,.16,3.2),METAL)
        for j in 5:
            shell.box(Vector3(wall+.01,5.9,z+(j-2.)*.6),Vector3(.03,2.18,.027),METAL)
        for h in [2.6,5.18]:
            shell.box(Vector3(wall+.23,h,z),Vector3(.21,.11,2.36),INK)
            bulbs.box(Vector3(wall+.26,h-.04,z),Vector3(.18,.05,2.19),Color("#fff5d7"))
    for h in [2.18,2.30]:
        shell.rod(Vector3(wall+.19,h,-14),Vector3(wall+.19,h,14),.032,Color("#42595d"))
    # Drawers, rolled handles and conduit loops at the edges of the bay.
    for station in [-2.32,5.12]:
        var a := Vector3(wall+.47,0,station)
        _footprint(self,a+UP*.004,.47,.71)
        shell.box(a+UP*.49,Vector3(.62,.94,1.10),RUBY)
        shell.box(a+UP*.99,Vector3(.68,.065,1.16),INK)
        for i in 6:
            shell.box(a+Vector3(.32,.16+i*.14,0),Vector3(.025,.12,1.01),Color("#852b22"))
            shell.box(a+Vector3(.35,.20+i*.14,0),Vector3(.04,.018,.88),LIGHT)
        shell.box(a+Vector3(-.26,1.56,.63),Vector3(.12,.38,.22),INK)
        bulbs.box(a+Vector3(-.19,1.68,.63),Vector3(.03,.022,.13),Color("#ff9c42"))
        shell.rod(a+Vector3(-.27,1.63,.63),a+Vector3(-.27,2.18,.63),.022,METAL)
        shell.box(a+Vector3(-.41,1.84,.04),Vector3(.1,.21,.19),METAL)
        shell.rod(a+Vector3(-.365,1.82,.04),a+Vector3(-.088,1.82,.04),.054,LIGHT)
        shell.rod(a+Vector3(-.088,1.82,.04),a+Vector3(-.07,1.82,.04),.084,RUBY)
        shell.rod(a+Vector3(-.14,1.52,.216),a+Vector3(-.14,1.21,.33),.015,INK)
        shell.rod(a+Vector3(-.14,1.21,.33),a+Vector3(-.14,1.12,.363),.025,GOLD)
        for ring in 3:
            var p := a+Vector3(-.19+.026*ring,1.53,.04)
            for k in 18:
                var t := TAU*k/18.
                var t2 := TAU*(k+1)/18.
                shell.rod(p+UP*.33*sin(t)+BACK*.177*cos(t),p+UP*.33*sin(t2)+BACK*.177*cos(t2),.015,INK,6)
    for side in [-1.,1.]:
        shell.face(Vector3(side*(_width+.38),.005,0),BACK*(_length+.38),SIDE*.025,GOLD)
        shell.face(Vector3(0,.005,side*(_length+.38)),BACK*.025,SIDE*(_width+.405),GOLD)
    _put(self,shell.mesh(),"Workshop")
    _put(self,bulbs.mesh(true),"Fluorescents")

# Baked falloff weights on nested rectangles provide a soft footprint
# even on handsets with shadow maps turned off.
func _footprint(parent: Node, at: Vector3, halfx: float, halfz: float):
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var points = [Vector3(-halfx,0,-halfz),Vector3(halfx,0,-halfz),Vector3(halfx,0,halfz),Vector3(-halfx,0,halfz)]
    var weights := [.81, .78, .58, .21, 0.]
    var sizes := [0., .58, .81, .95, 1.11]
    for ring in 4:
        for j in 4:
            for k in [0,1,3,0,3,2]:
                var i: int = ring + (k & 1)
                st.set_color(Color(0.01,.025,.035,weights[i]))
                st.add_vertex(points[(j+(k>>1))%4]*sizes[i])
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    st.set_material(mat)
    return _put(parent,st.commit(),"Falloff",at)

func _frame():
    var foot := Parts.new()
    var bed := Parts.new()
    var well := DRUM + .05
    var track_width := 2.0 * _width
    _shadow = _footprint(self, UP*.003, _width+.33, _length+.31)
    # Split the deck around the two axles. Each roller has a steel rim
    # and an unobstructed sightline from the side of the machine.
    var edge := _length-_halfbase-well
    for side in [-1.,1.]:
        var rail: float = side * (_width-.08)
        foot.box(Vector3(rail,.059,0),Vector3(.21,.118,2*_length),INK)
        foot.box(Vector3(rail,.13,0),Vector3(.18,.035,2*_length),METAL)
        foot.box(Vector3(rail,.24,_pivot.z),Vector3(.18,.26,.38),METAL)
        var boss := Vector3(side*(_width-.135),.16,-_length*.21)
        foot.box(boss,Vector3(.17,.148,.22),INK)
        foot.rod(boss,boss+SIDE*.127*side,.047,LIGHT,8)
        foot.rod(_pin+SIDE*rail,_pin+SIDE*side*(_width+.065),.11,RUBY,24)
        foot.rod(_pin+SIDE*side*(_width+.065),_pin+SIDE*side*(_width+.08),.065,LIGHT,8)
        for j in range(10):
            foot.box(Vector3(rail,.164,(_length-.2)*(j/4.5-1)),Vector3(.09,.029,.064),BLACK)
        # Wheel blocks, bridge sections and yellow high-visibility edging.
        bed.box(Vector3(0,-.265,side*_halfbase),Vector3((_track-.28)*2,.39,2*well),INK)
        bed.box(Vector3(0,-.27,side*_halfbase),Vector3(track_width-.19,.066,.63),BLACK)
        bed.box(Vector3(0,-.256,side*(_length-.5*edge)),Vector3(track_width,.405,edge),TEAL)
        bed.box(Vector3(0,-.112,side*(_length-.5*edge)),Vector3(track_width+.018,.046,edge-.01),JADE)
        bed.box(Vector3(0,-.04,side*(_length-.5*edge)),Vector3(track_width,.047,edge-.004),METAL)
        bed.box(Vector3(0,-.225,side*(_length-.009)),Vector3(track_width,.42,.031),INK)
        for j in 11:
            var q := Vector3(track_width*(j/11.-.45455),-.235,side*(_length+.009))
            bed.box(q,Vector3(track_width*.047,.259,.01),GOLD,Basis(BACK,-.385))
        for j in 6:
            bed.box(Vector3(0,-.014,side*(_length-(j+.45)*edge/6.)),Vector3(track_width-.02,.012,.019),LIGHT)
        for j in [-1.,1.]:
            var center := Vector3(_width,-.295,side*(_length-edge*(.5+.38*j)))
            bed.rod(center,center+SIDE*.015,.019,LIGHT,6)
        if side < 0.:
            var tag := Vector3(_width+.007,-.296,side*(_length-.53*edge))
            bed.box(tag,Vector3(.014,.154,.445),INK)
            bed.box(tag+Vector3(.01,0,.155),Vector3(.006,.112,.077),GOLD)
            for j in 3:
                bed.box(tag+Vector3(.01,.035*(j-1),-.04),Vector3(.006,.013,.237),LIGHT)
        for cross in [-1.,1.]:
            var tie := Vector3(_track*cross,.20,side*(_halfbase+.415))
            var hook := Vector3((_width-.18)*cross,-.004,side*(_length-.12))
            var delta := hook-tie
            var axes := Basis.looking_at(delta)
            bed.box((hook+tie)*.5,Vector3(.055,.014,delta.length()),GOLD,axes)
            bed.box(tie.lerp(hook,.65),Vector3(.072,.035,.11),INK,axes)
            bed.rod(hook-SIDE*.07,hook+SIDE*.07,.033,BLACK)
        bed.box(Vector3(rail,-.44,0),Vector3(.17,.092,2*_length-.035),INK)
        for i in 4:
            var z := (_halfbase-.47)*(2.*i/3.-1.)
            var center := Vector3(side*_width,-.215,z)
            bed.rod(center,center+SIDE*.018*side,.025,LIGHT,6)
    bed.box(Vector3(0,-.257,0),Vector3(track_width,.41,2*(_halfbase-well)),TEAL)
    bed.box(Vector3(0,-.115,0),Vector3(track_width+.016,.046,2*(_halfbase-well)),JADE)
    bed.box(Vector3(0,-.04,0),Vector3(track_width,.05,2*(_halfbase-well)),METAL)
    # Vent slots and a polished retainer strip.
    for j in 12:
        var z := (_halfbase-.58)*(2.*j/11.-1.)
        bed.box(Vector3(_width+.007,-.263,z),Vector3(.018,.145,.039),INK,Basis(SIDE,.22))
    for side in [-1.,1.]:
        bed.box(Vector3((_width-.05)*side,-.011,0),Vector3(.056,.01,2*(_halfbase-well)),GOLD)
        foot.box(Vector3(0,.065,side*(_length-.2)),Vector3(2*_width,.116,.2),INK)
    _put(self,foot.mesh(false,true),"Foundation")
    _put(platform,bed.mesh(false,true),"Lift")
    _footprint(platform,Vector3(0,-.003,0),_track+.23,_length-.26)

func _drum() -> Mesh:
    var g := Parts.new()
    var extent := _width-_track+.012
    g.rod(-SIDE*extent,SIDE*extent,DRUM-.006,METAL,40)
    for i in 32:
        var roll := Basis(SIDE,TAU*i/32.0)
        g.box(roll.y*(DRUM-.005),Vector3(2*extent-.04,.010,.026),LIGHT if i%8 else IVORY,roll)
    for s in [-1.,1.]:
        var p: Vector3 = SIDE*s*extent
        g.rod(p-SIDE*s*.021,p+SIDE*s*.01,DRUM,LIGHT,40)
        g.rod(p+SIDE*s*.01,p+SIDE*s*.018,DRUM*.84,INK,36)
        g.rod(p+SIDE*s*.018,p+SIDE*s*.027,DRUM*.53,METAL,26)
        g.rod(p+SIDE*s*.027,p+SIDE*s*.045,.055,RUBY,12)
        g.box(p+SIDE*s*.028+UP*(DRUM*.71),Vector3(.013,.115,.033),GOLD)
        for i in 6:
            var n: Vector3 = p+(Basis(SIDE,i*TAU/6.)*UP)*.085
            g.rod(n+SIDE*s*.026,n+SIDE*s*.035,.012,LIGHT,6)
    return g.mesh(false,true)

func _pistons():
    var stroke := Parts.new()
    # Unit cylinder along +Y. Keep its diameter fixed as the rod extends.
    stroke.rod(Vector3.ZERO,UP*.39,.077,RUBY,16)
    stroke.rod(UP*.39,UP*.414,.09,INK,16)
    stroke.rod(UP*.414,UP*.75,.060,METAL,16)
    stroke.rod(UP*.75,UP*.77,.07,INK,16)
    stroke.rod(UP*.77,UP,.041,LIGHT,16)
    var cylinder = stroke.mesh(false,true)
    for s in [-1.,1.]:
        var mount := Vector3(s*(_width-.135),.164,-_length*.21)
        rams.append(_put(self,cylinder,"HydraulicArm",mount))

func _lift():
    var tilt := Basis(SIDE,_angle)
    platform.transform = Transform3D(tilt,_pin-tilt*_pivot)
    for arm in rams:
        var finish = platform.transform * Vector3(arm.position.x,-.43,-_length*.75)
        var travel: Vector3 = finish-arm.position
        arm.basis = Basis(SIDE,travel, SIDE.cross(travel).normalized())
    _shadow.scale.z = 0.56+0.44*cos(2.*_angle)
    _shadow.position.z = (1.-_shadow.scale.z)*_length

func _frame_camera():
    # Hold the lens level and fixed in yaw. Fit the swept volume of the
    # deck, the actual shell (including imports), and the stationary base.
    var axes := Basis.looking_at(Vector3(-1.,-.205,.34),UP)
    var inverse := axes.transposed()
    var bounds := AABB(inverse*_ground_bounds[0], Vector3.ZERO)
    var cloud := PackedVector3Array()
    for p in _ground_bounds: cloud.append(inverse*p)
    for p in _bench_bounds: cloud.append(inverse*(platform.transform*p))
    for q in cloud: bounds = bounds.expand(q)
    var focus := bounds.get_center()
    var depth := 0.0
    var aspect := float(size.x)/maxi(1,size.y)
    var f := 1.067/tan(deg_to_rad(camera.fov*.5))
    for q in cloud:
        var local := q-focus
        depth = maxf(depth,local.z+f*maxf(absf(local.y),absf(local.x)/aspect))
    camera.transform = Transform3D(axes,axes*(focus+BACK*depth))
    _last_frame = _angle
    _last_size = size

func pose(dt: float, grade: float, spin: Array):
    if not vehicle: return
    var target := atan(clampf(grade,0.,1.))
    _angle = target if dt <= 0.0 else move_toward(_angle,target,dt*.6)
    if _last_frame != _angle or _last_size != size:
        _lift()
        _frame_camera()
    for i in 4:
        # Relative to the carrier all tyres turn about the same physical
        # axis, including the two that are mirrored in the model.
        _angles[i] = wrapf(_angles[i]-dt*float(spin[i]),-PI,PI)
        _drum_angles[i] = wrapf(_drum_angles[i]+dt*float(spin[i])*_radius/DRUM,-PI,PI)
        hubs[i].basis = Basis(SIDE,_angles[i])*_hub_basis[i]
        rollers[i].rotation.x = _drum_angles[i]
