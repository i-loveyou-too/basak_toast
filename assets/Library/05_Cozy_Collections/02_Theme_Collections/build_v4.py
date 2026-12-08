from pathlib import Path
import numpy as np, trimesh, math, json
out=Path(__file__).parent
s=(out/'mesh_base.py').read_text()
exec(s.split('# appliance')[0])

for k,h in {'ivory':'#FFF5DF','pink':'#DFA59B','mint':'#B1C5AB','glass':'#95B4B5','leaf':'#72976A','leaf2':'#A1B879','soil':'#8F6951','tire':'#48443F','screen':'#344C50','sky':'#BDD9DB','linen':'#E8D5B7','brown':'#76523F','lettuce':'#90AF69','patty':'#925C40'}.items():
 colors[k]=(h,0,.58); materials[k]=PBRMaterial(name=k,baseColorFactor=(*[int(h[i:i+2],16) for i in (1,3,5)],255),metallicFactor=0,roughnessFactor=.58)
manifest={}
def reset():
 global scene,objs
 scene=trimesh.Scene();objs=[]
def save(name):
 e=scene.copy();e.apply_transform(trimesh.transformations.rotation_matrix(-math.pi/2,[1,0,0]));p=out/(name+'.glb');p.write_bytes(e.export(file_type='glb',include_normals=True));r=trimesh.load(p,force='scene');assert len(r.geometry)>0
 manifest[name]={'objects':len(objs),'triangles':sum(len(m.faces) for _,m,_ in objs),'bounds':scene.bounds.tolist()};print(name,manifest[name],flush=True)
 import vtk
 from vtk.util.numpy_support import numpy_to_vtk,numpy_to_vtkIdTypeArray
 rr=vtk.vtkRenderer();rr.SetBackground(.97,.94,.88)
 for label,m,mat in objs:
  pts=vtk.vtkPoints();pts.SetData(numpy_to_vtk(np.asarray(m.vertices),deep=True));cells=vtk.vtkCellArray();f=np.asarray(m.faces,dtype=np.int64);cells.SetData(numpy_to_vtkIdTypeArray(np.arange(0,3*len(f)+1,3,dtype=np.int64),deep=True),numpy_to_vtkIdTypeArray(f.ravel(),deep=True));poly=vtk.vtkPolyData();poly.SetPoints(pts);poly.SetPolys(cells);norm=vtk.vtkPolyDataNormals();norm.SetInputData(poly);norm.SetFeatureAngle(55);norm.SplittingOn();mapper=vtk.vtkPolyDataMapper();mapper.SetInputConnection(norm.GetOutputPort());a=vtk.vtkActor();a.SetMapper(mapper);p=a.GetProperty();h,metal,rough=colors[mat];p.SetColor(*[int(h[i:i+2],16)/255 for i in (1,3,5)]);p.SetInterpolationToPhong();p.SetAmbient(.28);p.SetDiffuse(.74);p.SetSpecular(.16 if not metal else .30);p.SetSpecularPower(28);rr.AddActor(a)
 lo,hi=scene.bounds;center=(lo+hi)/2;span=max(hi-lo);floor=vtk.vtkPlaneSource();z=lo[2]-.012;floor.SetOrigin(-80,-80,z);floor.SetPoint1(80,-80,z);floor.SetPoint2(-80,80,z);fm=vtk.vtkPolyDataMapper();fm.SetInputConnection(floor.GetOutputPort());fa=vtk.vtkActor();fa.SetMapper(fm);fa.GetProperty().SetColor(.96,.92,.85);fa.GetProperty().SetAmbient(.65);rr.AddActor(fa)
 for off,intensity in [((-4,-6,9),.86),((5,4,7),.35),((0,5,9),.18)]:
  light=vtk.vtkLight();light.SetLightTypeToSceneLight();light.SetPosition(*(center+np.array(off)*span/5));light.SetFocalPoint(*center);light.SetIntensity(intensity);rr.AddLight(light)
 cam=rr.GetActiveCamera();cam.SetPosition(*(center+np.array([.95,-1.55,1.28])*span));cam.SetFocalPoint(*center);cam.SetViewUp(0,0,1);cam.ParallelProjectionOn();direction=np.array([.95,-1.55,1.28]);direction/=np.linalg.norm(direction);right=np.cross([0,0,1],direction);right/=np.linalg.norm(right);up=np.cross(direction,right);verts=np.concatenate([m.vertices for _,m,_ in objs])-center;cam.SetParallelScale(1.13*max(np.max(np.abs(verts@up)),np.max(np.abs(verts@right))*900/1200));rr.ResetCameraClippingRange()
 if hasattr(rr,'SetUseSSAO'):rr.SetUseSSAO(True);rr.SetSSAORadius(span*.035);rr.SetSSAOBias(.01);rr.SetSSAOKernelSize(64)
 win=vtk.vtkRenderWindow();win.SetOffScreenRendering(1);win.SetSize(1200,900);win.SetMultiSamples(0);win.AddRenderer(rr);win.Render();cap=vtk.vtkWindowToImageFilter();cap.SetInput(win);cap.Update();w=vtk.vtkPNGWriter();w.SetFileName(str(out/(name+'.png')));w.SetInputConnection(cap.GetOutputPort());w.Write();win.Finalize()
