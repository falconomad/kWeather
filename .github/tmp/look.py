# when does the picture change, and how much, inside the area of the widgets
import subprocess,sys,numpy as np
f=sys.argv[1]; W,H=300,650
p=[float(x) for x in subprocess.run(["ffprobe","-v","error","-select_streams","v","-show_entries","frame=pts_time","-of","csv=p=0",f],capture_output=True,text=True).stdout.replace(",","").split()]
d=subprocess.run(["ffmpeg","-v","error","-i",f,"-vf",f"scale={W}:{H},crop={W}:{H-150}:0:50,format=gray","-fps_mode","passthrough","-f","rawvideo","-"],capture_output=True).stdout
a=np.frombuffer(d,np.uint8).reshape(-1,H-150,W).astype(np.int16); n=min(len(a),len(p)); print("frames",n)
t=[p[i] for i in range(1,n) if (abs(a[i]-a[i-1])>3).sum()>3]
g=[]
for x in t:
    if g and x-g[-1][-1]<0.25: g[-1].append(x)
    else: g.append([x])
for q in g:
    e=np.diff(q)*1000 if len(q)>1 else [0]; print(f"from {q[0]:.2f} for {q[-1]-q[0]:.2f} s: {len(q)} pictures, gaps median {np.median(e):.0f} ms, longest {max(e):.0f} ms")
# both runners
