extends Node3D

# Road coordinates are baked in metres so the pillars, crash rail and haunches
# stay aligned with the same one-metre curve the tyres use.
const DATA = "res://valley/pass.bin"
const HAUL_SPEED = 2.1
var sectors := {}
var extents := {}
var carriers := []
var active_station := -100
var view_distance := -1
var carriage_mesh := {}
var world
var course
var tree_count := 0
var peat := ShaderMaterial.new()
var axle := ShaderMaterial.new()
var granite := ShaderMaterial.new()
var ford := ShaderMaterial.new()
var pans: ShaderMaterial
var gravel := ShaderMaterial.new()
var crossing: ShaderMaterial
var asphalt: ShaderMaterial
var last_station := 0.0
var wake := 0.0

# PNG payloads travel with the route so the editor and APK use identical data.
func ground_map(asset: String) -> Texture2D:
    var img := Image.new()
    var err := img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://valley/" + asset + ".bin"))
    if err != OK:
        push_error("Unreadable ground map " + asset)
        return preload("res://materials/forest_ground_04_Diffuse.jpg")
    img.convert(Image.FORMAT_RGBA8)
    if img.get_width() > 1024:
        img.resize(1024, roundi(1024.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
    img.generate_mipmaps()
    return ImageTexture.create_from_image(img)

func setup(track, street: ShaderMaterial):
    course = track
    world = get_parent().get_parent()
    var stream := FileAccess.open(DATA, FileAccess.READ)
    if stream == null or stream.get_32() != 125:
        push_error("Valley Sprint geometry is missing or incompatible.")
        return
    var detail := ShaderMaterial.new()
    detail.shader = preload("res://valley/detail.gdshader")
    detail.set_shader_parameter("grain", preload("res://materials/gray_rocks_Diffuse.jpg"))
    var river := ShaderMaterial.new()
    river.shader = preload("res://water.gdshader")
    river.set_shader_parameter("currents", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
    river.set_shader_parameter("alpine", preload("res://materials/Swiss.jpg"))
    var alpine := ShaderMaterial.new()
    alpine.shader = preload("res://valley/alpine.gdshader")
    alpine.set_shader_parameter("stone", preload("res://materials/gray_rocks_Diffuse.jpg"))
    alpine.set_shader_parameter("forest", preload("res://materials/forest_ground_04_Diffuse.jpg"))
    alpine.set_shader_parameter("grain_n", preload("res://materials/gravel_ground_01_nor_gl.jpg"))
    gravel.shader = preload("res://valley/gravel.gdshader")
    gravel.set_shader_parameter("limestone", preload("res://materials/gravel_ground_01_Diffuse.jpg"))
    gravel.set_shader_parameter("earth", preload("res://materials/brown_mud_rocks_01_Diffuse.jpg"))
    gravel.set_shader_parameter("mud_relief", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
    gravel.set_shader_parameter("grains", preload("res://materials/gravel_ground_01_nor_gl.jpg"))
    gravel.set_shader_parameter("forest", preload("res://materials/forest_ground_04_Diffuse.jpg"))
    gravel.set_shader_parameter("stone", preload("res://materials/gray_rocks_Diffuse.jpg"))
    crossing = river.duplicate()
    crossing.set_shader_parameter("crossing", true)
    asphalt = street
    var turf := ground_map("meadow")
    var earth := ground_map("clay")
    var peat_bank := ground_map("duff")
    for mat in [street, alpine, gravel]:
        mat.set_shader_parameter("turf", turf)
    alpine.set_shader_parameter("moss", peat_bank)
    gravel.set_shader_parameter("clay", earth)
    detail.set_shader_parameter("moss", peat_bank)
    var shards := ground_map("aggregate")
    var gneiss := ground_map("gneiss")
    peat.shader = preload("res://valley/peat.gdshader")
    peat.set_shader_parameter("aggregate", shards)
    peat.set_shader_parameter("clay", earth)
    peat.set_shader_parameter("moss", peat_bank)
    peat.set_shader_parameter("limestone", preload("res://materials/gravel_ground_01_Diffuse.jpg"))
    peat.set_shader_parameter("mud_n", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
    ford.shader = preload("res://valley/still.gdshader")
    ford.set_shader_parameter("canopy", ground_map("ford"))
    ford.set_shader_parameter("eddies", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
    var centre: Vector3 = track.point(4280.0)
    centre.y = track.level(4280.0) - 0.075
    ford.set_shader_parameter("centre", centre)
    pans = ford.duplicate()
    pans.set_shader_parameter("puddle", true)
    axle.shader = preload("res://valley/axle.gdshader")
    axle.set_shader_parameter("aggregate", shards)
    axle.set_shader_parameter("granite", gneiss)
    axle.set_shader_parameter("turf", turf)
    axle.set_shader_parameter("moss", peat_bank)
    axle.set_shader_parameter("clay", earth)
    axle.set_shader_parameter("relief", preload("res://materials/gravel_ground_01_nor_gl.jpg"))
    var cliff := ShaderMaterial.new()
    cliff.shader = preload("res://valley/cliff.gdshader")
    cliff.set_shader_parameter("granite", gneiss)
    cliff.set_shader_parameter("moss", peat_bank)
    cliff.set_shader_parameter("turf", turf)
    cliff.set_shader_parameter("cracks", preload("res://materials/gray_rocks_nor_gl.jpg"))
    var torrent := ShaderMaterial.new()
    torrent.shader = preload("res://valley/torrent.gdshader")
    torrent.set_shader_parameter("spray", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
    torrent.set_shader_parameter("streak", preload("res://materials/gray_rocks_Diffuse.jpg"))
    var surfaces := [detail, alpine, street, river, alpine, gravel, crossing, peat, ford, pans, axle, cliff, torrent]
    # Gneiss masonry, painted steel, peat ledges and raised road chips.
    var patterns := [gneiss, gneiss, peat_bank, shards]
    for material_idx in 4:
        var finish := ShaderMaterial.new()
        finish.shader = preload("res://valley/finish.gdshader")
        finish.set_shader_parameter("pattern", patterns[material_idx])
        finish.set_shader_parameter("bark", preload("res://forest.gd").bark_map())
        finish.set_shader_parameter("finish_type", 13 + material_idx)
        var relief = preload("res://materials/forest_ground_04_nor_gl.jpg") if material_idx == 2 else preload("res://materials/gray_rocks_nor_gl.jpg")
        finish.set_shader_parameter("relief", relief)
        surfaces.append(finish)
    # The rock shelf, crevasses, lake and mountains use independent vertex masks.
    var plate := ground_map("granite")
    var blue_ice := ground_map("ice")
    granite.shader = preload("res://valley/granite.gdshader")
    granite.set_shader_parameter("slab", plate)
    granite.set_shader_parameter("shale", shards)
    granite.set_shader_parameter("fines", earth)
    granite.set_shader_parameter("turf", turf)
    granite.set_shader_parameter("relief", preload("res://materials/gravel_ground_01_nor_gl.jpg"))
    var glacier := ShaderMaterial.new()
    glacier.shader = preload("res://valley/glacier.gdshader")
    glacier.set_shader_parameter("ice", blue_ice)
    glacier.set_shader_parameter("granite", gneiss)
    glacier.set_shader_parameter("relief", preload("res://materials/gray_rocks_nor_gl.jpg"))
    var lake := ShaderMaterial.new()
    lake.shader = preload("res://valley/steinsee.gdshader")
    lake.set_shader_parameter("ice", blue_ice)
    lake.set_shader_parameter("waves", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
    lake.set_shader_parameter("skyline", preload("res://materials/Swiss.jpg"))
    var moraine := ShaderMaterial.new()
    moraine.shader = preload("res://valley/moraine.gdshader")
    moraine.set_shader_parameter("slab", plate)
    moraine.set_shader_parameter("granite", gneiss)
    moraine.set_shader_parameter("scree", shards)
    moraine.set_shader_parameter("turf", turf)
    moraine.set_shader_parameter("relief", preload("res://materials/gray_rocks_nor_gl.jpg"))
    surfaces.append_array([granite, glacier, lake, moraine])
    var count := stream.get_32()
    for i in count:
        var sector := stream.get_32()
        var kind := stream.get_32()
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = stream.get_var()
        arrays[Mesh.ARRAY_NORMAL] = stream.get_var()
        arrays[Mesh.ARRAY_COLOR] = stream.get_var()
        var uv: PackedVector2Array = stream.get_var()
        if not uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = uv
        arrays[Mesh.ARRAY_INDEX] = stream.get_var()
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
        var piece := MeshInstance3D.new()
        piece.mesh = mesh
        piece.material_override = surfaces[kind]
        piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if kind in [0, 11, 13, 14, 15, 18, 20] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if sector >= 100 and sector < 200:
            carriage_mesh[sector - 100] = piece
            piece.name = "Carrier_%02d" % (sector - 100)
            _sector(14).add_child(piece)
        else:
            piece.name = "Pass_%03d" % i
            _sector(sector).add_child(piece)
            var bounds := mesh.get_aabb()
            _enclose(sector, Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)))
    var num_chairs := stream.get_32()
    for i in num_chairs:
        var rope: PackedVector3Array = stream.get_var()
        var fraction := stream.get_float()
        var lengths := PackedFloat32Array([0.0])
        for j in range(1, rope.size()):
            lengths.append(lengths[-1] + rope[j - 1].distance_to(rope[j]))
        var along: float = lengths[-1] * fraction
        carriers.append([carriage_mesh[i], rope, lengths, along, _on_rope(rope, lengths, along)])
        for point in rope:
            _enclose(14, Rect2(point.x - 5.0, point.z - 5.0, 10.0, 10.0))
    var firs: PackedFloat32Array = stream.get_var()
    stream.close()
    _woods(firs)
    _ground_cover()
    focus(0.0, 5)

func _enclose(index: int, bounds: Rect2) -> void:
    extents[index] = bounds if not extents.has(index) else extents[index].merge(bounds)

func _sector(index: int) -> Node3D:
    if not sectors.has(index):
        var batch := Node3D.new()
        batch.name = "Valley_%02d" % index
        add_child(batch)
        sectors[index] = batch
    return sectors[index]

func _woods(data: PackedFloat32Array) -> void:
    var maker = preload("res://forest.gd").new()
    maker.rng.seed = 85539
    var meshes = [maker.trunk(), maker.crown(1.85), maker.far_tree(0), maker.far_tree(1)]
    for i in [2, 3]:
        var foliage = meshes[i].surface_get_material(0)
        foliage.albedo_color = Color(0.62, 0.72, 0.56)
        foliage.emission_enabled = true
        foliage.emission = Color(0.046, 0.064, 0.035)
        foliage.emission_energy_multiplier = 0.72
    var groups := {}
    for i in range(0, data.size(), 4):
        var pos := Vector3(data[i], data[i+1], data[i+2])
        # Proximity is baked against the nearest road, including overlapping
        # sightlines where several ramps share the same northing.
        var close := data[i+3] < 0.0
        var sc := absf(data[i+3])
        var sector := floori(-pos.z * 0.01)
        if pos.z < -1540.0:
            sector = 200 + (floori(pos.x / 120.0) + 5) * 32 + floori(-pos.z / 120.0)
        if not groups.has(sector): groups[sector] = [[], [], []]
        var radius := sc * 4.5
        _enclose(sector, Rect2(pos.x - radius, pos.z - radius, 2.0 * radius, 2.0 * radius))
        var type_id := 0 if close else 1 + tree_count % 2
        var shade := Color(0.83, 0.94, 0.81) if close else Color(0.94, 1.02, 0.86)
        var item = maker.spot(pos.x, pos.y, pos.z, Vector3(sc * 0.94, sc, sc * 0.94), shade)
        groups[sector][type_id].append(item)
        tree_count += 1
    for sector in groups:
        var grove = preload("res://forest.gd").new()
        _sector(sector).add_child(grove)
        var list: Array = groups[sector]
        grove.place(meshes[0], list[0], "Trunks")
        grove.place(meshes[1], list[0], "Boughs")
        grove.place(meshes[2], list[1], "FirA", false)
        grove.place(meshes[3], list[2], "FirB", false)
    maker.free()

func _ground_cover() -> void:
    # Place short blades on the final triangles, then cull by small cells.
    var data := FileAccess.get_file_as_bytes("res://valley/tufts.bin").to_float32_array()
    var maker = preload("res://forest.gd").new()
    maker.rng.seed = 1224
    var herbs := [maker.herb(0), maker.herb(1), maker.herb(2)]
    var sward := ShaderMaterial.new()
    sward.shader = preload("res://valley/grass.gdshader")
    sward.set_shader_parameter("flowers", preload("res://flora/alpine.webp"))
    for herb in herbs:
        herb.surface_set_material(0, sward)
    var cells := {}
    for i in range(0, data.size(), 5):
        var x := data[i]
        var z := data[i + 2]
        var size := data[i + 3]
        var cell := Vector2i(floori(x / 44.0), floori(z / 44.0))
        var tint := Color(0.79, 0.88, 0.66).lerp(Color(1.0, 0.86, 0.52), 0.5 + 0.47 * sin(0.37 * x + z * 0.12))
        if not cells.has(cell): cells[cell] = [[], [], []]
        var item = maker.spot(x, data[i+1], z, Vector3.ONE * size, tint)
        cells[cell][int(data[i+4])].append(item)
    var cell_id := 0
    for cell in cells:
        cell_id += 1
        for kind in 3:
            maker.place(herbs[kind], cells[cell][kind], "Tuft_%d_%d" % [cell_id, kind], false)
    for tuft in maker.get_children():
        tuft.visibility_range_end = 426.0
        tuft.visibility_range_end_margin = 6.0
    add_child(maker)

func focus(s: float, ahead: int):
    # The van moves within each visibility sector. Keep shadows and water
    # displacement tied to the same transform even between sector changes.
    if s > 2980.0 and asphalt != null:
        var vehicle = asphalt.get_shader_parameter("vehicle")
        gravel.set_shader_parameter("vehicle", vehicle)
        if s > 4350.0:
            axle.set_shader_parameter("vehicle", vehicle)
            granite.set_shader_parameter("vehicle", vehicle)
        if s > 3850.0:
            peat.set_shader_parameter("vehicle", vehicle)
        if s > 3870.0 or absf(s - 3225.0) < 45.0:
            var dt := clampf(get_process_delta_time(), 0.008, 0.12)
            var speed := absf(s - last_station) / dt
            wake = 0.0 if speed > 50.0 else lerpf(wake, smoothstep(0.2, 2.8, speed), 1.0 - exp(-dt * 5.0))
            if s > 3870.0:
                for pool in [ford, pans]:
                    pool.set_shader_parameter("vehicle", vehicle)
                    pool.set_shader_parameter("wake", wake)
            else:
                crossing.set_shader_parameter("vehicle", vehicle)
                crossing.set_shader_parameter("wake", wake)
    last_station = s
    var now := floori(s / 12.0)
    if now == active_station and ahead == view_distance: return
    active_station = now
    view_distance = ahead
    var observer: Vector2 = course.flat(s)
    # Use actual mesh, lift and tree footprints. A mountain or a farm can be
    # much nearer than its sector centre, especially across a hairpin.
    var radius := maxf(1280.0, ahead * 100.0 + 780.0)
    for key in sectors:
        var bounds: Rect2 = extents[key]
        var nearest := observer.clamp(bounds.position, bounds.end)
        sectors[key].visible = observer.distance_squared_to(nearest) < radius * radius

func _on_rope(rope: PackedVector3Array, lengths: PackedFloat32Array, dist: float) -> Vector3:
    var j := clampi(lengths.bsearch(dist), 1, lengths.size() - 1)
    return rope[j-1].lerp(rope[j], inverse_lerp(lengths[j-1], lengths[j], dist))

func _process(dt: float):
    if carriers.is_empty() or not is_visible_in_tree(): return
    if world and "driving" in world and world.driving and world.driving.paused: return
    for c in carriers:
        c[3] = fposmod(c[3] + dt * HAUL_SPEED, c[2][-1])
        if sectors[14].visible:
            c[0].position = _on_rope(c[1], c[2], c[3]) - c[4]
