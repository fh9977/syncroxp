shader_type spatial;
render_mode diffuse_burley;
varying vec3 p;
varying vec3 n;
float hash(vec2 q) {
	return fract(sin(dot(q,vec2(41.373,23.67)))*1638.317);
}
void vertex() { p = VERTEX; n=NORMAL; }
void fragment() {
	float r=length(p.xz);
	float az=atan(p.x,p.z);
	float a=(az/6.2831853+0.5)*24.;
	float u=fract(a);
	float k=hash(floor(p.xz*510.));
	float band=hash(floor(p.xz*36.));
	ALBEDO=vec3(.052,.070,.086)*(0.55+.38*k+.16*band+.17*sin(az*5.));
	METALLIC=.42;
	SPECULAR=.24;
	ROUGHNESS=.53+.21*k;
	if(n.y>.5){
		ALBEDO*=.42;
		METALLIC=.26;
		SPECULAR=.075;
		ROUGHNESS=.61+.22*k;
		ALBEDO+=vec3(.022)*step(.985,fract(r*36.));
		float ring=step(abs(r-2.96),.013)+step(abs(r-3.10),.014);
		ALBEDO+=vec3(.16,.20,.24)*ring;
		if(r>2.99 && r<3.06){
			if(fract(a*2.)<.025)ALBEDO=vec3(.009);
			if(u>.23 && u<.77 && mod(floor(a),3.)==1.){
				EMISSION=vec3(.08,1.,.84)*1.8;
			}
		}
		if(r>2.90 && u<.009) ALBEDO=vec3(.002);
		if(r<2.84)ALBEDO*=.70+.25*step(.04,fract(p.x*9.))+.05*step(.04,fract(p.z*9.));
		if(r>3.115) ALBEDO+=vec3(.13);
	} else {
		float y=p.y/.23+.5;
		float lane=mod(floor(a),3.);
		ALBEDO*=.78;
		if(y>.94 || y<.055) ALBEDO=vec3(.16,.19,.21);
		if(u<.016 || u>.99) ALBEDO=vec3(.004);
		if(lane==1. && u>.11 && u<.89 && abs(y-.50)<.27) {
			ALBEDO=vec3(.003);
			if(abs(y-.5)<.105 && u>.15 && u<.85) EMISSION=vec3(.06,1.,.88)*2.3;
		}
		if(lane!=1. && y>.16 && y<.84 && u>.09 && u<.91){
			if(fract(4.*u-.64*y)>.48)ALBEDO=vec3(.47,.22,.028)*(.46+.66*k);
		}
		if(length(vec2((u-.045)*3.,y-.5))<.067)ALBEDO=vec3(.26);
	}
}
