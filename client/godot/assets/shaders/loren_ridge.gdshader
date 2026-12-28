shader_type spatial;
varying vec3 local_pos;
varying float up_face;
void vertex() { local_pos=VERTEX; up_face=max(NORMAL.y,0.0); }
void fragment() {
 float h=clamp(local_pos.y/4.2,0.0,1.0);
 float strata=sin(local_pos.y*10.0+sin(local_pos.x*1.7)*0.45+sin(local_pos.z*2.1)*0.3)*0.045;
 vec3 rock=mix(vec3(0.31,0.065,0.025),vec3(0.61,0.26,0.065),smoothstep(0.0,0.8,h));
 rock*=0.96+strata;
 rock=mix(rock,vec3(0.82,0.43,0.12),smoothstep(0.45,0.9,up_face)*0.65);
 ALBEDO=rock;
 ROUGHNESS=0.94;
 SPECULAR=0.16;
 EMISSION=rock*0.18;
}
