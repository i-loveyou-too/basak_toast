import numpy as np, trimesh, math, os
from PIL import Image, ImageDraw, ImageFilter
from scipy.interpolate import CubicSpline
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals
from pathlib import Path
OUT=Path(__file__).resolve().parent
scene=trimesh.Scene(); parts=[]
C={'skin':'F5C8B8','ear':'EBAA9E','hair':'593B31','hair2':'69483B','shirt':'FFF1D9','apron':'F6C45E','apron2':'FFE0A1','seam':'DA9C3F','shoe':'69473B','sock':'FFF2DD','hat':'F8DEB4','hatband':'EBC89C','crust':'C47B36','bread':'FFE4AB','dark':'452A23','pink':'D97770','button':'C18C3E'}
def rgba(c):
 c=C.get(c,c);return tuple(int(c[i:i+2],16) for i in (0,2,4))+(255,)
def add(name,m,c,rough=.72,uv=None,tex=None):
 if uv is None: uv=np.zeros((len(m.vertices),2))
 rough=1.0 if c in ('skin','ear') else rough
 mat=PBRMaterial(name=name+'_mat',baseColorFactor=rgba(c) if tex is None else (255,255,255,255),baseColorTexture=tex,roughnessFactor=rough,metallicFactor=0.0,doubleSided=True)
 m.visual=TextureVisuals(uv=uv,material=mat);scene.add_geometry(m,node_name=name,geom_name=name);parts.append((name,m,c,tex));return m
def surf(p,flip=False):
 n,k,_=p.shape; f=[]
 for i in range(n-1):
  for j in range(k-1):
   a=i*k+j;b=a+k;f.extend([(a,b,a+1),(a+1,b,b+1)] if not flip else [(a,a+1,b),(a+1,b+1,b)])
 m=trimesh.Trimesh(vertices=p.reshape(-1,3),faces=f,process=False);return m
def ell(name,loc,scale,c,rot=0,rough=.72):
 m=trimesh.creation.uv_sphere(radius=1,count=[28,40]);m.vertices*=scale
 if rot: m.apply_transform(trimesh.transformations.rotation_matrix(rot,[0,1,0]))
 m.vertices+=loc;return add(name,m,c,rough)
def rings(name,rows,c,rough=.75):
 # z, rx, ry, center x, center y
 a=np.linspace(0,2*np.pi,41); r=np.array(rows,float); t=np.arange(len(r)); tt=np.linspace(0,len(r)-1, max(19,4*len(r))); rr=CubicSpline(t,r,axis=0)(tt); rr[:,1:3]=np.maximum(rr[:,1:3],.002)
 z,rx,ry,cx,cy=rr.T;p=np.stack([cx[:,None]+rx[:,None]*np.sin(a),cy[:,None]-ry[:,None]*np.cos(a),np.broadcast_to(z[:,None],(len(tt),len(a)))],-1)
 return add(name,surf(p,True),c,rough)
def tube(name,points,radii,c,rough=.74,depth=1):
 t=np.arange(len(points)); tt=np.linspace(0,len(t)-1, max(18,5*len(t))); p=CubicSpline(t,np.array(points),axis=0)(tt); r=np.maximum(CubicSpline(t,np.array(radii),axis=0)(tt),.001); tang=np.gradient(p,axis=0);tang/=np.linalg.norm(tang,axis=1)[:,None]; a=np.linspace(0,2*np.pi,19); # cross frame
 ref=np.tile([0,1,0],(len(tt),1)); u=np.cross(tang,ref);u/=np.maximum(np.linalg.norm(u,axis=1)[:,None],1e-9);v=np.cross(tang,u)
 q=p[:,None,:]+r[:,None,None]*(u[:,None,:]*np.cos(a)[None,:,None]+depth*v[:,None,:]*np.sin(a)[None,:,None]); return add(name,surf(q),c,rough)
