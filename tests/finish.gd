extends SceneTree
var errors:=0
var checks:=0
func check(ok,what):
    checks+=1
    if not ok:
        errors+=1
        if errors<12: print("FAIL ",what)
func _initialize():go.call_deferred()
func go():
    root.content_scale_size=Vector2i(1800,810)
    root.size=Vector2i(1536,690)
    var world=load("res://Pass.tscn").instantiate()
    root.add_child(world)
    var u=world.driving
    var s=u.sim
    u.set_physics_process(false)
    u.set_process(false)
    s.muted=true
    for skip in [false,true]:
        u.menu_choice("start")
        u.change_difficulty(true)
        s.restart(4919.96)
        s.spawn=0.
        s.m.gear="G"
        s.m.handbrake=false
        s.m.state="running"
        s.m.speed=4.
        s.m.rpm=s.m.gear_rpm(4.,"G")
        s.m.spin.fill(4./s.m.radius)
        s.motion=10.
        s.moving=true
        s.elapsed=485.2
        s.damage._wear(4,9.2,"Coupling overheated")
        s.rig.select(s,skip)
        for i in 3:
            u._physics_process(1./60.)
            if s.complete:break
        check(s.complete and u.arrival.active and not u.paused,["automatic arrival",s.progress])
        check(s.elapsed>=494.2 and s.elapsed<494.25,["time and wear at line",s.elapsed])
        var time=s.elapsed
        check(u.best==time and u.best_van==s.profile.name,"record saved before parking")
        u.down(1,u.PAUSE.get_center())
        check(u.arrival.active and not u.paused and u.hands.is_empty(),"HUD disabled")
        if skip: u.down(4,u.SKIP_PARK.get_center())
        for i in 900:
            if not u.arrival.active: break
            u._physics_process(1./60.)
            u._process(1./60.)
            if i%50==0: await process_frame
            check(s.elapsed==time and s.damage_seconds==9 and u.gas==0.,"frozen results")
        u.queue_redraw()
        await process_frame
        await process_frame
        check(u.paused and not u.arrival.active and s.elapsed==time and u.zones.has("splits"),"automatic result")
        check(u.arrival.pos.distance_to(u.arrival.BAY)<.1,"parked")
        u.menu_choice("splits")
        u.queue_redraw()
        await process_frame
        await process_frame
        check(u.zones.has("report") and u.zones.has("restart"),"open splits")
        u.menu_choice("restart")
        check(not u.arrival.playing and not s.complete and not u.paused and s.elapsed==0. and s.damage_seconds==0 and s.van.visible,"restart")
        u.menu_choice("home")
        check(u.home and not s.van.visible,"return home")
    world.queue_free()
    await process_frame
    await process_frame
    print("FINISH INTEGRATION ",checks," checks ",errors," failures")
    quit(1 if errors else 0)
