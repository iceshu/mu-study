shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
varying vec2 pool_uv;
void vertex(){pool_uv=UV;}
void fragment(){
 float r=length(pool_uv);
 vec3 col=mix(vec3(0.015,0.22,0.30),vec3(0.10,0.75,0.78),smoothstep(0.05,0.77,r));
 col=mix(col,vec3(0.42,0.80,0.62),smoothstep(0.76,0.86,r));
 col=mix(col,vec3(0.46,0.28,0.075),smoothstep(0.85,0.90,r));
 float waves=sin(pool_uv.x*39.0+sin(pool_uv.y*18.0+TIME*0.4)*2.0+TIME*0.65);
 float spark=pow(max(0.0,waves*sin(pool_uv.y*43.0-TIME*0.45)),18.0);
 col+=vec3(0.28,0.32,0.20)*spark*(1.0-smoothstep(0.77,0.87,r));
 ALBEDO=col;
 ALPHA=1.0-smoothstep(0.90,1.0,r);
}
