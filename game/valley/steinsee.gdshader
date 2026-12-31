shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D ice : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skyline : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 site;
void vertex(){site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    vec2 eddy=texture(waves,UV*vec2(.21,.39)+vec2(.012,.021)*TIME).rg-.5;
    vec2 swell=texture(waves,UV.yx*vec2(.071,.047)-vec2(.006,.003)*TIME).rg-.5;
    vec3 view_dir=normalize(CAMERA_POSITION_WORLD-site);
    vec3 ray=reflect(-view_dir,normalize(vec3((eddy.x+swell.x)*.132,1.,(eddy.y+swell.y)*.145)));
    vec2 lookup=vec2(.5+.159155*atan(ray.x,ray.z),.5-.31831*asin(clamp(ray.y,-1.,1.)));
    vec3 horizon=texture(skyline,lookup).rgb;
    vec3 shelf=mix(vec3(.148,.445,.406),vec3(.021,.157,.215),COLOR.r);
    float silt=clamp(COLOR.b*.65+.12*swell.y,0.,1.);
    vec3 water=mix(shelf,vec3(.129,.382,.387),silt);
    float glint=.19+.47*pow(1.-abs(ray.y),3.);
    vec3 flecks=texture(ice,UV*.041).rgb;
    float coast=COLOR.g*smoothstep(.39,.92,eddy.x+.31*swell.y+.42*flecks.r);
    vec3 col=mix(water,horizon*vec3(.68,.9,1.01),glint);
    col=mix(col,flecks,max(COLOR.a,coast*.75));
    ALBEDO=col*(.96+.19*eddy.y);
    EMISSION=col*.13;
    ROUGHNESS=.29+.47*COLOR.a;
    SPECULAR=.31;
    NORMAL=normalize(mat3(VIEW_MATRIX)*vec3(eddy.x*.1,1.,eddy.y*.115));
}
