extends SceneTree
const Book=preload("res://race_book.gd")
var n:=0
var failed:=0
var world
var u
var sim
var d
func check(ok,what):
    n+=1
    if not ok:
        print("FAIL ",what)
        failed+=1
func _initialize(): go.call_deferred()
func frames():
    u.queue_redraw()
    await process_frame
    await process_frame
func tap(key):
    check(u.zones.has(key),["Missing zone",key,u.zones.keys()])
    if not u.zones.has(key):return
    var p=u.zones[key].get_center()
    u.down(10,p)
    u.up(10,p,false)
    await frames()
func go():
    root.content_scale_size=Vector2i(1800,810)
    root.size=Vector2i(1536,690)
    world=load("res://Pass.tscn").instantiate()
    root.add_child(world)
    u=world.driving
    u.set_physics_process(false)
    u.set_process(false)
    sim=u.sim
    sim.muted=true
    d=sim.damage
    await frames()
    check(sim.FINISH==4920 and not d.hard and not u.book.hard,"default at 4920 m, Easy")
    var old=ConfigFile.new()
    var legacy={}
    for i in 2:
        var van=u.fleet.rows[i]
        legacy[Book.old_key(van)] = 301.12+i
    old.set_value(Book.GROUP,"times",legacy)
    u.book.read_config(old,u.fleet.rows,4920)
    u.refresh_best()
    check(u.best_van=="The O.G." and u.best==301.12,"old Easy race record from fastest van")
    await tap("start")
    d._wear(2,58.75,"Locked turn on firm ground")
    d._wear(6,41.25,"Heavy compression")
    u.advance_damage(.01)
    check(u.damage_flights[0].reason=="Locked diff turn" and u.damage_flights[1].reason=="Heavy compression","recent reasons")
    u.advance_damage(4.)
    sim.elapsed=25.
    sim.score_damage()
    check(d.fatal<0 and sim.elapsed==25. and u.damage_text()=="Damage: 58%","easy worst only")
    d._wear(2,41.25,"Wheelspin then grip")
    u.advance_damage(.05)
    check(u.damage_flights[0].reason=="Sudden grip","current cause not lifetime dominant cause")
    sim.score_damage()
    check(d.fatal==2 and sim.m.failure=="mechanical","one component failed on Easy")
    u.pause_drive(true)
    await frames()
    check(u.zones.has("difficulty") and not u.zones.has("garage"),"pause controls")
    await tap("recover")
    check(sim.elapsed==85. and sim.penalty==60. and d.total()==0. and d.fatal<0,"easy recovery only")
    u.menu_choice("restart")
    u.pause_drive(true)
    await frames()
    await tap("difficulty")
    await tap("hard")
    check(u.best==0. and d.hard and u.book.hard,"Hard has separate record")
    await tap("resume")
    sim.elapsed=20.25
    d._wear(3,59.75,"Locked turn on firm ground")
    d._wear(7,39.75,"Left sill")
    sim.score_damage()
    u.advance_damage(.1)
    u.advance_damage(6.)
    check(d.fatal<0 and u.damage_text()=="Damage: 99%" and sim.damage_seconds==99,"sum before cutoff")
    check(sim.elapsed==119.25 and sim.penalty==99.,"one second per percent")
    sim.score_damage()
    check(sim.elapsed==119.25,"score once")
    d._wear(5,8.,"Hard collision")
    sim.score_damage()
    u.advance_damage(.05)
    u.advance_damage(6.)
    check(d.total()==100. and d.fatal==5 and d.peak()==59 and u.damage_text()=="Damage: 100%","Hard stops at 100 combined")
    check(sim.elapsed==120.25 and sim.penalty==100.,"Hard first threshold")
    var original=sim.progress
    sim.m.speed=4.
    sim.step(.25,1.,0.,0.)
    check(sim.progress==original,"cannot coast after failure")
    sim.m.speed=0.
    u.menu_choice("recover")
    check(sim.damage_seconds==100 and sim.penalty==160. and sim.elapsed==180.5 and d.total()==0. and d.hard and sim.recoveries==1,"Hard damage and recovery charged once")
    d._wear(3,.55,"First")
    sim.score_damage()
    u.menu_choice("recover")
    d._wear(7,.55,"Second")
    sim.score_damage()
    check(sim.damage_seconds==101 and sim.penalty==221. and sim.elapsed==241.5,"partial wear carried through recovery")
    u.splits[300]=120.25
    u.split_points[300]=100
    u.change_difficulty(false)
    check(sim.penalty==120. and sim.elapsed==140.5 and u.splits[300]==20.25 and u.best==301.12,"switch to Easy recalculates only penalties")
    u.change_difficulty(true)
    check(sim.penalty==221. and sim.elapsed==241.5 and u.splits[300]==120.25,"switch back restores points")
    u.menu_choice("restart")
    check(sim.damage_seconds==0 and sim.repaired_points==0. and sim.penalty==0. and sim.elapsed==0. and sim.recoveries==0 and d.hard,"restart")
    u.splits={300:18.5,1000:58.1,1700:100.,2400:140.,3000:180.,3900:236.,4400:250.,4680:272.}
    sim.elapsed=294.12
    u.record_finish()
    check(u.pb and u.best_van=="The O.G." and u.best==294.12,"race record")
    sim.profile.name="Test van"
    sim.elapsed=305.
    u.splits[300]=17.8
    u.splits[1000]=62.2
    u.record_finish()
    check(not u.pb and u.best_van=="The O.G." and u.book.record("Hard/race",300).van=="Test van" and u.book.record("Hard/race",1000).van=="The O.G.","best splits independently across vans")
    var config=ConfigFile.new()
    u.book.write_config(config)
    var copy=Book.new()
    var cfg=ConfigFile.new()
    check(cfg.parse(config.encode_to_text())==OK,"load saved board")
    copy.read_config(cfg,u.fleet.rows,4920)
    check(copy.hard and is_equal_approx(copy.record("Hard/race",4920).time,294.12) and copy.record("Hard/race",300).van=="Test van","name, mode and time persisted")
    sim.complete=true
    u.pause_drive(true)
    await frames()
    await tap("splits")
    check(u.zones.has("report"),"all splits displayed")
    await tap("home")
    await tap("practice")
    await tap("village")
    check(sim.finish_at==300 and u.training and sim.spawn==0. and u.course.path.size()==61,"village only")
    u.menu_choice("recover")
    check(sim.finish_at==300,"preserve village goal on recovery")
    u.menu_choice("restart")
    check(sim.finish_at==300 and sim.elapsed==0.,"village restart")
    # Cross the line partway through a physics tick.
    sim.progress=299.92
    sim.pos=sim.road.flat(sim.progress)
    sim.yaw=sim.road.heading(sim.progress)
    sim.forward=Vector2(sin(sim.yaw),-cos(sim.yaw))
    sim.m.speed=10.
    sim.m.spin.fill(10./sim.m.radius)
    sim.m.handbrake=false
    sim.moving=true
    sim.elapsed=17.
    u._physics_process(1./60.)
    await frames()
    check(sim.complete and sim.progress==300. and u.paused and sim.elapsed>17. and sim.elapsed<17.017,["village ends at Valley Sprint",sim.progress,sim.elapsed])
    check(u.best==294.12 and u.book.record("Hard/race",300).time==17.8,"practice never sets race record")
    check(u.splits.size()==0 and u.book.record(u.race_group(),300).van=="Test van","village one split")
    await tap("splits")
    await tap("restart")
    check(sim.finish_at==300. and sim.progress==0.,"replay village")
    u.menu_choice("home")
    u.menu_choice("start")
    await frames()
    check(sim.finish_at==4920 and u.course.path.size()==985 and not u.training,"full map restored")
    for i in d.names.size():
        for cause in ["Wheelspin then grip","Locked turn on firm ground","Road collapse","High-rev hill start","Sustained high revs"]+sim.suspension.LABELS:
            d.reset()
            d._wear(i,12.,cause)
            check(d.recent_reason(i).split(" ").size()<=3,["short cause",cause])
        var caption=u.damage_caption({"part":i,"amount":100.,"before":0.})
        check(u.bold.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,u.HIT_PX).x<=2.*u.DAMAGE_POS.x-10.,["popup width",caption])
    world.queue_free()
    await process_frame
    await process_frame
    print("SCORING ",n," checks ",failed," failures")
    quit(1 if failed else 0)
