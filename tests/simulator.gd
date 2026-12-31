extends SceneTree

const TABS := ["power","sprint","drag","rolling","top","hill"]
const TESTS := ["sprint","drag","rolling","top","hill"]
var checks=0
var errors=0
var ui
var u

func check(v,x):
    checks+=1
    if not v:
        if errors<40:print("FAIL ",x)
        errors+=1

func _initialize():
    go.call_deferred()
    create_timer(325.).timeout.connect(func():
        print("FAIL simulator QA timeout")
        quit(1))

func waitdraw():
    await process_frame
    await process_frame

func send_touch(p,down:bool,id=2):
    var e=InputEventScreenTouch.new()
    e.position=p*u.unit+u.pad
    e.index=id
    e.pressed=down
    u._input(e)

func send_drag(p,id=2):
    var e=InputEventScreenDrag.new()
    e.position=p*u.unit+u.pad
    e.index=id
    u._input(e)

func send_click(p,down):
    var e=InputEventMouseButton.new()
    e.button_index=MOUSE_BUTTON_LEFT
    e.pressed=down
    e.position=p*u.unit+u.pad
    u._input(e)

func mouse_probe(keys):
    var rect=u.panel.PLOT
    var span=u.panel.xmax
    var p=rect.position+rect.size*Vector2(.4817,.36)
    send_click(p,true)
    await waitdraw()
    check_reading(.4817*span,keys)
    var move=InputEventMouseMotion.new()
    var q=rect.position+rect.size*Vector2(.6431,.62)
    move.position=q*u.unit+u.pad
    u._input(move)
    await waitdraw()
    check_reading(.6431*span,keys)
    send_click(q,false)
    await waitdraw()
    check(u.finger==-1 and u.held=="","mouse releases cursor")

func touch(key):
    if not u.zones.has(key):
        check(false,["missing zone",key,u.zones.keys()])
        return
    var p=u.zones[key].get_center()
    send_touch(p,true)
    send_touch(p,false)
    await waitdraw()

func enter():
    await waitdraw()
    check(ui.zones.has("simulator"),"Simulator in main menu")
    if not ui.zones.has("simulator"):quit(1);return
    var pos=ui.zones.simulator.get_center()
    ui.down(1,pos)
    ui.up(1,pos,false)
    await waitdraw()
    u=ui.simulator
    if not u or not u.get("bay"):print("FAIL no bay");quit(1);return
    check(u.spec==ui.sim.profile and ui.paused and not ui.visible and u.visible,"active van and visibility")
    check(u.zones.has("run") and u.zones.has("compare") and not u.zones.has("clear"),"initial controls")
    check(u.mode=="power" and not u.running and u.TABS==TABS and u.MODES==TESTS,"power first and default, six tabs and five tests")
    check(u.panel.PLOT.size.y>280,"enlarged chart")
    check(u.motor_curves.size()>100 and u.last.is_empty(),"power before measured tests")

func verify_info():
    var expected="info_"+u.mode
    for key in TABS:
        check(u.zones.has("info_"+key)==(key==u.mode),["single active topic",key,u.mode])
    if u.zones.has(expected):
        var hit=u.zones[expected]
        check(hit.position.y>=85 and hit.end.y<=u.panel.PLOT.position.y and hit.position.x>=900,["info beside title",hit])
        check(hit.size.x>=50 and hit.size.y>=50,"readable help touch target")

func verify_controls():
    verify_info()
    for key in ["start","all","surface","view","probe","slower","faster","less","more"]:
        check(not u.zones.has(key),"retired "+key)
    var edge=900
    for key in TABS:
        check(u.zones.has(key),"tab "+key)
        if not u.zones.has(key):continue
        var hit=u.zones[key]
        check(abs(hit.position.x-edge)<=3 and hit.size.x>=100 and hit.size.y>=80,["contiguous full tabs",key,edge,hit])
        edge=hit.end.x
    check(abs(1800-edge)<=3,"full tab width")
    check(u.zones.has("clear")==not u.active_ref.is_empty(),"clear matches comparison")
    for k in u.zones:
        for j in u.zones:
            if str(k)<str(j): check(not u.zones[k].intersects(u.zones[j]),["overlap",k,j])
        if k.begins_with("gear_") or k.begins_with("pull_") or k in ["hill_start","hill_stall"]:
            check(u.zones[k].end.x<=900,["results and selectors under van",k])

