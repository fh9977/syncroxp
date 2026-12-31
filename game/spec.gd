extends RefCounted



const MODES = {"family": ["Auto", "TD", "TDI", "NA diesel", "Petrol", "Turbo petrol"],
    "turbo": ["Auto", "Fixed", "Variable", "None"], "tread": ["AT", "Road", "MT", "Sand"],
    "vc_mode": ["Standard", "Weak", "Aggressive"]}
const EXTRA = {"family": "Auto", "turbo": "Auto", "tread": "AT", "vc_mode": "Standard",
    "pressure": 2.5, "spring": 100.0, "cg": 780.0, "cd": 0.48, "area": 3.2, "capacity": 0.0,
    "onset": 0.0, "boost_max": 0.0, "low_nm": 0.0, "mid_nm": 0.0}
static func upgrade(d: Dictionary):
    d.merge(EXTRA, false)
static func preset(d: Dictionary, tdi: bool):
    var src = DEFAULTS.duplicate()
    if tdi:
        src.merge({"engine": "1.9 TDI AFN", "displacement": 1896.0, "power": 80.9, "power_rpm": 4150.0,
        "torque": 235.0, "torque_rpm": 1900.0, "redline": 5100.0}, true)
    for k in ["engine", "displacement", "power", "power_rpm", "torque", "torque_rpm", "idle", "cylinders", "redline"]: d[k] = src[k]
    for k in ["onset", "boost_max", "low_nm", "mid_nm", "capacity", "turbo"]: d[k] = EXTRA[k]
    d.family = "TDI" if tdi else "TD"
const DEFAULTS:= {
    "name": "Jagdwagen", "model": "VW T3 Syncro 14 · Standard roof", "asset": "", "engine": "1.6 TD JX",
    "cylinders": 4.0, "displacement": 1588.0, "power": 51.0, "power_rpm": 4500.0,
    "torque": 138.0, "torque_rpm": 2500.0, "idle": 900.0, "redline": 6000.0,
    "R": 6.03, "G": 6.03, "1": 3.78, "2": 2.06, "3": 1.23, "4": 0.78,
    "crown": 35.0, "pinion": 6.0, "rim": 16.0, "width": 195.0, "aspect": 80.0,
    "mass": 1900.0, "rear_percent": 54.0, "clearance": 260.0, "wheelbase": 2455.0, "track": 1570.0,
    "travel": 170.0, "damping": 100.0
}
const LIMITS:= {
    "pressure": Vector2(0.6, 5.0), "spring": Vector2(50, 180), "cg": Vector2(350, 1450), "cd": Vector2(0.2, 1.1), "area": Vector2(1.0, 6.0),
    "capacity": Vector2(0, 1800), "onset": Vector2(0, 8000), "boost_max": Vector2(0, 8500), "low_nm": Vector2(0, 900), "mid_nm": Vector2(0, 900),
    "cylinders": Vector2(2, 12), "displacement": Vector2(600, 8000),
    "power": Vector2(20, 400), "torque": Vector2(40, 900),
    "power_rpm": Vector2(1500, 8500), "torque_rpm": Vector2(800, 7500),
    "idle": Vector2(500, 1400), "redline": Vector2(2500, 9000),
    "R": Vector2(1, 10), "G": Vector2(1, 10), "1": Vector2(1, 8),
    "2": Vector2(0.6, 6), "3": Vector2(0.4, 4), "4": Vector2(0.35, 3),
    "crown": Vector2(15, 70), "pinion": Vector2(4, 20),
    "rim": Vector2(12, 24), "width": Vector2(145, 375), "aspect": Vector2(30, 95),
    "mass": Vector2(900, 4500), "rear_percent": Vector2(35, 65), "clearance": Vector2(85, 550), "wheelbase": Vector2(1800, 3800),
    "track": Vector2(1200, 2100), "travel": Vector2(60, 350), "damping": Vector2(40, 200)
}
const INTEGER:= ["cylinders", "displacement", "power_rpm", "torque_rpm", "idle", "redline", "crown", "pinion"]
# First car for a new garage. The JX constants above also seed the tuning presets.
static func stock() -> Dictionary:
    var d := jagdwagen()
    preset(d, true)
    d.merge({
        "name": "The O.G.", "model": "VW T25 Syncro Caravelle GL", "shell": "blue",
        "turbo": "Variable", "factory_ps": 110, "ecu": "038 906 018 J",
        "R": 6.03, "G": 6.03, "1": 3.78, "2": 1.88, "3": 1.14, "4": 0.73,
        "direct_final": 4.86, "gear_set": "Weddle HD",
        "width": 215.0, "aspect": 70.0, "rim": 16.0, "tread": "AT",
        "tyre_spec": "LT215/70R16 100/97R", "tyre_brand": "BFGoodrich KO2",
        "load_range": "C", "revs_mile": 746
    }, true)
    return d

