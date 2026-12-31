shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D flowers : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
void vertex(){
    // The base of every instance stays anchored. Shrink over a broad band
    // before the parent cell is eligible for distance culling.
    float range_m=distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
    float scale_blade=1.-smoothstep(170.,346.,range_m);
    VERTEX*=scale_blade;
}
void fragment(){
    vec4 blades=texture(flowers,UV);
    ALPHA=blades.a;
    ALPHA_SCISSOR_THRESHOLD=mix(.47,.29,smoothstep(22.,136.,length(VERTEX)));
    ALBEDO=blades.rgb*COLOR.rgb;
    ROUGHNESS=.96;
    SPECULAR=0.;
}
