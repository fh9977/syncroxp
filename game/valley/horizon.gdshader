shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;
#include "res://valley/ridge.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec2 blend_range = vec2(475.0, 925.0);

void fragment(){
    // Reverse depth. Reconstruct metres along the eye ray rather than
    // view Z, so the blend stays put during camera turns and zooms.
    float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
    float ndc_z = mix(CLIP_SPACE_FAR, 1.0, depth);
    vec4 axial = INV_PROJECTION_MATRIX * vec4(0.0, 0.0, ndc_z, 1.0);
    vec3 ray = normalize(VERTEX);
    float metres = axial.z / (axial.w * ray.z);
    float weight = smoothstep(blend_range.x, blend_range.y, metres);
    // Already clear pixels show the real sky. Skip sampling a second time.
    ALBEDO = vec3(0.0);
    ALPHA = 0.0;
    if (depth > 0.0 && weight > 0.0) {
        ALBEDO = alpine_sky(mat3(INV_VIEW_MATRIX) * ray);
        ALPHA = weight;
    }
}
