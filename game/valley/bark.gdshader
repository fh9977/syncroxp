shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying float phase;
void vertex(){
    phase=fract(dot(MODEL_MATRIX[3].xz,vec2(.741,.365)));
}
void fragment(){
    // One wrap around a bole. Shift the starting scale pattern for each tree.
    vec2 q=UV+vec2(phase,phase*.41);
    vec3 flakes=texture(bark,q).rgb;
    float relief=dot(flakes,vec3(.28,.59,.13));
    vec3 coarse=texture(bark,q*vec2(2.,1.79)+vec2(.19,.71)).rgb;
    vec3 col=flakes*(.79+clamp(coarse.g*1.5,.03,.62));
    vec3 n=normalize(NORMAL);
    vec3 dx=dFdx(VERTEX);
    vec3 dy=dFdy(VERTEX);
    vec3 a=cross(dy,n);
    vec3 b=cross(n,dx);
    float det=dot(dx,a);
    vec3 gradient=(dFdx(relief)*a+dFdy(relief)*b)*sign(det)/max(abs(det),.0000001);
    float near_detail=1.-smoothstep(7.,35.,length(VERTEX));
    NORMAL=normalize(n-near_detail*gradient*.012);
    ALBEDO=clamp((col-.13)*1.22+.13,vec3(.012),vec3(.79))*COLOR.rgb;
    SPECULAR=.115;
    ROUGHNESS=.965;
}
