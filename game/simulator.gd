extends Control

const Road = preload("res://dyno_run.gd")
const Hill = preload("res://dyno_hill.gd")
const Bay = preload("res://dyno_bay.gd")
const Motor = preload("res://motor.gd")
const Instruments = preload("res://dyno_panel.gd")
const MODES = ["sprint","drag","rolling","top","hill"]
const TABS = ["power","sprint","drag","rolling","top","hill"]
const RATES = [1,2,4,8]
const IDLE = [0.,0.,0.,0.]
const HISTORY = 18
const PAGE_SIZE = 6
var ui
var spec: Dictionary
var van_index := 0
var van_count := 0
var bay
var panel = Instruments.new()
var audio = preload("res://engine_audio.gd").new()
var tune
var focus_gear := ""
var mode := "power"
var focus_pull := -1
var hill_start := false
var cursor_x := -1.
var rate := 2
var test
var running := false
var pending := ""
var rest := 0.
var elapsed := 0.
var suspended := false
var info_key := ""
var records := {}
var seq := 0
var runs := []
var legacy_groups := {}
var current_id := 0
var current_date := ""
var last := {}
var last_id := 0
var active_ref := {}
var reference := {}
var saving_issue := false
var archive := false
var page := 0
var delete_request := {}
var archive_note := ""
var store_path := ""
var unit := 1.
var pad := Vector2.ZERO
var zones := {}
var finger := -1
var held := ""
var start_pos := Vector2.ZERO
var old_gear := ""
var motor_curves := []
var reference_motor := []
var muted := false
var message := ""

func setup(host):
    ui = host
    mouse_filter = MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    muted = ui.sim.muted
    store_path = ui.fleet.folder + "roller_results_v1.dat"
    restore()
    add_child(audio)
    resized.connect(layout)
    layout()
    choose_van(ui.fleet.active)

# This selector is local to the workshop. The garage's active row and
# the race vehicle, settings, damage and engine state are left alone.
func choose_van(index: int):
    van_count = ui.fleet.rows.size()
    van_index = posmod(index,van_count)
    spec = ui.fleet.rows[van_index].duplicate(true)
    tune = Motor.new()
    tune.configure(spec)
    motor_curves = power_curve(tune)
    if is_instance_valid(bay): bay.queue_free()
    bay = Bay.new()
    add_child(bay)
    bay.setup(spec,ui.fleet)
    select_mode(mode)

func layout():
    unit = maxf(.001,minf(size.x / 1800., size.y / 810.))
    pad = (size - Vector2(1800,810)*unit)*.5
    queue_redraw()

func power_curve(m) -> Array:
    var table := []
    for k in 111:
        var rpm: float = lerpf(m.idle,m.governor,k/110.)
        var nm: float = m.full_torque(rpm)
        table.append([rpm,nm,rpm*nm/(m.CONVERT*1000.)])
    return table

func restore():
    var file = FileAccess.open(store_path,FileAccess.READ)
    if file == null: return
    var saved = file.get_var(false)
    if not saved is Dictionary or not saved.get("records") is Dictionary: return
    seq = int(saved.get("seq",0))
    records = saved.records
    legacy_groups = saved.get("legacy_groups",{})
    # In 1.29/1.30 each test had a separate serial. Only link a complete
    # uninterrupted sequence with matching vehicle, date and test order.
    # Preserve the original rows, including any historic terrain readings.
    var old := {}
    for key in MODES:
        for row in records.get(key,[]):
            seq = maxi(seq,row.number)
            if not row.has("run_id") and not legacy_groups.has(row.number):
                old[row.number] = [key,row]
    for n in old:
        if old[n][0]!="sprint": continue
        var first = old[n][1]
        var complete := true
        for i in MODES.size():
            if not old.has(n+i) or old[n+i][0]!=MODES[i] or old[n+i][1].spec!=first.spec or old[n+i][1].date!=first.date:
                complete = false
                break
        if complete:
            for i in MODES.size(): legacy_groups[n+i] = n+MODES.size()-1
    rebuild_runs()

func rebuild_runs():
    var by_id := {}
    for key in MODES:
        for row in records.get(key,[]):
            var id: int = row.get("run_id",legacy_groups.get(row.number,row.number))
            if not by_id.has(id):
                by_id[id] = {"number":id,"spec":row.spec,"date":row.date,"tests":{}}
            by_id[id].tests[key] = row
    runs = by_id.values()
    runs.sort_custom(func(a,b): return a.number>b.number)
    if not active_ref.is_empty(): show_reference(by_id.get(active_ref.number,{}))

func save_test():
    if current_id==0:
        seq += 1
        current_id = seq
        current_date = Time.get_date_string_from_system()
    last_id = current_id
    last = {"number":current_id,"run_id":current_id,"spec":spec.duplicate(true),
        "result":test.result.duplicate(true),"status":test.status,
        "traces":test.traces.duplicate(true) if mode!="hill" else [],
        "date":current_date,"distance":test.distance,"time":test.time}
    if not records.has(mode): records[mode] = []
    records[mode].push_front(last)
    if records[mode].size() > HISTORY: records[mode].pop_back()
    saving_issue = not commit_history(records)
    rebuild_runs()

