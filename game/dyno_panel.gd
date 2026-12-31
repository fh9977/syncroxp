extends RefCounted

const PRINT = preload("res://hud/BarlowCondensed_700Bold.ttf")
const HEAD = preload("res://hud/BarlowCondensed_700Bold_Italic.ttf")
const DARK = Color("#071116")
const NAVY = Color("#102027")
const PLATE = Color("#172e35")
const GRID = Color("#294047")
const MUTE = Color("#abbec1")
const PAPER = Color("#fff4dc")
const WHITE = Color("#eef6f5")
const AQUA = Color("#38e3ce")
const GOLD = Color("#ffbd57")
const RED = Color("#f06044")
const COLOURS = [Color("#ff7964"),GOLD,AQUA,Color("#6cb8ff"),Color("#c7a2ff")]
const PLOT = Rect2(984,196,768,348)
const TITLES = ["POWER CURVE","0–100 KM/H","¼ MILE","ROLLING","TOP SPEED","ROAD STALL TEST"]
const NAMES = ["Power curve","Acceleration","Quarter mile","Rolling acceleration","Top speed","Road stall test"]
const TAB_WIDTHS = [168,148,115,129,144,196]
const OLD_SURFACES = ["Dry asphalt","Wet asphalt","Gravel","Mud","Snow"]
const AXIS = ["G","1","2","3","4"]
const PULLS = ["3rd  40–80","3rd  60–100","4th  40–80","4th  60–100"]
var u
var xmax := 0.
var ymax := 0.
var first_x := 0.
var last_x := 0.
var touchable := false
var result := {}
var trace := []
var series := []
var readings := []
var comparing := false
var start_view := false

func rect(x,y,w,h,c):
    u.draw_rect(Rect2(x,y,w,h),c)
func line(a,b,c,width:=2.):
    u.draw_line(a,b,c,width,true)
