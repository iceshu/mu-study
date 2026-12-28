shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
varying vec2 local_pos;
void vertex() {
 local_pos=VERTEX.xz;
 POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.0);
 POSITION.z-=0.00005*POSITION.w;
}
void fragment() {
 vec2 q=local_pos+vec2(TIME*0.045,-TIME*0.025);
 float flow=0.5+0.25*sin(q.x*1.7+q.y*0.8+sin(q.y*0.9))+0.22*cos(q.y*2.1-q.x*0.6);
 float radius=length(UV);
 float crust=smoothstep(0.38,1.0,radius+0.035*sin(q.x*4.0+q.y*3.0));
 vec3 core=mix(vec3(1.0,0.48,0.025),vec3(1.0,0.78,0.13),flow);
 vec3 hot=mix(core,vec3(0.36,0.045,0.009),crust);
 ALBEDO=hot;
 EMISSION=hot*0.55*(1.0-crust);
 ALPHA=1.0-smoothstep(0.88,1.0,radius);
}
