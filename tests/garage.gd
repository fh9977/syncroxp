extends SceneTree

const Spec = preload("res://spec.gd")
const Fleet = preload("res://fleet.gd")
var errors := 0
var checks := 0
var ui
var u
var folder := ""

func check(ok, label):
    checks += 1
    if not ok:
        errors += 1
        if errors < 20: print("FAIL ",label)

func _initialize():
    go.call_deferred()

func draw_frames():
    await process_frame
    await process_frame

# Create a tiny original GLB for a persisted custom van, with a distinct body
# node hierarchy. All test data lives in the isolated folder from test.py.
func fixture_model() -> PackedByteArray:
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    var shape = MeshInstance3D.new()
    shape.name = "TestBody"
    var body = BoxMesh.new()
    body.size = Vector3(1.7,1.9,4.6)
    shape.mesh = body
    var result = doc.append_from_scene(shape,state)
    var bytes = doc.generate_buffer(state) if result == OK else PackedByteArray()
    shape.free()
    return bytes

func fixture() -> bool:
    folder = OS.get_environment("SYNCRO_GARAGE_TEST")
    if not "--test" in OS.get_cmdline_user_args() or not folder.is_absolute_path(): return false
    if not folder.trim_suffix("/").get_file().begins_with("qa."): return false
    if FileAccess.file_exists(folder+"garage.json"): return false
    var fleet = Fleet.new(folder)
    var custom = fleet.clone_stock()
    custom.name = "Custom test van"
    custom.mass = 2360.
    custom.rim = 18.
    custom.track = 1720.
    custom.wheelbase = 3020.
    custom.direct_final = 5.15
    custom.power = 86.
    custom.torque = 249.
    var source = fixture_model()
    if source.is_empty(): return false
    var error = fleet.store(custom,-1,source)
    if error!="":
        print(error)
        return false
    return fleet.select(1)

func tap(key):
    if not u.zones.has(key):
        check(false,["missing zone",key,u.zones.keys()])
        return
    var e=InputEventScreenTouch.new()
    e.index=2
    e.position=u.zones[key].get_center()*u.unit+u.pad
    e.pressed=true
    u._input(e)
    e.pressed=false
    u._input(e)
    await draw_frames()

func inspect_van(index):
    var d=ui.fleet.rows[index]
    var b=u.bay
    check(u.spec==d,["local selection",d.name,u.spec.name])
    check(u.van_index==index and u.van_count==ui.fleet.rows.size(),"selector position and count")
    check(u.zones.has("van_prev") and u.zones.has("van_next"),"both selectors")
    if u.zones.has("van_prev") and u.zones.has("van_next"):
        check(not u.zones.van_prev.intersects(u.zones.van_next),"independent arrow zones")
    check(b.is_inside_tree() and b.vehicle!=ui.sim.van,"separate model")
    check(b.hubs.size()==4 and b.rollers.size()==4,"one set of wheels and rollers")
    check(is_equal_approx(b._radius,Spec.radius(d)),"tyre width and radius")
    check(is_equal_approx(b._halfbase,d.wheelbase*.0005) and is_equal_approx(b._track,d.track*.0005),"selected van dimensions")
    var shell=b.vehicle.get_node("Body")
    if index==2:
        check(shell.has_meta("envelope") and shell.get_child_count()>0,"custom GLB rendered on bench")
    else:
        check(shell is MeshInstance3D,"built-in shell rendered on bench")
    check(u.tune.mass==d.mass and u.tune.rated_kw==d.power and u.tune.peak_nm==d.torque,"selected engine")
    check(is_equal_approx(u.tune.final_drive,Spec.final_drive(d)),"selected transmission")
    check(u.motor_curves==u.power_curve(u.tune),"fresh torque and power curves")
    var count=0
    for child in u.get_children():
        if child is SubViewport: count+=1
    check(count==1,"only current bay retained")

