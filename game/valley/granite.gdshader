shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D slab : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shale : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fines : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 vehicle=vec4(0.,0.,1.,0.);
varying vec3 site;
void vertex(){site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
vec2 fold(vec2 p){return .002+.996*abs(fract(.5*p)*2.-1.);}
void fragment(){
    vec2 q=vec2(UV.x,UV.y-4680.);
    vec2 v=vec2(.869*q.x-.495*q.y,.495*q.x+.869*q.y);
    // Overlap two differently oriented cuts of stone at the mirrored
    // boundaries. A vein never turns back on itself at a tile edge.
    vec2 layer=v*.31;
    vec2 border=abs(fract(layer)-.5);
    float crossing=smoothstep(.28,.49,max(border.x,border.y));
    vec2 alternate=vec2(.967*q.x+.255*q.y,.967*q.y-.255*q.x)*.237+vec2(.23,.74);
    vec3 face=mix(texture(slab,fold(layer)).rgb,texture(slab,fold(alternate)).rgb,crossing*.87);
    vec3 seams=texture(slab,fold(q*vec2(.079,.143)+.78)).rgb;
    vec3 chips=texture(shale,fold(vec2(q.y,-q.x)*.472)).rgb;
    vec3 grit=texture(fines,fold(v*.18)).rgb;
    vec3 grass=texture(turf,fold(v*.44)).rgb;
    vec2 grain=texture(relief,q*.66).rg-.5;
    float fleck=seams.r+.53*grain.r+.3*grain.g;
    float bed=clamp(.18+COLOR.r*.8+.34*fleck-.16*COLOR.g+.13*sin(.23*q.y),0.,1.);
    vec3 dust=mix(chips*vec3(.88,.83,.78),grit*vec3(1.8,1.83,1.7),.49);
    vec3 rock=mix(face,seams,.26)*vec3(.91,.95,1.01);
    vec3 base=mix(dust,rock,bed);
    float track=COLOR.g*(1.-COLOR.b);
    base*=1.-track*(.25-.14*bed);
    float shade=1.-smoothstep(4710.,4810.,UV.y);
    float verge=smoothstep(2.03,3.47,abs(q.x)+fleck+.32*sin(q.y*1.7));
    base=mix(base,grass*vec3(1.08,.91,1.86),shade*verge*.78);
    base=mix(base,mix(chips,face,.48)*vec3(.54,.47,.43),COLOR.b);
    // Fine aggregate fills the interstices between individual stones.
    float cover=smoothstep(12.,122.,q.y)*(1.-smoothstep(147.,152.,q.y));
    base=mix(base,chips*vec3(.79,.79,.81),cover*(1.-smoothstep(3.,3.67,abs(q.x))));
    float frost=smoothstep(.36,.74,COLOR.a+.65*(fleck-.20)-.23*track);
    float summit=smoothstep(224.,238.,q.y);
    vec3 snow=vec3(.67,.779,.9)*(.78+.63*seams.r+.35*face.b);
    snow*=1.-.34*track-.055*sin(q.x*12.)*track;
    base=mix(base,snow,max(frost,summit*(1.-.3*track)));
    vec2 d=site.xz-vehicle.xy;
    vec2 car=abs(vec2(dot(d,vehicle.zw),dot(d,vec2(vehicle.w,-vehicle.z))));
    float shadow=1.-smoothstep(.0,.95,length(max(car-vec2(.66,1.77),vec2(0.))));
    ALBEDO=base*(1.-.73*shadow);
    ROUGHNESS=.9-.105*bed+.054*frost;
    SPECULAR=.12+.04*bed;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(grain.x,0.,grain.y)*(.53-.29*frost)*(1.-smoothstep(35.,182.,length(VERTEX))));
}