func text(t,x,y,sz,tint=WHITE,align=0.,width=0.,face=PRINT):
    var s := str(t)
    var dx: float = face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
    if width>0. and dx>width:
        sz = maxi(14,floori(sz*width/dx))
        dx = face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
        if dx>width:
            while s.length()>0 and dx>width:
                s = s.left(-1)
                dx = face.get_string_size(s+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
            s += "…"
    u.draw_string(face,Vector2(x-align*dx,y+(face.get_ascent(sz)-face.get_descent(sz))*.5),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,tint)
func button(key,s,x,y,w,h,tint=PLATE,col=WHITE,sz=28):
    var r = Rect2(x,y,w,h)
    u.zones[key] = r
    u.draw_rect(r,tint.lightened(.14) if u.held==key else tint)
    u.draw_rect(r,Color(1,1,1,.16),false,1.)
    text(s,r.get_center().x,r.get_center().y,sz,col,.5,w-12.)
func dial(x,w,caption,value,tint=WHITE):
    text(caption,x+w*.5,612,23,MUTE,.5,w-12)
    text(value,x+w*.5,659,47,tint,.5,w-12,HEAD)
func fmt(t):
    return "—" if t<0 else "%.2f s" % t
func pct(x):
    return "—" if x<0 else "%d%%" % x
func deg(x):
    return "%.1f°" % rad_to_deg(atan(x*.01))
func name_of(key):
    return NAMES[u.TABS.find(key)]
func scale_for(value: float,step:float) -> float:
    return maxf(step,ceilf(value/step)*step)

func paint(host):
    u = host
    u.zones.clear()
    touchable = not u.running and u.pending==""
    comparing = not u.active_ref.is_empty()
    result = u.test.result if u.running else u.last.get("result",{})
    start_view = u.mode=="hill" and (u.test.launch if u.running else u.hill_start)
    trace = []
    series.clear()
    readings.clear()
    if u.mode not in ["hill","power"]: trace = u.test.traces if u.running else u.last.get("traces",[])
    rect(-1500,-1500,4800,3810,DARK)
    workshop()
    rect(900,0,900,810,NAVY)
    if u.info_key!="":
        u.zones.clear()
        rect(0,0,900,810,Color(DARK,.58))
        u.zones.close_info_left = Rect2(0,0,900,810)
        tabs()
        information()
    elif u.archive:
        # The log owns all touches while open, including the left footer.
        u.zones.clear()
        u.zones.close_log = Rect2(646,714,226,75)
        u.zones.back = Rect2(0,0,278,85)
        archive()
    else:
        tabs()
        match u.mode:
            "power": engine_plot()
            "hill": stall_plot()
            _: road_plot()
        inspect_plot()
        footer()
    rect(898,0,2,810,GRID)
    u = null

func tabs():
    var left := 900.
    for j in 6:
        var key: String = u.TABS[j]
        var active: bool = key==u.mode
        var w: float = TAB_WIDTHS[j]
        rect(left,0,w-1.,85,PLATE if active else DARK)
        if touchable and u.info_key=="": u.zones[key] = Rect2(left,0,w,85)
        text(TITLES[j],left+w*.5,41,28,AQUA if active else (WHITE if touchable else MUTE),.5,w-15.)
        if active: rect(left,79,w,6,AQUA)
        left += w

func selector():
    var can_change: bool = touchable and not u.archive and u.van_count>1
    rect(632,9,250,66,NAVY)
    u.draw_rect(Rect2(632,9,250,66),GRID.lightened(.2),false,1.6)
    for i in 2:
        var k := "van_prev" if i==0 else "van_next"
        if can_change:
            u.zones[k] = Rect2(628+i*129,0,129,85)
            if u.held==k: rect(634+123*i,11,123,62,PLATE)
        var dx := -1. if i==0 else 1.
        var p := Vector2(757+dx*89,42)
        var tint := PAPER if can_change else GRID.lightened(.23)
        line(p+Vector2(-dx*8,-14),p+Vector2(dx*6,0),tint,4.5)
        line(p+Vector2(dx*6,0),p+Vector2(-dx*8,14),tint,4.5)
    text("%02d  /  %02d" % [u.van_index+1,u.van_count],757,41,29,WHITE if can_change else MUTE,.5,124)

func workshop():
    rect(0,0,900,85,DARK)
    u.zones.back = Rect2(0,0,278,85)
    line(Vector2(44,26),Vector2(27,42),GOLD,5.)
    line(Vector2(27,42),Vector2(44,58),GOLD,5.)
    text("SIMULATOR",65,41,48,PAPER,0,212,HEAD)
    text(u.spec.name.to_upper(),298,27,30,WHITE,0,312)
    text("%s   /   %d kg   /   %.2f final" % [u.spec.engine,u.spec.mass,u.tune.final_drive],298,60,21,MUTE,0,319)
    selector()
    u.draw_texture_rect(u.bay.get_texture(),Rect2(0,85,900,500),false)
    rect(0,585,900,112,DARK)
    if u.running:
        var m = u.test.m
        for x in [240,462,590]: rect(x,606,2,68,GRID)
        dial(12,224,"KM/H","%.1f"%(absf(m.speed)*3.6),AQUA)
        dial(241,220,"RPM","%d"%m.rpm)
        dial(463,126,"GEAR",m.gear,GOLD)
        if u.mode=="hill":
            var g = u.test.grade*100.
            dial(591,295,"GRADE","%d%%   %s"%[roundi(g),deg(g)],GOLD)
        elif u.mode=="drag": dial(591,295,"DISTANCE","%.1f m"%u.test.distance)
        else: dial(591,295,"PULL TIME" if u.mode=="rolling" else "TIME","%.2f s"%u.test.time)
    elif u.mode=="hill": hill_bar()
    elif u.mode=="power":
        result_row(["PEAK TORQUE","PEAK POWER","REV LIMIT"],power_values(u.spec),power_values(u.active_ref.spec) if comparing else [],[AQUA,GOLD,MUTE])
    else: road_bar()
    rect(0,697,900,113,NAVY)
    if u.archive:
        text("SAVED RUNS",37,748,38,PAPER,0,400,HEAD)
        button("close_log","BACK" if not u.delete_request.is_empty() else "CLOSE",646,714,226,75)
        return
    if touchable:
        button("run","RUN TESTS",28,714,437,76,AQUA,DARK,36)
    else:
        button("cancel","STOP",28,714,143,76,RED,DARK,33)
        var status = u.test.status if u.running else "Next   /   " + name_of(u.pending)
        text(status,187,737,28,WHITE,0,278)
        var info = "TEST %d / 5" % [u.MODES.find(u.mode)+1]
        if u.running: info += "    •    BOOST   %d%%" % roundi(u.test.m._boost*100.)
        text(info,187,774,22,MUTE,0,278)
    button("mute","SOUND" if not u.muted else "MUTED",481,714,164,76,PLATE,AQUA if not u.muted else MUTE,28)
    var rate: int = u.playback_rate()
    button("rate",("FAST   " if rate>u.RATES[u.rate] else "PLAY   ")+"%d×" % rate,661,714,211,76,DARK,GOLD,29)

func power_values(d):
    return ["%.0f Nm @ %d rpm"%[d.torque,d.torque_rpm],"%.1f kW @ %d rpm"%[d.power,d.power_rpm],"%d rpm"%d.redline]

func metrics(r):
    if r.is_empty(): return ["—","—","—","—"]
    match u.mode:
        "sprint": return [fmt(r.splits["30"]),fmt(r.splits["50"]),fmt(r.splits["80"]),fmt(r.splits["100"])]
        "rolling": return [fmt(r.rolling["3_40"]),fmt(r.rolling["3_60"]),fmt(r.rolling["4_40"]),fmt(r.rolling["4_60"])]
        "drag": return [fmt(r.time),"%.2f km/h"%r.speed if r.ok else "—",r.gear if r.ok else "—","%d"%r.rpm if r.ok else "—"]
        "top": return ["%.2f km/h"%r.speed if r.ok else "—",r.gear if r.ok else "—","%d"%r.rpm if r.ok else "—",r.get("limit","—")]
    return []

func road_bar():
    var captions = {"sprint":["0–30","0–50","0–80","0–100"],"rolling":PULLS,
        "top":["TOP SPEED","GEAR","RPM","LIMIT"],"drag":["¼ MILE TIME","FINISH SPEED","GEAR","RPM"]}[u.mode]
    var ref = metrics(u.reference.get("result",{})) if comparing else []
    result_row(captions,metrics(result),ref,COLOURS if u.mode=="rolling" else [AQUA,AQUA,AQUA,AQUA])

func result_row(captions,now,ref,colours):
    var weights := [330,330,240] if u.mode=="power" else [225,225,225,225]
    if u.mode=="top": weights = [238,132,172,358]
    if u.mode=="drag": weights = [240,268,158,234]
    var left := 0.
    for i in captions.size():
        var w: float = weights[i]
        var x := left+w*.5
        if u.mode=="rolling":
            if u.focus_pull==i: rect(left,585,w,112,PLATE)
            if touchable and (now[i]!="—" or (comparing and ref[i]!="—") or has_pull(i)):
                u.zones["pull_"+str(i)] = Rect2(left,585,w,112)
        if i: rect(left,601,1,80,GRID)
        text(captions[i],x,604 if comparing else 611,24,colours[i],.5,w-12.)
        text(now[i],x,639 if comparing else 657,37 if comparing else 43,WHITE,.5,w-20.,HEAD)
        if comparing: text(ref[i],x,675,28,GOLD,.5,w-18.)
        left += w

func has_pull(id):
    for samples in [trace,u.reference.get("traces",[])]:
        for s in samples:
            if s[3]==id: return true
    return false

func hill_bar():
    for i in 2:
        var on: bool = (i==0)==start_view
        var area := Rect2(5,588+i*54,154,50)
        if touchable: u.zones["hill_start" if i==0 else "hill_stall"] = area
        u.draw_rect(area,AQUA if on else PLATE)
        text("HILL START" if i==0 else "ROAD STALL",82,area.get_center().y,24,DARK if on else WHITE,.5,142)
    var gears: Array = u.Hill.START_GEARS if start_view else AXIS
    var other = u.reference.get("result",{})
    var group := "launch" if start_view else "sweeps"
    var w := 734./gears.size()
    for i in gears.size():
        var gear: String = gears[i]
        var left := 164.+i*w
        var x := left+w*.5
        var sel: bool = u.focus_gear==gear
        var colour: Color = COLOURS[AXIS.find(gear)]
        if sel: rect(left,585,w,112,PLATE)
        if touchable and (gear in result.get(group,{}) or gear in other.get(group,{})):
            u.zones["gear_"+gear] = Rect2(left,585,w,112)
        if i: rect(left,596,1,88,GRID)
        text("GEAR "+gear,x,599 if comparing else 605,23,colour,.5,w-8.)
        for row in (2 if comparing else 1):
            var data: Dictionary = (other if row else result).get(group,{})
            var tint := GOLD if row else WHITE
            var grade := "—"
            var cause := ""
            if gear in data:
                var g: int = data[gear] if start_view else data[gear].grade
                grade = "%d%%   %s"%[g,deg(g)] if g>=0 else "No start"
                if not start_view: cause = data[gear].cause
            if start_view:
                text(grade,x,(636+row*36) if comparing else 653,32 if comparing else 43,tint,.5,w-12.,HEAD)
            elif comparing:
                text(grade,x,622+row*42,23,tint,.5,w-7.)
                text(cause,x,641+row*42,19,tint,.5,w-6.)
            else:
                text(grade,x,642,30,tint,.5,w-10.,HEAD)
                text(cause,x,675,24,COLOURS[0] if cause=="Stall" else GOLD,.5,w-9.)

func header(title,subtitle):
    text(title,940,122,43,PAPER,0,724,HEAD)
    var x: float = 940+minf(724.,HEAD.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,43).x)+44.
    var key: String = "info_"+u.mode
    u.zones[key] = Rect2(x-36,86,72,71)
    u.draw_circle(Vector2(x,122),19.,AQUA,true,-1,true)
    u.draw_circle(Vector2(x,122),16.,PLATE if u.held!=key else AQUA,true,-1,true)
    text("i",x,121,30,DARK if u.held==key else AQUA,.5,23,HEAD)
    text(subtitle,942,164,23,MUTE,0,816)

