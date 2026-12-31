extends Node3D
var inspect_only = false
var explorer
var driving
var land = preload("res://village.gd").new()
var road = preload("res://road.gd").new()
var van = preload("res://coachwork.gd").new(null).build(preload("res://spec.gd").stock())
var camera = Camera3D.new()
var sun = DirectionalLight3D.new()
var environment = Environment.new()
var horizon := MeshInstance3D.new()
var aerial := ShaderMaterial.new()

func _ready():
    var start = Time.get_ticks_msec()
    add_child(land)
    land.setup(road, "--test" in OS.get_cmdline_user_args())
    fit_wheels()
    lighting()
    add_child(camera)
    camera.fov = 42
    camera.near = 0.062
    camera.far = 1080.0
    install_horizon()
    var overlay = preload("res://explorer.gd").new()
    explorer = overlay
    add_child(overlay)
    var vi = OS.get_cmdline_user_args()
    if not inspect_only and not vi.has("--frame"):
        overlay.visible = false
        overlay.process_mode = Node.PROCESS_MODE_DISABLED
        driving = load("res://cockpit.gd").new()
        add_child(driving)
    if vi.has("--frame"):
        overlay.goto_view(int(vi[-1]))
        if OS.get_environment("CLEAN") == "1": overlay.action("hide")
    print("THE SYNCRO EXPERIENCE • scene ready in ", Time.get_ticks_msec() - start, " ms")
    if "--frame" in OS.get_cmdline_user_args():
        test_frame()