from collections import defaultdict
for k,h in {'berrydark':'#A74F62','berry':'#D66B78','blush':'#F2B7B7','rosewood':'#C88C80','seed':'#F9E2A6','moss':'#799669','forest':'#567F65','mushroom':'#C58067','honey':'#DF9B45','gold':'#E7B65E'}.items():
 colors[k]=(h,0,.57);materials[k]=PBRMaterial(name=k,baseColorFactor=(*[int(h[i:i+2],16) for i in (1,3,5)],255),metallicFactor=0,roughnessFactor=.57)
def stem(n,x,y,z,h,mat='wood'):cyl(n,.075,h,x,y,z+h/2,mat)
def table(n,x,y,r=.68,mat='woodlight',leg='wood'):
 cyl(n+'_foot',r*.65,.13,x,y,.065,leg);cyl(n+'_stem',.14,.87,x,y,.54,leg);cyl(n+'_top',r,.16,x,y,1.04,mat);ell(n+'_rim',x,y,1.045,[r,r,.10],mat)
def stool(n,x,y,mat='sage'):
 for i in range(3):
  a=2*math.pi*i/3;box(n+'_leg'+str(i),.12,.12,.52,x+.25*math.cos(a),y+.25*math.sin(a),.27,'wood',.05,.04)
 ell(n+'_seat',x,y,.60,[.43,.43,.13],mat)
def berry(n,x,y,z,s=1):
 m=trimesh.creation.icosphere(subdivisions=3);v=m.vertices.copy();v[:,:2]*=(.78+.22*v[:,2,None]);m.vertices=v*np.array([.36,.32,.40])*s+[x,y,z];m.fix_normals();add(n+'_fruit',m,'berry')
 for i in range(5):
  a=i*2*math.pi/5;ell(n+'_leaf'+str(i),x+.13*s*math.cos(a),y+.13*s*math.sin(a),z+.33*s,[.15*s,.10*s,.047*s],'leaf')
 stem(n+'_stem',x,y,z+.33*s,.10*s,'forest')
 for j,zz in enumerate([-.18,-.03,.13]):
  for i in range(9):
   a=2*math.pi*(i+j*.5)/9;rad=math.sqrt(1-(zz/.4)**2)*(.78+.22*zz/.4);ell(n+f'_seed{j}_{i}',x+.36*rad*s*math.cos(a),y+.32*rad*s*math.sin(a),z+zz*s,[.021*s,.021*s,.030*s],'seed')
def booth(n,x,y,seat,back,base):
 box(n+'_base',2.45,.91,.47,x,y,.31,base,.22,.12)
 for i in [-.6,.6]:box(n+'_cushion'+str(i),1.16,.93,.25,x+i,y-.04,.64,seat,.24,.11)
 box(n+'_back',2.45,.31,.91,x,y+.43,1.00,back,.27,.15)
 for i in [-1,1]:box(n+'_arm'+str(i),.24,.95,.45,x+i*1.17,y,.72,back,.12,.10)
 for i in [-.85,.85]:
  for j in [-.29,.29]:box(n+'_foot'+str(i)+str(j),.16,.16,.14,x+i,y+j,.07,'wood',.06,.05)
def flower(n,x,y,z,mat='blush',s=1):
 for i in range(5):
  a=i*2*math.pi/5;ell(n+'_petal'+str(i),x+.115*s*math.cos(a),y+.115*s*math.sin(a),z,[.105*s,.105*s,.045*s],mat)
 ell(n+'_center',x,y,z+.025*s,[.08*s,.08*s,.045*s],'butter')