func position(x,y) -> Vector2:
    return Vector2(PLOT.position.x+PLOT.size.x*clampf(x/xmax,0.,1.),PLOT.end.y-PLOT.size.y*clampf(y/ymax,0.,1.))

func axis(x_limit,y_limit,unit_x,unit_y):
    xmax = maxf(.01,x_limit)
    ymax = maxf(.01,y_limit)
    u.draw_rect(PLOT,DARK)
    for i in 6:
        var y = PLOT.end.y-PLOT.size.y*i/5.
        line(Vector2(PLOT.position.x,y),Vector2(PLOT.end.x,y),GRID,1.4)
        text("%.0f"%(ymax*i/5.),970,y,21,MUTE,1.,60)
    for j in 6:
        var x = PLOT.position.x+PLOT.size.x*j/5.
        line(Vector2(x,PLOT.position.y),Vector2(x,PLOT.end.y),GRID,1.4)
        text("%.0f"%(xmax*j/5.),x,563,21,MUTE,.5,90)
    text(unit_x,1740,215,18,MUTE,1.,112)
    text(unit_y,995,215,18,MUTE,0.,125)

func point(p,c):
    u.draw_circle(p,8.,DARK,true,-1,true)
    u.draw_circle(p,5.5,c,true,-1,true)

# A continuous dash cycle, independent of the number of recorded samples.
func stroke(points,colour,ghost):
    if points.size()<2: return
    if not ghost:
        u.draw_polyline(points,colour,4.,true)
        return
    var marks := PackedVector2Array()
    var phase := 0.
    var a: Vector2 = points[0]
    for i in range(1,points.size()):
        var b: Vector2 = points[i]
        var length := a.distance_to(b)
        var dist := 0.
        while dist<length:
            var finish := minf(length,dist+(13. if phase<13. else 21.)-phase)
            if phase<13.:
                marks.append(a.lerp(b,dist/length))
                marks.append(a.lerp(b,finish/length))
            phase += finish-dist
            if phase>=20.9999: phase = 0.
            elif absf(phase-13.)<.0001: phase = 13.
            dist = finish
        a = b
    if not marks.is_empty(): u.draw_multiline(marks,Color(colour,.75),3.,true)

