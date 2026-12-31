extends RefCounted

# A local snow shelf cut into the baked moraine directly behind the lodge.
# Its +Z looks down the approach. No movement here changes the timed run.
const Spec = preload("res://spec.gd")
const Coach = preload("res://coachwork.gd")
const BAY := Vector2(-11.0,-1.75)
const GUEST := Vector2(-10.96,1.68)
const WAIT := 1.55
const GRID := 193
var ground := PackedByteArray()
var frame := Transform3D.IDENTITY
var visitor: Node3D
var active := false
var playing := false
var was_cab := false
var path := PackedVector2Array()
var distances := PackedFloat32Array()
var roll := []
var travelled := 0.
var length := 0.
var speed := 0.
var settling := 0.
var start_rpm := 0.
var pitch := 0.
var lean := 0.
var elapsed := 0.
var pos := Vector2.ZERO
var old_fov := 42.
var steer := 0.
var shadow: MeshInstance3D

func sample(p: Vector2) -> float:
    var uv := ((p+Vector2(16,6))*8.).clamp(Vector2.ZERO,Vector2(191.999,191.999))
    var x := floori(uv.x)
    var z := floori(uv.y)
    var a := 2*(GRID*z+x)
    var b := a+GRID*2
    return .001*lerpf(lerpf(ground.decode_s16(a),ground.decode_s16(a+2),uv.x-x),
        lerpf(ground.decode_s16(b),ground.decode_s16(b+2),uv.x-x),uv.y-z)

func _xyz(p: Vector2, lift:=0.) -> Vector3:
    return Vector3(p.x,sample(p)+lift,p.y)

func _shade() -> MeshInstance3D:
    # A soft tyre-contact footprint remains visible at low shadow settings.
    var mat := StandardMaterial3D.new()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.vertex_color_use_as_albedo = true
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_material(mat)
    for j in 25:
        for i in 13:
            var x := (i-6)*.24
            var z := (j-12)*.24
            var d := Vector2(maxf(absf(x)-.67,0.),maxf(absf(z)-1.84,0.)).length()
            st.set_color(Color(.035,.067,.105,.67*(1.-smoothstep(.01,.76,d))))
            st.add_vertex(Vector3(x,0,z))
            if i>0 and j>0:
                var k := j*13+i
                for t in [k,k-13,k-14,k,k-14,k-1]: st.add_index(t)
    var node := MeshInstance3D.new()
    node.mesh=st.commit()
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.visibility_range_end=118.
    return node

func _post(root,mesh,center: Vector3,dim: Vector3):
    var node := MeshInstance3D.new()
    node.mesh=mesh
    node.scale=dim
    node.position=center
    node.visibility_range_end=155.
    root.add_child(node)

func _block(c: Color) -> BoxMesh:
    var m := StandardMaterial3D.new()
    m.albedo_color=c
    m.roughness=.85
    var mesh := BoxMesh.new()
    mesh.material=m
    return mesh

func install(world):
    var route=world.road
    var here: Vector2=route.flat(4934.)
    frame=Transform3D(Basis(Vector3.UP,-route.heading(4934.)), Vector3(here.x,route.level(4934.),here.y))
    ground=FileAccess.get_file_as_bytes("res://valley/turnout.bin")
    var root=world.land.get_node_or_null("SummitParking")
    if is_instance_valid(root):
        visitor=root.get_node("NavyJagdwagen")
        return
    root=Node3D.new()
    root.name="SummitParking"
    root.transform=frame
    world.land.add_child(root)
    # The right and left bays sit on a slight crossfall for meltwater.
    visitor=Coach.new(null).build(Spec.jagdwagen())
    visitor.name="NavyJagdwagen"
    visitor.position=_xyz(GUEST,.002)
    visitor.rotation=Vector3(0,PI*.5,.014)
    var body: MeshInstance3D=visitor.get_node("Body")
    for i in body.mesh.get_surface_count():
        var base=body.get_active_material(i)
        if base.resource_name in ["paint","green_panels","body_stops"]:
            var mat=base.duplicate()
            if base.resource_name=="body_stops": mat.emission_energy_multiplier=.27
            else:
                mat.albedo_color=Color("#123b69")
                mat.albedo_texture=null
                mat.metallic=.26
                mat.roughness=.30
            body.set_surface_override_material(i,mat)
    for piece in visitor.find_children("*","MeshInstance3D",true,false):
        piece.visibility_range_end=145.
    root.add_child(visitor)
    var base_shadow := _shade()
    base_shadow.transform=visitor.transform
    base_shadow.position.y+=.012
    root.add_child(base_shadow)
    var timber:=_block(Color("#624832"))
    var snow:=_block(Color("#e0ebf1"))
    var white:=_block(Color("#fcfbeb"))
    var red:=_block(Color("#c74027"))
    for z in [-3.46,0.,3.46]:
        var top:=_xyz(Vector2(-14.37,z))
        _post(root,timber,top+Vector3.UP*.37,Vector3(.19,.90,.19))
        _post(root,white,top+Vector3.UP*.72,Vector3(.197,.18,.198))
        _post(root,red,top+Vector3(.100,.725,0),Vector3(.012,.118,.148))
        _post(root,snow,top+Vector3.UP*.85,Vector3(.22,.083,.23))
    for z in [-1.73,1.73]:
        var p:=_xyz(Vector2(-14.30,z))
        _post(root,timber,p+Vector3.UP*.45,Vector3(.17,.25,3.32))
        _post(root,snow,p+Vector3.UP*.59,Vector3(.21,.066,3.35))
        _post(root,timber,_xyz(Vector2(-13.05,z),.079),Vector3(.22,.166,2.1))