def sign(n,x,y,mat='wood',panel='cream',accent='forest'):
 for i in [-.38,.38]:box(n+'_leg'+str(i),.10,.15,.98,x+i,y,.5,mat,.04,.025)
 box(n+'_frame',.96,.20,1.05,x,y,1.00,mat,.14,.06);box(n+'_panel',.78,.045,.83,x,y-.12,1,panel,.10,.02)
 for i,w in enumerate([.47,.53,.35]):box(n+'_line'+str(i),w,.025,.045,x,y-.145,.97-i*.13,accent,.02,.008)
def plant(n,x,y,s=1,mat='red'):
 cyl(n+'_pot',.24*s,.35*s,x,y,.175*s,mat);cyl(n+'_lip',.27*s,.075*s,x,y,.34*s,'cream');cyl(n+'_soil',.20*s,.03*s,x,y,.385*s,'soil')
 for i in range(7):
  a=i*2.4;ell(n+'_leaf'+str(i),x+math.cos(a)*.14*s,y+math.sin(a)*.14*s,(.57+.05*(i%3))*s,[.17*s,.12*s,.25*s],'leaf' if i%2 else 'leaf2')
def individual(theme):
 folder=out/'individual'/theme;folder.mkdir(parents=True,exist_ok=True);groups=defaultdict(list)
 for n,m,mat in objs:groups[n.split('_')[0]].append((n,m))
 for name,items in groups.items():
  b=np.array([m.bounds for n,m in items]);lo=b[:,0].min(0);hi=b[:,1].max(0);offset=np.r_[(lo[:2]+hi[:2])/2,lo[2]];a=trimesh.Scene()
  for n,m in items:
   m=m.copy();m.apply_translation(-offset);a.add_geometry(m,node_name=n,geom_name=n)
  a.apply_transform(trimesh.transformations.rotation_matrix(-math.pi/2,[1,0,0]));p=folder/(name+'.glb');p.write_bytes(a.export(file_type='glb',include_normals=True));assert len(trimesh.load(p,force='scene').geometry)==len(items)
 manifest[theme]['individual_assets']=list(groups)
 # check bounding-box intersections between furniture pieces (intentional joins are within an asset)
 bounds={n:np.array([m.bounds for _,m in items]) for n,items in groups.items()};bounds={n:np.stack([b[:,0].min(0),b[:,1].max(0)]) for n,b in bounds.items()}; clashes=[]
 for i,(n,a) in enumerate(bounds.items()):
  for k,b in list(bounds.items())[i+1:]:
   if np.all(np.minimum(a[1],b[1])-np.maximum(a[0],b[0])>0.015):clashes.append([n,k])
 manifest[theme]['bounds_overlap_candidates']=clashes
 print('individual',theme,len(groups),clashes,flush=True)
def finish(n):save(n);individual(n)
reset()
booth('BerryBooth',-1.5,1.15,'blush','cream','rosewood')
for i,x in enumerate([-2.12,-.88]):
 ell('BerryBooth_pillow'+str(i),x,1.28,1.03,[.28,.16,.28],'berry');ell('BerryBooth_leaf'+str(i),x,1.21,1.25,[.15,.07,.05],'leaf')
table('PetalTable',-1.55,-.75,.65,'cream','rosewood')
for i in range(8):
 a=i*math.pi/4;ell('PetalTable_petals'+str(i),-1.55+.59*math.cos(a),-.75+.59*math.sin(a),1.045,[.19,.19,.08],'cream')
flower('PetalTable_flower',-1.55,-.75,1.16,'blush',.65)
stool('RoseStool',.04,-.95,'blush')
cyl('BerryLamp_base',.37,.13,1.38,1.17,.065,'rosewood');stem('BerryLamp_pole',1.38,1.17,.13,1.40,'wood');berry('BerryLamp_shade',1.38,1.17,1.69,1.26);ell('BerryLamp_glow',1.38,1.17,1.36,[.23,.23,.07],'ivory')
sign('BerryMenu',2.7,1.00,'rosewood','cream','berrydark');ell('BerryMenu_icon',2.7,.85,1.24,[.15,.035,.16],'berry');ell('BerryMenu_leaf',2.7,.82,1.38,[.12,.023,.045],'leaf')
box('BerryBag_bag',.74,.43,.85,1.35,-.93,.425,'blush',.11,.065)
for y in [-1.06,-.80]:tube('BerryBag_handle'+str(y),[(1.14,y,.80),(1.14,y,1.05),(1.56,y,1.05),(1.56,y,.80)],.035,'cream')
ell('BerryBag_logo',1.35,-1.155,.47,[.14,.025,.16],'berry');ell('BerryBag_leaf',1.35,-1.18,.59,[.10,.025,.04],'leaf');box('BerryBox_box',.73,.62,.30,2.30,-.93,.15,'cream',.12,.05);box('BerryBox_lid',.77,.66,.10,2.30,-.93,.33,'berry',.14,.04)
plant('RosePlant',3.25,-.63,.80,'blush');finish('01_Strawberry_Cafe')
reset()
booth('ForestBooth',-1.55,1.15,'moss','sage','wood')
for i,x in enumerate([-2.18,-.91]):
 ell('ForestBooth_leafPillow'+str(i),x,1.27,1.02,[.29,.16,.26],'forest');tube('ForestBooth_vein'+str(i),[(x-.15,1.12,.88),(x,1.10,1.02),(x+.14,1.12,1.14)],.016,'mint')
