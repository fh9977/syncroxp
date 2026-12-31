shader_type spatial;
render_mode depth_draw_never, cull_disabled;
uniform sampler2D canopy : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D eddies : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool puddle=false;
uniform vec3 centre=vec3(0.);
uniform vec4 vehicle=vec4(0.,0.,1.,0.);
uniform float wake=0.;
varying vec3 site;
void vertex(){
    site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec3 eye=normalize(CAMERA_POSITION_WORLD-site);
    float depth=max(0.,COLOR.r);
    vec2 d=site.xz-vehicle.xy;
    vec2 car=vec2(dot(d,vehicle.zw),dot(d,vec2(-vehicle.w,vehicle.z)));
    vec2 lip=max(abs(car)-vec2(.27,1.47),vec2(0.));
    float radius=length(lip);
    float shadow=smoothstep(.35,1.47,radius);
    float wash=wake*(1.-smoothstep(.74,3.88,radius))*smoothstep(.005,.074,depth);
    vec2 a=texture(eddies,site.xz*.24).rg-.5;
    vec2 b=texture(eddies,site.zx*.38-vec2(.013,.009)*TIME).rg-.5;
    float silt=smoothstep(-.18,.29,a.x+b.y);
    float phase=15.*radius+3.8*a.x-5.4*TIME;
    vec2 wave=normalize(d+vec2(.0001))*(.036*sin(phase))+.29*b;
    vec2 distort=.005*a+.0016*b+wave*wash;
    vec3 n=normalize(vec3(distort.x,1.,distort.y));
    vec3 r=reflect(-eye,n);
    // Reproject the reflected direction onto the banks enclosing the probe.
    if(!puddle){
        vec3 bounds=vec3(8.2,17.,17.);
        vec3 start=clamp(site-centre,-bounds+.02,bounds-.02);
        vec3 exits=(bounds-sign(r)*start)/max(abs(r),vec3(.0001));
        vec3 local_ray=normalize(start+r*min(exits.x,min(exits.y,exits.z)));
        r=normalize(mix(local_ray,r,smoothstep(.27,.82,r.y)));
    }
    vec2 uv=vec2(.5+atan(r.x,-r.z)/(2.*PI),.5-asin(clamp(r.y,-1.,1.))/PI);
    vec3 trees=texture(canopy,uv).rgb;
    float glint=pow(1.-clamp(dot(n,eye),0.,1.),3.);
    float edge=smoothstep(.002,puddle ? .038 : .093,depth);
    float deep=smoothstep(.04,.74,depth);
    float bow=smoothstep(.47,.68,radius)*(1.-smoothstep(.71,1.48,radius));
    float froth=wash*bow*silt*(.34+.6*smoothstep(.25,.98,sin(phase)));
    vec3 bottom=mix(vec3(.069,.037,.014),vec3(.012,.011,.007),deep)*(.79+.36*silt);
    ALBEDO=mix(bottom,vec3(.48,.44,.335),froth)*(.44+.56*shadow);
    EMISSION=trees*(.285+.91*glint)*shadow*(1.-.72*froth)*(puddle ? .69 : 1.);
    ROUGHNESS=.115+.13*wash+.29*froth;
    SPECULAR=.065;
    NORMAL=normalize(mat3(VIEW_MATRIX)*n);
    ALPHA=clamp(edge*(.42+.45*deep+.52*glint+.51*froth),.0,.96);
}
