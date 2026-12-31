shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D spray : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D streak : source_color, filter_linear_mipmap, repeat_enable;
void fragment(){
    vec2 stream=vec2(UV.x,UV.y-4400.);
    vec2 q=stream+vec2(.58*COLOR.b,TIME*2.74);
    vec2 a=texture(spray,q*vec2(.33,.19)).rg-.5;
    vec2 b=texture(spray,vec2(.23*stream.y+.72*TIME,.44*stream.x)+a*.09).rg-.5;
    float riffle=texture(streak,vec2(.44*q.x,.15*q.y)+b*.13).g;
    // Break the long hydraulic jumps into irregular tongues around outcrops.
    float split=texture(streak,stream*vec2(.174,.056)+vec2(COLOR.b*.31,.23)).r;
    float tongue=sin(stream.x*1.94+stream.y*.31+COLOR.b*5.1+1.7*a.x);
    float aerated=COLOR.r*(.52+.52*smoothstep(.11,.35,split))+.26*COLOR.g
        +.53*(a.x+b.y)+.82*riffle+.115*tongue;
    float foam=smoothstep(.49,.91,aerated);
    vec3 water=mix(vec3(.014,.078,.082),vec3(.071,.26,.24),COLOR.b);
    ALBEDO=mix(water,vec3(.72,.857,.844),foam);
    EMISSION=vec3(.088,.135,.149)*foam;
    ROUGHNESS=.26+.45*foam;
    SPECULAR=.46-.23*foam;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(a.x+b.x,0.,a.y+b.y)*.63);
}