func commit_history(next_records: Dictionary) -> bool:
    var temporary = store_path + ".tmp"
    var file = FileAccess.open(temporary,FileAccess.WRITE)
    if file==null: return false
    file.store_var({"records":next_records,"seq":seq,"legacy_groups":legacy_groups})
    var written = file.get_error()==OK
    file.flush()
    written = written and file.get_error()==OK
    file.close()
    if written and DirAccess.rename_absolute(temporary,store_path)==OK: return true
    DirAccess.remove_absolute(temporary)
    return false

func last_page() -> int:
    return maxi(0,ceili(runs.size()/float(PAGE_SIZE))-1)

func delete_run(only_current: bool):
    var updated = records.duplicate()
    var number: int = delete_request.number
    if only_current and not delete_request.tests.has(mode): return
    for key in delete_request.tests:
        if only_current and key!=mode: continue
        var rows: Array = records[key].duplicate()
        rows.erase(delete_request.tests[key])
        updated[key] = rows
    if not commit_history(updated):
        archive_note = "Could not save changes. Run %03d was kept." % number
        return
    records = updated
    saving_issue = false
    rebuild_runs()
    page = mini(page,last_page())
    if last_id==number: select_mode(mode)
    archive_note = ("Test deleted from run %03d." if only_current else "Run %03d deleted.") % number

# The selected run stays pinned independently of the displayed tab and van.
# Power is computed from the exact saved engine spec, even on a partial run.
func show_reference(run: Dictionary):
    active_ref = run
    reference = run.get("tests",{}).get(mode,{})
    reference_motor = []
    if not run.is_empty():
        var engine = Motor.new()
        engine.configure(run.spec)
        reference_motor = power_curve(engine)

func select_mode(key: String):
    mode = key
    focus_gear = ""
    focus_pull = -1
    hill_start = false
    cursor_x = -1.
    last = {}
    last_id = 0
    message = ""
    test = null
    reference = active_ref.get("tests",{}).get(mode,{})
    for run in runs:
        if not run.tests.has(mode) or run.spec!=spec: continue
        var row: Dictionary = run.tests[mode]
        if mode=="hill" and row.result.get("surface",0)!=0: continue
        last = row
        last_id = run.number
        break
    # Old sessions still have hill-start limits, even without an RPM trace.
    if key=="hill" and not last.is_empty() and not last.result.has("sweeps"):
        hill_start = true
    zones.clear()
    queue_redraw()

func begin_test(key: String):
    select_mode(key)
    pending = ""
    running = true
    elapsed = 0.
    old_gear = ""
    if mode=="hill":
        test = Hill.new()
        test.start(spec)
    else:
        test = Road.new()
        test.start(spec,mode)

func run_tests():
    current_id = 0
    begin_test(MODES[0])

func stop():
    running = false
    pending = ""
    rest = 0.
    audio.stop()
    zones.clear()
    queue_redraw()

func finish():
    save_test()
    cursor_x = -1.
    running = false
    audio.stop()
    var next_index := MODES.find(mode)+1
    if next_index<MODES.size():
        pending = MODES[next_index]
        rest = 1.25
    else:
        message = "Run %03d    /    All five tests saved" % current_id
    zones.clear()
    queue_redraw()

func back():
    if info_key!="": info_key = ""
    elif archive:
        if delete_request.is_empty(): archive = false
        else: delete_request = {}
        archive_note = ""
    elif running or pending!="": action("cancel")
    else:
        ui.close_simulator()
        return
    zones.clear()
    queue_redraw()

func _notification(what):
    if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
        finger = -1
        held = ""
        suspended = true
        if is_instance_valid(audio) and audio.is_inside_tree(): audio.stop()
    elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
        suspended = false

func playback_rate() -> int:
    var base: int = RATES[rate]
    if running and base >= 4 and mode=="hill":
        if test.launch: return base*2
        if test.testing_stall and test.ticks >= 180: return base*4
    return base

func _process(dt):
    if not visible or suspended or info_key!="" or not is_instance_valid(bay): return
    if pending!="":
        rest -= dt
        if rest<=0.: begin_test(pending)
    if running:
        var playback := playback_rate()
        elapsed += minf(dt,.15)*playback
        var count = mini(playback*9,floori(elapsed*60.))
        elapsed -= count/60.
        for n in count:
            var trial = test.ticks if mode=="hill" else 0
            test.tick()
            if mode=="hill" and test.ticks<trial: cursor_x = -1.
            if test.done:
                finish()
                break
        if running and not muted:
            if old_gear!="" and old_gear!=test.m.gear: audio.shift(test.m.gear=="N")
            old_gear = test.m.gear
            audio.update(test.m,test.gas,dt)
    var angle := 0.
    if mode=="hill":
        if running: angle = test.grade
        elif focus_gear!="":
            var measure = last.get("result",{})
            if hill_start: angle = maxf(0.,measure.get("launch",{}).get(focus_gear,0)*.01)
            else: angle = measure.get("sweeps",{}).get(focus_gear,{}).get("grade",0)*.01
    bay.pose(minf(dt,.08),angle,test.m.spin if running else IDLE)
    queue_redraw()

