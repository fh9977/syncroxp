extends RefCounted

# Front faces are tessellated from the Swiss Federal Roads Office artwork.
# Width-normalised vertices, with all colours in a single plane so the
# symbols and borders stay clean at low viewing angles on mobile.
const PALETTE = [Color("#df2029"), Color("#fafaf8"), Color("#101114"), Color("#075ba4")]
const ALUMINIUM = Color("#798284")
var meshes := {}
var finish := StandardMaterial3D.new()

func _init():
    # Readable in the shade of a rock wall or against the snowy summit.
    finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    finish.vertex_color_use_as_albedo = true
    finish.vertex_color_is_srgb = true
    finish.cull_mode = BaseMaterial3D.CULL_DISABLED
    var data := FileAccess.open("res://event/road_signs.bin", FileAccess.READ)
    for _index in data.get_32():
        var label := data.get_buffer(16).get_string_from_utf8()
        var rim := data.get_buffer(data.get_32() * 8).to_float32_array()
        var positions := PackedVector3Array()
        var tint := PackedColorArray()
        for colour in PALETTE:
            var xy := data.get_buffer(data.get_32() * 24).to_float32_array()
            for k in range(0, xy.size(), 2):
                positions.append(Vector3(xy[k], xy[k+1], 0.0))
                tint.append(colour)
        var thickness := Vector3(0, 0, -0.022)
        for k in range(0, rim.size(), 2):
            var j := (k + 2) % rim.size()
            var a := Vector3(rim[k],rim[k+1],0.0)
            var b := Vector3(rim[j],rim[j+1],0.0)
            for v in [a, a+thickness, b, b, a+thickness, b+thickness, thickness, b+thickness, a+thickness]:
                positions.append(v)
                tint.append(ALUMINIUM)
        var attr := []
        attr.resize(Mesh.ARRAY_MAX)
        attr[Mesh.ARRAY_VERTEX] = positions
        attr[Mesh.ARRAY_COLOR] = tint
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, attr)
        mesh.surface_set_material(0, finish)
        meshes[label] = mesh
    data.close()

func mount(kind: String, pose: Transform3D, width: float, station: float) -> MeshInstance3D:
    var panel := MeshInstance3D.new()
    panel.name = "Panel_%d" % roundi(station)
    panel.mesh = meshes[kind]
    panel.transform = pose
    panel.scale = Vector3.ONE * width
    panel.visibility_range_end = 215.0
    panel.visibility_range_end_margin = 12.0
    panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    panel.set_meta("symbol", kind)
    panel.set_meta("station", station)
    return panel
