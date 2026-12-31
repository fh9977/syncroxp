shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clay : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 vehicle=vec4(0.,0.,1.,0.);
varying vec3 site;
void vertex(){
    site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
vec2 fold_uv(vec2 p){return .002+.996*abs(fract(p*.5)*2.-1.);}
void fragment(){
    vec2 q=vec2(UV.x,UV.y-4400.);
    vec2 v=vec2(.8*q.x-.6*q.y,.6*q.x+.8*q.y);
    vec3 slabs=texture(granite,fold_uv(v*.207)).rgb;
    vec3 flakes=texture(aggregate,fold_uv((q+vec2(0.,500.))*.39+vec2(.24,.38))).rgb;
    vec3 dust=texture(clay,fold_uv(q*.138)).rgb;
    vec3 grass=texture(turf,fold_uv(v*vec2(.315,.29))).rgb;
    vec3 duff=texture(moss,fold_uv(q*vec2(.447,.284))).rgb;
    vec2 grain=texture(relief,q*.5).rg-.5;
    float exposed=clamp(.42+slabs.g+.18*grain.x-.21*COLOR.g+.12*COLOR.b,.12,.92);
    vec3 stone=mix(flakes,slabs*vec3(.95,.97,.99),exposed);
    float hole=smoothstep(.27,.88,COLOR.r+.38*grain.y);
    // Brighter open cuts alternate with beds of brown silt and needles.
    // Keep the diagonal lips legible even on the soil stretches.
    float thaw=clamp(.54+.3*sin(.081*q.y+.53*q.x)+.2*sin(.164*q.y-1.7)+.77*(slabs.g-.20),0.,1.);
    float tyre=COLOR.g*(1.-COLOR.b);
    float fines=clamp(.08+.6*thaw+.20*tyre+.35*hole-.55*COLOR.b,0.,.95);
    vec3 soil=mix(dust*vec3(1.54,1.73,1.58),duff*vec3(1.85,1.48,1.4),.39);
    vec3 base=mix(stone,soil,fines);
    base*=1.-.36*hole-.22*tyre+.13*COLOR.b;
    // Ragged thaw margins, plus an occasional grassy crown between ruts.
    float fleck=.52*grain.x+.39*grain.y+1.2*(grass.g-.13)+.88*(duff.r-.059);
    float edge=abs(q.x)+fleck+.24*sin(q.y*1.32+q.x);
    float bank=smoothstep(1.82,3.07,edge+.42*thaw);
    float crown=(1.-smoothstep(.08,.43,abs(q.x)+.23*fleck))*smoothstep(.55,.88,thaw+fleck);
    float herbs=max(bank,.72*crown)*(1.-COLOR.b)*(1.-.77*hole);
    float high=smoothstep(172.,275.,q.y);
    float fresh=smoothstep(.15,.72,thaw+fleck-.17*high);
    vec3 matting=mix(duff*vec3(1.88,1.97,1.72),grass*vec3(1.32,1.07,2.87),.20+.8*fresh);
    base=mix(base,matting,.94*herbs);
    base=mix(mix(flakes,dust,.34)*(1.-.23*COLOR.g),base,smoothstep(0.,12.,q.y));
    float melt=bank*((.21+.56*thaw)*(1.-.87*high)+.7*fleck);
    float snow=smoothstep(.39,.62,COLOR.a+.28*(slabs.r-.23)+.13*grain.r-melt);
    base=mix(base,vec3(.74,.83,.92)*(.82+.59*slabs.r),snow);
    vec2 delta=site.xz-vehicle.xy;
    vec2 car=abs(vec2(dot(delta,vehicle.zw),dot(delta,vec2(vehicle.w,-vehicle.z))));
    float shade=1.-smoothstep(.0,.96,length(max(car-vec2(.65,1.75),vec2(0.))));
    ALBEDO=base*(1.-.71*shade);
    ROUGHNESS=.91-.07*hole+.04*herbs;
    SPECULAR=.125;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(grain.x,0.,grain.y)*.63*(1.-smoothstep(78.,206.,length(VERTEX))));
}
