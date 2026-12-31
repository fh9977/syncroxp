shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D turf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain_n : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 site;
void vertex(){
    site = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
vec2 fold_uv(vec2 p){
    return .002+.996*abs(fract(p*.5)*2.-1.);
}
void fragment(){
    // Continuous in world space across the graded shoulder and triangular tiles.
    vec2 q = site.xz + vec2(.317,.194)*site.y;
    vec3 mulch = texture(forest,q*.36).rgb;
    vec3 slate = texture(stone,q*.263).rgb;
    vec3 grit = texture(grain_n,q*.56).rgb - .5;
    float dew = texture(forest,q*.084 + vec2(.13,-.35)).g;
    float low = texture(stone,q*.043).r;
    float land = clamp(COLOR.a + .36*(low-.18) + .46*(dew-.122), 0., 1.);
    vec3 pasture = mix(vec3(.205,.241,.051),vec3(.058,.126,.027),land);
    pasture *= .74 + clamp(1.65*mulch.g + .65*dew,.03,.58);
    // Fine blades, broad yellow swathes along the contours and brown litter.
    vec3 blades=texture(turf,fold_uv(q*.402)).rgb;
    vec2 field_uv=vec2(dot(q,vec2(.8,.6)),dot(q,vec2(-.6,.8)));
    vec3 bunches=texture(turf,fold_uv(field_uv*.107+.21)).rgb;
    vec3 duff=texture(moss,fold_uv(q*.37)).rgb;
    float stripe=.5+.5*sin(site.y*1.84+q.x*.29+q.y*.18+dew*4.+low*3.);
    float stubble=smoothstep(.32,.88,stripe*.46+dew+.94*low+.17*land);
    float fall=smoothstep(2675.,2760.,-site.z);
    float litter=clamp(.54*smoothstep(.18,.48,.86*dew+low-.08)+.68*fall,0.,.91);
    vec3 wild=mix(blades,bunches,.36)*vec3(.95,1.07,.91);
    pasture=mix(pasture,wild,.71)*mix(vec3(.86,1.,.9),vec3(1.38,1.14,.88),stubble);
    pasture=mix(pasture,duff*vec3(.86,.925,.74),litter);
    vec3 gritstone = vec3(.079,.070,.057) + .28*slate + .21*mulch;
    vec3 soil = mix(gritstone,pasture,smoothstep(.25,.83,COLOR.g));
    // Late snow retreats in lobes and leaves a wet darker halo on the turf.
    float field = COLOR.r + clamp(.46*(dew-.12)+.24*(slate.r-.2)+.12*grit.r,-.17,.17);
    float feather = min(.082, .016 + fwidth(field)*.57);
    float cover = smoothstep(.50-feather,.50+feather,field) * smoothstep(.11,.72,COLOR.g);
    float rim = 1.-smoothstep(.02,.10,abs(field-.49));
    float wet = smoothstep(.30,.49,field);
    soil *= 1. - .34 * wet - .14 * rim;
    vec3 powder = mix(vec3(.40,.53,.69),vec3(.86,.907,.956),smoothstep(.41,.69,field));
    powder *= .893 + min(.19,low*.28+dew*.19+slate.g*.16);
    powder -= vec3(.08,.064,.04)*rim;
    ALBEDO = mix(soil,powder,cover) * COLOR.b;
    ROUGHNESS = mix(.88-.28*wet,.81-.13*rim,cover);
    SPECULAR = .17 + .11 * wet;
    // All baked meshes have normals and world coordinates, no tangent stream.
    vec3 delta = vec3(grit.r,0.,grit.g);
    float strength = mix(.46,.108,cover) * (1.-smoothstep(129.,315.,length(VERTEX)));
    NORMAL = normalize(NORMAL+(mat3(VIEW_MATRIX)*delta)*strength);
}