# The same arrays drive the plotted curves, their time bounds and the cursor.
func curve(key,caption,colour,now,ref,col:=1):
    series.append({"key":key,"caption":caption,"colour":colour,"now":now,"ref":ref,"col":col})
    for ghost in [true,false]:
        var samples: Array = ref if ghost else now
        if samples.is_empty(): continue
        var pts := PackedVector2Array()
        var prior := ""
        var prev_x := -100.
        for k in samples.size():
            var a = samples[k]
            var p = position(a[0],a[col])
            if key=="speed" and not ghost and a[2]!=prior and a[2]!="N":
                if prior!="":
                    line(p,p+Vector2.DOWN*14.,GOLD)
                    text(a[2],p.x,p.y+26,19,GOLD,.5)
                prior = a[2]
            if p.x-prev_x>1. or k==samples.size()-1 or u.mode=="hill":
                pts.append(p)
                prev_x = p.x
        stroke(pts,GOLD if ghost and key=="speed" else colour,ghost)
        if not ghost and u.mode!="power": point(pts[-1],colour)

func engine_plot():
    var top: float = u.spec.redline
    var upper: float = maxf(u.spec.power,u.spec.torque)
    if comparing:
        var other = u.active_ref.spec
        top = maxf(top,other.redline)
        upper = maxf(upper,maxf(other.torque,other.power))
    header("POWER CURVE","")
    text("TORQUE   Nm",942,164,23,AQUA)
    text("POWER   kW",1088,164,23,GOLD)
    text("Full throttle",1750,164,23,MUTE,1.)
    axis(scale_for(top,500.),scale_for(upper*1.09,50.),"RPM","")
    curve("torque","TORQUE  (Nm)",AQUA,u.motor_curves,u.reference_motor)
    curve("power","POWER  (kW)",GOLD,u.motor_curves,u.reference_motor,2)
    point(position(u.spec.torque_rpm,u.spec.torque),AQUA)
    point(position(u.spec.power_rpm,u.spec.power),GOLD)

