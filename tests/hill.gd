extends SceneTree

const Hill = preload("res://dyno_hill.gd")
const Spec = preload("res://spec.gd")
var checks := 0
var errors := 0

func check(ok, detail):
    checks += 1
    if not ok:
        if errors<15: print("FAIL ",detail)
        errors += 1

func exercise(h, d, starts := {}, limits := [], g_cause := ""):
    var snapshot = d.duplicate(true)
    check(Spec.validate(d)=="", "valid "+d.name)
    h.start(d)
    var starting := []
    var rolling := []
    var stalled := {}
    var observed := {}
    var pulls := []
    var previous := {}
    var starts_observed := {}
    var mu = .94*h.m.road_factor
    check(h.grip==[mu,mu,mu,mu] and h.gas==.84 and h.stage==0, "dry road reset")
    for t in 210000:
        if h.done: break
        var g = h.gear
        var grade = h.trial
        var stamp = g+"@"+str(grade)
        if h.ticks==0:
            check(h.launch!=h.testing_stall and h.m.coupled and h.m.gear==g,"two phases only "+stamp)
            if h.launch:
                starts_observed[g] = []
                if not g in starting: starting.append(g)
                check(h.m.speed==0 and h.m.handbrake and g in ["1","G"],"standing start "+g)
                check(grade==previous.get(g,ceili(100.*mu)+1)-1,"descending attempts "+stamp)
                previous[g] = grade
            if h.testing_stall:
                if not g in rolling: rolling.append(g)
                check(absf(h.m.rpm-h.m.peak_torque_rpm)<.01 and not h.m.handbrake and h.gas==1., "peak rpm "+stamp)
                check(not stamp in pulls,"unique trials "+stamp)
                pulls.append(stamp)
        if h.launch and h.ticks%3==0:
            starts_observed[g].append([h.ticks/60.,h.m.rpm])
        if h.testing_stall:
            if h.m._lug_time>=.54: stalled[stamp]=true
            if h.spinning>=59 or h.slipping>=59 or h.rolling_back>=89: observed[stamp]=true
        h.tick()
    var r = h.result
    check(h.done and r.ok and r.sweeps.size()==5 and not h.testing_stall and not h.launch and h.gas==0.,"all gears complete")
    check(snapshot==d,"unchanged van")
    check(r.surface==0 and r.keys().size()==7 and r.has("starts"), "only road stall and hill start data")
    var saved_starts=r.get("starts",{})
    for g in saved_starts: check(g in Hill.START_GEARS,"only save standing launch in 1 and G")
    for g in Hill.START_GEARS:
        if r.launch[g]<0:
            check(not saved_starts.has(g),"no curve for no launch")
            continue
        var saved=saved_starts.get(g,{})
        var points=saved.get("points",[])
        check(saved.get("grade")==r.launch[g],"curve is from steepest successful start "+g)
        check(points.size()==91 and starts_observed[g].size()==90,"4.5 second standing start trace")
        for i in points.size():
            check(absf(points[i][0]-i*.05)<.00001 and is_finite(points[i][1]) and points[i][1]>0.,"trace bounds "+g)
            if i<starts_observed[g].size():
                check(points[i][1]==starts_observed[g][i][1],"actual RPM sample "+g+" at "+str(points[i][0]))
    check(starting==["1","G"] and r.launch.size()==2 and r.standing==max(r.launch["G"],r.launch["1"]),"starts only")
    check(rolling==["G","1","2","3","4"],"every rolling gear")
    check(r.standing<=100 and (r.standing<0 or r.standing==r.launch[r.start_gear]),"max grade")
    if not starts.is_empty(): check(r.launch==starts,"v1.30 launches "+d.name)
    var rows := []
    for g in r.sweeps:
        var item = r.sweeps[g]
        var stamp = g+"@"+str(item.grade)
        rows.append(stamp+" "+item.cause+" %.1fs"%item.seconds)
        check(item.grade>=0 and item.grade<=100 and item.points.size()>=2 and item.points[-1]==[item.seconds,item.rpm],"valid trace")
        check(item.seconds<=Hill.STALL_SECONDS and absf(item.points[0][1]-d.torque_rpm)<.01,"trace bounds")
        check(stamp in pulls and (item.grade==0 or item.cause=="No stall" or (g+"@"+str(item.grade-1)) in pulls),"adjacent grade tested "+stamp)
        if item.cause=="Stall":
            check(g!="G" and stalled.has(stamp) and item.rpm<h.m.idle,"stall "+stamp)
        elif item.cause=="No stall":
            check(item.grade==100,"rig limit "+stamp)
        else:
            check(observed.has(stamp),"limit "+stamp)
        if not limits.is_empty():
            check(item.grade==limits[Hill.GEARS.find(g)] and item.cause==(g_cause if g=="G" else "Stall"),"v1.30 "+d.name+" "+stamp)
    print(d.name," ",roundi(h.time),"s ",r.launch,"  ",rows)

func _initialize():
    var h=Hill.new()
    exercise(h,Spec.stock(),{"1":38,"G":86},[94,68,28,16,8],"Wheelspin")
    exercise(h,Spec.jagdwagen(),{"1":38,"G":68},[77,41,20,11,6],"Clutch slip")
    var camper=Spec.jagdwagen()
    camper.merge({"name":"Loaded camper","mass":3100.,"tread":"MT","pressure":1.9,"direct_final":4.5},true)
    exercise(h,camper)
    var custom=Spec.stock()
    custom.merge({"name":"Low clutch capacity","tread":"Road","capacity":125.,"direct_final":5.2},true)
    exercise(h,custom)
    print("ROAD STALL ",checks," checks ",errors," errors")
    quit(1 if errors else 0)
