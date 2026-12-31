shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;

uniform sampler2D tar:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D stone:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D clay:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grain:hint_normal,filter_linear_mipmap,repeat_enable;
uniform vec3 gates;
uniform vec4 vehicle=vec4(0.,0.,1.,0.);
uniform vec4 cut=vec4(0.);
uniform vec2 depths=vec2(0.);

// Same world-space depressions as werk_road.gd. Front left, rear right.
float rut(vec2 p) {
	float longitudinal = abs(p.y - (p.x < 0. ? cut.x : cut.y));
	float lateral = abs(p.x) - cut.z;
	float weight = cut.w * (1.-smoothstep(.52,1.12,longitudinal))
		* smoothstep(-.59,-.32,lateral) * (1.-smoothstep(.41,1.04,lateral));
	return weight * (p.x < 0. ? depths.x : depths.y);
}

void vertex() {
	if(cut.w>0. && abs(UV2.x)<2.4 && UV2.y>cut.y-1.4 && UV2.y<cut.x+1.4) {
		VERTEX.y -= rut(UV2);
		vec2 e=vec2(.07,0.);
		float dx=(rut(UV2+e)-rut(UV2-e))/.14;
		float ds=(rut(UV2+e.yx)-rut(UV2-e.yx))/.14;
		NORMAL=normalize(NORMAL+vec3(dx,0.,-ds)*NORMAL.y);
	}
}

float line(float d,float wid){
	float aa=max(fwidth(d)*.52,.002);
	return 1.-smoothstep(wid-aa,wid+aa,abs(d));
}
float span(float s,float a,float b,float feather){
	return smoothstep(a-feather,a+feather,s)*(1.-smoothstep(b-feather,b+feather,s));
}
vec3 arrows(vec3 surface,float path,float gate,float size,vec3 ink){
	vec2 d=vec2(abs(path),gate)/size;
	float top=d.x*.78+d.y;
	float mark=max(line(top,.18),line(top+1.,.18))*span(d.y,-2.1,.25,.11);
	vec3 paint=mix(ink,vec3(.93,.90,.80),smoothstep(.81,.84,d.x));
	float edge=max(line(top,.25),line(top+1.,.25))*span(d.y,-2.2,.31,.10);
	surface*=1.-.82*edge*(1.-smoothstep(1.,1.12,d.x));
	return mix(surface,paint,.96*mark*(1.-smoothstep(.98,1.04,d.x)));
}

