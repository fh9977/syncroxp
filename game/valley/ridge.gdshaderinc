// Sky and distant surfaces must use exactly the same world-space ray.
uniform sampler2D plate : source_color, repeat_disable, filter_linear_mipmap;
vec3 alpine_sky(vec3 ray){
    float lat = asin(clamp(ray.y,-1.,1.));
    float lon = atan(ray.x,-ray.z);
    float a = fract((lon - .18) / PI + .174);
    float u = 1. - abs(a*2.-1.);
    float v = .550 - 1.94*lat;
    vec3 rim = textureLod(plate, vec2(u,clamp(v,.004,.992)),0.).rgb;
    vec3 air = mix(vec3(.19,.39,.67),vec3(.035,.148,.362),smoothstep(.32,1.24,lat));
    vec3 haze = vec3(.52,.627,.735);
    vec3 ridge = mix(rim*vec3(1.045,1.,.946), haze, .115+.16*(1.-smoothstep(-.08,.17,lat)));
    vec3 back = mix(air,ridge,smoothstep(-.08,.025,v));
    back = mix(back,vec3(.105,.165,.22),smoothstep(.92,1.11,v));
    float sun = max(dot(ray, normalize(vec3(.66,.83,-.48))),0.);
    return back + vec3(1.,.82,.63)*(.23*pow(sun,6.)+.53*pow(sun,64.)+2.*pow(sun,512.));
}
