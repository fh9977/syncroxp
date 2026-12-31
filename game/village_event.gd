extends RefCounted



const EVENT := preload("res://event/verbier.res")

class TimingBridge extends Node:
    var world: Node
    var material: ShaderMaterial
    var sent_time := -1
    var green := false
    var village_exit: Node3D
    var finish_parts := []
    var village_run := false

    func set_finish(short_run: bool):
        if village_run==short_run: return
        village_run = short_run
        village_exit.visible = not short_run
        for assembly in finish_parts:
            assembly[0].transform = assembly[1] if short_run else assembly[2]

    func _ready() -> void:
        world = get_parent()
        while world and not ("driving" in world):
            world = world.get_parent()
        if not world:
            set_process(false)

    func _process(_delta: float) -> void:
        if not is_instance_valid(world) or not world.driving or not world.driving.sim: return
        var sim = world.driving.sim
        if sim.circuit: return
        set_finish(sim.finish_at==300.)
        var ticks := int(sim.elapsed * 100.0)
        var permitted: bool = sim.moving or (sim.m.state == "running" and not sim.m.handbrake and sim.m.gear not in ["N", "R"])
        if ticks != sent_time:
            material.set_shader_parameter("seconds", sim.elapsed)
            sent_time = ticks
        if green != permitted:
            material.set_shader_parameter("go", permitted)
            green = permitted

func build(parent: Node3D, route) -> void:
    var site := EVENT.instantiate()
    var bridge := TimingBridge.new()
    bridge.name = "TimingBridge"
    bridge.village_exit = parent.get_node("VillageExit")
    var lights: MeshInstance3D = site.get_node("Clock_0")
    bridge.material = lights.mesh.surface_get_material(0).duplicate()
    lights.material_override = bridge.material
    site.get_node("Clock_4").material_override = bridge.material
    # The original finish kit is baked in world space at 300 m. Rebase it
    # as one assembly to retain the live clock, painted feet and fabric.
    var turn := Basis(Vector3.UP, route.heading(300.0) - route.heading(4920.0))
    var move := Transform3D(turn, route.point(4920.0) - turn * route.point(300.0))
    for part in ["Iron_4", "Silk_4", "Clock_4", "Base_4"]:
        var rig: Node3D = site.get_node(part)
        bridge.finish_parts.append([rig,rig.transform,move*rig.transform])
        rig.transform = move * rig.transform
    site.add_child(bridge)
    parent.add_child(site)