# Calculate the ordinate independently from raw saved samples. Never extrapolate
# a second vehicle's trace when its acceleration or stall finished earlier.
func ordinate(values,x,col=1,group=-1):
    var previous=null
    for a in values:
        if group>=0 and a[3]!=group:continue
        if a[0]>=x:
            if a[0]==x:return a[col]
            if previous==null:return null
            return previous[col]+(x-previous[0])*(a[col]-previous[col])/(a[0]-previous[0])
        previous=a
    return null

func expected_at(x,key,ref):
    if ref and u.active_ref.is_empty():return null
    if u.mode=="power":
        return ordinate(u.reference_motor if ref else u.motor_curves,x,1 if key=="torque" else 2)
    var saved=u.reference if ref else u.last
    if saved.is_empty():return null
    if u.mode=="hill":
        var source=saved.result.get("starts" if u.hill_start else "sweeps",{})
        return ordinate(source.get(key,{}).get("points",[]),x)
    return ordinate(saved.traces,x,1,int(key) if u.mode=="rolling" else -1)

func check_reading(x,keys):
    x=clampf(x,u.panel.first_x,u.panel.last_x)
    check(abs(u.cursor_x-x)<0.005,["cursor tracks touch",u.mode,u.cursor_x,x])
    var visible=[]
    for reading in u.panel.readings:
        var key=reading.key
        visible.append(key)
        check(key in keys,["selected key",u.mode,key,keys])
        for side in ["now","ref"]:
            var want=expected_at(u.cursor_x,key,side=="ref")
            var got=reading[side]
            if want==null or got==null:
                check(want==got,["no extrapolation",u.mode,key,u.cursor_x,side,got,want])
            else:
                check(abs(want-got)<0.02,["interpolation",u.mode,key,u.cursor_x,side,got,want])
    check(visible.size()==keys.size() and keys.all(func(k):return k in visible),["readout keys",u.mode,visible,keys])

func probe(keys,full=true):
    check(u.zones.has("chart"),["chart interactive",u.mode])
    if not u.zones.has("chart"):return
    var span=u.panel.xmax
    var rect=u.panel.PLOT
    var x1=0.4237 if u.mode=="power" else 0.0357
    var x2=0.5932
    var x3=0.8923
    var p=rect.position+rect.size*Vector2(x1,.52)
    send_touch(p,true)
    send_touch(p,false)
    await waitdraw()
    check_reading(x1*span,keys)
    if not full:return
    send_touch(p,true)
    var q=rect.position+rect.size*Vector2(x2,.18)
    send_drag(q)
    await waitdraw()
    check_reading(x2*span,keys)
    var sel=u.cursor_x
    send_drag(p,4)
    send_touch(p,false,4)
    check(u.cursor_x==sel and u.finger==2,"scrubbing belongs to first finger")
    var end=rect.position+rect.size*Vector2(x3,.79)
    send_drag(end)
    send_touch(end,false)
    await waitdraw()
    check_reading(x3*span,keys)
    var frozen=u.cursor_x
    send_drag(q)
    await waitdraw()
    check(u.finger==-1 and u.cursor_x==frozen,"lift leaves inspection cursor in place")
    if u.mode=="power":
        await mouse_probe(keys)
        send_touch(p,true)
        send_drag(Vector2(36.,p.y))
        await waitdraw()
        check_reading(0.,keys)
        send_touch(Vector2(1850.,q.y),false)
        await waitdraw()
        check_reading(span,keys)
    if u.mode=="sprint" and not u.reference.is_empty() and u.spec!=u.active_ref.spec:
        var gap=0.5*(u.last.traces.back()[0]+u.reference.traces.back()[0])
        var mid=rect.position+rect.size*Vector2(gap/span,.25)
        send_touch(mid,true)
        send_touch(mid,false)
        await waitdraw()
        check_reading(gap,keys)
        check((u.panel.readings[0].now==null)!=(u.panel.readings[0].ref==null),"only longer trace gets a reading past first finish")

