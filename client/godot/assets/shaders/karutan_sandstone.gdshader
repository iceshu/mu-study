// Warm sandstone independent of the shared cool fill light; no brick textures.
shader_type spatial;
render_mode unshaded, cull_back;
varying vec3 local_pos;
varying vec3 rock_normal;
void vertex() {
 local_pos=VERTEX;
 rock_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
 float strata=sin(local_pos.y*23.0+sin(local_pos.x*2.0+local_pos.z)*0.18);
 float band=smoothstep(-0.65,0.6,strata);
 vec3 rock=mix(vec3(0.38,0.13,0.035),vec3(0.58,0.28,0.075),band*0.65);
 float grain=fract(sin(dot(floor(local_pos*65.0),vec3(12.9,78.2,37.4)))*43758.5);
 rock*=0.96+0.06*grain;
 // Directional facets give volume without violet ambient shadows. Bright planar caps.
 vec3 n=normalize(rock_normal);
 float face=0.78+0.22*max(dot(n,normalize(vec3(-0.5,0.65,0.4))),0.0);
 ALBEDO=mix(rock*face,vec3(0.70,0.40,0.13),smoothstep(0.5,0.85,n.y));
 ROUGHNESS=0.95;
}
