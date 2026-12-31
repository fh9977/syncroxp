extends SceneTree
# Drive the stock vans through the guided course with the actual gearbox,
# tyre contact, handbrake, shift prompts, lock delays and hill resistance.
const DT := 1.0 / 60.0
var world
var c
var m
var sim
var g
var errors := 0
var n := 0
func check(ok, what):
    n += 1
    if not ok:
        errors += 1
        if errors <= 12: print("FAIL ", what)

func _initialize(): run.call_deferred()

func run():
    root.size = Vector2i(1536,690)
    world = load("res://Pass.tscn").instantiate()
    root.add_child(world)
    c = world.driving
    await process_frame
    c.set_physics_process(false)
    c.set_process(false)
    sim = c.sim
    m = c.m
    g = c.werk.guide
    sim.muted = true
    for idx in [0,1]:
        if idx == 1:
            c.menu_choice("home")
            c.open_garage()
            c.garage.action("next")
            c.garage.action("choose")
            c.close_garage()
        c.finish_fade = -1.
        c.menu_choice("tutorial")
        c.werk.briefing.skip(c)
        check(c.werk.guided and m.guided_training and sim.circuit, "guided driving")
        print("Testing ",sim.profile.name)
        drive()
    world.queue_free()
    await process_frame
    await process_frame
    print("GUIDED TRAINING ",n," checks ",errors," failures")
    quit(1 if errors else 0)

func tap(point):
    c.down(1,point)
    c.up(1,point,false)

func drive():
    var prev = ""
    var start = 0
    var stops = []
    var shifts = []
    var locks = []
    var wheel_view = []
    var cones = []
    var neutral = false
    var gentle = false
    var heavy = false
    var previous_camera = null
    var jump = 0.
    var high = OS.get_environment("HIGH4")=="1"
    for i in 60*310:
        var s = sim.progress
        var f = g._focus
        var words = c.guide_prompt()
        if g.done: break
        if prev != words:
            prev = words
            start = i
            check("clutch" not in words.to_lower() and "75%" not in words and "80%" not in words, "retired text "+words)
            if words.begins_with("Gently accelerate"): gentle = true
            if words.begins_with("Steer between the cones") and "front diff locked" in words: heavy = true
            if f in ["2","3","4"] and s < 298.:
                shifts.append(roundi(m.rpm))
                check(m.rpm>=2500. and m.rpm<2540., "upshift at 2500 rpm")
        if m.gear=="4" and stops.is_empty() and m.state=="running":
            check(words=="", "uninterrupted fourth gear")
        if c.permits("gas"):
            if m.handbrake: c.gas = g.throttle_mark
            elif s<310. and m.gear!="4": c.gas = .65
            elif s>=438. and s<484.: c.gas = 1.
            elif s>=484.: c.gas = .42
            elif s<345. and high: c.gas = 1.
            else: c.gas = .75
        else: c.gas = 0.
        c.brake = .9 if f=="brake" and not prev.contains("Release") else 0.
        if m.key_held and m.state=="running": c.release_key()
        if f=="2" and not neutral and i-start>=4:
            tap(c.N)
            neutral = m.gear=="N"
            check(neutral, "tap N between first and second")
        if i-start>=16:
            if f=="key" and not m.glowing() and not m.key_held: c.ignite()
            elif f=="G": c.engage(f)
            elif f in c.GATES: tap(c.N+c.GATES[f])
            elif f=="hb": c.toggle_handbrake()
            elif f in ["front","vc","rear"] and c.permits(f):
                locks.append(f)
                if f=="front" and m.front_lock: check(s>=553.,"unlock after second cone pair")
                c.toggle_diff(["front","vc","rear"].find(f))
        var was = m.state
        c.holding_wheel = c.permits("wheel")
        if c.holding_wheel: c.steering = -1. if s<510. else 1. if s<550. else 0.
        c._physics_process(DT)
        if g.spotter_clock>=0.:
            sim.camera_step(DT)
            if g.diagonal:
                check("Use zoom and rotate" in g._instruction, "diagonal prompt")
                var cam = sim.cam
                var pos = cam.global_position
                if previous_camera!=null: jump = maxf(jump, pos.distance_to(previous_camera))
                previous_camera = pos
                if sim.spotter_blend>.999:
                    var hub = 0 if sim.spotter_front else 3
                    var point = sim.hubs[hub].global_position
                    check(cam.is_position_in_frustum(point) and pos.distance_to(point)<3.1, "wheel in view")
                    if wheel_view.is_empty() or wheel_view[-1]!=hub: wheel_view.append(hub)
                elif not wheel_view.is_empty() and wheel_view[-1]!=-1 and sim.spotter_blend==0. and absf(sim.orbit_yaw)<0.001 and absf(sim.zoom_factor-1.)<0.001:
                    check(absf(pos.x-sim.pos.x)<.05 and pos.z-sim.pos.y>8., "centred rear view")
                    wheel_view.append(-1)
        if m.state=="stalled" and was!="stalled": stops.append(snappedf(sim.progress,.01))
        for at in [510.,550.]:
            if absf(sim.progress-at)<2.35:
                check(m.front_lock and m.rear_lock and c.permits("wheel"), "both locks through gates")
                check(absf(sim.lateral-sim.road.gate_offset(at)) < .90, "clears cones at %s x=%.3f"%[at,sim.lateral])
            if s<at and sim.progress>=at:
                cones.append(snappedf(sim.lateral,.01))
        if i-start>60*48: break
    print("Shifts ",shifts," stops ",stops," wheels ",wheel_view," max camera step ",snappedf(jump,.001)," locks ",locks," cone centres ",cones," finish ",sim.progress)
    check(g.done and c.werk.qualified and sim.progress>=697., "finishes course")
    check(shifts.size()==3 and neutral, "all three shifts")
    check(g.tried==[true,true,true,true] and stops.size()==4, "all four lessons")
    check(wheel_view==[3,-1,0,-1] and jump<.4, "smooth rear / centre / left-front / centre")
    check(locks==["vc","rear","front","front","rear"], "minimum lock sequence")
    check(gentle and heavy and cones.size()==2, "driving prompts")
