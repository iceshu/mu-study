// Organic vermilion rock; three worn trails and a textured arrival plaza.
shader_type spatial;
render_mode cull_back;
uniform sampler2D tex_stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float segment(vec2 p, vec2 a, vec2 b) {
 vec2 v=b-a; return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));
}
// Three continuous, gently meandering spines visit all six encounter groups.
float trails(vec2 p) {
 float z=clamp(p.y,12.0,66.0);
 float t=(z-12.0)/54.0;
  // Interpolated waypoints, rather than six radial spokes.
  float lx=mix(40.0,22.0,smoothstep(12.0,24.0,z));
  lx=mix(lx,24.0,smoothstep(24.0,38.0,z));
  lx=mix(lx,26.0,smoothstep(38.0,54.0,z));
  lx=mix(lx,40.0,smoothstep(54.0,66.0,z));
  float rx=mix(40.0,56.0,smoothstep(12.0,28.0,z));
  rx=mix(rx,40.0,smoothstep(44.0,66.0,z));
  vec2 l=vec2(lx+0.55*sin((z-12.0)*0.45)*sin(t*3.14159),z);
  vec2 r=vec2(rx+0.65*sin((z-12.0)*0.39)*sin(t*3.14159),z);
  vec2 m=vec2(40.0+1.3*sin(t*6.28318),z);
 // Distance to the three continuous displaced centerlines, with rounded ends.
 return min(length(p-l),min(length(p-r),length(p-m)));
}
// F2-F1 cellular border: no preferred orientation or periodic stripe axis.
float cellular_edge(vec2 p) {
 vec2 cell=floor(p), f=fract(p);
 float f1=10.0, f2=10.0;
 for(int y=-1;y<=1;y++) { for(int x=-1;x<=1;x++) {
  vec2 g=vec2(float(x),float(y));
  vec2 jitter=vec2(hash(cell+g),hash(cell+g+vec2(39.7,91.2)));
  float d=length(g+0.15+0.7*jitter-f);
  if(d<f1) { f2=f1; f1=d; } else { f2=min(f2,d); }
 }}
 return f2-f1;
}
void vertex() { world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz; }
void fragment() {
 vec2 p=world_pos.xz;
 float broad=noise(p*0.057+vec2(noise(p*0.035),noise(p*0.043+17.0))*1.5);
 vec3 col=mix(vec3(0.40,0.16,0.075),vec3(0.63,0.32,0.12),smoothstep(0.17,0.73,broad));
 col=mix(col,vec3(0.70,0.49,0.24),smoothstep(0.69,0.91,broad)*0.70);
 float stone=texture(tex_stone,p*0.75).r;
 col*=0.94+stone*0.08+noise(p*1.1)*0.04;
 float path=trails(p);
 float erosion=(noise(p*1.45)-0.5)*0.8;
 float road=(1.0-smoothstep(0.65,1.25,path+erosion))*0.78;
 float grit=texture(tex_dirt,p*1.0).r*0.5+texture(tex_cobble,p*0.9).r*0.3+noise(p*4.0)*0.2;
 col=mix(col,vec3(0.70,0.47,0.23)*(0.90+grit*0.18),road);
 // Preserve both original straight clearance corridors and the visible curved trails.
 float old_path=100.0;
 old_path=min(old_path,segment(p,vec2(40,12),vec2(22,24)));
 old_path=min(old_path,segment(p,vec2(40,12),vec2(56,28)));
 old_path=min(old_path,segment(p,vec2(40,12),vec2(24,38)));
 old_path=min(old_path,segment(p,vec2(40,12),vec2(56,44)));
 old_path=min(old_path,segment(p,vec2(40,12),vec2(26,54)));
 old_path=min(old_path,segment(p,vec2(40,12),vec2(40,66)));
 float clear=smoothstep(2.8,3.2,min(path,old_path));
 clear*=smoothstep(5.0,5.4,length(p-vec2(22,24)))*smoothstep(5.0,5.4,length(p-vec2(56,28)));
 clear*=smoothstep(5.0,5.4,length(p-vec2(24,38)))*smoothstep(5.0,5.4,length(p-vec2(56,44)));
 clear*=smoothstep(5.0,5.4,length(p-vec2(26,54)))*smoothstep(3.0,3.4,length(p-vec2(40,66)));
 clear*=smoothstep(3.0,3.4,length(p-vec2(20,24)))*smoothstep(3.0,3.4,length(p-vec2(54,28)));
 clear*=smoothstep(3.0,3.4,length(p-vec2(22,38)))*smoothstep(3.0,3.4,length(p-vec2(54,44)))*smoothstep(3.0,3.4,length(p-vec2(24,54)));
 clear*=smoothstep(3.0,3.4,length(max(max(vec2(34,4)-p,p-vec2(46,16)),vec2(0))));
 float pool=min(length((p-vec2(52,13))/vec2(1.4,1.1)),length((p-vec2(51,8))/vec2(1.4,1.1)));
 pool=min(pool,min(length((p-vec2(8,9))/3.0),length((p-vec2(71,11))/3.0)));
 pool=min(pool,min(length((p-vec2(7,53))/5.0),length((p-vec2(72,63))/6.0)));
 pool=min(pool,min(length((p-vec2(18,73))/5.0),length((p-vec2(61,74))/5.0)));
 float near_pool=1.0-smoothstep(1.0,3.0,pool);
 float patch=smoothstep(0.74,0.87,noise(p*0.13+31.0)+near_pool*0.20)*clear;
 float fissure=(1.0-smoothstep(0.009,0.020,cellular_edge(p*0.25)))*patch;
 col=mix(col,vec3(0.95,0.45,0.05),fissure);
 vec2 plaza_p=p-vec2(40,12);
 float radius=length(plaza_p);
 float plaza=1.0-smoothstep(3.45,4.05,radius+(noise(p*1.9)-0.5)*0.5);
 vec2 tile=p*0.6;
 float tile_var=hash(floor(tile));
 float tile_tex=texture(tex_stone,tile).r;
 // Warm sandstone/gold, independent of other regions' paving materials.
 vec3 paving=mix(vec3(0.62,0.38,0.16),vec3(0.80,0.59,0.30),tile_tex)*(0.96+tile_var*0.08);
 vec2 seams=abs(fract(tile)-0.5);
 float seam=smoothstep(0.482,0.497,max(seams.x,seams.y))*smoothstep(0.25,0.60,noise(p*3.0));
 paving=mix(paving,paving*0.80,seam*0.55);
 col=mix(col,paving,plaza);
 float arc=(1.0-smoothstep(0.025,0.065,abs(radius-3.65)))*smoothstep(-0.1,0.25,sin(atan(plaza_p.y,plaza_p.x)*4.0+0.6));
 col=mix(col,vec3(0.76,0.48,0.13),arc*0.65);
 // Mip-filtered rock rather than a per-pixel hash that shimmers in motion.
 col*=0.96+stone*0.10;
 ALBEDO=col*vec3(0.71,1.23,1.96);
 ROUGHNESS=0.78;
 METALLIC=0.04;
 SPECULAR=0.25;
 EMISSION=col*0.045+vec3(0.95,0.45,0.05)*fissure*0.65;
}