# face texture in frontal x,z image coordinates. use supersampled vector strokes, airbrushed gradients
N=1024; xs=np.linspace(-.84,.84,N); zs=np.linspace(3.05,1.42,N); X,Z=np.meshgrid(xs,zs); base=np.array(rgba('skin')[:3],float); rgb=np.broadcast_to(base,(N,N,3)).copy()
for cx,cz,sx,sz,col,strength in [(-.44,2.11,.17,.13,(235,150,157),.57),(.44,2.11,.17,.13,(235,150,157),.57),(0,2.02,.36,.28,(250,221,210),.09),(0,2.30,.13,.1,(235,165,157),.12)]:
 w=(np.exp(-.5*((X-cx)/sx)**2-.5*((Z-cz)/sz)**2)*strength)[...,None];rgb=rgb*(1-w)+np.array(col)*w
im=Image.fromarray(np.uint8(np.clip(rgb,0,255)),'RGB');d=ImageDraw.Draw(im)
def P(x,z):return ((x+.84)/1.68*(N-1),(3.05-z)/1.63*(N-1))
def poly(coords,fill):d.polygon([P(*p) for p in coords],fill=fill)
def oval(x,z,rx,rz,fill):d.ellipse([P(x-rx,z+rz),P(x+rx,z-rz)],fill=fill)
def curve(points,fill,width):
 pts=np.array(points); t=np.arange(len(pts));q=CubicSpline(t,pts,axis=0)(np.linspace(0,len(t)-1,120));d.line([P(*p) for p in q],fill=fill,width=int(width*N/1.68),joint='curve')
for s in [-1,1]:
 cx=s*.273; cz=2.29
 # soft eyeshadow rim, warm ivory sclera
 oval(cx,cz,.165,.190,(123,67,58));oval(cx,cz-.006,.159,.183,(255,237,220))
 # iris fills most eye, brown gradient, masked
 ix=cx-s*.012; iz=cz+.003; irx=.145; irz=.177
 mask=np.abs((X-ix)/irx)**2.7+np.abs((Z-iz)/irz)**2.7<=1
 arr=np.asarray(im).copy(); light=np.clip((iz-Z+irz)/(2*irz),0,1); edge=np.clip(((X-ix)/irx)**2+((Z-iz)/irz)**2,0,1)
 top=np.array([43,24,22]);bottom=np.array([138,85,61]); grad=top+(bottom-top)*light[...,None];grad*=1-.27*edge[...,None];arr[mask]=grad[mask].astype(np.uint8);im=Image.fromarray(arr);d=ImageDraw.Draw(im)
 oval(ix,iz+.018,.083,.123,(42,25,23));oval(ix-.049,iz+.087,.021,.025,(209,187,171));oval(ix+.060,iz-.075,.008,.010,(177,141,119))
 # lash curve with outer taper, eyebrow
 curve([(cx-s*.154,cz+.06),(cx-s*.11,cz+.153),(cx,cz+.186),(cx+s*.12,cz+.15),(cx+s*.175,cz+.067)],(55,30,26),.029)
 poly([(cx+s*.12,cz+.132),(cx+s*.207,cz+.177),(cx+s*.17,cz+.067),(cx+s*.145,cz+.027)],(55,30,26))
 curve([(cx-s*.11,2.555),(cx,2.585),(cx+s*.12,2.57)],(92,53,41),.034)
 for i in range(2):
  xx=s*(.40+i*.043);curve([(xx,2.115),(xx+s*.012,2.096)],(157,81,75),.013)
# expressive open smile with gently rounded lips and upper teeth
def shape(coords,fill):
 t=np.arange(len(coords));q=CubicSpline(t,np.array(coords),axis=0,bc_type='periodic')(np.linspace(0,len(t)-1,120));poly(q,fill)
shape([(-.126,2.012),(0,1.993),(.126,2.012),(.108,1.949),(.06,1.912),(0,1.901),(-.06,1.912),(-.108,1.949),(-.126,2.012)],(103,47,43))
shape([(-.104,1.996),(0,1.984),(.104,1.996),(.082,1.945),(0,1.916),(-.082,1.945),(-.104,1.996)],(166,66,67))
shape([(-.07,1.945),(0,1.955),(.07,1.945),(.045,1.924),(0,1.918),(-.045,1.924),(-.07,1.945)],(240,130,131))
shape([(-.098,1.996),(0,1.984),(.098,1.996),(.074,1.971),(0,1.965),(-.074,1.971),(-.098,1.996)],(255,245,230))
oval(0,2.145,.022,.010,(233,157,141))
# map projected face to spherical texture, only on front
W,H=2048,1024; u=np.linspace(0,1,W);vv=np.linspace(1,0,H); A,T=np.meshgrid(u*2*np.pi-np.pi,(1-vv)*np.pi)
# head shape: full cheeks, small chin

