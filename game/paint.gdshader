shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D grit:source_color,filter_linear_mipmap,repeat_enable;
varying vec3 panel;
void vertex(){panel=VERTEX;}
void fragment(){
 vec3 base=COLOR.rgb*vec3(1.045,1.10,1.18);
 float low=1.-smoothstep(.46,1.08,panel.y);
 float trail=1.-smoothstep(.12,.86,abs(abs(panel.z)-1.26));
 vec2 uv=vec2(panel.x+panel.z,panel.y);
 float flakes=texture(grit,uv*.62).r;
 float drips=texture(grit,uv*vec2(2.42,.35)).g;
 float film=low*(.29+trail*.26)*(smoothstep(.06,.3,drips)+.25);
 float mud=clamp(smoothstep(.12,.43,flakes)*low*2.57+film,0.,.87);
 ALBEDO=mix(base,vec3(.124,.078,.039)*(.59+drips*2.),mud);
 ROUGHNESS=mix(.32,.93,mud);
 METALLIC=.18*(1.-mud);
 SPECULAR=.49;
}
