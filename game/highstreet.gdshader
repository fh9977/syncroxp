shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D salt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tar : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moraine : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 vehicle = vec4(0,0,1,0);
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
float hash(vec2 p){
	vec3 a=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p){
	vec2 h=floor(p), t=fract(p);
	t=t*t*(3.-2.*t);
	return mix(mix(hash(h),hash(h+vec2(1.,0.)),t.x),mix(hash(h+vec2(0.,1.)),hash(h+1.),t.x),t.y);
}
vec2 fold_uv(vec2 p){
    return .002+.996*abs(fract(p*.5)*2.-1.);
}
void fragment(){
	vec2 p = UV;
	float x=abs(p.x), s=p.y;
	float band=COLOR.r;
	float dist = length(VERTEX);
	float near=1.-smoothstep(134.,326.,dist);
	vec3 grit=texture(tar,p*.244).rgb;
	vec3 rock=texture(moraine,p.yx*.31).rgb;
	float mottling=noise(.85*p);
	float blot=noise(.217*p);
	float detail=clamp((grit.r-.14)*2.4+rock.r*.79, -.35,.48);
	vec3 col=vec3(.12);
	float shine=.86;
	float spec=.24;
	if(band<.1) {
		// Runoff collects in the outer channel.
		float lip=smoothstep(3.09,4.24,x+mottling*.32);
		float splash=texture(tar,vec2(p.x*1.8,s*.067)).g;
		float wet=smoothstep(.42,.83,lip*.8+.36*blot+.24*mottling+splash*.33);
		float wheel = abs(abs(x-2.02-.056*sin(.65*s))-.78);
		float tracks=(1.-smoothstep(.075,.48,wheel))*(.65+.35*mottling);
		float shift=.032*sin(s*.49)*max(1.-x*.24,0.);
		vec3 saltmap=texture(salt,vec2(.50+p.x/8.43+shift,s*.096)).rgb;
		col=(.97*saltmap + .097*grit)*vec3(.816,.91,1.04)*(.85+.34*blot+.105*mottling+.48*splash+.43*near*detail);
		col+=vec3(.054,.057,.062)*pow(lip,3.)*mottling;
		col*=1.-.17*tracks-.29*wet;
		col+=vec3(.022,.019,.016)*smoothstep(.055,.32,splash)*near;
		vec2 w=vec2(p.x+.007*sin(s*5.)+.006*mottling,s);
		float along=fwidth(s);
		float track=fwidth(w.x);
		float white=(1.-smoothstep(.048,.055+track,x))*(1.-smoothstep(1.18,1.21+along,abs(mod(s+4.35,6.)-3.)));
		// Worn paint fades in beyond the last village kerb.
		float valley=smoothstep(390.,425.,s);
		float taper=.8*smoothstep(2960.,3030.,s);
		float edge=1.-smoothstep(.041,.059+track,abs(x-3.66+taper+.006*mottling));
		if(s>1750. && s<2840.){
			float apex=abs(mod(s-1825.+95.,190.)-95.);
			if(s>2110. && s<2290.) apex=abs(s-2195.);
			float solid=1.-smoothstep(34.,37.,apex);
			white=max(white,solid*(1.-smoothstep(.05,.061+track,x)));
			col*=1.-.13*solid*tracks*(.55+.45*blot);
		}
		white=max(white,edge*valley*(.83+.16*blot))*(1.-smoothstep(2983.,3000.,s));
		float beam=1.-smoothstep(.15,.19+along,min(abs(s-1000.),abs(s-2400.)));
		col=mix(col,vec3(.66,.63,.56),beam*.79);
		col=mix(col,vec3(.206,.177,.126),smoothstep(3.79,4.21,x+taper+.07*mottling)*valley*.61);
		// Cold joints, service patches and edge gutter.
		float seam=abs(x-.87+.09*sin(.08*s)+.024*mottling);
		col*=1.-near*.35*(1.-smoothstep(.003,.021,seam))*smoothstep(.36,.56,blot);
		col=mix(col,vec3(.46,.448,.396),white*clamp(.78+detail*.67,0.,.95));
		if(x>4.01 && s<390.) {
			float joint=step(.977,fract(s/.43));
			col=mix(vec3(.24,.226,.211)*(.7+detail+.2*mottling),vec3(.046),joint);
			if(abs(mod(s+4.,16.)-8.)<.33){
				col=vec3(.06)*(.27+.73*step(.45,fract(s*22.)));
			}
		}
		col*=1.-.67*smoothstep(3.84,4.2,x+taper);
		shine=mix(.79-.12*splash,.255+.29*detail,wet);
		spec=mix(.147,.44,wet);
		vec2 q=world.xz-vehicle.xy;
		vec2 car=abs(vec2(dot(q,vehicle.zw),dot(q,vec2(vehicle.w,-vehicle.z))));
		float ao=length(max(car-vec2(.63,1.74),vec2(0.)));
		float occlusion=1.-smoothstep(.0,.99,ao);
		float contact=length((car-vec2(.81,1.235))*vec2(1.2,.88));
		col*= (1.-occlusion*.67)*(0.25+.75*smoothstep(.04,.42,contact));
		spec*=1.-occlusion*.9;
	} else if(band<.30) {
		vec2 grid=vec2(s/.88,(x-4.43)/.482);
		grid.x+=mod(floor(grid.y),2.)*.5;
		vec2 lines=abs(fract(grid)-.5);
		float mortar=smoothstep(.474,.501,max(lines.x,lines.y));
		col=(vec3(.22,.202,.185)+rock*.18)*(.805+.175*hash(floor(grid))+.47*detail+.058*blot);
		col*=1.-near*mortar*.36;
		col*=1.-smoothstep(6.38,7.61,x)*.47;
		float foot=1.-smoothstep(4.48,5.14,x)+smoothstep(6.51,7.75,x);
		col*=1.-.23*foot*smoothstep(.22,.77,mottling+.19*blot);
		shine=.74;
	} else if(band<.48) {
		vec3 face=texture(moraine,vec2(s,world.y)*1.05).rgb;
		float cuts=step(.978,fract(s*.91));
		col=(face*.45+vec3(.13,.115,.10))*(.84-.54*cuts+.15*blot);
	} else {
		if(band>.69 && band<.79) {
			col=(rock*.53+vec3(.103,.095,.077))*(.87+.32*blot);
		} else {
			float shade=clamp(.26*COLOR.g+.46*blot+.26*mottling+.35*rock.r,.0,1.);
			col=mix(vec3(.192,.218,.056),vec3(.061,.103,.021),shade)*(.89+.38*detail+.27*blot);
			vec2 site=world.xz+vec2(.317,.194)*world.y;
            vec3 blades=texture(turf,fold_uv(site*.402)).rgb;
            vec3 herbs=texture(turf,fold_uv(site.yx*.121)).rgb;
            col=mix(col,mix(blades,herbs,.28)*vec3(.96,1.07,.88),.68);
            col*=.79+.36*blot+.13*mottling;
            col*=1.-.38*(1.-smoothstep(7.65,9.25,x));
		}
		shine=.86;
	}
	ROUGHNESS=shine;
	SPECULAR=spec;
	ALBEDO=col;
}