func road_plot():
    var info := "Standing start    /    Speed in km/h    /    Gear changes marked on the curve"
    if u.mode=="drag": info = "Standing start    /    402.336 m"
    if u.mode=="rolling": info = "Fixed gear    /    Tap a result under the van to isolate its curve"
    if u.mode=="top": info = "Full throttle on level rollers"
    if not u.running and u.mode=="rolling" and u.focus_pull>=0:
        info = PULLS[u.focus_pull]+" km/h    /    Tap the selected result again for all pulls"
    header(name_of(u.mode).to_upper(),info)
    var x := 10.
    var y := 110.
    var compare_trace: Array = u.reference.get("traces",[])
    var groups := [[[],[],[],[]],[[],[],[],[]]]
    for row in 2:
        var samples: Array = trace if row==0 else compare_trace
        if samples.is_empty(): continue
        if u.mode=="rolling":
            for a in samples:
                if u.focus_pull>=0 and u.focus_pull!=a[3]: continue
                groups[row][a[3]].append(a)
                x = maxf(x,a[0])
        else:
            x = maxf(x,samples[-1][0])
            y = maxf(y,samples[-1][1]+8.)
    axis(scale_for(x,5.),scale_for(y,10.),"SECONDS","KM/H")
    if u.mode=="rolling":
        for i in 4:
            if u.focus_pull>=0 and u.focus_pull!=i: continue
            curve(str(i),PULLS[i]+"  km/h",COLOURS[i],groups[0][i],groups[1][i])
    else: curve("speed","SPEED  (km/h)",AQUA,trace,compare_trace)
    if u.mode=="sprint" and not result.is_empty():
        for km in u.Road.TARGETS:
            var split: float = result.splits[str(km)]
            if split>=0: point(position(split,km),GOLD)

func stall_plot():
    var group := "starts" if start_view else "sweeps"
    var now: Dictionary = result.get(group,{}).duplicate()
    var ref: Dictionary = u.reference.get("result",{}).get(group,{})
    var title := "ROAD STALL TEST"
    if start_view: title += "    /    HILL START"
    if u.focus_gear!="": title += "    /    GEAR "+u.focus_gear
    var info := "Dry asphalt    /    VC engaged    /    Tap a gear under the van to isolate its curve"
    if u.running:
        now[u.test.gear] = {"points":u.test.samples,"grade":u.test.trial}
        info = "Dry asphalt    /    VC engaged    /    From rest" if start_view else "Dry asphalt    /    VC engaged    /    From %d rpm"%u.tune.peak_torque_rpm
    elif u.focus_gear!="":
        info = "Tap the selected gear again to show all curves"
    if start_view and not result.get("launch",{}).is_empty() and not result.has("starts"):
        info = "Earlier run    /    Hill start grades saved without RPM data"
    header(title,info)
    var longest := 0.
    var top: float = u.tune.peak_torque_rpm*1.12
    for data in [now,ref]:
        for gear in data:
            if u.focus_gear!="" and u.focus_gear!=gear: continue
            var samples: Array = data[gear].points
            if samples.is_empty(): continue
            longest = maxf(longest,samples[-1][0])
            for a in samples: top = maxf(top,a[1]*1.09)
    var span := scale_for(longest,5. if longest<=30. else 10.)
    if longest==0. and not start_view: span = 30.
    axis(span,scale_for(top,500.),"SECONDS","RPM")
    for gear in (u.Hill.START_GEARS if start_view else AXIS):
        if u.focus_gear!="" and gear!=u.focus_gear: continue
        var a: Dictionary = now.get(gear,{})
        var b: Dictionary = ref.get(gear,{})
        curve(gear,"GEAR "+gear+"   rpm",COLOURS[AXIS.find(gear)],a.get("points",[]),b.get("points",[]))
        if a.get("cause","")=="Stall":
            var p := position(a.seconds,a.rpm)
            u.draw_circle(p,10.,DARK,true,-1,true)
            line(p-Vector2(6,6),p+Vector2(6,6),RED,4.)
            line(p-Vector2(6,-6),p+Vector2(6,-6),RED,4.)

# Interpolate between real samples only. Shorter runs and unavailable
# historic tests show a dash once the cursor is outside their data.
func at_x(samples: Array, x: float, col: int):
    if samples.is_empty() or x<samples[0][0] or x>samples[-1][0]: return null
    var low := 0
    var high := samples.size()-1
    while low<high:
        var mid := (low+high)>>1
        if samples[mid][0]<x: low = mid+1
        else: high = mid
    var b = samples[low]
    if low==0 or b[0]==x: return b[col]
    var a = samples[low-1]
    return lerpf(a[col],b[col],inverse_lerp(a[0],b[0],x))

