shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 planar;
void vertex() {
    planar = vec2(VERTEX.x + VERTEX.z * .72, VERTEX.y + VERTEX.z * .33);
}
vec2 fold_uv(vec2 p){
    return .002+.996*abs(fract(p*.5)*2.-1.);
}
void fragment() {
    vec3 tint = pow(max(COLOR.rgb,vec3(0.0)),vec3(2.2));
    float wear = texture(grain,planar*.57).r;
    float snow = smoothstep(.52,.78,tint.b)*smoothstep(.46,.73,tint.g);
    float glass = smoothstep(.045,.19,tint.b-tint.r)*(1.-snow);
    float shale = 1.-smoothstep(.02,.095,abs(tint.r-tint.b));
    float variation = mix(.29,.62,shale)*(1.-.62*snow);
    ALBEDO = tint * (1. + variation * clamp(2.65*wear-.57,-.62,.91));
    vec3 bark = texture(moss,fold_uv(planar*.48)).rgb;
    float bark_weight = (1.-snow)*(1.-glass)*(1.-smoothstep(.12,.38,tint.b));
    ALBEDO *= 1.+clamp(3.6*(bark.g-.095)+.86*(bark.r-.092),-.31,.51)*bark_weight;
    ROUGHNESS = mix(.85,.28,glass);
    SPECULAR = mix(.23,.55,glass);
    EMISSION = .035*tint;
}
