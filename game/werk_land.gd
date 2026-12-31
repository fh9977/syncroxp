extends Node3D

var road = preload("res://werk_road.gd").new()
var surface_material
var sky = Sky.new()
func setup(test):
    var mat = ShaderMaterial.new()
    mat.shader = preload("res://werk_sky.gdshader")
    sky.sky_material = mat
    sky.radiance_size = Sky.RADIANCE_SIZE_256
    if test: return
    var surface = load("res://werk_surface.gd").new()
    add_child(surface)
    surface.setup(road)
    surface_material = surface.get("surface_material")
    var art = load("res://werk_art.gd" if get_meta("guided", true) else "res://practice_art.gd").new()
    add_child(art)
    art.setup(road)


    var drawables = find_children("*", "GeometryInstance3D", true, false)
    for side in [-1, 1]:
        var approach = Node3D.new()
        approach.name = "Before" if side < 0 else "Beyond"
        add_child(approach)
        approach.position.z = - side * road.LENGTH
        for item in drawables:
            var local_pose = global_transform.affine_inverse() * item.global_transform
            var bounds = local_pose * item.get_aabb()

            if side < 0 and bounds.position.z > - road.LENGTH + 360.0: continue
            if side > 0 and bounds.end.z < -360.0: continue
            var copy = item.duplicate(0)
            if item.is_in_group("practice_setup"): copy.add_to_group("practice_setup")
            approach.add_child(copy)
            copy.transform = local_pose

func focus(_s: float, _full = false):
    pass