func _make_path(s):
    # Follow the rear axle, rather than sliding a van sideways along a
    # path for its centre. Ease into the apron, turn, then straighten up.
    var local: Transform3D = frame.affine_inverse()*s.van.global_transform
    var fwd := -Vector2(local.basis.z.x,local.basis.z.z).normalized()
    var axle: Vector2 = Vector2(local.origin.x,local.origin.z)-fwd*(s.base_length*.5)
    var handle := axle+fwd*4.1
    var join := Vector2(0,5.25)
    var end: Vector2 = BAY+Vector2.RIGHT*(s.base_length*.5)
    path.clear()
    distances.clear()
    for i in 61: path.append(axle.bezier_interpolate(handle,join+Vector2.DOWN*3.5,join,i/60.))
    # A near circular 7 m turn, tangent to the two straight sections.
    for i in range(1,85):
        path.append(join.bezier_interpolate(Vector2(0,1.384),Vector2(-3.134,-1.75),Vector2(-7.,-1.75),i/84.))
    path.append(end)
    length=0.
    for i in path.size():
        if i>0: length+=path[i].distance_to(path[i-1])
        distances.append(length)

func _at(d: float) -> Vector2:
    d=clampf(d,0.,length)
    var i:=clampi(distances.bsearch(d),1,distances.size()-1)
    return path[i-1].lerp(path[i],inverse_lerp(distances[i-1],distances[i],d))

func _direction(d: float) -> Vector2:
    return (_at(d+.17)-_at(d-.17)).normalized()

func start(c):
    clear(c)
    var s=c.sim
    if not is_instance_valid(visitor): install(c.get_parent())
    c.clear_input()
    was_cab=s.rig.cab
    old_fov=s.cam.fov
    s.rig.cab=false
    s.van.show()
    active=true
    playing=true
    travelled=0.
    elapsed=0.
    settling=0.
    speed=clampf(absf(s.m.speed),1.,9.8)
    start_rpm=s.m.rpm
    roll=s.spin.duplicate()
    pitch=s.body.rotation.x
    lean=s.body.rotation.z
    steer=s.angle
    _make_path(s)
    _stage(s,0.,0.)

func tick(c,dt:float) -> bool:
    if not active: return false
    var s=c.sim
    var step:=clampf(dt,0.,.1)
    elapsed+=step
    var before:=travelled
    if travelled<length:
        var remaining:=length-travelled
        var cruise:=lerpf(3.05,4.2,1.-smoothstep(2.,10.,travelled))
        var target:=minf(cruise,sqrt(3.4*remaining))
        var v0:=speed
        speed=move_toward(speed,target,(1.7 if target>speed else 3.65)*step)
        travelled=minf(length,travelled+maxf(.025,.5*(speed+v0))*step)
        if travelled>=length: speed=0.
    else: settling += step
    _stage(s,step,travelled-before)
    if settling>=WAIT:
        active=false
        s.silence()
    return not active

