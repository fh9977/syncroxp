extends SceneTree
var n = 0
var errors = 0
func check(ok,desc):
    n += 1
    if not ok:
        errors+=1
        print("FAIL ",desc)
func _initialize():
    go.call_deferred()
func go():
    root.content_scale_size=Vector2i(1800,810)
    root.size=Vector2i(1536,690)
    var world=load("res://Pass.tscn").instantiate()
    root.add_child(world)
    var ui=world.driving
    ui.sim.muted=true
    ui.set_physics_process(false)
    ui.set_process(false)
    ui.start_run(645.,true)
    var d=ui.sim.damage
    check(ui.damage_text()=="Damage: 0%" and ui.damage_flights.is_empty(),"new start")
    d._wear(d.FRONT_SUSP,2.9,"Heavy compression")
    ui._process(.1)
    check(ui.damage_flights.size()==1 and ui.damage_text()=="Damage: 0%","first impact")
    d._wear(d.FRONT_SUSP,4.4,"Heavy compression")
    ui._process(.1)
    check(ui.damage_flights.size()==1 and ui.damage_caption(ui.damage_flights[0])=="Front suspension   +7%","aggregate front suspension hits")
    d._wear(d.BODY,4.3,"Rocks")
    d._wear(d.REAR_DIFF,2.6,"Locked turn")
    ui._process(.1)
    check(ui.damage_flights.size()==3,"independent component hits")
    check(ui.damage_flights[1].age<0. and ui.damage_flights[2].age<ui.damage_flights[1].age,"different take-off times")
    for i in 3:ui._process(.1)
    await process_frame
    await process_frame
    ui.down(0,ui.STATUS_AREA.get_center())
    check(ui.paused and ui.menu_page==3 and d.peak()==7 and ui.damage_text()=="Damage: 7%","immediate report available")
    var age=ui.damage_flights[0].age
    ui._process(1.)
    check(ui.damage_flights[0].age==age,"pause holds flights")
    ui.menu_choice("resume")
    for i in 12:
        ui._process(.1)
        if i%3==0:await process_frame
    check(ui.damage_flights.size()==2 and ui.damage_text()=="Damage: 7%" and ui.damage_flash>0.,"land and highlight")
    for i in 22:ui._process(.1)
    check(ui.damage_flights.is_empty() and ui.damage_text()=="Damage: 7%" and ui.damage_flash==0.,"worst component rather than sum")
    d._wear(d.FRONT_SUSP,3.6,"Heavy compression")
    ui._process(.0167)
    check(ui.damage_caption(ui.damage_flights[0])=="Front suspension   +3%","incremental display")
    var old=ui.sim.elapsed
    ui.pause_drive(true)
    await process_frame
    await process_frame
    check(ui.zones.has("camera") and ui.zones.has("recover") and not ui.zones.has("practice") and not ui.zones.has("help"),"pause buttons")
    ui.down(2,ui.zones.recover.get_center())
    check(ui.damage_flights.is_empty() and ui.damage_text()=="Damage: 0%" and not ui.paused,"clear on recovery")
    check(ui.sim.elapsed==old+60.0 and ui.penalty_flights.size()==1 and ui.timer_text()==ui.formatted(old),"existing time penalty")
    for i in 20: ui._process(.1)
    check(ui.timer_text()==ui.formatted(old+60.) and ui.penalty_flights.is_empty(),"time lands correctly")
    ui.start_run(0,false)
    d._wear(d.VC,.04,"Hot")
    ui._process(.01)
    check(ui.damage_caption(ui.damage_flights[0])=="Viscous coupling   <1%","first fractional wear")
    for i in 80:
        d._wear(d.VC,.01,"Hot")
        ui._process(.03)
    check(ui.damage_flights.is_empty() and ui.damage_text()=="Damage: <1%","subpercent no flood")
    d._wear(d.ENGINE,100.,"Water ingestion")
    ui._process(.01)
    check(ui.damage_caption(ui.damage_flights[0])=="Engine   +100%","fatal")
    ui._process(1.4)
    check(ui.damage_text()=="Damage: 100%","fatal lands")
    ui.start_run(0,false)
    for i in 8:
        for k in 80:
            d._wear(i,.25,"Test")
            ui._process(.016)
            check(ui.damage_flights.size()<=10,"bounded flights")
        if i%2==0:await process_frame
    ui._process(12.)
    check(ui.damage_flights.size()==0 and ui.damage_text()=="Damage: 20%","many hits complete")
    for i in 8:
        check(ui.landed_damage[i]==20.,"no missed %d"%i)
        var s=ui.damage_caption({"part":i,"amount":100.,"before":0})
        for j in 80:
            var t=smoothstep(.53,1.38,j*.01725)
            var px=roundi(40.-21.*t)
            var w=ui.bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
            check(lerpf(659,208,t)>w*.5,"caption fits on arrival")
    ui.menu_choice("restart")
    check(ui.damage_text()=="Damage: 0%" and ui.damage_flights.is_empty(),"restart")
    world.queue_free()
    await process_frame
    await process_frame
    print("DAMAGE HUD ",n," checks ",errors," failures")
    quit(1 if errors else 0)
