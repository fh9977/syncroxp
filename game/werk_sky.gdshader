shader_type sky;
// North German morning. Cache the cloud noise on the radiance cubemap.
render_mode use_half_res_pass;
float hash(vec2 p) {
	vec3 a=fract(p.xyx*vec3(.1031,.103,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p), u=fract(p);
	u=u*u*(3.-2.*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),u.x),u.y);
}
void sky(){
	if(AT_HALF_RES_PASS || AT_CUBEMAP_PASS){
		vec3 d=normalize(EYEDIR);
		float sun=max(dot(d,normalize(vec3(-.57,.86,.43))),0.);
		vec3 base=mix(vec3(.83,.89,.91),vec3(.086,.30,.60),smoothstep(-.05,.61,d.y));
		vec2 p=d.xz*vec2(1.8,2.8)/(max(d.y,0.)+.022);
		float cloud=.54*noise2(p)+.26*noise2(p*2.14)+.135*noise2(p*4.61)+.065*noise2(p*9.6);
		float dim=smoothstep(.41,.73,cloud);
		base=mix(base,mix(vec3(.78,.84,.94),vec3(1.56,1.54,1.43),1.-dim),smoothstep(.43,.65,cloud)*smoothstep(0.,.12,d.y));
		COLOR=base+vec3(1.,.84,.60)*(.38*pow(sun,8.)+3.*pow(sun,180.));
	}else{
		COLOR=HALF_RES_COLOR.rgb;
	}
}
