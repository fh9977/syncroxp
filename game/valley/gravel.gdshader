shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D clay : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D limestone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grains : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 vehicle = vec4(0.,0.,1.,0.);
varying vec3 site;
varying vec2 spill;
void vertex(){
    spill = vec2(UV.x,UV.y-3480.);
    site = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
vec2 fold_uv(vec2 p){
    return .002+.996*abs(fract(p*.5)*2.-1.);
}
void fragment(){
    float s=UV.y;
    float x=abs(UV.x);
    vec2 q=site.xz + vec2(.317,.194)*site.y;
    vec3 stones=texture(limestone,q*.38).rgb;
    vec3 loam=texture(earth,q*.453).rgb;
    vec3 grit=texture(grains,q*.56).rgb-.5;
    float aggregate=texture(limestone,q*.105).r;
    float flecks=texture(earth,q*.142).g;
    float wear=texture(earth,vec2(UV.x*.54,s*.053)).g;
    float r=abs(x-.81-.058*sin(s*.268)-.16*(wear-.12));
    float rut=1.-smoothstep(.104,.38,r);
    float verge=smoothstep(2.44,3.63,x+.35*(aggregate-.2));
    float shaded=.27*smoothstep(1.5,3.8,-UV.x)+.17*smoothstep(3090.,3170.,s);
    float wet=clamp(.83*COLOR.r+.83*COLOR.b+1.2*flecks+.17*rut+shaded-.14,0.,1.);
    vec3 rock=vec3(.163,.135,.096)+stones*vec3(.63,.57,.45)+.11*aggregate;
    vec3 mud=vec3(.051,.032,.016)+loam*vec3(.72,.47,.24);
    vec3 clods=texture(clay,fold_uv(q*.55)).rgb;
    mud=mix(mud,clods*vec3(.94,.79,.61),.59);
    vec3 base=mix(rock,mud,clamp(.33*verge+COLOR.r+shaded+.15*wet,0.,1.));
    // The scree fan has loose grey facets and larger fragments on the left.
    vec3 facets=texture(stone,q*.645).rgb;
    vec3 chips=vec3(.13,.127,.118)+.59*facets+.23*stones;
    chips*=.74+.53*smoothstep(.095,.245,facets.r+.14*grit.g);
    base=mix(base,chips,COLOR.g);
    base*= (.98+.47*(wear-.12))*(1.-.30*rut-.32*wet);
    float shoulder=smoothstep(3.18,4.60,x+.8*(flecks-.12)+.31*grit.r);
    // Sample the same melt edge on both sides of the forest verge.
    float dew=texture(forest,q*.084+vec2(.13,-.35)).g;
    vec3 slate=texture(stone,q*.263).rgb;
    vec3 grass=mix(vec3(.143,.206,.051),vec3(.057,.107,.025),clamp(2.*aggregate+shaded,0.,1.));
    grass*=.72+min(.56,2.45*loam.g+.6*aggregate);
    vec3 blades=texture(turf,fold_uv(q*.402)).rgb;
    grass=mix(grass,blades*vec3(.88,1.04,.81),.66);
    float field=COLOR.a + clamp(.46*(dew-.12)+.24*(slate.r-.2)+.12*grit.r,-.17,.17);
    float snow=smoothstep(.46,.54,field)*(1.-max(COLOR.b,COLOR.r));
    vec3 bank=mix(grass*(1.-.33*smoothstep(.29,.49,field)),mix(vec3(.465,.578,.69),vec3(.841,.896,.96),smoothstep(.4,.67,field))*(.91+.28*stones.r),snow);
    base=mix(base,bank,shoulder*(1.-max(COLOR.g,max(COLOR.r,COLOR.b))));
    // Compacted snow reaches the centre between the wheel paths on the
    // upper slopes. Scree, exposed mud and submerged gravel stay visible.
    float settled=smoothstep(177.,193.,site.y)*smoothstep(.34,.73,field);
    float compacted=settled*(1.-max(COLOR.g,max(COLOR.r,COLOR.b)))*(1.-shoulder);
    vec3 crust=mix(vec3(.51,.57,.60),vec3(.77,.81,.84),verge)*(.87+.52*stones.g+.28*grit.r);
    float thaw=smoothstep(3879.,3900.,s);
    compacted*=1.-thaw;
    base=mix(base,crust,compacted*(.92-.74*rut));
    vec3 approach=vec3(.087,.069,.048)+stones*vec3(.42,.38,.31);
    base=mix(base,approach*(1.-.29*rut),thaw*(1.-shoulder));
    wet=mix(wet,.16+.41*rut,compacted);
    float roughness=mix(.91-.56*wet,.847,shoulder*snow);
    float sheen=.16+.24*wet;
    vec2 detail=grit.rg*(.45-.25*wet);
    // Clay fan below the cut bank at 3.480 km. Use local metres to keep
    // fine detail stable on mobile. The original tyre ruts curve across it.
    if (abs(spill.y)<25.) {
        float u=spill.x;
        float t=spill.y;
        float flow=t+1.07*u+.48*sin(.91*u);
        float meander=.36*sin(.45*t);
        float edge_noise=clamp((aggregate-.17)*3.4+(flecks-.1)*4.+grit.g*.54,-1.,1.);
        float fan=(1.-smoothstep(7.,14.3,abs(flow)+edge_noise))*(1.-smoothstep(3.,9.,u));
        float mask=smoothstep(.04,.89,fan*.58+COLOR.r*.42+fan*.19*edge_noise);
        // Drag stones and ribbons of wet silt downslope. The raised shoulders
        // expose rough, drier clumps. The low tyre troughs hold a thin film.
        vec2 wash=vec2((u-t)*.103,(flow+.65*edge_noise)*.57);
        vec3 silt=texture(earth,wash).rgb;
        // Coarser runs of clay separate pockets of grit and standing water.
        float runnel=texture(clay,fold_uv(wash*vec2(.72,.39))).r;
        float scour=smoothstep(.035,.17,runnel+.3*flecks+.025*edge_noise);
        vec2 furrow=texture(mud_relief,wash).rg-.5;
        vec2 mud_grain=texture(mud_relief,spill*.87).rg-.5;
        float groove=abs(abs(u-meander)-.85);
        float pressed=1.-smoothstep(.065,.39,groove+.11*mud_grain.r);
        float lip=1.-smoothstep(.04,.17,abs(groove-.39+.10*mud_grain.g));
        float pebbles=smoothstep(.085,.25,loam.g+.17*mud_grain.g+.2*aggregate)*(.41+.81*scour);
        float water=clamp(.23+.41*pressed+.19*smoothstep(-3.,3.,u)-.24*lip-.32*pebbles+.36*(1.-scour)
                         +.41*furrow.g+.47*(.14-silt.g),0.,1.);
        float film=smoothstep(.59,.98,water+.32*mud_grain.r);
        vec3 earth_colour=mix(vec3(.151,.083,.042),vec3(.047,.029,.017),water);
        vec3 dirt=earth_colour*(.45+1.72*clods.r+1.43*silt.g+.73*loam.g);
        dirt=mix(dirt,loam*vec3(.75,.59,.48)+.035,pebbles*.68);
        dirt*=.84+.37*scour+.21*lip-.15*pressed+.12*edge_noise;
        dirt=mix(dirt,vec3(.046,.034,.025),.66*film);
        base=mix(base,dirt,mask);
        detail=mix(detail,(mud_grain*.87+vec2(furrow.g,-furrow.r)*.36)*(1.-.87*film),mask);
        roughness=mix(roughness,clamp(.91-.45*water-.32*film,.18,.93),mask);
        sheen=mix(sheen,.22+.24*water,mask);
    }
    vec2 d=site.xz-vehicle.xy;
    vec2 car=abs(vec2(dot(d,vehicle.zw),dot(d,vec2(vehicle.w,-vehicle.z))));
    float shade=1.-smoothstep(.0,.91,length(max(car-vec2(.63,1.71),vec2(0.))));
    ALBEDO=base*(1.-.69*shade);
    SPECULAR=sheen;
    ROUGHNESS=roughness;
    NORMAL=normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(detail.x,0.,detail.y)*(1.-smoothstep(57.,152.,length(VERTEX))));
}
