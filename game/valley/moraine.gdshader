shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D slab : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D granite : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D scree : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 site;
varying vec3 slope;
void vertex(){
    site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    slope=abs(NORMAL);
}
vec2 fold(vec2 p){return .002+.996*abs(fract(p*.5)*2.-1.);}
void fragment(){
    vec3 a=slope*slope;
    a=a*a;
    a/=max(.001,a.x+a.y+a.z);
    vec3 p=site*.134;
    vec3 slices=texture(slab,fold(vec2(p.z,-p.y))).rgb*a.x+
                texture(slab,fold(p.xz)).rgb*a.y+
                texture(slab,fold(vec2(p.x,-p.y))).rgb*a.z;
    vec2 u=UV*vec2(.063,.104);
    vec3 facets=texture(granite,fold(u)).rgb;
    vec3 chips=texture(scree,fold(UV*.266)).rgb;
    vec3 herbs=texture(turf,fold(site.xz*.23)).rgb;
    vec2 grit=texture(relief,UV*.245).rg-.5;
    float chips_mix=smoothstep(.46,.92,COLOR.g)*.49;
    vec3 bare=mix(mix(slices,facets,.38),chips,chips_mix);
    bare*=mix(vec3(.57,.58,.625),vec3(1.06,1.,.94),COLOR.r);
    // Coarser, oblique fracture planes span the high walls above the lake.
    vec2 face=vec2(site.x*.71+site.z*.62,-site.y+site.x*.21-site.z*.28);
    vec3 strata=texture(slab,fold(face*vec2(.013,.025)+facets.rb*.054)).rgb;
    float wall=1.-smoothstep(.31,.83,slope.y);
    float band=clamp((strata.g-.235)*1.95+grit.r*.3,-.43,.46);
    bare*=1.+band*wall;
    float shelves=(facets.g-.23)*.85+(slices.r-.19)*.48+.115*grit.g;
    float herb=smoothstep(.23,.83,COLOR.b+.64*shelves);
    bare=mix(bare,herbs*vec3(.92,.87,1.59),.84*herb);
    float cover=smoothstep(.346,.61,COLOR.a+.68*shelves+.136*wall*band-.09*herb);
    vec3 snow=mix(vec3(.398,.514,.656),vec3(.79,.843,.925),COLOR.g);
    snow*=.78+.24*COLOR.r+.2*shelves;
    ALBEDO=mix(bare,snow,cover)*(.65+.39*COLOR.r);
    ROUGHNESS=.925;
    SPECULAR=.108;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(grit.r,.37*grit.r,grit.g)*(.42+.33*wall)*(1.-.67*cover));
}