func test_frame():
    await get_tree().process_frame
    for i in 2: await RenderingServer.frame_post_draw
    var pic = get_viewport().get_texture().get_image()
    var dest = OS.get_environment("FRAME")
    print("Capture ", pic.get_size(), " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " calls")
    pic.save_png(dest)
    get_tree().quit()
func fit_wheels():
    add_child(van)

func install_horizon():
    # Only distant surfaces pass the normal depth test. Fade them to the
    # same mountain image as the sky before clipping or sector culling.
    # Keep water and other transparent objects in front of this blend.
    var plane := QuadMesh.new()
    plane.size = Vector2(960.0, 260.0)
    aerial.shader = preload("res://valley/horizon.gdshader")
    aerial.set_shader_parameter("plate", preload("res://verbier.png"))
    aerial.render_priority = -127
    horizon.name = "AlpineHorizon"
    horizon.mesh = plane
    horizon.material_override = aerial
    horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    horizon.position.z = -100.0
    camera.add_child(horizon)

func lighting():
    var sky = Sky.new()
    var mat = ShaderMaterial.new()
    mat.shader = preload("res://mountains.gdshader")
    mat.set_shader_parameter("plate", preload("res://verbier.png"))
    sky.sky_material = mat
    sky.radiance_size = Sky.RADIANCE_SIZE_256
    environment.background_mode = Environment.BG_SKY
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#f0f1e7")
    environment.ambient_light_energy = 0.66
    environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    environment.tonemap_mode = Environment.TONE_MAPPER_ACES
    environment.tonemap_white = 5.2
    environment.tonemap_exposure = 0.96
    environment.fog_enabled = true
    environment.fog_light_color = Color("#aac4db")

    environment.fog_mode = Environment.FOG_MODE_DEPTH
    environment.fog_depth_begin = 48.0
    environment.fog_depth_end = 425.0
    environment.fog_depth_curve = 1.21
    environment.fog_density = 0.48
    environment.fog_sky_affect = 0.0
    environment.fog_sun_scatter = 0.07
    var world = WorldEnvironment.new()
    world.environment = environment
    add_child(world)
    add_child(sun)
    sun.light_color = Color("#ffe5c7")
    sun.light_energy = 2.02
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 148.0
    sun.directional_shadow_fade_start = 0.64
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
    sun.directional_shadow_split_1 = 0.18
    sun.directional_shadow_blend_splits = true
    sun.shadow_bias = 0.03
    sun.shadow_normal_bias = 0.65
    sun.look_at(Vector3(-0.7, -0.74, 0.48))


var cold_light: float = -1.0
func _process(_dt):
    if driving:
        var s: float = driving.sim.progress
        land.focus(s)
        horizon.visible = land.visible and not driving.sim.circuit
        if not driving.sim.circuit:
            var ice := smoothstep(2760.0, 3950.0, s)
            var woods := smoothstep(3840.0, 4000.0, s)
            var gorge := smoothstep(4380.0, 4475.0, s)
            var susten := smoothstep(4640.0, 4750.0, s)
            var canopy := woods * (1.0 - gorge)
            var opening := smoothstep(320.0, 486.0, s)
            environment.fog_depth_begin = 48.0 + 13.0 * opening - 27.0 * canopy
            # Keep colour and relief in the middle distance. Haze should
            # never completely replace the ridge with a monochrome card.
            environment.fog_density = 0.55 + 0.07 * opening - 0.09 * woods - 0.12 * susten
            environment.fog_depth_end = 755.0 + 156.0 * opening - 619.0 * canopy - 501.0 * gorge + 325.0 * susten
            var range_end := clampf(environment.fog_depth_end + 90.0, 540.0, 925.0)
            aerial.set_shader_parameter("blend_range", Vector2(range_end * 0.51, range_end))
            if absf(ice + woods + gorge + susten - cold_light) < 0.0025: return
            cold_light = ice + woods + gorge + susten
            environment.fog_light_color = Color("#aac4db").lerp(Color("#cfdef1"), ice).lerp(Color("#788480"), woods).lerp(Color("#9fb1bd"), gorge).lerp(Color("#b4ccdb"), susten)
            environment.tonemap_exposure = lerpf(0.96, 0.92, ice) + 0.025 * canopy - 0.043 * susten
            sun.light_color = Color("#ffe5c7").lerp(Color("#f6f6ff"), ice)
            sun.light_energy = 2.02 - 0.3 * ice - 0.62 * woods + 0.39 * gorge + 0.135 * susten
            environment.ambient_light_color = Color("#f0f1e7").lerp(Color("#bed8ff"), ice).lerp(Color("#b2bfbd"), woods).lerp(Color("#b4c8dd"), gorge)
            environment.ambient_light_energy = 0.66 + 0.12 * ice - 0.125 * woods + 0.09 * gorge

var alpine_land
var alpine_sky
var alpine_road
var werk_land

func set_course(werk: bool, guided := true):


    if alpine_land == null:
        alpine_land = land
        alpine_road = road
        alpine_sky = environment.sky
    land.visible = false
    if werk:
        if werk_land != null and werk_land.get_meta("guided", true) != guided:
            werk_land.queue_free()
            werk_land = null
        if werk_land == null:
            werk_land = preload("res://Werk17.tscn").instantiate()
            werk_land.set_meta("guided", guided)
            add_child(werk_land)
            werk_land.setup("--test" in OS.get_cmdline_user_args())
        land = werk_land
        road = werk_land.road
        environment.sky = werk_land.sky
    else:
        land = alpine_land
        road = alpine_road
        environment.sky = alpine_sky
        if werk_land != null:
            werk_land.queue_free()
            werk_land = null
    sun.light_color = Color("#ffe5c7")
    sun.light_energy = 2.02
    environment.ambient_light_color = Color("#f0f1e7")
    environment.ambient_light_energy = 0.66
    cold_light = -1.0
    environment.fog_light_color = Color("#aac4db")
    environment.tonemap_exposure = 0.96
    environment.fog_depth_begin = 6.0 if werk else 48.0
    environment.fog_depth_end = 300.0 if werk else 425.0
    environment.fog_density = 0.65 if werk else 0.48
    camera.far = 335.0 if werk else 1080.0
    horizon.visible = not werk
    driving.sim.road = road
    driving.sim.circuit = werk