void fragment(){
	vec2 p=UV;
	float x=UV2.x;
	float s=UV2.y;
	float w=COLOR.r*8.;
	float ax=abs(x);
	float edge=ax-w;
	float r=.86;
	vec3 white=vec3(.88,.845,.73);
	vec3 yellow=vec3(1.,.53,.018);
	vec3 teal=vec3(.012,.69,.52);
	vec3 ns=vec3(.5,.5,1.);
	vec3 col;
	vec3 lawn=texture(soil,p*(130./700.)).rgb;
	float varg=texture(soil,p*(16./700.)).r;
	vec3 grass=lawn*vec3(.58,.84,.39)*(.63+varg*1.64);
	if(edge>1.8 && (s>68. || edge>6.3)){
		col=grass;
	} else {
		vec2 tx=p*(172./700.);
		vec3 gravel=texture(stone,tx).rgb;
		vec3 asphalt=texture(tar,tx).rgb;
		float streak=1.-smoothstep(.09,.44,abs(abs(mod(x+1.8,3.6)-1.8)-.83));
		col=asphalt*.68*(.96+.34*varg-.185*streak);
		float wear=clamp(.64+1.1*asphalt.r,.72,.96);
		float apron=(1.-step(68.,s))*smoothstep(.05,.7,edge);
		float wing=step(ax,12.);
		float service=apron*wing;
		float gutter=1.-smoothstep(0.,.34,abs(edge-.18));
		// Approach kerbs and three sets of braking bars leading into the sand.
		float lanes=line(ax-1.8,.061)*span(mod(s,6.),.36,2.8,.08);
		float side=line(edge+.42,.092);
		col=mix(col,white,max(lanes*span(s,5.,695.,.5),side)*wear);
		float approach=span(s,215.,299.,3.);
		float rumble=line(edge+.15,.149)*approach;
		col=mix(col,mix(vec3(.65,.027,.018),white,step(1.25,mod(s,2.5))),rumble*.94);
		if(s>269. && s<295.){
			float bars=mod(s-271.,8.)-2.;
			float count=step(abs(bars),1.62);
			float stripes=line(mod(bars+.35,.7)-.35,.109);
			col=mix(col,yellow,wear*count*stripes*span(ax,1.48,5.12,.03));
		}
		if(s>298. && s<607.){
			// The same packed scalar field drives the contact solver and
			// texture blend. On the dry bank it represents loose sand.
			vec3 dirt=texture(clay,tx).rgb;
			vec3 normal=texture(grain,tx).rgb;
			float track=1.-smoothstep(.10,.45,abs(ax-.8));
			float strip=span(s,381.,436.,.36);
			vec3 base=gravel*vec3(.67,.61,.53)*(.81+.94*varg-.15*track);
			float feather=(dirt.r-.15)*.35;
			float sand=span(s,310.,344.,1.5)*smoothstep(.04,.88,COLOR.g+feather);
			float corrugation=sin(18.*s+3.5*x+1.9*sin(3.4*x+1.7*s)+2.*varg);
			float loose=.71+.31*varg+.23*gravel.r+.18*dirt.r;
			vec3 fan=vec3(.79,.52,.24)*(loose+.039*corrugation-.22*track);
			base=mix(base,fan,sand);
			// A watered clay ramp, then alternating sunken wheel tracks.
			// Firmer shoulders are visibly drier and retain tread marks.
			float wet=span(s,345.,437.,1.)*clamp(COLOR.g*1.25+feather,0.,1.);
			float glaze=smoothstep(.55,1.,wet)*(.22+.64*track);
			float rib=smoothstep(.38,.61,fract(s*3.1+.8*abs(ax-.79)));
			vec3 dry=mix(dirt*vec3(.83,.57,.33),base,.3);
			base=mix(base,dry,strip);
			vec3 clay_col=mix(dirt*vec3(.61,.36,.22),vec3(.047,.023,.012)+.09*dirt,glaze);
			base=mix(base,clay_col,wet);
			base*=1.-.18*track*rib*max(strip,wet);
			float chevrons=step(.56,mod(s+.85*ax,1.12));
			vec3 hatch=mix(vec3(.018),yellow,chevrons);
			base=mix(base,hatch,strip*line(edge+.18,.16)*.93);
			base=mix(base,white,strip*line(edge+.38,.04)*.79);
			// Loose stones and shiny clay runnels. The low-grip side of the
			// slope alternates between the tyres just as it does in the solver.
			if(s>438. && s<481.){
				float bank=span(s,444.,476.,3.0);
				float slip=1.-smoothstep(.53,.81,COLOR.b+feather);
				float wash=bank*clamp(.21+.52*slip+.31*track-.14*gravel.r,0.,1.);
				vec3 chalk=gravel*vec3(.71,.57,.41)*(.93+varg);
				vec3 slurry=mix(dirt*vec3(.77,.53,.37),vec3(.060,.042,.027)+dirt*.10,wash);
				base=mix(base,mix(chalk,slurry,.30+.69*wash),bank);
				base*=1.-.24*bank*track*rib;
				glaze=max(glaze,wash);
			}
			// Wind-rippled sand beyond the crest. Two worn tyre tracks lead
			// through the left and right cones, then back to the centreline.
			float second=gates.x+gates.y;
			float centre=gates.z*(2.*smoothstep(gates.x,second,s)
				-smoothstep(484.,gates.x,s)-smoothstep(second,second+34.,s));
			if(s>480.){
				float later=smoothstep(481.,488.,s+feather);
				float trench=1.-smoothstep(.08,.40,abs(abs(x-centre)-.80));
				vec3 dune=vec3(.83,.57,.28)*(loose+.032*corrugation-.16*trench);
				dune*=1.-.045*trench*smoothstep(.43,.61,fract(s*3.1+abs(x-centre)));
				base=mix(base,dune,later);
				sand=max(sand,later);
			}
			float patch=span(s+.30*gravel.r+.16*varg,300.,605.,.25);
			col=mix(col,base,patch);
			r=mix(.86,mix(.91,.17,glaze),patch);
			ns=mix(ns,normal,patch*mix(.68,.12,max(sand,glaze)));
			if(s>=448. && s<473.) {
				float posts = line(ax-3.1,.12) * step(.45,fract((s-448.)/2.));
				col = mix(col,yellow,posts*.88);
			}
			if(s>gates.x-4. && s<second+1.){
				float gate=s-(s<gates.x+.5*gates.y?gates.x:second);
				col=arrows(col,x-centre,gate,1.05,teal);
			}
		}
		if(s<68. || s>694.){
			float t=s>694.?s-700.:s;
			// Repeatable parking target with wide corner brackets.
			float border=max(ax-2.05,abs(t)-3.55);
			float ends=step(1.32,ax)*step(2.82,abs(t));
			float bay=step(6.,t)*line(mod(t-5.,5.)-2.5,.07)*step(4.4,ax);
			col=mix(col,col*vec3(1.15,.93,.62),1.-step(.0,border));
			col=mix(col,yellow,max(line(border,.092+.119*ends),bay)*.98);
			float checks=mod(floor(t*2.)+floor(x*2.),2.);
			col=mix(col,mix(vec3(.018),white,checks),line(t-13.,.75)*step(ax,5.25)*wear);
		}
		if(s>681. && s<695.)col=arrows(col,x,mod(s-687.+3.,6.)-3.,1.1,yellow);
		float a=mod(s-28.,50.)-2.;
		float arrow=max(line(ax,.145)*span(a,-1.95,.57,.05),line(.5*abs(a-1.75)-ax,.17)*span(a,-.18,1.78,.05));
		col=mix(col,white,arrow*.8*span(s,19.,204.,1.));
		float outside=smoothstep(-.012,.012,edge)*(1.-service);
		float green=smoothstep(.55,1.67,edge+.54*(gravel.r-.2));
		col=mix(col,mix(gravel*.48,grass,green),outside);
		col*=1.-.27*gutter*(1.-service);
	}
	vec2 rel=p+MODEL_MATRIX[3].xz-vehicle.xy;
	vec2 local=vec2(dot(rel,vehicle.zw),dot(rel,vec2(-vehicle.w,vehicle.z)));
	float occ=mix(.24,1.,smoothstep(.23,1.,length(local/vec2(1.64,3.05))));
	ALBEDO=col*occ;
	NORMAL_MAP=ns;
	ROUGHNESS=r;
	SPECULAR=.33;
}