static func jagdwagen() -> Dictionary:
    var d = DEFAULTS.duplicate()
    upgrade(d)
    d.shell = "green"
    d.family = "TD"
    d.turbo = "Fixed"
    return d

static func bounds(key: String) -> Vector2:
    if key == "direct_final": return Vector2(2, 9)
    return LIMITS.get(key, Vector2.ZERO)

# The reference supplies a ratio directly. Custom vans without a direct
# ratio still use their own ring and pinion tooth counts.
static func final_drive(d: Dictionary) -> float:
    return float(d.direct_final) if d.has("direct_final") else float(d.crown) / float(d.pinion)

static func has_ko2(d: Dictionary) -> bool:
    return d.get("revs_mile", 0) == 746 and d.rim == 16 and d.width == 215 and d.aspect == 70 and d.tread == "AT"

static func radius(d: Dictionary) -> float:
    # Use the loaded rolling radius in the gearbox, contact model and HUD.
    if has_ko2(d): return 1609.344 / (TAU * float(d.revs_mile))
    return float(d.rim) * 0.0254 * 0.5 + float(d.width) * 0.001 * (float(d.aspect) / 100.0)

static func speed4500(d: Dictionary) -> float:

    if float(d.crown) <= 0.0 or float(d.pinion) <= 0.0 or float(d["4"]) <= 0.0: return 0.0
    return 4500.0 * TAU * radius(d) * 0.06 / (float(d["4"]) * final_drive(d))

static func validate(d: Dictionary) -> String:
    for k in ["name", "model", "engine", "asset"]:
        if not d.get(k) is String: return "Missing " + k + "."
        if k != "asset" and String(d[k]).strip_edges().is_empty(): return "Enter a " + k + "."
    for k in MODES:
        if d.get(k) not in MODES[k]: return "Invalid " + k
    for k in LIMITS:
        if typeof(d.get(k)) not in [TYPE_FLOAT, TYPE_INT]: return "Enter a number for " + k + "."
        var v:= float(d[k])
        var range_v: Vector2 = LIMITS[k]
        if not is_finite(v) or v < range_v.x or v > range_v.y:
            return "%s must be %s to %s." % [k.capitalize(), str(range_v.x), str(range_v.y)]
        if k in INTEGER and v != roundf(v): return "Enter a whole number for " + k + "."
    if not (d.idle < d.torque_rpm and d.torque_rpm < d.power_rpm and d.power_rpm < d.redline):
        return "Keep idle below peak torque rpm, then peak power rpm, then redline."
    if maxf(d.low_nm, d.mid_nm) > d.torque: return "Curve points cannot exceed peak torque."
    if d.onset >= d.redline or d.boost_max >= d.redline or (d.boost_max > 0 and d.boost_max <= d.onset): return "Check boost RPM order and redline."
    var min_kw: float = d.torque * d.torque_rpm * PI / 30000.0
    var max_kw: float = d.torque * d.power_rpm * PI / 30000.0

    if d.power < min_kw - 0.5 or d.power > max_kw + 0.5:
        return "For that torque and rpm, enter %.1f to %.1f kW." % [min_kw, max_kw]
    if not (d.G >= d["1"] and d["1"] > d["2"] and d["2"] > d["3"] and d["3"] > d["4"]):
        return "Use decreasing ratios from G through 4th."
    if d.has("direct_final") and typeof(d.direct_final) not in [TYPE_INT, TYPE_FLOAT]: return "Invalid final drive."
    var axle_ratio := final_drive(d)
    if not is_finite(axle_ratio) or axle_ratio < 2.0 or axle_ratio > 9.0: return "Final drive must be between 2 and 9."
    if radius(d) < 0.23 or radius(d) > 0.54: return "Use an overall tyre diameter of 460 to 1080 mm."
    return ""
