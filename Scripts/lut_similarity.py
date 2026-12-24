"""Misura le LUT .dat dei filtri: spostamento medio, nero/bianco, coppie più vicine,
cluster per famiglia e asse dei grigi (task-filtri.md, §1.1 e §6).

Uso: python3 Scripts/lut_similarity.py "Simple Camera"   (richiede numpy)
"""
import struct, glob, os, sys
import numpy as np
root = sys.argv[1]
files = {}
for d in ["Freefilters","Sicilianmood","FilmFiltersPremium","ExpiredFilters","CinematicFilters","RetroFilters"]:
    for f in glob.glob(os.path.join(root,d,"*.dat")):
        files[os.path.basename(f)[:-4]] = f
def load(p, n=17):
    b = open(p,"rb").read()
    N = struct.unpack("<I", b[:4])[0]
    dtype, scale = {1: ("u1", 255), 2: ("<u2", 65535), 4: ("<f4", 1)}[(len(b) - 4) // (N**3 * 3)]
    a = np.frombuffer(b[4:], dtype=dtype).reshape(N,N,N,3) / scale  # [b][g][r]
    idx = np.round(np.linspace(0,N-1,n)).astype(int)
    return N, a[np.ix_(idx,idx,idx)].reshape(-1,3)
luts = {k: load(v) for k,v in sorted(files.items())}
grid = np.stack(np.meshgrid(np.linspace(0,1,17),np.linspace(0,1,17),np.linspace(0,1,17),indexing='ij'),-1).reshape(-1,3)[:,::-1]
names = list(luts)
# identity distance, gray axis stats
print("name N meanShift(identity,0-255) grayBlack grayWhite")
for k in names:
    N,a = luts[k]
    d = np.abs(a-grid).mean()*255
    print(f"{k:22s} {N} {d:5.1f}  black={a[0]*255} white={a[-1]*255}")
M = np.array([[np.sqrt(((luts[x][1]-luts[y][1])**2).sum(1)).mean()*255 for y in names] for x in names])
print("\nCoppie più vicine (dist media RGB /255):")
pairs = sorted((M[i,j],names[i],names[j]) for i in range(len(names)) for j in range(i+1,len(names)))
for d,x,y in pairs[:45]: print(f"{d:5.1f}  {x}  ~  {y}")
print("\nCluster (legame completo) per famiglia, soglie 9 e 12:")
for th in (9,12):
  for fam in ["sicilianmood","FILM","EXPIRED","CINEMATIC"]:
    idx=[i for i,n in enumerate(names) if n.startswith(fam)]
    clusters=[]
    for i in sorted(idx,key=lambda i:M[i,idx].mean()):
        for c in clusters:
            if all(M[i,j]<th for j in c): c.append(i); break
        else: clusters.append([i])
    print(th, fam, [[names[i] for i in c] for c in clusters if len(c)>1])
# gray axis curve: input gray 0.25/0.5/0.75 out
print("\nAsse dei grigi (in 0.25/0.5/0.75 -> out RGB):")
for k in names:
    N,a=luts[k]; g=a.reshape(17,17,17,3)
    print(f"{k:18s}", " | ".join(" ".join(f"{v*255:4.0f}" for v in g[i,i,i]) for i in (4,8,12)))