func inspect_plot():
    rect(900,585,900,112,DARK)
    first_x = INF
    last_x = 0.
    for row in series:
        for values in [row.now,row.ref]:
            if not values.is_empty():
                first_x = minf(first_x,values[0][0])
                last_x = maxf(last_x,values[-1][0])
    if first_x==INF:
        var hint := "Tap Run Tests to record this curve"
        if not result.is_empty() and not u.running: hint = "No curve recorded for this result"
        text(hint,1368,365,31,WHITE,.5,720)
        text("Curve readings will appear here",1350,641,26,MUTE,.5,800)
        return
    u.zones.chart = PLOT
    if u.cursor_x<0.:
        var pos := Vector2(1038,642)
        line(pos-Vector2(0,25),pos+Vector2(0,25),MUTE,2.)
        line(pos-Vector2(25,0),pos+Vector2(25,0),MUTE,2.)
        point(pos,AQUA)
        text("Tap or drag on the chart to read values",1090,641,31,WHITE,0,660)
        return
    var x := clampf(u.cursor_x,first_x,last_x)
    var px := position(x,0.).x
    line(Vector2(px,PLOT.position.y),Vector2(px,PLOT.end.y),Color(WHITE,.75),2.)
    var power: bool = u.mode=="power"
    var base := 150. if series.size()>=4 else 288. if series.size()==2 else 450.
    text("ENGINE  (rpm)" if power else "TIME  (s)",900.+base*.5,609,23,MUTE,.5,base-10.)
    text("%d"%roundi(x) if power else "%.2f"%x,900.+base*.5,655,42,WHITE,.5,base-10.,HEAD)
    var w := (900.-base)/series.size()
    for i in series.size():
        var row: Dictionary = series[i]
        var a = at_x(row.now,x,row.col)
        var b = at_x(row.ref,x,row.col)
        readings.append({"key":row.key,"now":a,"ref":b})
        if b!=null:
            var dot := position(x,b)
            u.draw_circle(dot,10.,GOLD,true,-1,true)
            u.draw_circle(dot,7.,DARK,true,-1,true)
        if a!=null: point(position(x,a),row.colour)
        var left := 900.+base+w*i
        var cx := left+w*.5
        rect(left,601,1,80,GRID)
        text(row.caption,cx,606 if comparing else 610,23,row.colour,.5,w-9.)
        var fmt_y := "%.0f" if u.mode=="hill" else "%.1f"
        text(fmt_y%a if a!=null else "—",cx,641 if comparing else 656,35 if comparing else 42,WHITE,.5,w-8.,HEAD)
        if comparing: text(fmt_y%b if b!=null else "—",cx,676,28,GOLD,.5,w-8.)

func footer():
    rect(900,697,900,113,NAVY)
    var title = "SAVED RUNS    /    %d" % u.runs.size()
    var detail = "Select a saved run to compare all tabs."
    if u.mode=="power":
        title = "ENGINE OUTPUT"
        detail = "Calculated from the selected engine setup."
    elif not u.last.is_empty():
        title = "RUN %03d    /    %s" % [u.last_id,u.last.date]
        detail = u.last.status
    if u.running or u.pending!="":
        title = "AUTOMATIC TESTS"
        detail = "Playback speed does not affect measurements."
    elif u.message!="": title = u.message.to_upper()
    if comparing:
        title = u.spec.name.to_upper()+"    /    SOLID"
        detail = "Comparison in gold    /    Dashed curves"
        if u.mode!="power" and u.reference.is_empty(): detail = "No comparison result for this test."
        elif u.mode=="hill" and start_view and not u.reference.result.has("starts"): detail = "Comparison has no hill start curve."
        elif u.mode=="hill" and not start_view and not u.reference.result.has("sweeps"): detail = "Comparison has hill starts only."
    if u.saving_issue:
        title = "SAVE FAILED"
        detail = "Results available for this session."
    var space := 382 if comparing else 489
    text(title,933,734,25,RED if u.saving_issue else WHITE,0,space)
    text(detail,933,771,23,GOLD if comparing else MUTE,0,space)
    if comparing:
        var area := Rect2(1331,712,351,82)
        u.draw_rect(area,PLATE)
        if touchable: u.zones.compare = area
        text("COMPARING   /   %03d"%u.active_ref.number,1350,736,22,MUTE,0,314)
        text(u.active_ref.spec.name.to_upper(),1350,769,31,GOLD,0,314)
        var close := Rect2(1684,712,89,82)
        u.zones.clear = close
        u.draw_rect(close,PLATE.lightened(.08) if u.held=="clear" else PLATE)
        var pt := close.get_center()
        for d in [Vector2(13,13),Vector2(-13,13)]: line(pt-d,pt+d,WHITE,4.)
    elif touchable: button("compare","RUNS / COMPARE",1455,716,301,72,PLATE,AQUA,30)
    else: text("AUTO SAVE",1600,754,29,MUTE,.5)