def headcoords(t,a):
 z=2.245+.687*np.cos(t); f=1+.045*np.exp(-((z-2.13)/.24)**2)-.09*np.exp(-((z-1.65)/.12)**2)
 x=.715*np.sin(t)*np.sin(a)*f;y=-.526*np.sin(t)*np.cos(a)
 # slightly flatten front into cheeks
 y-=.043*np.sin(t)**2*np.maximum(np.cos(a),0)**5
 return x,y,z
xx,yy,zz=headcoords(T,A); pxi=np.clip(((xx+.84)/1.68*(N-1)).astype(int),0,N-1);pzi=np.clip(((3.05-zz)/1.63*(N-1)).astype(int),0,N-1)
from scipy.ndimage import map_coordinates
coords=np.array([(3.05-zz)/1.63*(N-1),(xx+.84)/1.68*(N-1)]); face_rgb=np.asarray(im).astype(float);tex=np.stack([map_coordinates(face_rgb[:,:,i],coords,order=1,mode="nearest") for i in range(3)],-1); blend=np.clip((np.cos(A)-.09)/.34,0,1)[...,None];tex=tex*blend+base*(1-blend); face_tex=Image.fromarray(np.uint8(tex));face_tex.save(OUT/'face_texture.png')
t=np.linspace(.0001,np.pi-.0001,55); a=np.linspace(-np.pi,np.pi,97);T,A=np.meshgrid(t,a,indexing='ij');x,y,z=headcoords(T,A);p=np.stack([x,y,z],-1);add('Head_face',surf(p), 'skin',.77,np.stack([(A+np.pi)/(2*np.pi),1-T/np.pi],-1).reshape(-1,2),face_tex)
# neck + ears
ell('Neck',(0,.02,1.61),(.19,.17,.24),'skin')
for s in [-1,1]:
 ell(f'Ear_{s}',(s*.704,.025,2.20),(.145,.118,.20),'skin',s*.15)
 ell(f'Ear_inner_{s}',(s*.743,-.064,2.205),(.073,.028,.12),'ear',s*.15)
# hair cap smooth hairline + sculpted bands
phi=np.linspace(-np.pi,np.pi,141);w=np.abs(phi)
from scipy.interpolate import PchipInterpolator
hairline=PchipInterpolator([0,.10,.18,.29,.45,.65,.85,1.12,1.40,1.75,2.25,np.pi],[1.13,1.15,1.12,.93,1.01,1.22,1.43,1.63,1.85,2.12,2.35,2.43])(w)
q=np.linspace(.0001,1,55);t=q[:,None]*hairline[None,:];a=np.broadcast_to(phi,t.shape);z0=2.275; ripple=(.017*np.cos(12*a+1.6*t)+.005*np.cos(28*a-2*t))*np.sin(t)**1.4
x=(.753+ripple)*np.sin(t)*np.sin(a);y=-(.563+ripple)*np.sin(t)*np.cos(a)+.018;z=z0+(.724+ripple)*np.cos(t)
front=np.maximum(np.cos(a),0);y-=.090*np.sin(t)*front**2
add('Hair_sculpted_cap',surf(np.stack([x,y,z],-1)),'hair',.49)
# A continuous back mass with layered, softly curved locks
rings('Hair_back_mass',[(1.22,.02,.02,0,.35),(1.31,.38,.16,0,.37),(1.43,.57,.27,0,.36),(1.64,.65,.30,0,.34),(1.93,.64,.29,0,.35),(2.20,.64,.27,0,.30),(2.48,.60,.25,0,.27),(2.72,.40,.19,0,.23),(2.84,.01,.01,0,.17)],'hair',.43)
for side in [-1,1]:
 tube(f'Hair_side_lock_{side}',[(side*.51,-.25,2.64),(side*.64,-.29,2.44),(side*.69,-.27,2.18),(side*.65,-.25,1.94),(side*.58,-.21,1.79),(side*.58,-.12,1.62),(side*.61,-.035,1.47),(side*.52,.04,1.39)],[.03,.115,.111,.105,.113,.130,.09,.004],'hair',.44,.80)
 tube(f'Hair_outer_wave_{side}',[(side*.48,.21,2.61),(side*.64,.22,2.35),(side*.67,.25,2.03),(side*.62,.24,1.77),(side*.69,.25,1.56),(side*.57,.23,1.38),(side*.40,.21,1.34)],[.07,.15,.16,.17,.15,.12,.008],'hair',.45,.80)
 tube(f'Hair_back_wave_{side}',[(side*.19,.43,2.70),(side*.31,.53,2.43),(side*.34,.57,2.14),(side*.27,.59,1.90),(side*.34,.58,1.65),(side*.29,.55,1.45),(side*.12,.48,1.34)],[.04,.15,.16,.17,.16,.12,.005],'hair',.46,.52)