func action(key: String):
    if key in ["back","close_log","close_info","close_info_left"]:
        back()
        return
    if not delete_request.is_empty():
        if key in ["confirm_delete","delete_one"]: delete_run(key=="delete_one")
        elif key!="cancel_delete": return
        delete_request = {}
    elif archive:
        if key.begins_with("delete_"):
            var number = int(key.trim_prefix("delete_"))
            for run in runs:
                if run.number==number:
                    delete_request = run
                    archive_note = ""
                    break
        elif key=="previous": page = maxi(0,page-1)
        elif key=="next": page = mini(page+1,last_page())
        elif key=="clear":
            show_reference({})
            archive = false
        elif key.begins_with("ref_"):
            var idx := int(key.trim_prefix("ref_"))
            if idx>=0 and idx<runs.size():
                var chosen = runs[idx]
                show_reference({} if chosen.number==active_ref.get("number",-1) else chosen)
                cursor_x = -1.
                archive = false
    elif key.begins_with("info_"):
        var topic := key.trim_prefix("info_")
        if topic not in TABS: return
        info_key = "" if info_key==topic else topic
        if info_key!="": audio.stop()
    elif info_key!="": return
    elif key=="clear":
        show_reference({})
        cursor_x = -1.
    elif key=="cancel":
        if not running and pending=="": return
        stop()
        select_mode(mode)
        message = "Tests stopped"
    elif key=="rate": rate = (rate+1)%RATES.size()
    elif key=="mute":
        muted = not muted
        if muted: audio.stop()
    elif running or pending!="": return
    elif key in ["hill_start","hill_stall"] and mode=="hill":
        hill_start = key=="hill_start"
        focus_gear = ""
        cursor_x = -1.
    elif key.begins_with("gear_") and mode=="hill":
        var selected := key.trim_prefix("gear_")
        var group := "launch" if hill_start else "sweeps"
        if selected in last.get("result",{}).get(group,{}) or selected in reference.get("result",{}).get(group,{}):
            focus_gear = "" if focus_gear==selected else selected
            cursor_x = -1.
    elif key.begins_with("pull_") and mode=="rolling":
        var slot := int(key.trim_prefix("pull_"))
        if slot >= 0 and slot < Road.PULLS.size():
            focus_pull = -1 if focus_pull==slot else slot
            cursor_x = -1.
    elif key in TABS: select_mode(key)
    elif key=="van_next" or key=="van_prev": choose_van(van_index+(1 if key=="van_next" else -1))
    elif key=="run": run_tests()
    elif key=="compare":
        archive = true
        page = 0
        archive_note = ""
    zones.clear()
    queue_redraw()

func scrub(p: Vector2):
    if not zones.has("chart"): return
    var raw: float = panel.xmax * (p.x-panel.PLOT.position.x)/panel.PLOT.size.x
    cursor_x = clampf(raw,panel.first_x,panel.last_x)
    queue_redraw()

func press(id, p):
    if finger!=-1: return
    for k in zones:
        if zones[k].has_point(p):
            held = k
            finger = id
            start_pos = p
            if k=="chart": scrub(p)
            return

func release(id,p,cancelled):
    if finger!=id: return
    var key := held
    finger = -1
    held = ""
    if cancelled: return
    if key=="chart":
        scrub(p)
        return
    if zones.has(key) and zones[key].grow(6.).has_point(p) and p.distance_to(start_pos)<45.: action(key)

func _input(e):
    if not visible or suspended: return
    if e.device==InputEvent.DEVICE_ID_EMULATION: return
    if e is InputEventScreenTouch or e is InputEventScreenDrag:
        var p = (e.position-pad)/unit
        if e is InputEventScreenTouch:
            if e.pressed: press(e.index,p)
            else: release(e.index,p,e.canceled)
        elif finger==e.index and held=="chart": scrub(p)
    elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
        var p = (e.position-pad)/unit
        if e.pressed: press(-2,p)
        else: release(-2,p,false)
    elif e is InputEventMouseMotion and finger==-2 and held=="chart":
        scrub((e.position-pad)/unit)
    elif e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_ESCAPE: back()
        elif not archive and info_key=="" and e.keycode==KEY_SPACE: action("cancel" if running or pending!="" else "run")
        else: return
    else: return
    get_viewport().set_input_as_handled()

func _draw():
    if ui==null or bay==null: return
    draw_set_transform(pad,0.,Vector2.ONE*unit)
    panel.paint(self)