table('ForestTable',-1.5,-.65,.68,'woodlight','wood');stool('MossStool',.02,-.97,'moss')
cyl('MushroomLamp_base',.40,.13,1.05,1.18,.065,'wood');stem('MushroomLamp_stem',1.05,1.18,.13,1.18,'cream');ell('MushroomLamp_cap',1.05,1.18,1.53,[.59,.59,.37],'mushroom');ell('MushroomLamp_diffuser',1.05,1.18,1.36,[.47,.47,.11],'ivory')
for i in range(6):
 a=i*2.4;rad=.30 if i%2 else .40;z=1.53+.37*math.sqrt(1-(rad/.59)**2);ell('MushroomLamp_spot'+str(i),1.05+rad*math.cos(a),1.18+rad*math.sin(a),z,[.065,.065,.025],'cream')
for x in [2.04,3.03]:box('ForestShelf_side'+str(x),.13,.63,1.97,x,1.14,1.02,'wood',.06,.045)
for i in range(3):box('ForestShelf_shelf'+str(i),1.10,.73,.13,2.535,1.14,.22+.64*i,'woodlight',.11,.05)
box('ForestShelf_top',1.22,.76,.20,2.535,1.14,2.05,'sage',.14,.08)
for i in range(3):box('ForestShelf_book'+str(i),.14,.36,.35+i*.03,2.25+i*.18,1.11,1.73,['red','cream','moss'][i],.035,.015)
for i in range(2):cyl('ForestShelf_mug'+str(i),.14,.22,2.32+i*.42,1.1,.41,'cream')
plant('ForestPlanter',1.23,-.80,1.25,'sage');sign('ForestMenu',2.69,-.78);ell('ForestMenu_leaf',2.69,-.92,1.29,[.16,.025,.08],'leaf');finish('02_Woodland_Cafe')
reset()
booth('ButterBooth',-1.55,1.15,'butter','cream','woodlight')
for i,x in enumerate([-2.16,-.94]):
 box('ButterBooth_toastPillow'+str(i),.49,.22,.48,x,1.26,1.04,'crust',.17,.10);box('ButterBooth_crumb'+str(i),.37,.035,.36,x,1.137,1.04,'crumb',.13,.015)
table('ToastTable',-1.55,-.65,.69);box('ToastTable_coaster',.38,.38,.045,-1.55,-.65,1.16,'cream',.1,.02);stool('ButterStool',-.01,-.94,'butter')
box('RetroToaster_body',1.03,.70,.74,1.10,-.76,.45,'butter',.22,.16);box('RetroToaster_top',.94,.63,.10,1.1,-.76,.84,'steel',.16,.04)
for i in [-.18,.18]:box('RetroToaster_slot'+str(i),.09,.48,.016,1.1+i,-.76,.898,'iron',.043,.005)
box('RetroToaster_toast',.14,.40,.36,.92,-.76,1.02,'crust',.06,.06);box('RetroToaster_lever',.24,.12,.10,1.64,-.76,.58,'sage',.055,.04);ell('RetroToaster_knob',1.10,-1.12,.40,[.11,.05,.11],'cream')
box('DisplayCase_base',2.04,.90,.23,1.64,1.15,.115,'woodlight',.16,.08)
for x in [.71,2.57]:
 for y in [.75,1.55]:box('DisplayCase_post'+str(x)+str(y),.075,.075,1.06,x,y,.72,'wood',.03,.02)
for z in [.65,1.20]:box('DisplayCase_shelf'+str(z),1.94,.85,.08,1.64,1.15,z,'cream',.12,.03)
for z in [.24,.69]:
 for i in range(3):
  x=1.01+i*.61;box('DisplayCase_pastry'+str(z)+str(i),.42,.37,.19,x,1.15,z+.095,'crust',.14,.07);box('DisplayCase_face'+str(z)+str(i),.33,.29,.045,x,1.15,z+.19,'toast',.10,.02)