func race_state():
    return [ui.fleet.active,ui.fleet.rows.duplicate(true),ui.sim.profile.duplicate(true),
        ui.sim.van.get_instance_id(),ui.m.speed,ui.m.rpm,ui.m.state,ui.m.fuel,ui.m.mass,
        ui.m.final_drive,ui.best,ui.sim.progress,ui.sim.elapsed,ui.sim.damage.peak(),
        FileAccess.get_file_as_bytes(folder+"garage.json")]

func open_sim():
    ui.open_simulator()
    await draw_frames()
    u=ui.simulator
    check(u!=null and ui.paused,"open Simulator")
    inspect_van(ui.fleet.active)

func go():
    if not fixture():
        print("FAIL use python3 tools/test.py garage with isolated test storage")
        quit(1)
        return
    root.content_scale_size=Vector2i(1800,810)
    root.size=Vector2i(1800,810)
    var world=load("res://Pass.tscn").instantiate()
    root.add_child(world)
    ui=world.driving
    await draw_frames()
    check(ui.fleet.rows.size()==3 and ui.fleet.active==1 and ui.sim.profile.name=="Jagdwagen","active green van restored from disk")
    var initial=race_state()
    await open_sim()
    for pair in [["van_next",2],["van_next",0],["van_prev",2],["van_prev",1],["van_prev",0]]:
        await tap(pair[0])
        inspect_van(pair[1])
        check(race_state()==initial,"local selection leaves garage and race unchanged")
    await tap("back")
    check(ui.simulator==null and race_state()==initial,"leaving retains garage selection")
    await open_sim()
    await tap("back")
    ui.open_garage()
    ui.garage.action("next")
    ui.garage.action("choose")
    ui.close_garage()
    await draw_frames()
    check(ui.fleet.active==2 and ui.sim.profile.name=="Custom test van","select saved custom in garage")
    initial=race_state()
    root.size=Vector2i(1440,1080)
    await open_sim()
    await tap("power")
    await tap("van_next")
    inspect_van(0)
    check(u.mode=="power","retain current tab while browsing")
    await tap("run")
    check(u.running and u.mode=="sprint","suite starts from local van")
    if u.running:
        check(u.test.m.rated_kw==ui.fleet.rows[0].power and u.test.m.radius==u.tune.radius,"test uses simulator motor")
        check(not u.zones.has("van_prev") and not u.zones.has("van_next"),"no selector while running")
        u.action("van_prev")
        check(u.spec==ui.fleet.rows[0],"cannot change van mid-run")
        for k in 200:
            if u.pending!="" or not u.running: break
            u._process(.125)
        await draw_frames()
        check(u.pending!="","between tests")
        check(not u.zones.has("van_prev") and not u.zones.has("van_next"),"no selector between tests")
        u.action("van_next")
        check(u.spec==ui.fleet.rows[0],"cannot change van between tests")
        u.back()
        await draw_frames()
        check(not u.running and u.pending=="","stop suite")
        inspect_van(0)
        check(not u.last.is_empty() and u.last.spec==ui.fleet.rows[0],"sprint belongs to local van")
        var original_curve = u.motor_curves.duplicate(true)
        await tap("compare")
        check(not u.zones.has("van_prev") and not u.zones.has("van_next"),"selector disabled in saved runs")
        await tap("ref_0")
        await tap("van_prev")
        inspect_van(2)
        check(u.last.is_empty(),"new selection hides unrelated sprint")
        check(u.reference.get("spec")==ui.fleet.rows[0],"comparison remains on original van")
        await tap("power")
        check(u.reference_motor==original_curve and u.motor_curves!=u.reference_motor,"custom power differs from selected reference")
        await tap("sprint")
        await tap("van_next")
        check(not u.last.is_empty() and u.last.spec==ui.fleet.rows[0],"return restores sprint for that van")
    await tap("back")
    check(ui.simulator==null and race_state()==initial,"custom race van undisturbed after wrap")
    await open_sim()
    await tap("back")
    check(Fleet.new(folder).active==2,"active garage van persisted")
    world.queue_free()
    await draw_frames()
    await create_timer(.25).timeout
    print("GARAGE SELECTOR ",checks," checks ",errors," failures")
    quit(1 if errors else 0)