func _stage(s,dt:float,delta:float):
    var t:=travelled/length
    var dir:=_direction(travelled)
    var right:=Vector2(-dir.y,dir.x)
    var half: float=s.base_length*.5
    pos=_at(travelled)+dir*half
    var curvature:=_direction(travelled-.38).angle_to(_direction(travelled+.38))/.76
    var wish:=atan(s.base_length*curvature)
    steer=move_toward(steer,wish,dt*.91)
    var wheels: Array[float]=[]
    var level := 0.
    for i in 4:
        var pin: Vector3=s.suspension.anchor[i]
        var h:=sample(pos+right*pin.x-dir*pin.z)
        wheels.append(h)
        level+=h*.25
    var weight:=1.-exp(-dt*10.)
    var brake:=maxf(smoothstep(4.4,6.0,speed),smoothstep(length-4.,length-.85,travelled)*(1.-smoothstep(.25,.89,settling)))
    pitch=lerpf(pitch,atan((wheels[0]+wheels[1]-wheels[2]-wheels[3])/(4.*half))-.016*brake,weight)
    lean=lerpf(lean,atan((wheels[1]+wheels[3]-wheels[0]-wheels[2])/(4.*s.half_track))+.006*speed*speed*curvature,weight)
    var root:=frame*Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),Vector3(pos.x,level,pos.y))
    s.van.global_transform=root
    s.body.rotation=Vector3(pitch,0,lean)
    var rods=s.van.get_node_or_null("RunningGear")
    if rods: rods.transform=Transform3D(s.body.basis.orthonormalized(),s.body.position)
    for i in 4:
        var pin: Vector3=s.suspension.anchor[i]
        var track: float=1.-pin.x*curvature
        var steer_i:=atan(tan(steer)/maxf(.5,track)) if i<2 else 0.
        var wheel: Node3D=s.hubs[i]
        roll[i]=wrapf(roll[i]-delta*track/(s.m.radius*cos(steer_i)),-PI,PI)
        wheel.position=Vector3(pin.x,wheels[i]-level+s.m.radius,pin.z)
        var orient:=Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,lean)*Basis(Vector3.UP,-steer_i)
        wheel.basis=orient*Basis(Vector3.RIGHT,roll[i])*Basis(Vector3.UP,PI if i%2 else 0.)
        if wheel is MeshInstance3D: wheel.basis=wheel.basis.scaled_local(s.tyre_scale)
    if s.lamps: s.lamps.emission_energy_multiplier=.38+brake*5.8
    var shade:=Vector4(root.origin.x,root.origin.z,root.basis.x.x,root.basis.x.z)
    s.scene.land.surface_material.set_shader_parameter("vehicle",shade)
    # Once the van leaves the road the parking snow is a second material.
    if not is_instance_valid(shadow) and pos.x< -3.:
        shadow=_shade()
        s.scene.land.add_child(shadow)
    if is_instance_valid(shadow):
        shadow.visible=pos.x< -5.65
        shadow.global_transform=root*Transform3D(Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,lean),Vector3.UP*.017)
    _shot(s,t,level)
    if not s.muted:
        var rpm:float=lerpf(start_rpm,maxf(s.m.idle,speed*380.),smoothstep(0.,1.,elapsed))
        var actual=s.m.rpm
        s.m.rpm=rpm
        s.engine.update(s.m,.18+.15*smoothstep(.3,2.5,speed),dt)
        s.m.rpm=actual
        s.engine.motor.volume_db-=3.+9.*smoothstep(0.,1.,settling)
        if speed>.12:
            if not s.gravel.playing: s.gravel.play()
            s.gravel.volume_db=clampf(-33.+2.*speed,-33.,-19.)
            s.gravel.pitch_scale=clampf(.5+.15*speed,.54,1.75)
        else: s.gravel.stop()

func _shot(s,t:float,level:float):
    # A single crane move. Start ahead of the timing arch looking back
    # down the pass, clear the snow poles, then settle above the two bays.
    var eye:=Vector3(4.3,1.25,5.6).bezier_interpolate(Vector3(5.,3.,-1.6),Vector3(4.8,4.8,-5.),Vector3(2.8,5.95,-7.),minf(t/.50,1.))
    var w:=smoothstep(.36,1.10,t+settling*.067)
    eye+=Vector3(-20.48*w,-1.47*w,-3.1*sin(w*PI)+3.7*w*w)
    var target:=Vector3(pos.x,level+1.02,pos.y)
    target=target.lerp(Vector3(-11.62,.82,-.42),smoothstep(.76,1.,t))
    s.cam.global_transform=Transform3D(Basis.IDENTITY,frame*eye).looking_at(frame*target,Vector3.UP)
    var aspect:float=s.cam.get_viewport().get_visible_rect().size.aspect()
    var tablet:=1.-smoothstep(1.33,1.95,aspect)
    var wide:float=lerpf(45.,48.+6.*tablet,smoothstep(.57,.9,t))
    s.cam.fov=wide+5.5*sin(t*PI)+4.0*tablet*smoothstep(.5,.72,t)*(1.-smoothstep(.79,.95,t))

func skip(c):
    if not active: return
    travelled=length
    speed=0.
    settling=WAIT
    steer=0.
    _stage(c.sim,1.,0.)
    c.sim.silence()
    active=false

func clear(c):
    if is_instance_valid(shadow):
        shadow.hide()
        shadow.queue_free()
        shadow=null
    if playing:
        c.sim.silence()
        c.sim.cam.fov=old_fov
        c.sim.rig.cab=was_cab
        if c.sim.lamps: c.sim.lamps.emission_energy_multiplier=.38
    playing=false
    active=false
