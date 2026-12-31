extends RefCounted



func build(parent: Node3D, _road) -> void :
	var houses = preload("res://arch/buildings.scn").instantiate()
	var finish = ShaderMaterial.new()
	finish.shader = preload("res://arch/facade.gdshader")
	finish.set_shader_parameter("sheet", preload("res://arch/timber.jpg"))
	finish.set_shader_parameter("fittings", preload("res://arch/details.jpg"))
	finish.set_shader_parameter("panes", preload("res://arch/panes.jpg"))
	for section in houses.get_children():
		if section.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		section.material_override = finish
	parent.add_child(houses)
