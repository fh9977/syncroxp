shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D pattern : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int finish_type=13;
varying vec3 site;
varying vec3 axis;
void vertex(){
    site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    axis=abs(NORMAL);
}
vec2 fold_uv(vec2 p){return .002+.996*abs(fract(p*.5)*2.-1.);}
void fragment(){
    vec3 tint=pow(max(COLOR.rgb,vec3(0.)),vec3(2.2));
    bool wood=finish_type==15;
    bool painted=finish_type==14;
    vec2 q;
    if(axis.y>.73){q=site.xz;}
    else if(axis.z>axis.x){q=vec2(site.x,-site.y);}
    else {q=vec2(site.z,-site.y);}
    vec2 pattern_uv=q*(wood ? vec2(.72,.38) : vec2(.414,.414));
    vec3 texel=texture(pattern,fold_uv(pattern_uv)).rgb;
    vec2 facets=texture(relief,q*.79).rg-.5;
    float light=smoothstep(.37,.68,tint.b);
    float grain=clamp((texel.r+texel.g)*1.62-.56,-.6,.77);
    vec3 base=tint*(1.+grain*(painted ? .22 : .76)*(1.-light*.69));
    if(wood){
        vec3 grooves=texture(bark,q*vec2(.91,.79)).rgb;
        float vertical=1.-smoothstep(.17,.66,axis.y);
        float green=smoothstep(-.008,.017,tint.g-tint.r);
        base=mix(base,texel*(.38+.54*green),(.23+.37*green)*(1.-light));
        vec3 woody=tint*clamp(.21+grooves*6.1,vec3(.27),vec3(2.75));
        base=mix(base,woody,vertical*(1.-light)*(1.-green)*.90);
    }
    ALBEDO=base;
    ROUGHNESS=painted ? .58 : .925;
    SPECULAR=painted ? .26 : .105;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(facets.x,facets.y,.36*facets.x)*(painted ? .054 : .41));
}
