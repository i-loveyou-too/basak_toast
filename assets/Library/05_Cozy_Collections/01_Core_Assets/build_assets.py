from pathlib import Path
import numpy as np, trimesh, math, json
out=Path(__file__).parent
s=(out/'kitchen_base.py').read_text()
exec(s.split('# export glTF Y-up')[0].replace('[-.78,.12,1.02]','[-.73,.035,.80]').replace('1.075,.91,.79,.20','1.075,.91,.68,.20').replace('.77,.64,.125,-1.75,-.78','.77,.54,.125,-1.75,-.73').replace('rng.uniform(-.25,.25)','rng.uniform(-.20,.20)').replace('-1.75+x,-.78+y','-1.75+x,-.73+y'))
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
ms=sorted([m.bounds for n,m,c in objs if n.startswith('Egg_Mold_') and 'Handle' not in n],key=lambda b:b[0,1]);gap=[float(b[0,1]-a[1,1]) for a,b in zip(ms,ms[1:])];assert min(gap)>.08;assert ms[0][0,1]>-1.135 and ms[-1][1,1]<1.255
save('01_Kitchen')
def plant(n,x,y,z,s=1):
 cyl(n+'_pot',.23*s,.32*s,x,y,z+.16*s,'red');cyl(n+'_lip',.26*s,.075*s,x,y,z+.31*s,'cream');cyl(n+'_soil',.20*s,.025*s,x,y,z+.355*s,'soil')
 for i in range(7):
  a=i*2.4;ell(n+'_leaf'+str(i),x+math.cos(a)*.14*s,y+math.sin(a)*.14*s,z+(.52+.05*(i%3))*s,[.17*s,.12*s,.23*s],'leaf' if i%2 else 'leaf2')
def chair(n,x,y,z=0,back=1):
 for i,dx in enumerate([-.33,.33]):
  for j,dy in enumerate([-.30,.30]):box(n+f'_leg{i}{j}',.13,.13,.64,x+dx,y+dy,z+.33,'wood',.06,.045)
 box(n+'_seat',.90,.84,.19,x,y,z+.72,'sage',.20,.085);box(n+'_back',.87,.16,.58,x,y+back*.36,z+1.18,'cream',.18,.07)
def table(n,x,y,z=0):
 for i,dx in enumerate([-.61,.61]):
  for j,dy in enumerate([-.41,.41]):box(n+f'_leg{i}{j}',.17,.17,1.15,x+dx,y+dy,z+.57,'wood',.07,.055)
 box(n+'_top',1.65,1.24,.20,x,y,z+1.22,'woodlight',.24,.09)
def bread(n,x,y,z,kind='crumb',w=.8,d=.8,h=.22):
 bread_piece(n+'_crust',w,d,h,x,y,z,'crust',.21,.085);bread_piece(n+'_face',w*.86,d*.86,.05,x,y,z+h/2,kind,.17,.02)
reset()
for i,(lab,w,d,h) in enumerate([('Classic',.85,.84,.22),('Thin',.90,.84,.12),('Brioche',.93,.87,.32)]):
 x=-2.6+i*1.2;cyl(lab+'_plate',.52,.08,x,1.4,.06,'ivory');bread(lab,x,1.4,.13+h/2,'crumb' if i!=2 else 'toast',w,d,h)
