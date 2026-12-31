shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D limestone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clay : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 vehicle = vec4(0.,0.,1.,0.);
varying vec3 site;
void vertex(){
    site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
vec2 fold_uv(vec2 p){
    return .002+.996*abs(fract(p*.5)*2.-1.);
}
void fragment(){
    // The wet road darkens by absorption. Only the separate pool meshes reflect.
    vec2 q=vec2(UV.x,UV.y-3900.);
    float x=abs(q.x);
    vec2 v=vec2(.83*q.x+.55776*q.y,.83*q.y-.55776*q.x);
    vec3 clods=texture(clay,fold_uv(v*.331)).rgb;
    vec3 chips=texture(aggregate,fold_uv(q*.39+vec2(.24,.38))).rgb;
    vec3 grit=texture(aggregate,fold_uv(v*.144)).rgb;
    vec3 litter=texture(moss,fold_uv(q*.292)).rgb;
    vec2 dent=texture(mud_n,v*.52).rg-.5;
    float wheel=clamp(COLOR.g*(.95+.64*dent.y-.49*clods.r),0.,1.);
    float sink=smoothstep(.32,.93,COLOR.r+.12*wheel+.22*dent.y-.32*grit.r);
    float crown=1.-smoothstep(.19,.74,x+.19*dent.x);
    float gravel=clamp(.69-.38*sink+.21*crown+.42*(grit.r-.14),.26,.94);
    vec3 soil=mix(clods*vec3(1.18,1.09,1.03),chips,gravel);
    soil*=clamp(.8+1.54*grit.g,.75,1.35);
    float stone=smoothstep(.11,.36,chips.g);
    soil+=vec3(.035,.032,.026)*stone;
    // Keep visible relief between the ruts even where the substrate is soft.
    float lug=(q.y+.19*abs(x-.81)+.045*dent.x)*6.2;
    float prints=(1.-smoothstep(.10,.25,abs(fract(lug)-.5)))*(1.-smoothstep(.18,.65,fwidth(lug)));
    soil*=1.-.19*sink-.24*wheel-.17*prints*wheel-.22*COLOR.b;
    float verge=smoothstep(1.97,3.59,x+.31*dent.x+.92*(litter.r-.1));
    vec3 bank=mix(litter,clods,.135)*vec3(.86,.925,.74);
    float snow=smoothstep(.41,.57,COLOR.a+.17*dent.r+.39*(grit.r-.18));
    vec3 frost=mix(vec3(.36,.45,.55),vec3(.74,.822,.88),smoothstep(.39,.75,COLOR.a));
    soil=mix(soil,mix(bank,frost*(.81+.64*grit.g),snow),verge);
    vec3 cobble=texture(limestone,(site.xz+vec2(.317,.194)*site.y)*.38).rgb;
    vec3 join=vec3(.087,.069,.048)+cobble*vec3(.42,.38,.31);
    soil=mix(soil,join*(1.-.29*wheel),(1.-smoothstep(0.,14.,q.y))*(1.-verge));
    vec2 d=site.xz-vehicle.xy;
    vec2 car=abs(vec2(dot(d,vehicle.zw),dot(d,vec2(vehicle.w,-vehicle.z))));
    float shade=1.-smoothstep(.0,.91,length(max(car-vec2(.63,1.71),vec2(0.))));
    ALBEDO=soil*(1.-.69*shade);
    SPECULAR=0.;
    ROUGHNESS=clamp(.96-.09*sink+.12*dent.x,.82,1.);
    float range_fade=1.-smoothstep(84.,204.,length(VERTEX));
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(dent.x,0.,dent.y)*.82*range_fade);
}
