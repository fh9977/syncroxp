shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 site;
varying vec3 axis;
void vertex(){
    site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    axis=abs(NORMAL);
}
vec2 fold_uv(vec2 p){return .002+.996*abs(fract(p*.5)*2.-1.);}
void fragment(){
    vec3 weight=pow(axis,vec3(3.));
    weight/=max(.001,weight.x+weight.y+weight.z);
    vec3 slab=texture(granite,fold_uv(site.zy*vec2(.132,-.118))).rgb*weight.x
             +texture(granite,fold_uv(site.xz*.149)).rgb*weight.y
             +texture(granite,fold_uv(site.xy*vec2(.16,-.15))).rgb*weight.z;
    vec3 outcrop=texture(granite,fold_uv(UV*vec2(.044,-.051))).rgb;
    vec2 chip=texture(cracks,UV*.334).rg-.5;
    vec3 lichen=texture(moss,fold_uv(UV*.256)).rgb;
    vec3 turf_mat=texture(turf,fold_uv(vec2(UV.x-.42*UV.y,.42*UV.x+UV.y)*.176)).rgb;
    float runnel=smoothstep(.51,.91,COLOR.b+.6*(outcrop.g-.16));
    vec3 base=slab*(.78+1.91*outcrop.r)*mix(vec3(1.05,1.,.93),vec3(.72,.81,.85),runnel);
    // Soil gathers in shelves and damp cracks under the spruce canopy.
    // Catches are broad enough to read from the opposite side of the gorge.
    float ledge=smoothstep(.22,.64,COLOR.g);
    float scatter=.98*(turf_mat.g-.13)+.79*(lichen.g-.045)+.25*chip.x;
    float seam=smoothstep(.30,.64,.26+.27*runnel+1.6*(.21-outcrop.r)+scatter);
    float growth=smoothstep(.16,.75,.54*ledge+.45*seam+.71*(.69-COLOR.r)+scatter);
    vec3 humus=lichen*vec3(1.38,1.61,1.42);
    vec3 alpine=turf_mat*vec3(1.09,.82,2.87);
    base=mix(base,mix(humus,alpine,.23+.61*ledge),growth*.93);
    // Upper drifts survive. Partial thaw exposes fissures lower down.
    float melt=.62*growth*seam*(1.-smoothstep(279.,313.,site.y));
    float snow=smoothstep(.41,.61,COLOR.a+.35*(slab.g-.21)+.17*chip.x-melt);
    vec3 cap=vec3(.75,.84,.93)*(.82+.59*slab.r);
    ALBEDO=mix(base*(.41+.88*COLOR.r),cap,snow);
    ROUGHNESS=.92-.28*runnel*(1.-snow);
    SPECULAR=.15;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(chip.x,chip.y,chip.x*.35)*(.47-.31*snow));
}
