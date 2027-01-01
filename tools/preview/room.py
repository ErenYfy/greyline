"""room.py <pack> <out> <x0> <x1> <y0> <y1> <z0> <z1> <ox> <oy> <oz>: one room of the finished town as three.js data, moved so that ox,oy,oz is 0. <pack> is the town's pack folder (meshes.bin, meshes.json, props.json, pic/)."""
import json,sys,os,shutil,numpy as np
pack,out=sys.argv[1:3]; b=list(map(float,sys.argv[3:])); lo,hi,o=np.array(b[0:6:2]),np.array(b[1:6:2]),np.array(b[6:9])
blob=np.memmap(pack+'/meshes.bin',dtype='u1'); M=json.load(open(pack+'/meshes.json')); G={}
# What stands in the town by itself, and the props: one mesh each, set down at many places (Blender's axes: z up).
C=np.array([[1,0,0],[0,0,1],[0,-1,0]])
def turned(r):
    x,y,z=np.radians(r); c,s=np.cos,np.sin
    return C@np.array([[c(z),-s(z),0],[s(z),c(z),0],[0,0,1]])@np.array([[c(y),0,s(y)],[0,1,0],[-s(y),0,c(y)]])@np.array([[1,0,0],[0,c(x),-s(x)],[0,s(x),c(x)]])@C.T
P=json.load(open(pack+'/props.json')); of={i for l in P['parts'].values() for i in l}
todo=[(m,np.eye(3),np.zeros(3)) for i,m in enumerate(M) if i not in of]
for q in P['places']:
    at=C@np.array(q['at'],float)
    if (at>lo-3).all() and (at<hi+3).all(): todo+=[(M[i],turned(q['rot'])*q['scale'],at) for i in P['parts'][q['name']]]
for m,R,at in todo:
    c,s=R@np.array(m['at'])+at,abs(R)@(np.array(m['size'])/2)
    if (c-s>hi).any() or (c+s<lo).any(): continue
    a,n=m['off'],m['verts']; v=np.frombuffer(bytes(blob[a:a+n*36]),[("f","<f4",8),("c","u1",4)]); t=np.frombuffer(bytes(blob[a+n*36:a+n*36+m['tris']*12]),"<u4").reshape(-1,3)
    p=(v['f'][:,:3]+np.array(m['at']))@R.T+at; q=p[t]; keep=((q.min(1)<hi)&(q.max(1)>lo)).all(1)
    if not keep.any(): continue
    N=v['f'][:,3:6]@R.T; N=N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-6)
    t=t[keep]; u,inv=np.unique(t.ravel(),return_inverse=True); g=G.setdefault(m['mat'],[[],[],[],[],[],0]); g[0].append(p[u]-o); g[1].append(N[u]); g[2].append(v['f'][u,6:8]); g[3].append(v['c'][u,:3]/255.); g[4].append(inv.reshape(-1,3)+g[5]); g[5]+=len(u)
os.makedirs(out+'/room',exist_ok=True); idx={}; buf=b''
for k,g in G.items():
    e={'off':len(buf),'verts':g[5],'tris':int(sum(map(len,g[4])))}; buf+=np.concatenate([np.hstack(x) for x in zip(g[0],g[1],g[2],g[3])]).astype('<f4').tobytes()+np.vstack(g[4]).astype('<u4').tobytes(); idx[k]=e
    for kind in('Color','Normal'):
        for ext in('jpg','png'):
            f=f'{k}_{kind}.{ext}'
            if os.path.exists(f'{pack}/pic/{f}'): shutil.copy(f'{pack}/pic/{f}',f'{out}/room/{f}'); e[kind]=f'room/{f}'; break
open(out+'/room/room.bin','wb').write(buf); json.dump(idx,open(out+'/room/room.json','w')); print({k:(e['tris'],e.get('Color')) for k,e in idx.items()})
