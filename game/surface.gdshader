shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D gravel:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D gravel_n:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grey:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grey_n:hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D earth:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D earth_n:hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D scree:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D scree_n:hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D tar:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 vehicle = vec4(0.,0.,1.,0.);
varying float shelter;
varying float loose;
varying vec4 bed;
varying float cliff_x;
void vertex(){
 shelter=CUSTOM0.x;
 loose=CUSTOM0.y;
 bed=vec4(VERTEX,NORMAL.y);
 cliff_x=NORMAL.x;
}

// Mineral bands and thin fractures, softened where each crosses several pixels.
float joint(float z,float width){
 float span=max(fwidth(z),0.0006);
 return (1.-smoothstep(width,width+span*.76,abs(fract(z)-.5)))*width/max(width,span*.55);
}

void fragment(){
 vec2 p=UV;
 float sx=abs(UV2.x);
 float station=UV2.y;
 float tracks=1.-smoothstep(.1,.43,abs(sx-.81));
 float slab=smoothstep(4630.,4790.,station);
 bool cliff=sx>40.;
 if(cliff) slab=1.;
 float skirt=(1.-step(40.,sx))*smoothstep(9.,12.,sx)*(1.-smoothstep(.53,.78,bed.w));
 // The missing shoulder exposes bare bedrock even below the snowline.
 float outcrop=(1.-smoothstep(4.,7.,abs(station-4750.)))*(1.-smoothstep(4.,5.5,sx));
 slab=max(slab,outcrop);
 vec3 col=vec3(0.);
 vec3 ns=vec3(.5,.5,1.);
 float rough=.89;
 float relief=1.18;
 if (slab<1.) {
  vec2 a=p*.257,b=mat2(vec2(.74,.672),vec2(-.672,.74))*p*.34,c=p*.193;
  float cut=texture(earth,c*.42).r;
  float grain=texture(grey,b).r;
  float edge=smoothstep(.22,.82,COLOR.r+(cut-.18)*1.85+(grain-.21)*.77);
  float detritus=smoothstep(.17,.77,COLOR.g+(grain-.17)*1.03+(cut-.23)*.94);
  float stone=clamp(detritus*.58+.32*sin(.48*p.x+.7*p.y)+.17,0.,1.);
  vec3 s=mix(texture(scree,p*.505).rgb*vec3(1.48,1.27,1.2),texture(grey,b).rgb,stone);
  vec3 sn=mix(texture(scree_n,p*.505).rgb,texture(grey_n,b).rgb,stone);
  vec3 dry=texture(gravel,a).rgb*vec3(.76,.74,.74);
  vec3 path=mix(dry,s,detritus);
  ns=mix(texture(gravel_n,a).rgb,sn,detritus);
  vec3 leaf=texture(earth,c).rgb*mix(vec3(.48,.59,.30),vec3(.73,.86,.49),smoothstep(.07,.24,cut));
  col=mix(path,leaf,edge);
  ns=mix(ns,texture(earth_n,c).rgb,edge);
  float wet=COLOR.b;
  float tarmac=smoothstep(.19,.83,COLOR.a+(grain-.2)*.5+cut*.33);
  // Fine asphalt aggregate fades before it aliases in the distance.
  vec3 asphalt=texture(tar,p*.204).rgb*.75;
  float chips=texture(tar,p*vec2(1.37,1.52)).r;
  float near_detail=1.-smoothstep(8.,32.,length(VERTEX));
  col=mix(col,asphalt*(1.+near_detail*.50*(chips-.22)),tarmac);
  ns=mix(ns,vec3(.5,.5,1.),.93*tarmac);
  float lanes=1.-smoothstep(.23,.48,abs(abs(sx-2.)-.8));
  float mud=smoothstep(3889.,3915.,station)*(1.-smoothstep(4390.,4410.,station))*(1.-edge);
  col=mix(col,s*vec3(.51,.30,.19),mud*.93);
  col*=1.-(tracks*.17*(1.-edge)*(1.-tarmac)+lanes*.13*tarmac);
  float aa=max(.012,fwidth(sx)*.61);
  float centre=1.-smoothstep(.077-aa,.077+aa,sx);
  float line=1.-smoothstep(.091-aa,.091+aa,abs(sx-3.97));
  float dash=mix(1.-step(2.75,mod(station,8.)),.38,smoothstep(1.9,6.,fwidth(station)));
  float stripes=max(centre*dash,line)*clamp(.221/aa,.46,1.);
  float fissure=joint(.107*station+sin(.37*sx)*.033+cut*.091,.0027);
  float patch=1.-smoothstep(.75,1.12,length(vec2((sx-2.)*.91,mod(station+7.6,41.)-1.34))+cut*.22);
  col*=1.-tarmac*(.07*patch+.205*fissure);
  float checkline=step(.5,fract((floor(station*2.5)+floor(UV2.x*2.5))*.5));
  float finish=step(abs(station-13.),.81)*step(sx,4.);
  col=mix(col,vec3(.877,.884,.814),stripes*tarmac*.965);
  col=mix(col,vec3(.015+.79*checkline),finish*.91);
  col*=(.76+cut*.82)*(1.-wet*.54);
  float pool=smoothstep(.68,.99,wet)*mud;
  col=mix(col,vec3(.040,.029,.017),pool*.45);
  ns=mix(ns,vec3(.5,.5,1.),pool*.84);
  rough=mix(.9,.21,wet);

  if(loose>0.) {
   float boundary=smoothstep(.012,.53,loose*(.75+grain*1.25));
   if (station>3750. && station<3850.) {
    // Shallow sand wavelets normal to the spill from the inside bank.
    float phase=station*10.7-UV2.x*8.5+cut*6.1+.71*sin(3.*UV2.x);
    float ripple=sin(phase)*(1.-smoothstep(.6,3.,fwidth(phase)));
    vec3 sand=vec3(.53,.29,.122)*clamp(.69+grain*.83+cut*.7+.115*ripple,.54,1.44);
    col=mix(col,sand,boundary);
    ns=mix(ns,vec3(.5,.5,1.),.68*boundary);
    rough=mix(rough,.96,boundary);
   } else {
    float pool=smoothstep(.3,.92,loose);
    vec3 bank=mix(vec3(.247,.121,.059),vec3(.032,.019,.009),smoothstep(.06,.78,loose));
    col=mix(col,bank*clamp(.49+grain+cut*1.52,.48,1.28),boundary);
    ns=mix(ns,vec3(.5,.5,1.),.65*pool);
    rough=mix(rough,.24,pool);
   }
  }

  if(station>3446. && station<3514.) {
   // A saturated fan spreads across the road from the left cut bank.
   // Follow the actual displaced geometry, breaking its edges with scree.
   float clay=smoothstep(.04,.37,wet+.2*(grain-.25));
   float ridge=texture(scree,vec2(UV2.x*.16,(station+.81*UV2.x)*.83)).r;
   vec3 wash=mix(vec3(.032,.016,.007),vec3(.26,.082,.026),clamp(.22+1.25*ridge+grain*.67,0.,1.));
   float groove=abs(abs(UV2.x-.36*sin(.45*(station-3480.)))-.85);
   float trench=1.-smoothstep(.08,.48,groove);
   wash*=clamp(.29+grain+cut*1.23+ridge-.46*trench,.19,1.45);
   col=mix(col,wash,clay);
   ns=mix(ns,sn,clay);
   rough=mix(rough,.58-.31*trench,clay);
  }

  // Drained clay ridges over saturated channels. Depth comes from the same
  // surface the wheels ride, leaving the cut banks pale and the basins slick.
  if (station>4145. && station<4355.) {
   float deep=.78*(1.-smoothstep(10.,15.,abs(station-4160.)))+1.-smoothstep(10.,15.,abs(station-4340.));
   float churn=deep*(1.-smoothstep(3.25,4.56,sx+(grain-.2)*.94));
   float saturation=smoothstep(.1,.86,wet+(grain-.2)*.65);
   float streak=texture(scree,vec2(UV2.x*1.67,station*.36)).r;
   vec3 soil=mix(vec3(.142,.065,.030),vec3(.025,.014,.008),saturation);
   soil*=clamp(.28+grain*1.33+cut*.79+streak*1.83,.39,1.56);
   soil*=1.-.17*tracks-.19*(1.-smoothstep(.76,.98,bed.w));
   col=mix(col,soil,churn);
   vec3 soaked=mix(sn,vec3(.5,.5,1.),.23+.57*saturation);
   ns=mix(ns,soaked,churn);
   rough=mix(rough,mix(.72,.23,saturation),churn);
  }
 }

 if (station>4430.) {
  // Bleached scree precedes darker granite. Two intersecting fracture
  // directions with small feldspar veins give the rock its faceted grain.
  vec3 q=bed.xyz;
  vec2 face=q.xz+vec2(.43,-.61)*q.y;
  // Choose a vertical plane on steep slabs so the stone texture
  // maintains its scale on both the cut and the downhill side.
  if(cliff && abs(bed.w)<.65) {
   face=abs(cliff_x)>.64 ? q.zy : q.xy;
  }
  float aggregate=texture(grey,face*.25).r;
  float variation=texture(earth,face*.059).r;
  float mica=texture(gravel,face*.73).r;
  float drift=texture(scree,face*.106).r;
  vec3 stone_n=texture(grey_n,face*.25).rgb;
  float mineral=clamp(.20+1.48*aggregate+.42*mica+.63*variation,.28,1.8);
  float displace=.12*drift+.03*aggregate;
  float joint_a=dot(q,vec3(.37,-.12,.16))+displace;
  float joint_b=dot(q,vec3(.14,.25,-.36))-.57*displace;
  float quartz=joint(joint_a*.47+joint_b*.21,.005);
  float crack=max(joint(joint_a,.005),joint(joint_b,.003));
  vec3 rock=mix(vec3(.157,.154,.144),vec3(.077,.082,.088),smoothstep(4590.,4836.,station));
  if(cliff) {
   // Vertical cuts carry fractured secondary planes at right angles to
   // the inclined shelves. Vary the grain to break up stretched faces.
   float seam=texture(grey,vec2(q.x+q.z*.34,q.y-.18*q.z)*.19).r;
   float fault=texture(scree,vec2(q.z,q.y+.23*q.x)*.22).r;
   rock*=clamp(.41+1.3*seam+1.63*fault,.48,1.54);
  }
  rock=rock*mineral*(1.-.61*crack)+.073*quartz;
  rock*=.86+.14*smoothstep(.19,.91,bed.w);
  float laned=tracks*.26+.23*(1.-smoothstep(.07,.5,abs(abs(UV2.x+.10*sin(station*.6))-.81)));
  rock*=1.-laned;
  col=mix(col,rock,slab);
  ns=mix(ns,stone_n,slab);
  relief=mix(relief,.77,slab);
  rough=mix(rough,.74+variation*.27-.29*laned,slab);

  // Snow drifts first settle off-road, then encroach on the granite spine.
  // Snow cover tracks the mesh normals so vertical tears expose rock.
  float field=smoothstep(4904.,4918.,station);
  float edge=mix(3.2,1.93,smoothstep(4730.,4848.,station));
  float shoulder=smoothstep(edge-.36,edge+.51,sx+(variation-.18)*1.9+sin(.68*station)*.14);
  float snowbank=smoothstep(4430.,4842.,station)*shoulder;
  float mottling=clamp(variation*1.02+drift*.64+aggregate*.21,.0,.94);
  float blanket=smoothstep(.63,.88,snowbank*.85+mottling);
  float face_up=smoothstep(.35,.82,bed.w+.16*(mottling-.34));
  if(!cliff && abs(station-4635.)<15. && UV2.x>0.) blanket*=smoothstep(.15,.72,COLOR.r);
  float snow=cliff ? smoothstep(.47,.85,bed.w+.34*(mottling-.36))*smoothstep(4495.,4740.,station) : mix(blanket*face_up,1.,field);
  float grain=texture(tar,face*.42).r;
  // Linear ripples, polished on windward faces and blue in their lee.
  float wind=sin(q.x*1.55+q.z*.95+3.*variation);
  float wash=texture(gravel,vec2(q.x-.43*q.z,.51*q.z+.18*q.x)*vec2(.09,.58)).r;
  float windphase=dot(q.xz,vec2(.54,1.7))+.91*variation+.18*wind+wash*.17;
  float scuff=joint(windphase,.043)*(1.-smoothstep(.08,.41,fwidth(windphase)));
  float hollow=clamp(.35-.28*wind+1.3*wash-.53*mottling+.17*scuff,.0,1.);
  vec3 powder=mix(vec3(.677,.775,.90),vec3(.391,.503,.681),hollow);
  powder*=clamp(.68+.19*mottling+.44*grain+.21*mica+.14*wash,.74,1.23);
  vec3 normal_snow=mix(vec3(.5,.5,1.),stone_n,.23);
  normal_snow.y+=.058*wind-.034*scuff;
  float packed=0.;
  if(!cliff && station>4904.) {
   // Mesh UV2 is measured from the same meandering centre as packed_snow().
   float rut=abs(sx-.81);
   float tread=1.-smoothstep(.12,.21,rut);
   packed=(1.-smoothstep(.25,.53,rut+(aggregate-.21)*.21))*(1.-smoothstep(5016.,5024.,station));
   float checker=station*5.9+2.3*rut+.23*step(.81,sx);
   float ridges=joint(checker,.098);
   vec3 track=mix(vec3(.292,.386,.509),vec3(.134,.205,.302),tread*(.98-.43*ridges));
   powder=mix(powder,track*(.87+.41*aggregate+.19*mica),packed);
   normal_snow=mix(normal_snow,stone_n,.16*packed);
   float finish=step(abs(station-5006.),.81)*step(sx,4.);
   float checkline=step(.5,fract((floor(station*2.5)+floor(UV2.x*2.5))*.5));
   powder=mix(powder,vec3(.015+.79*checkline),finish*.80);
  }
  col=mix(col,powder,snow);
  ns=mix(ns,normal_snow,snow);
  rough=mix(rough,.83-.35*packed,snow);
 }
 if(!cliff && skirt>0. && (station<4904. || sx>12.)) {
  vec2 face=bed.xz+bed.y*vec2(.47,-.31);
  if(station>4510. && sx>12.) {
   face=abs(cliff_x)>.64 ? bed.zy : bed.xy;
   face.y+=.14*face.x;
  }
  col=mix(col,texture(grey,face*.23).rgb*vec3(.58,.65,.69),skirt);
  ns=mix(ns,texture(grey_n,face*.23).rgb,skirt);
 }
 vec2 rel=p-vehicle.xy;
 vec2 local=vec2(dot(rel,vehicle.zw),dot(rel,vec2(-vehicle.w,vehicle.z)));
 float occ=mix(.24,1.,smoothstep(.23,1.,length(local/vec2(1.64,3.05))));
 ALBEDO=col*occ*(1.-.23*shelter);
 AO=1.-.76*shelter;
 NORMAL_MAP=ns;
 NORMAL_MAP_DEPTH=relief;
 ROUGHNESS=rough;
 SPECULAR=.32;
}
