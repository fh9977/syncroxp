extends SceneTree

# Touch the actual buttons in an isolated profile. The packaged game
# must not depend on the retired tour scripts.
const HOME := ["start","garage","simulator","practice","tutorial"]
const STARTS := ["full","village","valley","switchbacks","forest","mud","axle","rock"]
var checks := 0
var errors := 0
var ui
func check(ok,detail):
    checks+=1
    if not ok:
        print("FAIL ",detail)
        errors+=1
func _initialize():
    run.call_deferred()
func draw_frames():
    await process_frame
    await process_frame
func tap(key):
    if not ui.zones.has(key):
        check(false,["zone",key,ui.zones.keys()])
        return
    var at=ui.zones[key].get_center()
    ui.down(0,at)
    ui.up(0,at,false)
    await draw_frames()
func run():
    for kind in ["","climb_","forest_","peat_","axle_","rock_"]:
        var path="res://valley/"+kind+"tour.gd"
        check(not FileAccess.file_exists(path) and not ResourceLoader.exists(path),"removed "+path)
    var source=FileAccess.get_file_as_string("res://cockpit.gd")
    check(not source.contains("continue_werk"),"duplicate practice shortcut removed")
    check(not source.contains("film"),"tour player removed")
    root.size=Vector2i(1536,690)
    var scene=load("res://Pass.tscn").instantiate()
    root.add_child(scene)
    ui=scene.driving
    await draw_frames()
    var order=ui.zones.keys()
    order.sort_custom(func(a,b):return ui.zones[a].get_center().x<ui.zones[b].get_center().x)
    check(order==HOME,["home button order",order])
    var stations=[0.,0.,ui.course.VALLEY,ui.course.CLIMB,ui.course.FOREST,ui.course.MUD,ui.course.AXLE,ui.course.ROCK]
    await tap("practice")
    check(ui.zones.size()==9,["eight starts and Back",ui.zones.keys()])
    for key in STARTS+["back"]:
        check(ui.zones.has(key),"practice button "+key)
        if not ui.zones.has(key):continue
        for other in ui.zones:
            if str(other)==key:continue
            check(not ui.zones[key].intersects(ui.zones[other]),["overlap",key,other])
    await tap("back")
    check(ui.home and ui.zones.has("practice"),"back to main menu")
    for i in STARTS.size():
        await tap("practice")
        await tap(STARTS[i])
        check(ui.training and not ui.sim.circuit and not ui.home and not ui.paused and ui.start_at==stations[i],["playable start",STARTS[i],ui.start_at])
        check(ui.sim.finish_at==(ui.course.VALLEY if STARTS[i]=="village" else ui.sim.FINISH),"correct practice finish")
        ui.pause_drive(true)
        await draw_frames()
        check(ui.zones.has("difficulty") and not ui.zones.has("garage") and not ui.zones.has("help") and not ui.zones.has("practice"),"practice pause options")
        await tap("home")
    await tap("tutorial")
    check(ui.sim.circuit and ui.werk.guided and ui.werk.briefing.active and not ui.home,"guided tutorial still available")
    ui.menu_choice("home")
    await draw_frames()
    await tap("start")
    check(not ui.sim.circuit and not ui.training and not ui.home and not ui.paused and ui.start_at==0.,"return from tutorial to race")
    scene.queue_free()
    await draw_frames()
    print("PRACTICE ",checks," checks ",errors," failures")
    quit(1 if errors else 0)
