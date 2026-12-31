shader_type spatial;
render_mode depth_draw_never,cull_disabled;
uniform sampler2D currents:hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D alpine:source_color,filter_linear_mipmap,repeat_enable;
uniform bool muddy=false;
uniform bool crossing=false;
uniform vec4 vehicle=vec4(0.,0.,1.,0.);
uniform float wake=0.;
varying vec3 ws;
void vertex(){
 ws=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 float t=TIME*.135;
 vec3 eye=normalize(CAMERA_POSITION_WORLD-ws);
 vec2 a=texture(currents,UV*vec2(.24,.40)-vec2(t,.017*TIME)).rg-.5;
 vec2 b=texture(currents,UV.yx*vec2(.31,.36)+vec2(.04*t,-.48*t)).rg-.5;
 vec3 n=normalize(vec3((a+b).x*.32,1.,(a-b).y*.32));
 vec3 r=reflect(-eye,n);
 vec2 uv=vec2(.62+atan(r.x,-r.z)/(2.*PI),.48-asin(r.y)/PI);
 float fresnel=pow(1.-clamp(dot(n,eye),0.,1.),3.);
 vec3 sky=texture(alpine,uv).rgb;
 EMISSION=sky*(.12+.43*fresnel);
 ALBEDO=vec3(.021,.053,.051);
 ROUGHNESS=.14;
 SPECULAR=.62;
 NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
 ALPHA=.51+.40*fresnel;
 if(crossing){
  // The crossing mesh carries water depth in metres. Keep gravel visible
  // in the shallows, with a darker silty channel across the ford.
  float depth=COLOR.r;
  float deep=smoothstep(.05,.8,depth);
  float silt=smoothstep(-.2,.32,a.y-b.x);
  vec2 delta=ws.xz-vehicle.xy;
  vec2 body=vec2(dot(delta,vehicle.zw),dot(delta,vec2(-vehicle.w,vehicle.z)));
  float distance_to_van=length(max(abs(body)-vec2(.16,1.36),vec2(0.)));
  float rings=distance_to_van+.86*(a.x+b.y)+.14*sin(ws.z*4.1+a.y*2.);
  float bow=(1.-smoothstep(.65,2.45,rings))*smoothstep(.51,.8,rings);
  float ripples=smoothstep(.32,.99,sin(16.*rings-TIME*5.+silt*6.));
  float fringe=(1.-smoothstep(.01,.085,depth))*smoothstep(.004,.035,depth);
  float foam=clamp(bow*(.075+.57*wake)*(ripples+.28)*silt+.25*fringe*silt,0.,1.);
  float shade=smoothstep(.37,1.89,distance_to_van+silt*.31);
  vec3 shallows=mix(vec3(.047,.047,.021),vec3(.033,.060,.035),silt);
  vec3 channel=mix(shallows,vec3(.012,.053,.048)+silt*.018,deep);
  ALBEDO=mix(channel,vec3(.47,.52,.42),foam)*(.56+.44*shade);
  EMISSION=sky*(.08+.26*fresnel)*shade+vec3(.17)*foam;
  ROUGHNESS=.19+.25*foam;
  ALPHA=clamp(.26+.26*smoothstep(.0,.65,depth)+.18*fresnel+.36*foam,.24,.84);
 }
 if(muddy){
  float silt=smoothstep(-.21,.28,a.x+b.y);
  EMISSION=sky*(.054+.33*fresnel);
  ALBEDO=mix(vec3(.035,.014,.006),vec3(.081,.044,.020),silt);
  ROUGHNESS=.23;
  ALPHA=.90+.10*fresnel;
 }
}