# body with soft flared apron dress
# Seamless blouse: blend shoulders and sleeves into a single smooth surface.
from skimage.measure import marching_cubes
step=.009
origin=np.array([-.65,-.33,.70]); end=np.array([.65,.36,1.69]); axes=[np.arange(a,b+step,step) for a,b in zip(origin,end)]
GX,GY,GZ=np.meshgrid(*axes,indexing='ij',sparse=True)
rows=np.array([[.75,.025,.025],[.80,.32,.205],[1.00,.31,.22],[1.27,.33,.225],[1.40,.345,.205],[1.46,.315,.192],[1.52,.245,.17],[1.57,.178,.145],[1.60,.08,.08],[1.62,.008,.008]])
rx=np.maximum(.005,PchipInterpolator(rows[:,0],rows[:,1])(np.clip(GZ,.75,1.62)));ry=np.maximum(.005,PchipInterpolator(rows[:,0],rows[:,2])(np.clip(GZ,.75,1.62)))
field=(np.sqrt((GX/rx)**2+((GY-.015)/ry)**2)-1)*np.minimum(rx,ry)
field=np.maximum(field,np.maximum(.75-GZ,GZ-1.62))
def softmin(a,b,k):
 h=np.maximum(k-np.abs(a-b),0)/k
 return np.minimum(a,b)-h*h*k*.25
for side in (-1,1):
 path=np.array([[side*.235,.014,1.455],[side*.302,.012,1.423],[side*.365,.008,1.365],[side*.408,.003,1.285],[side*.43,-.003,1.228]])
 radii=[.111,.116,.110,.095,.074]
 armfield=np.full(np.broadcast_shapes(GX.shape,GY.shape,GZ.shape),1.,dtype=np.float32)
 for i in range(len(path)-1):
  a=path[i];b=path[i+1];d=b-a
  dx=GX-a[0];dy=(GY-a[1])*1.07;dz=GZ-a[2]
  t=np.clip((dx*d[0]+dy*d[1]+dz*d[2])/np.dot(d,d),0,1)
  dist=np.sqrt((dx-t*d[0])**2+(dy-t*d[1])**2+(dz-t*d[2])**2)-(radii[i]+t*(radii[i+1]-radii[i]))
  armfield=np.minimum(armfield,dist)
 armfield=np.maximum(armfield,1.208-GZ)
 field=softmin(field,armfield,.105)
