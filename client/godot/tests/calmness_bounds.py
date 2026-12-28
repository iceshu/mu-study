"""Measure bind mesh heights; requires numpy. Prints JSON, optionally writes argv[1]."""
import json,struct,pathlib,sys,numpy as np
out=[]
for path in sorted((pathlib.Path(__file__).resolve().parents[1] / 'assets/models/characters/mu_gen').glob('mu_calmness_*.glb')):
 f=open(path,'rb');f.seek(12);n,_=struct.unpack('<II',f.read(8));d=json.loads(f.read(n));n,_=struct.unpack('<II',f.read(8));blob=f.read(n)
 def matrix(node):
  if 'matrix' in node:return np.array(node['matrix']).reshape(4,4).T
  x,y,z,w=node.get('rotation',[0,0,0,1]);r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
  m=np.eye(4);m[:3,:3]=r@np.diag(node.get('scale',[1]*3));m[:3,3]=node.get('translation',[0]*3);return m
 points=[]
 def visit(i,parent):
  node=d['nodes'][i];m=parent@matrix(node)
  if 'mesh' in node:
   for p in d['meshes'][node['mesh']]['primitives']:
    a=d['accessors'][p['attributes']['POSITION']];v=d['bufferViews'][a['bufferView']];stride=v.get('byteStride',12);offset=v.get('byteOffset',0)+a.get('byteOffset',0)
    vertices=np.ndarray((a['count'],3),dtype='<f4',buffer=blob,offset=offset,strides=(stride,4));points.extend((np.c_[vertices,np.ones(len(vertices))]@m.T)[:,1])
  for c in node.get('children',[]):visit(c,m)
 for i in d['scenes'][d.get('scene',0)]['nodes']:visit(i,np.eye(4))
 lo=float(min(points));hi=float(max(points));key=path.stem.removeprefix('mu_calmness_');target=3.8 if key=='medusa' else 2.4;s=target/(hi-lo)
 out.append(dict(key=key,minY=lo,maxY=hi,height=hi-lo,targetHeight=target,scale=round(s,7),yOffset=round(-lo*s,7)))
if len(sys.argv) > 1:
 json.dump(out,open(sys.argv[1],'w'),indent=2)
print(json.dumps(out,indent=2))
