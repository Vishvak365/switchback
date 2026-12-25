import numpy as np, glob, os
D=os.environ['SB_SCRATCH']+'/ict/'  # Holds x/, the .obj files of ICT-FaceKit's FaceXModel
def V(n): return np.array([l.split()[1:4] for l in open(D+'x/'+n+'.obj') if l.startswith('v ')],np.float32)
g=V('generic_neutral_mesh'); names=sorted(n[:-4] for n in os.listdir(D+'x') if n.endswith('.obj') and not n.startswith('generic')); out=dict(neutral=g)
for n in names: out[n]=V(n)-g
F,FT,T,M=[],[],[],[]; m=0; mats=[]
for l in open(D+'x/generic_neutral_mesh.obj'):
    if l.startswith('vt '): T.append(l.split()[1:3])
    elif l.startswith('usemtl'): k=l.split()[1]; mats.append(k) if k not in mats else 0; m=mats.index(k)
    elif l.startswith('f '): q=[c.split('/') for c in l.split()[1:]]; F.append([int(c[0])-1 for c in q]); FT.append([int(c[1])-1 for c in q]); M.append(m)
np.savez(D+'ict.npz',**out); import pickle; pickle.dump(dict(F=F,FT=FT,T=np.array(T,np.float32),M=M,mats=mats),open(D+'topo.pkl','wb')); print(g.min(0),g.max(0),mats,len(F),len(T),{k:round(float(np.abs(out[k]).max()),2) for k in names[:4]+names[-12:-8]})