for i in range(3):bread('ToastStack'+str(i),1.1,1.4,.13+i*.19,'toast')
cyl('Sandwich_plate',.64,.08,2.65,1.4,.06,'ivory');bread('Sandwich_bottom',2.65,1.4,.22,'toast',.9,.85);box('Sandwich_egg',.79,.76,.13,2.65,1.4,.40,'egg',.13,.05);box('Sandwich_ham',.83,.79,.07,2.65,1.4,.50,'ham',.18,.03);box('Sandwich_cheese',.85,.82,.04,2.65,1.4,.56,'cheese',.10,.015);bread('Sandwich_top',2.65,1.4,.70,'toast',.9,.85)
for i,(n,mat) in enumerate([('Hashbrown','toast'),('Bulgogi','patty'),('Cabbage','lettuce'),('Ham','ham'),('Cheese','cheese')]):
 x=-2.6+i*1.30;box(n+'_tray',1.12,.87,.15,x,-.05,.10,'cream',.18,.055)
 if n in ['Hashbrown','Ham','Cheese']:
  for j in range(3):box(n+str(j),.72,.57,.09 if n=='Hashbrown' else .04,x+.03*j,-.05,.22+j*.075,mat,.12,.018)
 else:
  for j in range(8):ell(n+str(j),x+(.17*(j%4)-.25),-.16+.20*(j//4),.23+.025*(j%3),[.17,.13,.065],mat)
for i,(mat,x) in enumerate([('red',-2.6),('butter',-1.85),('cream',-1.1)]):
 box('Bottle'+str(i),.48,.46,.72,x,-1.55,.39,mat,.22,.18);cyl('BottleCap'+str(i),.13,.11,x,-1.55,.81,'ivory');ell('BottleTip'+str(i),x,-1.55,.94,[.065,.065,.13],'ivory')
cyl('Mix_Jug',.39,.76,-.12,-1.55,.41,'cream');cyl('Mix_Egg_Surface',.34,.028,-.12,-1.55,.80,'egg');tube('Mix_Handle',[(.25,-1.55,.67),(.52,-1.55,.65),(.54,-1.55,.30),(.25,-1.55,.25)],.065,'sage')
box('Takeaway_Box',1.05,.83,.43,1.00,-1.55,.24,'cream',.16,.08);box('Takeaway_Lid',1.12,.89,.12,1,-1.55,.48,'butter',.18,.05);box('Paper_Bag',.78,.43,.94,2.23,-1.55,.49,'linen',.10,.07)
for y in [-1.70,-1.40]:tube('Bag_Handle'+str(y),[(1.98,y,.89),(1.98,y,1.16),(2.48,y,1.16),(2.48,y,.89)],.035,'brown')
plant('Counter_plant',3.1,-1.45,0,.8);save('02_Food_Tools')
reset()
box('Chassis',6.85,2.72,.36,0,0,.74,'dark',.23,.14);box('Cabin_lower',2.25,2.65,1.12,-2.22,0,1.39,'butter',.38,.23);box('Cabin_upper',1.65,2.49,1.06,-2.03,0,2.30,'cream',.38,.28);box('Windshield',.12,2.04,.76,-2.86,0,2.36,'glass',.22,.05)
for side in [-1,1]:
 box('Cab_window'+str(side),1.13,.08,.70,-2.06,side*1.25,2.36,'glass',.18,.035);box('Cab_door'+str(side),1.40,.075,.86,-2.02,side*1.32,1.46,'butter',.14,.03);box('Door_handle'+str(side),.26,.08,.075,-1.67,side*1.38,1.68,'edge',.035,.025)
for x in [-2.30,2.23]:
 for y in [-1.40,1.40]:
  cyl('Wheel'+str(x)+str(y),.63,.37,x,y,.64,'tire','y');cyl('Hub'+str(x)+str(y),.30,.10,x,y+np.sign(y)*.205,.64,'cream','y');cyl('HubDot'+str(x)+str(y),.13,.12,x,y+np.sign(y)*.245,.64,'sage','y')
box('Front_bumper',.24,2.59,.27,-3.37,0,.88,'cream',.12,.10)
for y in [-.83,.83]:ell('Headlight'+str(y),-3.34,y,1.35,[.10,.26,.24],'ivory')
box('CounterBase',4.13,2.76,1.18,.96,0,1.34,'butter',.24,.11);box('BackWall',4.08,.17,1.96,.96,1.27,2.68,'cream',.10,.05)
for x in [-.99,2.93]:box('EndWall'+str(x),.18,2.62,1.92,x,0,2.66,'cream',.08,.06)
box('Roof',4.30,2.85,.30,.96,0,3.69,'butter',.35,.13);box('Serving_Counter',4.10,.78,.18,.96,-1.47,2.00,'woodlight',.19,.08);box('Internal_Griddle',2.35,.90,.23,.7,.53,2.02,'iron',.12,.07);box('Internal_Prep',1.15,.76,.12,2.45,.57,2.01,'woodlight',.13,.05)
for i in range(8):
 x=-.85+i*.52;box('Awning'+str(i),.53,1.08,.17,x,-1.73,3.56,'cream' if i%2 else 'butter',.08,.07);ell('Scallop'+str(i),x,-2.23,3.48,[.26,.10,.14],'cream' if i%2 else 'butter')
box('Sign',2.15,.15,.64,.95,-.05,4.07,'cream',.25,.07);box('Toast_Icon',.45,.10,.43,.95,-.15,4.07,'crust',.14,.04);box('Toast_Face',.33,.035,.30,.95,-.215,4.07,'crumb',.10,.015)
for x in [-.35,2.25]:ell('SignDot'+str(x),x,-.15,4.07,[.07,.035,.07],'sage')
save('03_Food_Truck')
reset()
box('Shop_Floor',8.5,6.4,.30,0,0,.15,'woodlight',.25,.10)
for j in range(9):box('Floor_Seam'+str(j),8.12,.023,.007,0,-2.75+j*.68,.304,'wood',.01,.002)
box('Back_Wall',8.4,.25,3.25,0,3.03,1.90,'cream',.13,.09);box('Left_Wall',.25,6.05,3.25,-4.08,0,1.90,'cream',.13,.09);box('Back_Wainscot',8.12,.09,.85,0,2.86,.76,'sage',.05,.03);box('Left_Wainscot',.09,5.8,.85,-3.92,0,.76,'sage',.05,.03)
for x in [-2.7,0,2.7]:
 box('Window_Frame'+str(x),2.03,.16,1.56,x,2.83,2.29,'wood',.16,.07);box('Window_Glass'+str(x),1.77,.08,1.29,x,2.71,2.29,'sky',.10,.03);box('Window_Mullion'+str(x),.085,.10,1.29,x,2.64,2.29,'cream',.04,.025)
box('Counter_Base',4.32,.80,1.10,-1.15,.82,.85,'sage',.18,.09);box('Counter_Top',4.58,.99,.19,-1.15,.82,1.48,'woodlight',.19,.08)
for i in range(7):box('Counter_Flute'+str(i),.10,.04,.81,-3.03+i*.62,.40,.88,'mint',.04,.018)
box('Kitchen_Backbench',4.42,.86,.97,-1.1,2.39,.80,'cream',.12,.06);box('Kitchen_Top',4.50,.92,.15,-1.1,2.39,1.35,'woodlight',.11,.05);box('Kitchen_Griddle',2.27,.76,.19,-1.62,2.38,1.52,'iron',.12,.06);box('Kitchen_Prep',1.12,.70,.10,.26,2.38,1.49,'wood',.12,.04)
for i,(x,y) in enumerate([(2.65,1.15),(-1.90,-1.65),(1.65,-1.65)]):
 table('Dining'+str(i),x,y,.30);chair('Chair'+str(i)+'A',x,y-.93,.30,-1);chair('Chair'+str(i)+'B',x,y+.93,.30);cyl('TablePlate'+str(i),.30,.05,x,y,1.64,'ivory')
plant('CornerPlant',3.60,2.42,.30,1.2);plant('EntrancePlant',-3.42,-2.35,.30,1.35)
for i,x in enumerate([-2.6,0,2.6]):
 tube('PendantWire'+str(i),[(x,.1,3.7),(x,.1,3.12)],.025,'brown');ell('PendantShade'+str(i),x,.1,3.10,[.36,.36,.23],'butter');ell('PendantBulb'+str(i),x,.1,2.95,[.15,.15,.12],'ivory')
save('04_Cafe')
reset();table('Table',-2.6,1.1);chair('Seat_A',-2.6,-.02,0,-1);chair('Seat_B',-2.6,2.25)
box('Bench_Base',2.13,.80,.45,.1,1.60,.28,'wood',.17,.09);box('Bench_Cushion',2.12,.82,.25,.1,1.60,.64,'pink',.24,.11);box('Bench_Back',2.13,.21,.70,.1,1.94,.99,'cream',.19,.09)
box('Kiosk_Foot',.94,.72,.17,2.4,1.40,.09,'sage',.16,.07);box('Kiosk_Column',.28,.24,1.44,2.4,1.40,.85,'cream',.10,.09);box('Kiosk_Housing',1.03,.33,1.25,2.4,1.40,1.88,'butter',.22,.15);box('Kiosk_Display',.80,.05,.89,2.4,1.205,1.96,'screen',.10,.02)
for j in range(3):box('Kiosk_UI'+str(j),.54,.014,.12,2.4,1.171,2.21-j*.25,'cream' if j!=2 else 'sage',.045,.006)
box('Tablet_Foot',1.00,.70,.14,2.4,-1.42,.08,'woodlight',.16,.05);box('Tablet_Stand',.24,.24,.45,2.4,-1.42,.32,'sage',.10,.08);box('Tablet_Body',1.08,.21,.76,2.4,-1.42,.78,'cream',.15,.08);box('Tablet_Display',.90,.03,.60,2.4,-1.54,.78,'screen',.08,.012)
for i in range(2):box('Tablet_UI'+str(i),.62,.014,.14,2.4,-1.56,.91-i*.23,'sage' if i else 'cream',.04,.006)
plant('Tall_Plant',-.25,-1.53,0,1.65);plant('Small_Plant',.72,-1.45,0,.85);box('Trash_Body',.70,.65,.80,-1.23,-1.51,.43,'sage',.22,.14);box('Trash_Lid',.78,.73,.13,-1.23,-1.51,.87,'cream',.23,.05);box('Trash_Opening',.47,.31,.032,-1.23,-1.51,.95,'dark',.11,.01)
save('05_Furniture_Devices')
(out/'manifest.json').write_text(json.dumps({'egg_mold_clearance':gap,'assets':manifest},indent=2))
reset()
# Small shop facade. Door and windows are visual modules; interior is a separate asset.
box('Facade_Platform',7.0,4.7,.27,0,0,.14,'woodlight',.28,.10)
box('Facade_Body',6.35,3.75,2.95,0,.30,1.75,'cream',.25,.12)
box('Facade_Footing',6.45,3.86,.25,0,.30,.40,'sage',.18,.08)
box('Facade_Roof',6.70,4.05,.48,0,.30,3.29,'butter',.32,.20)
box('Facade_Roof_Upper',6.15,3.50,.16,0,.30,3.56,'cream',.25,.07)
for x in [-1.85,1.85]:
 box('Facade_WindowFrame'+str(x),1.72,.17,1.56,x,-1.63,1.70,'wood',.19,.07);box('Facade_Glass'+str(x),1.46,.065,1.30,x,-1.75,1.70,'glass',.12,.026);box('Facade_Mullion'+str(x),.08,.075,1.30,x,-1.80,1.70,'cream',.035,.025);box('Facade_WindowSill'+str(x),1.87,.33,.14,x,-1.77,.93,'woodlight',.09,.06)
box('Door_Frame',1.40,.18,2.29,0,-1.63,1.45,'wood',.15,.06);box('Door_Panel',1.18,.10,2.08,0,-1.75,1.44,'sage',.13,.045);box('Door_Glass',.90,.05,1.18,0,-1.82,1.72,'glass',.10,.02);ell('Door_Knob',.43,-1.88,1.20,[.07,.06,.07],'butter')
for i in range(10):
 x=-2.7+i*.60;box('Facade_Awning'+str(i),.61,.82,.19,x,-1.96,2.66,'butter' if i%2==0 else 'ivory',.08,.07);ell('Facade_Scallop'+str(i),x,-2.33,2.56,[.30,.085,.13],'butter' if i%2==0 else 'ivory')
box('Facade_Sign',2.80,.18,.72,0,-1.56,3.88,'ivory',.26,.08);box('Facade_Toast',.58,.10,.49,0,-1.68,3.88,'crust',.14,.04);box('Facade_Toast_Center',.44,.04,.37,0,-1.75,3.88,'crumb',.11,.016)
for x in [-.9,.9]:ell('Facade_SignDot'+str(x),x,-1.67,3.88,[.095,.04,.095],'sage')
for x in [-2.85,2.85]:plant('Facade_Plant'+str(x),x,-1.99,.27,1.2)
save('06_Cafe_Exterior')
reset()
# Original, simple non-rigged animal-inspired mascot concepts.
def mascot(n,x,fur,apron,kind):
 ell(n+'_body',x,0,.78,[.43,.32,.48],fur);ell(n+'_head',x,0,1.46,[.57,.47,.54],fur)
 for side in [-1,1]:
  if kind=='rabbit':
   ell(n+'_ear'+str(side),x+side*.28,0,2.06,[.17,.13,.40],fur);ell(n+'_earinner'+str(side),x+side*.28,-.10,2.08,[.085,.04,.27],'pink')
  else:
   ell(n+'_ear'+str(side),x+side*.43,0,1.86,[.24,.17,.24],fur);ell(n+'_earinner'+str(side),x+side*.43,-.13,1.87,[.12,.06,.12],'pink')
  ell(n+'_eye'+str(side),x+side*.19,-.43,1.52,[.052,.035,.074],'dark');ell(n+'_cheek'+str(side),x+side*.30,-.40,1.36,[.085,.025,.042],'pink');ell(n+'_arm'+str(side),x+side*.43,-.025,.82,[.16,.17,.30],fur);ell(n+'_foot'+str(side),x+side*.20,-.09,.19,[.22,.24,.18],fur)
 ell(n+'_muzzle',x,-.43,1.33,[.22,.095,.15],'ivory');ell(n+'_nose',x,-.522,1.40,[.064,.035,.044],'dark')
 box(n+'_apron',.65,.15,.58,x,-.27,.74,apron,.18,.065);box(n+'_pocket',.32,.055,.20,x,-.37,.64,'cream',.08,.02)
 for side in [-1,1]:tube(n+'_strap'+str(side),[(x+side*.19,-.33,.95),(x+side*.22,-.23,1.12),(x+side*.22,.10,1.08)],.045,apron)
 if kind=='bear':
  ell(n+'_hat',x,0,1.99,[.32,.27,.12],'ivory');ell(n+'_hat_top',x,0,2.09,[.25,.23,.16],'ivory')
 else:
  ell(n+'_tail',x,.31,.58,[.16,.16,.16],fur)
mascot('Bori',-1.65,'woodlight','sage','bear');mascot('Momo',0,'cream','pink','rabbit');mascot('Dodo',1.65,'wood','butter','bear')
save('07_Staff_Mascots')
(out/'manifest.json').write_text(json.dumps({'egg_mold_clearance':gap,'assets':manifest},indent=2))
