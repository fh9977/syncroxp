extends RefCounted


const Spec = preload("res://spec.gd")
const LIMIT = 48 * 1024 * 1024
var folder = "user://bay03/"
const BUILT_INS = 2
var rows = [Spec.stock(), Spec.jagdwagen()]
var active = 0
var warning = ""
var unreadable = false
var model_error = ""

func _init(where = "user://bay03/"):
    folder = where
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
    var f = FileAccess.open(folder + "garage.json", FileAccess.READ)
    if not f: return
    var book = JSON.parse_string(f.get_as_text())
    if not book is Dictionary or not book.get("vans") is Array:
        unreadable = true
        warning = "Could not read the saved garage."
        return
    var chosen = book.get("active", "")
    if chosen is String and lookup(chosen) >= 0: active = lookup(chosen)
    for d in book.vans:
        if not d is Dictionary:
            unreadable = true
            continue
        Spec.upgrade(d)
        if Spec.validate(d) != "" or not valid_file(d.asset):
            unreadable = true
            warning = "Check garage data. Saving disabled to protect your vans."
            continue
        # Keep an older custom van even if its name now matches a built-in.
        var original = d.name
        if lookup(d.name) != -1:
            d.name = unique_name(original)
        if original == chosen: active = rows.size()
        rows.append(d)


func lookup(label):
    for i in rows.size():
        if rows[i].name.nocasecmp_to(label.strip_edges()) == 0: return i
    return -1

func unique_name(label):
    var count = 2
    while lookup(label + " " + str(count)) != -1: count += 1
    return label + " " + str(count)

func clone_stock(index = 0):
    var d = rows[index if index >= 0 and index < BUILT_INS else 0].duplicate()
    d.name = unique_name(d.name)
    return d

func valid_file(key):
    return key == "" or (key.length() == 24 and key.is_valid_hex_number(false))

func file_for(key):
    return folder + key + ".glb"

func persist(items, which):
    if unreadable: return false
    var dir0 = DirAccess.open(folder)
    if dir0.file_exists("garage.json") and not dir0.file_exists("garage.pre17.json"):
        if dir0.copy(folder + "garage.json", folder + "backup.tmp") != OK or dir0.rename("backup.tmp", "garage.pre17.json") != OK: return false
    var f = FileAccess.open(folder + "next.tmp", FileAccess.WRITE)
    if not f: return false
    f.store_string(JSON.stringify({"active": items[which].name, "vans": items.slice(BUILT_INS)}, "", true, true))
    f.flush()
    var err = f.get_error()
    f.close()
    if err != OK: return false
    var dir = DirAccess.open(folder)
    if not dir or dir.rename("next.tmp", "garage.json") != OK: return false
    rows = items
    active = which
    return true

func store(d: Dictionary, replace: int, source: PackedByteArray) -> String:
    var data = d.duplicate()
    for key in ["name", "model", "engine"]: data[key] = data[key].strip_edges()
    var message = Spec.validate(data)
    if message != "": return message
    if (replace >= 0 and replace < BUILT_INS) or replace >= rows.size(): return "Create a new van to change a factory setup."
    var other = lookup(data.name)
    if other != -1 and other != replace: return "Choose another name. This one is taken."
    if not valid_file(data.asset): return "Choose the model again."
    var previous = rows[replace].asset if replace >= BUILT_INS else ""
    if not source.is_empty():
        var hasher = HashingContext.new()
        hasher.start(HashingContext.HASH_SHA256)
        hasher.update(source)
        data.asset = hasher.finish().hex_encode().left(24)
        var dest = file_for(data.asset)
        if not FileAccess.file_exists(dest):
            var f = FileAccess.open(folder + "model.tmp", FileAccess.WRITE)
            if not f: return "Could not save the GLB."
            f.store_buffer(source)
            f.flush()
            var ok = f.get_error() == OK and f.get_length() == source.size()
            f.close()
            if not ok or DirAccess.open(folder).rename("model.tmp", data.asset + ".glb") != OK: return "Could not save the GLB."
    if data.asset != "" and not FileAccess.file_exists(file_for(data.asset)): return "Load the GLB again before saving."
    var next = rows.duplicate()
    if replace < 0: next.append(data)
    else: next[replace] = data
    if not persist(next, active): return "Could not save the garage."
    if previous != "":
        for r in rows:
            if r.asset == previous: return ""
        var backup = folder + "garage.pre17.json"
        if not FileAccess.file_exists(backup) or not FileAccess.get_file_as_string(backup).contains(previous):
            DirAccess.open(folder).remove(previous + ".glb")
    return ""

func select(index):
    if index < 0 or index >= rows.size(): return false
    return index == active or persist(rows, index)



func preflight(bytes: PackedByteArray) -> String:
    if bytes.size() > LIMIT: return "Choose a GLB of 48 MiB or less."
    if bytes.size() < 32 or bytes.decode_u32(0) != 1179937895 or bytes.decode_u32(4) != 2 or bytes.decode_u32(8) != bytes.size():
        return "Choose a complete binary glTF 2.0 (.glb) file."
    var n = bytes.decode_u32(12)
    if n > 8388608 or n + 28 > bytes.size() or bytes.decode_u32(16) != 1313821514: return "Check the GLB header and embedded geometry."
    var doc = JSON.parse_string(bytes.slice(20, 20 + n).get_string_from_utf8())
    if not doc is Dictionary or not doc.get("meshes") is Array or not doc.get("nodes") is Array: return "No mesh in this GLB."
    if doc.nodes.size() > 4096 or doc.meshes.size() > 1024: return "Simplify this model for mobile first."
    for group in ["buffers", "images"]:
        if not doc.get(group, []) is Array: return "Invalid GLB resource."
        for entry in doc.get(group, []):
            if not entry is Dictionary or entry.has("uri"): return "Export a GLB with all resources embedded."
    if doc.get("images", []).size() > 48: return "Reduce the number of textures for mobile."
    if not doc.get("accessors", []) is Array: return "Invalid mesh data."
    var vertices = 0
    for a in doc.get("accessors", []):
        if not a is Dictionary: return "Invalid mesh data."
        if a.get("type", "") == "VEC3": vertices += int(a.get("count", 0))
    if vertices > 3600000: return "Simplify the mesh before importing."
    return ""

func read_model(path: String) -> PackedByteArray:
    model_error = ""
    var f = FileAccess.open(path, FileAccess.READ)
    if not f or f.get_length() > LIMIT:
        model_error = "Choose a readable GLB of 48 MiB or less."
        return PackedByteArray()
    var bytes = f.get_buffer(f.get_length())
    model_error = preflight(bytes)
    return bytes if model_error == "" else PackedByteArray()