box('DisplayCase_header',1.98,.12,.15,1.64,.73,1.26,'butter',.07,.04);box('DisplayCase_badge',.56,.05,.10,1.64,.65,1.26,'cream',.04,.02)
sign('ToastMenu',2.83,-.82,'wood','cream','wood');box('ToastMenu_logo',.43,.04,.37,2.83,-.95,1.25,'crust',.13,.018);box('ToastMenu_crumb',.33,.025,.28,2.83,-.98,1.25,'crumb',.10,.012)
plant('ButterPlant',3.4,.38,.72,'butter');finish('03_Butter_Bakery')
reset()
box('GardenBench_seat',2.18,.65,.18,-1.62,1.25,.68,'woodlight',.15,.07);box('GardenBench_back',2.18,.16,.56,-1.62,1.52,1.10,'sage',.15,.06)
for x in [-2.40,-.84]:
 for y in [1.05,1.45]:box('GardenBench_leg'+str(x)+str(y),.14,.14,.60,x,y,.32,'wood',.05,.04)
for x in [-2.58,-.66]:tube('GardenBench_arm'+str(x),[(x,.98,.68),(x,.98,1.0),(x,1.50,1.0)],.07,'wood')
table('PatioTable',-1.62,-.9,.64);stem('PatioTable_pole',-1.62,-.9,1.14,1.48,'wood')
for i in range(10):
 a0=i*2*math.pi/10;a1=(i+1)*2*math.pi/10;angs=np.linspace(a0,a1,9);v=[]
 for zoff in [0,-.04]:
  for r in [.018,.35,.78,1.02]:
   for a in angs:v.append([-1.62+r*math.cos(a),-.9+r*math.sin(a),2.68-.45*(r/1.02)**1.35+zoff])
 f=[];n=9;N=36
 for off in [0,N]:
  for j in range(3):
   for k in range(8):
    q=off+j*n+k;f.extend([(q,q+1,q+n+1),(q,q+n+1,q+n)])
 for j in [0,3]:
  for k in range(8):q=j*n+k;f.extend([(q,q+1,q+1+N),(q,q+1+N,q+N)])
 for k in [0,8]:
  for j in range(3):q=j*n+k;f.extend([(q,q+n,q+n+N),(q,q+n+N,q+N)])
 m=trimesh.Trimesh(v,f,process=True);m.fix_normals();add('PatioTable_canopy'+str(i),m,'cream' if i%2 else 'sage')
ell('PatioTable_finial',-1.62,-.9,2.70,[.075,.075,.09],'wood');stool('PatioStool',.0,-.95,'sage')
box('FlowerTrough_base',1.52,.59,.44,1.35,1.18,.22,'sage',.13,.07);box('FlowerTrough_soil',1.32,.40,.04,1.35,1.18,.45,'soil',.10,.015)
for i in range(5):
 x=.81+i*.27;stem('FlowerTrough_stem'+str(i),x,1.18,.46,.30+.06*(i%2),'leaf');flower('FlowerTrough_bloom'+str(i),x,1.18,.78+.06*(i%2),['blush','cream','butter'][i%3],.82)
cyl('StreetLamp_base',.33,.16,2.98,1.18,.08,'wood');stem('StreetLamp_pole',2.98,1.18,.16,1.72,'forest');box('StreetLamp_lantern',.44,.44,.48,2.98,1.18,1.99,'ivory',.08,.05);box('StreetLamp_roof',.60,.60,.15,2.98,1.18,2.27,'forest',.13,.06)
for dx in [-.205,.205]:
 for dy in [-.205,.205]:box('StreetLamp_frame'+str(dx)+str(dy),.045,.045,.48,2.98+dx,1.18+dy,1.99,'forest',.02,.012)
box('PickupStand_base',1.43,.73,.82,1.67,-.74,.41,'sage',.18,.09);box('PickupStand_top',1.55,.86,.15,1.67,-.74,.89,'woodlight',.15,.06);box('PickupStand_sign',1.08,.065,.28,1.67,-1.13,.52,'cream',.07,.025)
for i in range(2):box('PickupStand_bag'+str(i),.38,.30,.43,1.36+i*.58,-.72,1.19,'linen',.06,.035)
plant('PatioPlant',3.02,-.86,.92,'red');finish('04_Garden_Patio')
(out/'manifest.json').write_text(json.dumps(manifest,indent=2))
