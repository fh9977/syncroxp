shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D ice : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D granite : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
vec2 fold(vec2 p){return .002+.996*abs(fract(p*.5)*2.-1.);}
void fragment(){
    vec3 crystal=texture(ice,fold(UV*vec2(.071,.102))).rgb;
    vec3 strata=texture(ice,fold(vec2(UV.y*.029,UV.x*.047+UV.y*.009))).rgb;
    vec3 gravel=texture(granite,fold(UV*.16)).rgb;
    vec2 grain=texture(relief,UV*.07).rg-.5;
    float crack=smoothstep(.08,.93,COLOR.r+.16*(.42-strata.g));
    float dust=smoothstep(.09,.87,COLOR.b+.43*(gravel.r-.23));
    float sheet=smoothstep(.19,.96,COLOR.a+.46*(strata.r-.42));
    vec3 blue=mix(crystal,strata,.28)*mix(vec3(.85,.97,1.05),vec3(.29,.677,.851),COLOR.g);
    vec3 snow=vec3(.85,.91,.98)*(.67+.32*crystal.g+.17*strata.r);
    vec3 skin=mix(blue,snow,sheet);
    skin=mix(skin,vec3(.024,.131,.187)+.13*blue,crack*.96);
    skin=mix(skin,gravel*vec3(.96,.945,.875),dust*.87);
    ALBEDO=skin;
    EMISSION=skin*vec3(.041,.095,.136)*(1.-dust);
    ROUGHNESS=.51+.36*sheet+.07*dust;
    SPECULAR=.24-.1*sheet;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(grain.x,.35*grain.y,grain.y)*.53);
}
