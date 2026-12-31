extends RefCounted

const Spec = preload("res://spec.gd")
const GROUP = "Verbier4920"
var hard := false
var boards := {}

func name_for_mode() -> String:
    return "Hard" if hard else "Easy"

# Releases up to 1.33 stored a finish time against the setup alone.
static func old_key(profile: Dictionary) -> String:
    var setup := []
    for key in Spec.DEFAULTS:
        if key not in ["name","model","asset","engine"]: setup.append(float(profile[key]))
    if profile.has("direct_final"):
        setup.append(Spec.final_drive(profile))
        setup.append(Spec.radius(profile))
    return JSON.stringify(setup,"",true,true)

func read_config(data: ConfigFile, vans: Array, distance: int):
    hard = data.get_value(GROUP,"hard",false)
    var saved = data.get_value(GROUP,"boards",{})
    boards = saved if saved is Dictionary else {}
    var old = data.get_value(GROUP,"times",{})
    if not old is Dictionary or old.is_empty(): return
    var lookup := {}
    for van in vans:
        var signature := old_key(van)
        lookup[signature] = van.name if not lookup.has(signature) else "Previous van"
    for key in old:
        if typeof(old[key]) not in [TYPE_FLOAT,TYPE_INT]: continue
        keep("Easy/race",distance,old[key],lookup.get(key,"Previous van"))

func write_config(data: ConfigFile):
    data.set_value(GROUP,"hard",hard)
    data.set_value(GROUP,"boards",boards)

func group(practice: bool, start: float, finish: float) -> String:
    # Only comparable courses share a clock. All vans share each board.
    return name_for_mode()+("/practice/%d/%d"%[start,finish] if practice else "/race")

func record(group_key: String, gate: int) -> Dictionary:
    return boards.get(group_key,{}).get(str(gate),{})

func keep(group_key: String, gate: int, seconds: float, van: String) -> bool:
    if seconds<=0. or not is_finite(seconds): return false
    var prior := record(group_key,gate)
    if not prior.is_empty() and prior.time<=seconds: return false
    if not boards.has(group_key): boards[group_key] = {}
    boards[group_key][str(gate)] = {"time":seconds,"van":van}
    return true