verts,faces,_,_=marching_cubes(field.astype(np.float32),level=0,spacing=(step,step,step),allow_degenerate=False)
m=trimesh.Trimesh(vertices=verts+origin,faces=faces,process=True)
add('Blouse_seamless_shoulders',m,'shirt',.94)
rings('Apron_skirt',[(.53,.08,.08,0,.014),(.56,.405,.27,0,.015),(.60,.46,.285,0,.015),(.73,.43,.266,0,.015),(.96,.365,.23,0,.015),(1.10,.30,.212,0,.015),(1.16,.31,.214,0,.015)],'apron')
# front apron bib sculpted panel using elliptical surface and rounded corners
# parametric grid shaped with soft rectangle profile
u=np.linspace(-1,1,45);v=np.linspace(0,1,35);U,V=np.meshgrid(u,v);z=.99+.41*V-.022*U**6; x=U*(.27-.025*V)*(1-.10*np.maximum((V-.8)/.2,0)**2);y=-.245-.020*np.cos(U*np.pi/2)+.072*U**2;add('Apron_bib',surf(np.stack([x,y,z],-1)), 'apron')
for s in [-1,1]:
 tube(f'Apron_strap_{s}',[(s*.18,-.226,1.30),(s*.19,-.208,1.45),(s*.20,-.105,1.525),(s*.20,.05,1.525),(s*.22,.17,1.43),(s*.22,.225,1.19)],[.037]*6,'apron',.82,.36)
 ell(f'Apron_button_{s}',(s*.18,-.259,1.338),(.035,.014,.035),'button',rough=.55)
 # short puff sleeves and arms relaxed, hands softly shaped
 # sleeves integrated into Blouse_seamless_shoulders
 tube(f'Arm_{s}',[(s*.43,-.004,1.25),(s*.465,-.02,1.13),(s*.49,-.065,.99),(s*.51,-.09,.91)],[.071,.077,.068,.048],'skin',.76,.95)
 ell(f'Hand_{s}',(s*.51,-.094,.91),(.081,.073,.105),'skin',s*.13)
 ell(f'Thumb_{s}',(s*.459,-.142,.94),(.040,.042,.058),'skin',-s*.28)
 # legs socks and shoes
 ell(f'Leg_{s}',(s*.172,.018,.47),(.123,.121,.225),'skin')
 rings(f'Sock_{s}',[(.18,.10,.115,s*.17,.02),(.24,.13,.13,s*.17,.02),(.35,.127,.124,s*.17,.02),(.39,.117,.116,s*.17,.02)],'sock')
 ell(f'Shoe_{s}',(s*.177,-.065,.17),(.157,.225,.125),'shoe',rough=.56)
 ell(f'Sole_{s}',(s*.177,-.072,.105),(.161,.226,.046),'dark',rough=.79)
 # collar lapels tapered soft shape
 tube(f'Collar_{s}',[(s*.025,-.169,1.574),(s*.108,-.203,1.51),(s*.17,-.222,1.47),(s*.195,-.215,1.54)],[.016,.046,.042,.01],'shirt',.8,.46)