func inspect_hill():
    var r=u.last.result
    check(r.sweeps.size()==5 and r.launch.size()==2 and r.surface==0,"road stall measurements")
    for retired in ["target","grade","hold","matched","at_speed","checked"]:
        check(not r.has(retired),"no old probes "+retired)
    check(r.get("starts",{}).size()==2,"two saved standing-start traces")
    for g in u.Hill.START_GEARS:
        var start=r.get("starts",{}).get(g,{})
        check(start.get("grade")==r.launch[g] and start.get("points",[]).size()>1,["start trace matches best grade",g])
    check(not u.hill_start and u.focus_gear=="","initial stall overview")
    await probe(u.Hill.GEARS)
    for gear in u.Hill.GEARS:
        await touch("gear_"+gear)
        check(u.focus_gear==gear,"focus gear "+gear)
        await probe([gear],false)
    await touch("gear_4")
    check(u.focus_gear=="","overview")
    await touch("hill_start")
    check(u.hill_start and u.focus_gear=="","switch to hill starts")
    verify_controls()
    for g in ["2","3","4"]:
        check(not u.zones.has("gear_"+g),"no hill start in "+g)
    await probe(u.Hill.START_GEARS)
    for gear in u.Hill.START_GEARS:
        await touch("gear_"+gear)
        check(u.focus_gear==gear,"focus hill start "+gear)
        await probe([gear],false)
    await touch("hill_stall")
    check(not u.hill_start and u.focus_gear=="","return to stall overview")

func inspect_comparison(n):
    var before=FileAccess.get_file_as_bytes(u.store_path)
    if n==0:
        # A van from the garage that has not yet run must never inherit
        # current numbers from its pinned comparison.
        await touch("van_next")
        await touch("sprint")
        check(u.last.is_empty() and u.reference.number==1,"comparison-only sprint")
        await probe(["speed"],false)
        await touch("hill")
        check(u.last.is_empty() and u.reference.number==1,"comparison-only road stall")
        await touch("gear_2")
        await probe(["2"],false)
        await touch("hill_start")
        await probe(u.Hill.START_GEARS,false)
        await touch("van_prev")
        check(u.last_id==1 and u.spec==ui.sim.profile and u.reference.number==1,"comparison retained through van change")
    for key in TABS:
        await touch(key)
        verify_controls()
        check(u.active_ref.get("number")==1 and u.active_ref.spec.name=="The O.G." and not u.archive,"overlay "+key)
        if key=="power":
            check(not u.reference_motor.is_empty() and not u.motor_curves.is_empty() and u.last.is_empty(),"power only from engine")
            await probe(["torque","power"])
            continue
        check(u.last_id==n+1 and u.last.spec==u.spec and u.last.number==n+1 and u.reference.number==1,"linked result "+key)
        if key=="hill":
            await inspect_hill()
        elif key=="rolling":
            await probe(["0","1","2","3"])
            for group in 4:
                await touch("pull_"+str(group))
                check(u.focus_pull==group,["rolling selection",group])
                await probe([str(group)],false)
            await touch("pull_3")
            check(u.focus_pull==-1,"rolling clear")
        else:
            await probe(["speed"])
    await touch("clear")
    check(u.reference.is_empty() and u.active_ref.is_empty() and u.reference_motor.is_empty() and not u.archive,"one-tap clear on chart")
    await touch("power")
    await probe(["torque","power"],false)
    await touch("compare")
    await touch("ref_0")
    check(u.active_ref.get("number")==n+1 and u.zones.has("clear"),"pin from Power Curve")
    await touch("compare")
    await touch("ref_0")
    check(u.active_ref.is_empty() and u.reference_motor.is_empty() and not u.archive,"tap same run to clear")
    check(FileAccess.get_file_as_bytes(u.store_path)==before,"inspection and clearing do not change history")
    for key in TESTS:
        await touch(key)
        check(u.active_ref.is_empty() and u.reference.is_empty() and not u.zones.has("clear"),["all tabs cleared",key])