func summary(run):
    if u.mode=="power": return "%.0f Nm    /    %.1f kW" % [run.spec.torque,run.spec.power]
    if not run.tests.has(u.mode): return "No saved result for this test"
    var r = run.tests[u.mode]
    var x = r.result
    match u.mode:
        "sprint": return "0–100 km/h     " + fmt(x.splits["100"])
        "drag": return "%s     /     %.2f km/h" % [fmt(x.time),x.speed] if x.ok else r.status
        "rolling": return "40–80   /   3rd   %s   •   4th   %s" % [fmt(x.rolling["3_40"]),fmt(x.rolling["4_40"])]
        "top": return "%.2f km/h   /   Gear %s"%[x.speed,x.gear] if x.ok else r.status
        "hill":
            var terrain: String = OLD_SURFACES[clampi(x.get("surface",0),0,4)]
            return "%s   /   1st  %s   G  %s" % [terrain if x.has("sweeps") else terrain+" • Starts only",pct(x.launch.get("1",-1)),pct(x.launch.get("G",-1))]
    return ""

func archive():
    rect(900,0,900,85,DARK)
    if not u.delete_request.is_empty():
        var run = u.delete_request
        var size: int = run.tests.size()
        var single: bool = size>1 and run.tests.has(u.mode)
        text("SAVED RUNS",940,42,32,MUTE,0,810,HEAD)
        text("DELETE RUN %03d?" % run.number,1350,163,54,PAPER,.5,790,HEAD)
        rect(963,225,774,178,DARK)
        text(run.spec.name.to_upper(),1350,265,38,WHITE,.5,728)
        text("%s    /    %s    /    %d %s" % [run.spec.engine,run.date,size,"test" if size==1 else "tests"],1350,315,27,MUTE,.5,728)
        var detail = summary(run)
        if size==1: detail = name_of(run.tests.keys()[0])
        text(detail,1350,365,29,AQUA,.5,728)
        if single: text("Delete only %s or the entire run?" % name_of(u.mode),1350,468,30,WHITE,.5,816)
        text("Deleting a saved result cannot be undone.",1350,522,26,MUTE,.5,810)
        button("cancel_delete","CANCEL",953,705,199,80,PLATE,WHITE,29)
        if single: button("delete_one","THIS TEST ONLY",1170,705,270,80,Color("#382126"),COLOURS[0],26)
        button("confirm_delete","ALL %d TESTS" % size if size>1 else "DELETE RUN",1460,705,284,80,COLOURS[0],DARK,28)
        return
    text("SAVED RUNS",940,42,43,PAPER,0,410,HEAD)
    text(name_of(u.mode).to_upper(),1756,42,26,AQUA,1.,405)
    if u.archive_note!="": text(u.archive_note,940,122,25,GOLD,0.,815)
    else: text("Choose a run for all tabs. Tap it again to clear.",940,122,26,WHITE,0.,815)
    for i in u.PAGE_SIZE:
        var idx = u.page*u.PAGE_SIZE+i
        if idx>=u.runs.size(): break
        var run = u.runs[idx]
        var y = 160+i*87
        var selected: bool = run.number==u.active_ref.get("number",-1)
        u.zones["ref_"+str(idx)] = Rect2(925,y,694,82)
        rect(925,y,694,82,PLATE if selected else DARK)
        if selected: rect(925,y,5,82,GOLD)
        text("%03d"%run.number,962,y+40,24,GOLD,.5,62)
        text(run.spec.name,1001,y+23,28,WHITE,0.,274)
        text("%s  /  %.2f final  /  %d kg"%[run.spec.engine,preload("res://spec.gd").final_drive(run.spec),run.spec.mass],1001,y+58,21,MUTE,0.,310)
        text(summary(run),1603,y+24,24,AQUA,1.,316)
        text("%d / 5    •    %s" % [run.tests.size(),run.date],1603,y+58,21,MUTE,1.,283)
        button("delete_"+str(run.number),"DELETE",1631,y+2,144,78,Color("#382126"),COLOURS[0],25)
    if u.runs.is_empty(): text("Tap RUN TESTS to save your first run.",1350,397,34,WHITE,.5,800)
    if not u.active_ref.is_empty(): button("clear","CLEAR COMPARISON",927,710,289,77,PLATE,WHITE,26)
    if u.page>0: button("previous","PREV",1232,710,125,77)
    if u.page<u.last_page(): button("next","NEXT",1372,710,125,77)
    button("back","DONE",1525,710,225,77,AQUA,DARK,31)

