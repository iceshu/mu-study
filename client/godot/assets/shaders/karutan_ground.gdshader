// Map-local bright gold sand. Fine texture sits over smooth, metre-scale colour masses.
shader_type spatial;
render_mode diffuse_lambert, cull_back;
uniform sampler2D tex_stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 road_points[24]; // Three independent eight-point paths, never a spawn fan.
varying vec3 world_pos;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*f*(f*(f*6.0-15.0)+10.0);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float fbm(vec2 p) {
 float s=0.0, a=0.5333;
 for(int i=0;i<4;i++){s+=noise(p)*a;p=mat2(vec2(1.6,1.2),vec2(-1.2,1.6))*p+vec2(7.3,11.7);a*=0.5;}
 return s;
}
float segment(vec2 p,vec2 a,vec2 b) {vec2 v=b-a;return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));}
// Jittered Voronoi, including exact distance to the nearest cell boundary.
vec2 slab(vec2 p) {
 vec2 cell=floor(p), nearest=vec2(0), offset=vec2(0);float best=100.0;
 for(int y=-1;y<=1;y++){for(int x=-1;x<=1;x++){
  vec2 g=vec2(float(x),float(y));vec2 id=cell+g;
  vec2 r=g+vec2(hash(id),hash(id+19.2))-fract(p);
  if(dot(r,r)<best){best=dot(r,r);nearest=r;offset=g;}
 }}
 float edge=100.0;
 for(int y=-2;y<=2;y++){for(int x=-2;x<=2;x++){
  vec2 g=offset+vec2(float(x),float(y)), id=cell+g;
  vec2 r=g+vec2(hash(id),hash(id+19.2))-fract(p);
  if(dot(r-nearest,r-nearest)>0.0001) edge=min(edge,dot(0.5*(nearest+r),normalize(r-nearest)));
 }}
 return vec2(edge,hash(cell+offset));
}
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec2 p=world_pos.xz;
 float mass=fbm(p*0.06);
 vec3 col=mix(vec3(0.55,0.26,0.05),vec3(0.80,0.52,0.16),smoothstep(0.20,0.65,mass));
 col=mix(col,vec3(0.90,0.68,0.32),smoothstep(0.62,0.85,mass)*0.65);
 float dirt=dot(mix(texture(tex_dirt,p*1.35).rgb,texture(tex_stone,p*2.17+vec2(0.23)).rgb,0.35),vec3(0.3,0.59,0.11));
 float grain=noise(p*19.0);
 col*=0.94+0.12*dirt+0.035*(grain-0.5);
 float patch=smoothstep(0.65,0.8,fbm(p*0.13+17.0));
 col*=1.0-patch*0.05*(0.5+0.5*sin(p.x*6.0+p.y*1.8+fbm(p*0.3)*6.0));
 float d=100.0;
 vec2 bent=p+vec2(sin(p.y*0.32),sin(p.x*0.27))*0.38;
 for(int r=0;r<3;r++){for(int j=0;j<7;j++){int i=r*8+j;d=min(d,segment(bent,road_points[i],road_points[i+1]));}}
 // Compacted amber sand: wider core, with an irregular, feathered dark shoulder.
 // Shared erosion keeps the shoulder attached to the tread, never a crisp trim.
 float worn_d=d+(noise(p*2.1)-0.5)*0.8+(fbm(p*0.7+9.0)-0.5)*0.35;
 float road=1.0-smoothstep(0.95,1.60,worn_d);
 float shoulder=(1.0-smoothstep(1.45,1.95,worn_d))*smoothstep(0.85,1.40,worn_d);
 float cobble=dot(texture(tex_cobble,p*1.7).rgb,vec3(0.3,0.59,0.11));
 col=mix(col,vec3(0.36,0.16,0.035)*(0.88+0.22*dirt+0.08*grain),shoulder*0.48);
 col=mix(col,vec3(0.46,0.235,0.065)*(0.86+0.22*cobble+0.09*grain),road*0.94);
 float radius=length(p-vec2(40,12));
 float court=1.0-smoothstep(3.45,4.0,radius+(noise(p*1.6)-0.5)*0.55);
 vec2 tile=slab(p/1.2);
 float seam=(1.0-smoothstep(0.008,0.028,tile.x))*smoothstep(0.28,0.65,noise(p*4.0));
 vec3 paving=mix(vec3(0.82,0.60,0.31),vec3(0.94,0.70,0.40),tile.y)*(0.96+0.06*dirt);
 paving*=1.0-seam*0.15;
 col=mix(col,paving,court*0.9);
 float angle=atan(p.y-12.0,p.x-40.0);
 float arc=smoothstep(0.12,0.22,abs(sin(angle*2.0+0.2)))*(1.0-smoothstep(0.025,0.055,abs(radius-3.25)));
 col=mix(col,vec3(1.0,0.75,0.24),arc*0.55);
 // Retain the sand texture without subpixel RGB grain.
 float value=dot(col,vec3(0.30,0.59,0.11));
 ALBEDO=mix(col,vec3(value),0.31)*vec3(0.53,0.59,0.77);
 ROUGHNESS=0.92;
 SPECULAR=0.18;
}
