extends SceneTree
const Ride = preload("res://ride.gd")
const Spec = preload("res://spec.gd")
const Road = preload("res://road.gd")
const DT = 1./60.
var total:=0
var errors:=0
func check(ok, detail):
    total+=1
    if ok: return
    errors+=1
    if errors<15: print("FAIL ",detail)
func _initialize(): run.call_deferred()

func place(d,side,clearance,v,angle):
    var s:=35.
    var x:float=side*(d.road.width(s)-d.footprint-clearance)
    d.progress=s
    d.pos=d.road.flat(s,x)
    d.lateral=x
    d.yaw=d.road.heading(s)+side*signf(v)*angle
    d.align_axes()
    d.m.speed=v
    d.rail_contact=false
    d.blocked=0.
    d.angle=0.

func margins(d):
    for side in [-1.,1.]:
        for speed in [-3.,1.,8.,25.,32.]:
            for step in [1./30.,1./60.,1./120.]:
                for assist in [false,true]:
                    d.assist=assist
                    for gap in [2.,1.,.55,.4,.25,.1,.01]:
                        for heading in [-.001,.001]:
                            place(d,side,gap,speed,heading)
                            d.advance_chassis(speed*step)
                            check(not d.rail_contact and d.collision_speed==0.,["phantom contact",speed,gap])
                            check(absf(d.m.speed-speed)<.00001,["lost speed before contact",speed,gap,heading,d.m.speed])
                    var old:=absf(speed)
                    for heading in [.001,.15,.52]:
                        place(d,side,0.,speed,heading)
                        d.advance_chassis(speed*step)
                        check(d.rail_contact and d.blocked>0.,["missed rail",side,speed,heading])
                        check(absf(d.collision_speed-speed*sin(heading))<.0001,"normal direction impact speed")
                        check(absf(d.m.speed)<old and signf(d.m.speed)==signf(speed),"increasing scrub with angle")
                        if heading==.001: check(absf(d.m.speed)>absf(speed)*.998,"no heavy braking on shallow scrape")
                        old=absf(d.m.speed)

func pull(d, speed, on, turn, hand, request, vc:=0., lock:=false, hz:=60):
    d.m.reset()
    d.m.coupled=on
    d.m.front_lock=lock
    d.m.rear_lock=lock
    d.m.speed=speed
    d.m.vc=vc
    d.steering_held=hand
    d.rack=turn
    for k in int(hz*.25): d.steer_step(1./hz,request)
    return d.rack

func steering(d):
    d.road=null
    d.assist=false
    for side in [1.,-1.]:
        check(pull(d,0.,true,.6*side,false,0.)==.6*side,"no stationary sweep")
        for v in [-6.,1.1,4.,9.,21.]:
            var plain=absf(pull(d,v,false,.62*side,true,.62*side))
            var held=absf(pull(d,v,true,.62*side,true,.62*side))
            var load=absf(pull(d,v,true,.62*side,true,.62*side,.8))
            check(plain>held and held>load and load>.40,["VC restoring force while held",v,plain,held,load])
            var loose=absf(pull(d,v,false,side,false,0.))
            var vc=absf(pull(d,v,true,side,false,0.))
            var locked=absf(pull(d,v,true,side,false,0.,0.,true))
            check(vc<loose and vc>0. and locked>vc,["VC assists release and retains lock resistance",v,loose,vc,locked])
            check(absf(vc-absf(pull(d,v,true,side,false,0.,0.,false,120)))<.00001,"consistent rack at 120Hz")
            d.steering_held=true
            for i in 180: d.steer_step(DT,side)
            check(absf(d.rack-side)<.00001,"full lock reachable")
            d.steering_held=false
            for i in 240: d.steer_step(DT,0.)
            check(d.rack==0. and d.angle==0.,"no overshoot on release")
    d.m.coupled=true
    d.m.patch_load[0]=0.
    d.m.patch_load[1]=0.
    check(d.vc_centring()==0.,"no restoring force without ground contact")

func pedal(c):
    var sim = c.sim
    var m = c.m
    for side in [-1.,1.]:
        c.start_run(0.,false)
        sim.muted=true
        sim.assist=false
        place(sim,side,.25,25.,.001)
        m.handbrake=false
        m.state="running"
        m.gear="4"
        m.spin.fill(m.speed/m.radius)
        m._clutch_t=2.
        m._boost=1.
        m.rpm=m.gear_rpm(m.speed,m.gear)
        m.shaft_rpm=m.rpm
        sim.last_speed=m.speed
        sim.pose(DT,true,0.)
        var pos=c.GAS.position+Vector2(22.,1.)
        c.down(0,pos)
        for slot in 4:
            c.down(slot+1,c.WHEEL)
            for _tick in 12:
                c._physics_process(DT)
                check(c.owns("gas") and c.gas>.99 and c.brake==0.,"continuous throttle while steering")
                check(m.state=="running" and m.speed>24.95 and not sim.rail_contact,["full throttle on open pavement",sim.profile.name,sim.progress,m.speed])
            c.up(slot+1,c.WHEEL,false)
        print(sim.profile.name," 90 km/h approaching road edge with 25 cm gap -> ",snappedf(m.speed*3.6,.01)," km/h after 0.8 s")
        c.up(0,pos,false)
        check(c.gas==0. and not c.owns("gas"),"no stuck gas after release")
        check(m.fuel>0.8 and m.temp<100. and m.failure=="","no heat/fuel failure during pull")
        m.fuel=0.
        m.step(DT,1.,0.,0.,sim.grip)
        check(m.state=="stalled","retain genuine fuel exhaustion")
        c.menu_choice("home")

func stall_checks(m):
    for gear in ["N","G","1"]:
        m.reset()
        m.state="running"
        m.rpm=m.idle
        m.gear=gear
        for i in 70: m._ignition(DT,1.,0.)
        check((m.state=="running")==(gear=="N"),["no handbrake load in neutral",gear])
    for direction in [1.,-1.]:
        m.reset()
        m.state="running"
        m.handbrake=false
        m.gear="G"
        m.rpm=m.idle*2.
        m.speed=2.*direction
        for i in 180: m._ignition(DT,0.,.09)
        check(m.stutter==0 and m.state=="running","light brake in G at speed")
        m.speed=0.
        m.rpm=m.idle*.7
        for i in 128: m._ignition(DT,0.,.8)
        check(m.state=="stalled","genuine brake stall in G")
    m.reset()

func run():
    for spec in [Spec.stock(),Spec.jagdwagen()]:
        var d=Ride.new()
        d.road=Road.new()
        d.muted=true
        check(d.configure(spec),"configured")
        stall_checks(d.m)
        margins(d)
        steering(d)
    var world=load("res://Pass.tscn").instantiate()
    root.add_child(world)
    var c=world.driving
    c.set_physics_process(false)
    c.set_process(false)
    await process_frame
    pedal(c)
    c.open_garage()
    c.garage.action("next")
    c.garage.action("choose")
    c.close_garage()
    check(c.sim.profile.name=="Jagdwagen","second van")
    pedal(c)
    world.queue_free()
    await process_frame
    await process_frame
    print("ROAD EDGE AND VC ",total," checks ",errors," failures")
    quit(1 if errors else 0)