const EXPLANATIONS = {
    "sprint": [
        ["ONE STANDING START","The van accelerates from rest at full throttle.",
            "The automatic driver changes gear and records the",
            "time to reach 30, 50, 80 and 100 km/h."],
        ["READ THE TIMES","Each time starts at zero. For example, subtract the 0–50",
            "time from the 0–80 time to find the 50–80 time.",
            "A dash means the van has no time for that speed."],
        ["COMPARE ACCELERATION","Lower times mean quicker acceleration. On the chart,",
            "a steeper line means the van is gaining speed faster.",
            "The small numbers mark gear changes."]
    ],
    "drag": [
        ["FROM REST TO THE FINISH","The van starts from rest and covers a quarter mile",
            "(402.336 metres). The automatic driver accelerates",
            "at full throttle and changes gear."],
        ["TIME AND FINISH SPEED","The shorter time wins. Finish speed is how fast the",
            "van was going as it crossed the line. Gear and RPM",
            "are recorded at that same instant."],
        ["COMPARE TWO VANS","A van can finish first with a lower finish speed.",
            "A quicker launch can give it enough of a lead to stay",
            "ahead while the other van is still gaining speed."]
    ],
    "rolling": [
        ["FOUR FIXED-GEAR TESTS","The van is already moving when the timer starts.",
            "It accelerates from 40 to 80 and from 60 to 100 km/h",
            "in both 3rd and 4th. It stays in gear for each test."],
        ["READ THE COLOURS","Match each line to its coloured speed range and gear.",
            "Time runs from left to right. A shorter time means",
            "the van picks up speed more quickly in that gear."],
        ["CHOOSING A GEAR","Compare the same speed range in 3rd and 4th to see",
            "how much a downshift helps. A dash means the gear",
            "could not complete that range, or has yet to be tested."]
    ],
    "top": [
        ["SUSTAINED SPEED","The driver holds full throttle on level rollers. The test",
            "records speed, gear and RPM once speed has stayed",
            "almost constant for three seconds."],
        ["POWER LIMITED OR REV LIMITED","Power limited means the engine is using its available",
            "power to overcome air and tyre resistance. Rev limited",
            "means the engine is within 3% of its RPM limit."],
        ["OTHER LIMITS","Grip limited means the tyres are spinning. Clutch limited",
            "means the clutch is slipping. No steady speed means",
            "the run ended before the van settled at a top speed."]
    ],
    "hill": [
        ["1    HILL START","Tap Hill Start under the van for the steepest grade",
            "it can start on in 1st and G. A 38% grade rises 3.8 m",
            "over 10 m horizontally. The same slope measures 20.8°."],
        ["2    ROAD STALL","Tap Road Stall to see each gear’s limit. The rig tries",
            "fixed grades on dry asphalt with the VC engaged, at full",
            "throttle for up to 180 seconds per grade."],
        ["READ THE RESULT","Tap a gear to see RPM over time. A red × marks a stall.",
            "Wheelspin, clutch slip or rollback can limit the climb",
            "while the engine keeps running. Higher grades are steeper."]
    ],
    "power": [
        ["ENGINE OUTPUT","This chart uses the selected van’s engine settings.",
            "It is available immediately. Read engine speed (RPM)",
            "along the bottom and follow each curve upwards."],
        ["TORQUE    /    Nm","The turquoise curve shows the engine’s turning force.",
            "A broad peak means strong torque over a wider range",
            "of engine speeds. Gearing affects the force at the tyres."],
        ["POWER    /    kW","The amber curve shows how quickly the engine can do",
            "work. The dot marks maximum power. Dashed",
            "curves show the selected comparison run."]
    ]
}

func information():
    var topic: String = u.info_key
    var sections: Array = EXPLANATIONS[topic]
    text(name_of(topic).to_upper(),939,133,45,PAPER,0,812,HEAD)
    for i in 3:
        var section: Array = sections[i]
        var y := 198+i*166
        rect(940,y-21,810,2,GRID)
        text(section[0],943,y+12,26,AQUA if i<2 else GOLD,0,805)
        for n in range(1,section.size()): text(section[n],943,y+18+n*33,28,WHITE,0,807)
    rect(900,697,900,113,DARK)
    var paused: bool = u.running or u.pending!=""
    text("TESTS PAUSED" if paused else "TEST GUIDE",940,734,24,GOLD if paused else MUTE,0,510)
    text("Close this guide to resume." if paused else "Tap the chart title’s info icon for help.",940,771,25,WHITE,0,510)
    button("close_info","RESUME" if paused else "CLOSE",1506,713,250,76,AQUA,DARK,31)
