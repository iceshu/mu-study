"""Original procedural artwork; Blender 4.2, no external assets/textures.
Run: blender -b --python client/godot/assets/models/effects/build_effects.py
Coordinates authored in Blender; GLB exports Y-up. Arrow points +Y in
Godot (legacy hook rotates X 90 degrees), other projectiles point +Z.
"""
import bpy, math, os
from mathutils import Vector
OUT = os.path.dirname(os.path.abspath(__file__))
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
def mat(name, color, glow=1.5, metal=.45):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Metallic'].default_value=metal; p.inputs['Roughness'].default_value=.22
    p.inputs['Emission Color'].default_value=(*color,1); p.inputs['Emission Strength'].default_value=glow
    return m
gold=mat('MU_Polished_Gold',(1,.56,.035)); white=mat('MU_Ivory_Core',(1,.93,.62),2.8)
cyan=mat('MU_Glacial_Cyan',(.025,.65,1),1.8); blue=mat('MU_Royal_Sapphire',(.09,.12,1))
purple=mat('MU_Dragon_Amethyst',(.48,.015,1),1.2); red=mat('MU_Crimson_Flame',(1,.015,.12),1.8)
green=mat('MU_Emerald_Trail',(.04,1,.32),2); orange=mat('MU_Flame_Orange',(1,.18,.005),2)
def mesh(name,verts,faces,m):
    d=bpy.data.meshes.new(name); d.from_pydata(verts,[],faces); d.update()
    o=bpy.data.objects.new(name,d); bpy.context.collection.objects.link(o); o.data.materials.append(m); return o
def gem(name,loc,scale,m):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=loc); o=bpy.context.object; o.name=name; o.scale=scale; o.data.materials.append(m); return o
def spear(name,a,b,r,m,vertices=6):
    a,b=Vector(a),Vector(b); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices,radius1=r,radius2=0,depth=d.length,location=(a+b)/2)
    o=bpy.context.object; o.name=name; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); o.data.materials.append(m); return o
def arc(name,r,width,start,end,m,z=0):
    # Closed bevel-section ribbon, tapered to needle tips, not a torus.
    verts=[]; n=40
    for i in range(n+1):
        t=i/n; a=start+(end-start)*t; w=width*math.sin(math.pi*t)**.7+.002
        for rr,zz in [(r-w,z),(r,z+.065),(r+w,z),(r,z-.065)]: verts.append((rr*math.cos(a),rr*math.sin(a),zz))
    faces=[]
    for i in range(n):
        for j in range(4): faces.append((4*i+j,4*i+(j+1)%4,4*(i+1)+(j+1)%4,4*(i+1)+j))
    faces.extend([(3,2,1,0),(4*n,4*n+1,4*n+2,4*n+3)])
    return mesh(name,verts,faces,m)
def export(name):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT,name+'.glb'),export_format='GLB',use_selection=True,export_yup=True)
    bpy.ops.object.delete(use_global=False)
# Open sweeping crescent, fine gold spine + white sharpened edge.
arc('Forged_Gold_Crescent',1.25,.23,-.85,2.25,gold)
arc('White_Hot_Cutting_Edge',1.44,.055,-.8,2.23,white,.025)
arc('Inner_Ember_Filigree',1.0,.025,-.5,1.85,orange,.035)
export('cyclone_crescent')
# Hooked sapphire/cyan scimitar, longer and narrower than golden crescent.
arc('Sapphire_Hooked_Blade',.72,.18,-1.6,1.8,blue)
arc('Glacial_Edge',.88,.045,-1.58,1.8,cyan,.035)
arc('Golden_Fuller',.61,.022,-1.15,1.5,gold,.05)
export('twisting_scimitar')
# Faceted dragon head: snout, brows, twin horns, swept wings, flame spine/tail.
gem('Dragon_Skull',(0,0,0),(.36,.52,.3),purple)
gem('Armoured_Muzzle',(0,-.43,-.02),(.23,.34,.18),red)
for s in [-1,1]:
    gem('Golden_Brow',(s*.24,-.25,.19),(.15,.25,.08),gold)
    gem('Incandescent_Eye',(s*.29,-.33,.12),(.06,.10,.05),white)
    spear('Swept_Horn',(s*.23,.1,.19),(s*.46,.52,.66),.13,gold)
    mesh('Flame_Wing',[(s*.22,.12,0),(s*1.05,.62,.12),(s*.64,.5,-.15),(s*.8,1.05,0),(s*.2,.65,-.1)],[(0,1,2),(0,2,4),(2,3,4)],red)
    spear('Wing_Gold_Spar',(s*.2,.12,0),(s*1.05,.62,.12),.035,gold)
for i in range(5):
    gem('Segmented_Flame_Tail',(math.sin(i*.8)*.12,.4+i*.23,-.04),(.22-i*.03,.26,.19-i*.025),purple if i%2 else red)
    spear('Dorsal_Flame',(0,.25+i*.22,.10),(0,.45+i*.22,.45-i*.045),.1,gold)
export('dragon_wave')
# Arrow along Blender Z => Godot +Y, matches original X rotation.
spear('Golden_Shaft',(0,0,-.65),(0,0,.65),.045,gold)
spear('Diamond_Arrowhead',(0,0,.55),(0,0,1.05),.18,white,4)
for a in range(4):
    t=a*math.pi/2; x,y=math.cos(t),math.sin(t)
    mesh('Emerald_Fletching',[(0,0,-.3),(.22*x,.22*y,-.75),(0,0,-.63)],[(0,1,2)],green)
    spear('Light_Trail',(.08*x,.08*y,-.45),(.04*x,.04*y,-1.65),.065,green)
export('radiant_arrow')
gem('Fire_Core',(0,0,0),(.32,.4,.32),white)
for i in range(7):
    a=i*math.tau/7; x,y=math.cos(a),math.sin(a)
    gem('Flame_Petal',(x*.22,.12,y*.22),(.18,.42,.18),orange)
    spear('Trailing_Tongue',(x*.2,.15,y*.2),(x*.12,.95+(i%3)*.15,y*.12),.15,red if i%2 else gold)
export('fireball')
for i in range(5):
    a=i*math.tau/5; x,y=math.cos(a),math.sin(a)
    spear('Ice_Lance',(x*.27,y*.27,-.35),(x*.38,y*.38,.65+(i%2)*.3),.18,cyan if i%2 else blue,5)
    spear('Gold_Crystal_Inlay',(x*.27,y*.27,-.1),(x*.38,y*.38,.72),.035,white,4)
export('ice_burst')
# Narrow branched lightning pillar, open silhouette rather than opaque cylinder.
points=[(0,0,0),(.12,0,.45),(-.12,0,.9),(.08,0,1.35),(-.05,0,1.9)]
for a,b in zip(points,points[1:]):
    spear('Lightning_Core',a,b,.085,white,4)
for s in [-1,1]:
    spear('Azure_Fork',(0,0,.9),(s*.45,.03,1.25),.065,cyan,4)
arc('Gold_Sigil',.43,.025,0,math.tau,gold,.02)
export('lightning_pillar')
for i in range(10):
    a=i*math.tau/10; v=Vector((math.cos(a),math.sin(a),.2*math.sin(a*3)))
    spear('Impact_Ray',v*.16,v*(.65 if i%2 else .95),.075,white if i%2 else gold,4)
    gem('Flying_Shard',v*.72,(.06,.06,.12),cyan if i%3==0 else gold)
export('hit_starburst')
print('EFFECT_ASSETS_DONE')