func session(n):
    var m=ui.m
    var record=[m.speed,m.rpm,m.state,m.fuel,ui.sim.progress,ui.sim.elapsed,ui.sim.damage.peak(),ui.best]
    await enter()
    check(u.rate==2,"initial 4x")
    await touch("rate")
    check(u.rate==3,"speed button")
    await probe(["torque","power"])
    for key in TABS:
        await touch(key)
        verify_controls()
        check(u.mode==key,"tab "+key)
        await touch("info_"+key)
        check(u.info_key==key and not u.zones.has("run") and not u.zones.has("chart"),"help overlay "+key)
        check(u.panel.EXPLANATIONS[key].size()==3,"specific guide "+key)
        if key=="hill":
            u.back()
            await waitdraw()
        else: await touch("close_info")
        check(u.info_key=="" and u.mode==key,"back to tab")
    await touch("power")
    await touch("run")
    check(u.running and u.mode=="sprint","run from power starts suite")
    verify_info()
    await touch("info_sprint")
    var t=u.test.time
    u._process(.13)
    check(u.info_key=="sprint" and u.test.time==t,"help pauses")
    await touch("close_info")
    u._process(.13)
    check(u.test.time>t,"help resumes")
    await touch("cancel")
    check(not u.running and u.seq==n and u.runs.size()==n,"stop before first result")
    await touch("hill")
    if n==1:
        await touch("compare")
        await touch("ref_0")
        check(u.active_ref.number==1 and u.reference.spec.name=="The O.G.","run 1 pinned")
    await touch("mute")
    await touch("run")
    var seen=[]
    for k in 1900:
        if not u.running and u.pending=="":break
        if not seen.has(u.mode):
            seen.append(u.mode)
            await waitdraw()
            verify_info()
            check(not u.zones.has("run") and not u.zones.has("van_next"),"locked while running")
            if n: check(u.reference.get("number")==1 and u.active_ref.number==1,"sync reference during "+u.mode)
        u._process(.125)
        if k%27==0:await waitdraw()
    print("Run ",n+1," seen ",seen," saved ",u.seq," issue ",u.saving_issue)
    check(seen==TESTS and u.seq==n+1 and not u.running and u.pending=="","complete all")
    check(not u.saving_issue and u.records.size()==5 and u.runs.size()==n+1,"saved")
    check(record==[m.speed,m.rpm,m.state,m.fuel,ui.sim.progress,ui.sim.elapsed,ui.sim.damage.peak(),ui.best],"no race mutation")
    await waitdraw()
    if not n:
        await touch("compare")
        await touch("ref_0")
    await inspect_comparison(n)
    await touch("back")
    check(ui.simulator==null and ui.home and ui.visible and ui.paused,"leave")

func go():
    root.content_scale_size=Vector2i(1800,810)
    root.size=Vector2i(1800,810)
    var screen=load("res://Pass.tscn").instantiate()
    root.add_child(screen)
    ui=screen.driving
    await session(0)
    ui.open_garage()
    var garage=ui.garage
    garage.action("next")
    garage.action("choose")
    ui.close_garage()
    await waitdraw()
    root.size=Vector2i(1440,1080)
    check(ui.sim.profile.name=="Jagdwagen","van switch")
    await session(1)
    await enter()
    check(u.seq==2 and u.runs.size()==2 and u.runs[1].tests.size()==5 and u.runs[0].tests.size()==5,"relaunch results")
    await touch("hill")
    check(u.last.get("result",{}).get("starts",{}).size()==2,"standing curves persisted")
    await touch("hill_start")
    await probe(u.Hill.START_GEARS)
    await touch("compare")
    await touch("ref_1")
    await touch("run")
    check(u.active_ref.get("number")==1 and u.zones.has("clear"),"clear remains available during new run")
    await touch("clear")
    check(u.active_ref.is_empty() and u.running and u.mode=="sprint","clear while test continues")
    u._notification(NOTIFICATION_APPLICATION_PAUSED)
    var t=u.test.time
    u._process(.15)
    check(t==u.test.time,"suspended test")
    u._notification(NOTIFICATION_APPLICATION_RESUMED)
    u.back()
    u.back()
    ui.start_run(0.,false)
    check(ui.sim.van.visible and not ui.paused and ui.simulator==null,"return to race")
    screen.queue_free()
    await waitdraw()
    await create_timer(.5).timeout
    print("SIMULATOR ",checks," checks ",errors," failures")
    quit(1 if errors else 0)