# Folded apron hem and pleated underskirt
A=np.linspace(0,2*np.pi,129);Q=np.linspace(0,1,20);AA,QQ=np.meshgrid(A,Q);pleat=.012*np.cos(18*AA);rx=.422+.056*QQ+pleat*QQ;ry=.254+.045*QQ+pleat*QQ;Z=.575-.065*QQ+.005*np.cos(18*AA)*QQ
add('Pleated_cream_hem',surf(np.stack([rx*np.sin(AA),.015-ry*np.cos(AA),Z],-1),True),'shirt',.83)
rings('Apron_hem_binding',[(.565,.43,.267,0,.015),(.573,.448,.278,0,.015),(.590,.457,.285,0,.015),(.605,.45,.28,0,.015)],'apron2',.75)
N2=256;yy2,xx2=np.mgrid[:N2,:N2];pal=np.array([[255,239,203],[249,204,124],[249,204,124],[233,170,79]],np.uint8);gingham=Image.fromarray(pal[(xx2//43)%2+2*((yy2//43)%2)])
for side in [-1,1]:
 u=np.linspace(-1,1,40);v=np.linspace(0,1,30);U,V=np.meshgrid(u,v);x=side*.207+U*.108*(.82+.18*V);z=.705+.16*V+.035*U**4*(1-V);y=-.259+.50*x*x-.023;add(f'Gingham_pocket_{side}',surf(np.stack([x,y,z],-1)), 'apron2',.84,np.stack([(U+1)/2,V],-1).reshape(-1,2),gingham)
 tube(f'Pocket_top_seam_{side}',[(side*.207+u*.108,-.282+.5*(side*.207+u*.108)**2,.865) for u in np.linspace(-1,1,10)],[.009]*10,'apron2',.84)
 ell(f'Sleeve_cuff_{side}',(side*.43,-.006,1.221),(.083,.079,.032),'shirt',-side*.29,.94)
 tube(f'Shoe_strap_{side}',[(side*.177-.11,-.06,.245),(side*.177-.06,-.09,.282),(side*.177,-.10,.292),(side*.177+.06,-.09,.282),(side*.177+.11,-.06,.245)],[.015,.025,.025,.025,.015],'shoe',.43,.55)
 ell(f'Shoe_buckle_{side}',(side*.177+side*.078,-.107,.278),(.029,.014,.023),'button',rough=.36)
 rings(f'Sock_cuff_{side}',[(.355,.118,.115,side*.17,.02),(.362,.133,.13,side*.17,.02),(.385,.133,.13,side*.17,.02),(.399,.119,.116,side*.17,.02)],'sock',.83)
 tube(f'Bow_loop_{side}',[(side*.01,.264,1.055),(side*.13,.292,1.106),(side*.26,.276,1.13),(side*.23,.274,1.015),(side*.08,.27,1.05)],[.025,.059,.065,.061,.016],'apron2',.63,.40)
 tube(f'Bow_tail_{side}',[(side*.032,.272,1.049),(side*.12,.285,.965),(side*.19,.298,.865)],[.025,.047,.050],'apron',.72,.30)
ell('Bow_knot',(0,.291,1.054),(.055,.040,.055),'apron2',rough=.66)
# beret form, cream soft domed, slightly slouched
rings('Beret_crown',[(2.78,.49,.39,0,.035),(2.83,.60,.47,-.015,.035),(2.91,.68,.51,-.04,.045),(3.00,.72,.54,-.065,.06),(3.09,.69,.52,-.08,.08),(3.18,.56,.43,-.09,.095),(3.24,.33,.27,-.11,.11),(3.26,.10,.10,-.12,.12),(3.265,.001,.001,-.12,.12)],'hat',.8)
ell('Beret_nub',(-.12,.12,3.263),(.035,.035,.025),'hat')
# toast badge with smooth silhouette as radial contour in XZ plane, oriented front
# use sampled closed spline outline and convex dome with rounded edge
outline=np.array([[-.11,-.10],[-.115,.019],[-.135,.075],[-.108,.124],[-.047,.139],[0,.122],[.047,.139],[.108,.124],[.135,.075],[.115,.019],[.11,-.10],[.07,-.12],[-.07,-.12],[-.11,-.10]])
def badge(name,cx,cy,cz,scale,col):
 t=np.arange(len(outline)); pp=CubicSpline(t,outline,bc_type='periodic')(np.linspace(0,len(t)-1,73))*scale
 p=[]
 for rr,dd in [(0.001,-.03),(.58,-.029),(.88,-.021),(1,0),(.94,.019),(.5,.026),(.001,.026)]:
  p.append(np.stack([cx+rr*pp[:,0],np.full(len(pp),cy+dd*scale),cz+rr*pp[:,1]],-1))
 add(name,surf(np.array(p)),col,.64)
badge('Toast_badge_crust',.31,-.455,3.034,.87,'crust');badge('Toast_badge_bread',.31,-.481,3.034,.68,'bread')
for s in [-1,1]:ell(f'Badge_eye_{s}',(.31+s*.033,-.505,3.047),(.010,.007,.014),'dark')
tube('Badge_smile',[(.292,-.507,3.017),(.31,-.509,3.009),(.328,-.507,3.017)],[.006]*3,'dark')
badge('Apron_toast_crust',0,-.279,1.205,.55,'crust');badge('Apron_toast_bread',0,-.295,1.205,.43,'bread')
for side in [-1,1]: ell(f'Apron_badge_eye_{side}',(side*.021,-.310,1.218),(.006,.004,.009),'dark')
tube('Apron_badge_smile',[(-.011,-.311,1.193),(0,-.312,1.188),(.011,-.311,1.193)],[.004]*3,'dark')
# ensure consistent outward normals for ring/parametric surfaces; render double sided
for n,m,c,tex in parts:
 if m.volume<0:m.invert()
 # equalize normals across coincident seam vertices
 v=np.round(m.vertices,6);_,inv=np.unique(v,axis=0,return_inverse=True); vn=np.array(m.vertex_normals); acc=np.zeros((inv.max()+1,3));np.add.at(acc,inv,vn); acc/=np.maximum(np.linalg.norm(acc,axis=1,keepdims=True),1e-8);m.vertex_normals=acc[inv]
export_scene=scene.copy();export_scene.apply_transform(trimesh.transformations.rotation_matrix(-np.pi/2,[1,0,0]));export_scene.export(OUT/'BasakToast_Girl_v4.glb')
print('parts',len(parts),'triangles',sum(len(m.faces) for _,m,_,_ in parts))
# vtk render actual meshes, orthographic front and 3/4 view
import vtk
from vtk.util.numpy_support import numpy_to_vtk,numpy_to_vtkIdTypeArray
ren=vtk.vtkRenderer();ren.SetBackground(.965,.902,.85);ren.SetBackground2(.99,.955,.91);ren.GradientBackgroundOn()
win=vtk.vtkRenderWindow();win.SetOffScreenRendering(1);win.SetSize(960,1100);win.SetMultiSamples(8);win.AddRenderer(ren)
for name,m,c,tex in parts:
 pd=vtk.vtkPolyData();pts=vtk.vtkPoints();pts.SetData(numpy_to_vtk(np.asarray(m.vertices),deep=1));pd.SetPoints(pts);cell=vtk.vtkCellArray();f=np.asarray(m.faces,dtype=np.int64);cell.SetData(numpy_to_vtkIdTypeArray(np.arange(0,3*(len(f)+1),3,dtype=np.int64),deep=1),numpy_to_vtkIdTypeArray(f.ravel(),deep=1));pd.SetPolys(cell)
 norms=numpy_to_vtk(np.asarray(m.vertex_normals),deep=1);norms.SetName('Normals');pd.GetPointData().SetNormals(norms)
 mapper=vtk.vtkPolyDataMapper();mapper.SetInputData(pd);act=vtk.vtkActor();act.SetMapper(mapper);pr=act.GetProperty();pr.SetInterpolationToPhong();pr.SetAmbient(.63 if c in ('skin','ear') else .49);pr.SetDiffuse(.40 if c in ('skin','ear') else .56);pr.SetSpecular(0.0 if c in ('skin','ear') else (.10 if 'Hair' in name else .055));pr.SetSpecularPower(26);pr.SetColor(*(np.array(rgba(c)[:3])/255))
 if tex is not None:
  uv=numpy_to_vtk(np.asarray(m.visual.uv),deep=1);pd.GetPointData().SetTCoords(uv);ar=np.asarray(tex)[::-1].copy();img=vtk.vtkImageData();img.SetDimensions(ar.shape[1],ar.shape[0],1);img.GetPointData().SetScalars(numpy_to_vtk(ar.reshape(-1,3),deep=1,array_type=vtk.VTK_UNSIGNED_CHAR));tx=vtk.vtkTexture();tx.SetInputData(img);tx.InterpolateOn();act.SetTexture(tx);pr.SetColor(1,1,1)
 ren.AddActor(act)
# studio lights
ren.AutomaticLightCreationOff()
for pos,intensity,col in [((-3,-5,6),.66,(1,.97,.94)),((4,-2,3),.49,(.94,.96,1)),((0,3,5),.32,(1,.94,.88)),((0,-6,.8),.26,(1,.98,.96))]:
 l=vtk.vtkLight();l.SetLightTypeToSceneLight();l.SetPosition(*pos);l.SetFocalPoint(0,0,1.7);l.SetColor(*col);l.SetIntensity(intensity);ren.AddLight(l)
cam=ren.GetActiveCamera();cam.ParallelProjectionOn();cam.SetParallelScale(1.83);cam.SetFocalPoint(0,0,1.65);cam.SetViewUp(0,0,1)
for label,pos in [('front',(0,-8,2.00)),('threequarter',(4,-7,2.40)),('back',(3,7,2.4))]:
 cam.SetPosition(*pos);ren.ResetCameraClippingRange();win.Render();w=vtk.vtkWindowToImageFilter();w.SetInput(win);w.Update();writer=vtk.vtkPNGWriter();writer.SetFileName(str(OUT/f'{label}.png'));writer.SetInputConnection(w.GetOutputPort());writer.Write()
