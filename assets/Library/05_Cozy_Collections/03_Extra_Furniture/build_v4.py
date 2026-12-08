import numpy as np, trimesh, math, json
from trimesh.visual.material import PBRMaterial
from trimesh.visual import TextureVisuals
from pathlib import Path
out=Path(__file__).parent
scene=trimesh.Scene(); objs=[]
colors={
'cream':('#F7E6C2',.0,.42),'butter':('#F5CF73',.0,.42),'steel':('#B7B6AA',.48,.40),'edge':('#D8D4C5',.42,.38),'iron':('#484541',.12,.66),'dark':('#57463A',.0,.55),'sage':('#9EB596',.0,.44),'wood':('#BD895D',0,.63),'woodlight':('#E5B984',0,.60),'crust':('#C18440',0,.65),'crumb':('#F9E6BC',0,.75),'toast':('#E0A54C',0,.73),'burn':('#79503C',0,.83),'egg':('#EFC451',0,.61),'corn':('#FFE28A',0,.5),'ham':('#E6A29B',0,.60),'cheese':('#F0B63A',0,.5),'sauce':('#A25D36',0,.42),'white':('#FFF2D8',0,.48),'red':('#D78065',0,.42),'black':('#242623',0,.45),'bacon':('#A9503D',0,.65),'fat':('#E9AD84',0,.68),'light':('#C75F3B',0,.35)}
materials={}
for k,(h,metal,rough) in colors.items():
    rgb=tuple(int(h[i:i+2],16) for i in (1,3,5)); materials[k]=PBRMaterial(name=k,baseColorFactor=(*rgb,255),metallicFactor=metal,roughnessFactor=rough)
def add(name,m,mat):
    m.visual=TextureVisuals(material=materials[mat]); scene.add_geometry(m,node_name=name,geom_name=name); objs.append((name,m,mat)); return m
# rounded rectangular bevel loft, z up. closed mesh with consistent faces.
def outline(w,d,r,n=12):
    r=min(r,w/2-.00001,d/2-.00001); p=[]
    for cx,cy,a in [(w/2-r,d/2-r,0),(-w/2+r,d/2-r,90),(-w/2+r,-d/2+r,180),(w/2-r,-d/2+r,270)]:
        for theta in np.linspace(a,a+90,n,endpoint=True):
            t=math.radians(theta);p.append((cx+r*math.cos(t),cy+r*math.sin(t)))
    return np.array(p)
def loft(w,d,h,r,b,center):
    b=min(b,h*.49,r*.85); rings=[]
    # rounded cross section near top and bottom
    for a in np.linspace(0,math.pi/2,6):
        inset=b*(1-math.sin(a));z=-h/2+b*(1-math.cos(a));rings.append((inset,z))
    for a in np.linspace(0,math.pi/2,6):
        inset=b*(1-math.cos(a));z=h/2-b+b*math.sin(a);rings.append((inset,z))
    v=[];f=[]
    for inset,z in rings:
        q=outline(w-2*inset,d-2*inset,max(.001,r-inset));v.extend([(x,y,z) for x,y in q])
    n=len(q)
    for j in range(len(rings)-1):
        for i in range(n):
            k=(i+1)%n; a=j*n+i;c=j*n+k; f.extend([(a,c,c+n),(a,c+n,a+n)])
    v.extend([(0,0,-h/2),(0,0,h/2)]);lo=len(v)-2;hi=lo+1
    for i in range(n):
        k=(i+1)%n;f.extend([(lo,k,i),(hi,(len(rings)-1)*n+i,(len(rings)-1)*n+k)])
    m=trimesh.Trimesh(vertices=np.array(v)+center,faces=f,process=True);m.fix_normals();return m
def box(name,w,d,h,x,y,z,mat,r=.08,b=.03):return add(name,loft(w,d,h,r,b,np.array([x,y,z])),mat)
def cyl(name,r,h,x,y,z,mat,axis='z'):
    m=trimesh.creation.cylinder(radius=r,height=h,sections=40)
    if axis=='y':m.apply_transform(trimesh.transformations.rotation_matrix(math.pi/2,[1,0,0]))
    m.apply_translation([x,y,z]);return add(name,m,mat)
def ell(name,x,y,z,s,mat):
    m=trimesh.creation.icosphere(subdivisions=2);m.apply_scale(s);m.apply_translation([x,y,z]);return add(name,m,mat)
def tube(name,points,r,mat):
    meshes=[]
    for a,b in zip(points[:-1],points[1:]):
        a,b=np.array(a),np.array(b); delta=b-a
        m=trimesh.creation.cylinder(radius=r,height=np.linalg.norm(delta),sections=12,transform=trimesh.geometry.align_vectors([0,0,1],delta));m.apply_translation((a+b)/2);meshes.append(m)
    for p in points:
        m=trimesh.creation.icosphere(subdivisions=1,radius=r);m.apply_translation(p);meshes.append(m)
    return add(name,trimesh.util.concatenate(meshes),mat)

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
for k,h in {'berry':'#D76A73','blush':'#F0B8B6','rose':'#C9848C','milk':'#FFF3E2','moss':'#6C8866','forest':'#56775F','oak':'#BC895C','honey':'#E7AD60','gold':'#D2A252','cocoa':'#795743'}.items():
 colors[k]=(h,0,.55);materials[k]=PBRMaterial(name=k,baseColorFactor=(*[int(h[i:i+2],16) for i in (1,3,5)],255),metallicFactor=0,roughnessFactor=.55)
individual=out/'individual';individual.mkdir(exist_ok=True)
def asset(n,fn):
 start=len(objs);fn();e=trimesh.Scene()
 for label,m,mat in objs[start:]:e.add_geometry(m.copy(),node_name=label,geom_name=label)
 lo,hi=e.bounds;e.apply_translation([-(lo[0]+hi[0])/2,-(lo[1]+hi[1])/2,-lo[2]]);e.apply_transform(trimesh.transformations.rotation_matrix(-math.pi/2,[1,0,0]));(individual/(n+'.glb')).write_bytes(e.export(file_type='glb',include_normals=True))
def berry(n,x,y,z,s=1):
 m=trimesh.creation.icosphere(subdivisions=3);v=m.vertices.copy();v[:,:2]*=(.82+.25*v[:,2,None]);m.vertices=v*np.array([.31,.29,.37])*s+[x,y,z];add(n+'_fruit',m,'berry')
 for i in range(5):
  a=i*2*math.pi/5;ell(n+'_leaf'+str(i),x+math.cos(a)*.10*s,y+math.sin(a)*.10*s,z+.34*s,[.12*s,.085*s,.04*s],'leaf')
 for j in range(3):
  zz=(-.15+j*.15)*s;rad=(.21+j*.023)*s
  for i in range(7):
   a=i*2*math.pi/7+j*.4;ell(n+f'_seed{j}_{i}',x+rad*math.cos(a),y+rad*math.sin(a),z+zz,[.020*s,.020*s,.035*s],'milk')
def legs(n,x,y,w,d,h):
 for i,dx in enumerate([-w,w]):
  for j,dy in enumerate([-d,d]):box(n+f'_leg{i}{j}',.13,.13,h,x+dx,y+dy,h/2,'wood',.06,.045)
def berry_chair(x,y):
 legs('BerryChair',x,y,.30,.28,.61);box('BerryChair_seat',.88,.82,.23,x,y,.70,'blush',.25,.105);box('BerryChair_backpost',.15,.15,.70,x,y+.33,1.01,'wood',.07,.045)
 ell('BerryChair_back',x,y+.33,1.23,[.48,.135,.48],'berry');ell('BerryChair_back_pad',x,y+.21,1.23,[.37,.08,.36],'blush')
 for i in range(3):ell('BerryChair_seed'+str(i),x+(i-1)*.19,y+.133,1.26-.12*(i==1),[.028,.014,.049],'milk');ell('BerryChair_leaf'+str(i),x+(i-1)*.13,y+.32,1.65,[.12,.09,.06],'leaf')
def berry_table(x,y):
 legs('BerryTable',x,y,.54,.43,1.04);box('BerryTable_top',1.72,1.38,.23,x,y,1.12,'milk',.34,.105);box('BerryTable_trim',1.66,1.32,.08,x,y,1.015,'rose',.32,.035);cyl('BerryTable_plate',.28,.045,x,y,1.26,'blush');berry('BerryTable_ornament',x,y,1.44,.42)
def berry_sofa(x,y):
 legs('BerrySofa',x,y,.85,.32,.22);box('BerrySofa_base',2.3,1.03,.46,x,y,.39,'rose',.30,.16);box('BerrySofa_seat',2.05,.83,.26,x,y-.03,.70,'blush',.30,.12);box('BerrySofa_back',2.27,.30,.87,x,y+.36,1.04,'blush',.29,.14)
 for i in [-1,1]:box('BerrySofa_arm'+str(i),.29,.93,.43,x+i*1.04,y,.83,'rose',.14,.13)
 berry('BerrySofa_cushion',x+.60,y+.16,1.04,.64);ell('BerrySofa_milk_cushion',x-.59,y+.15,1.04,[.32,.17,.30],'milk')
def lamp(n,x,y,theme):
 cyl(n+'_base',.34,.12,x,y,.06,'cream' if theme=='blush' else 'oak');cyl(n+'_stem',.065,1.54,x,y,.86,'gold' if theme=='blush' else 'woodlight');ell(n+'_shade',x,y,1.73,[.49,.49,.29],theme);cyl(n+'_diffuser',.31,.07,x,y,1.54,'milk')
 if theme=='blush':berry(n+'_finial',x,y,2.08,.38)
 else:
  for i in range(6):
   a=i*math.pi/3;ell(n+'_dot'+str(i),x+.29*math.cos(a),y+.29*math.sin(a),1.96,[.07,.07,.032],'milk')
def rug(x,y):
 ell('BerryRug_base',x,y,.045,[.92,.72,.045],'berry');ell('BerryRug_center',x,y,.08,[.80,.60,.015],'blush')
 for j in range(8):
  a=j*math.pi/4;ell('BerryRug_dot'+str(j),x+.60*math.cos(a),y+.44*math.sin(a),.097,[.045,.055,.012],'milk')
 for j in range(3):ell('BerryRug_leaf'+str(j),x+(j-1)*.18,y+.68,.055,[.19,.21,.04],'leaf')
reset();asset('Strawberry_Table',lambda:berry_table(-2.3,1.1));asset('Strawberry_Chair',lambda:berry_chair(-2.3,-.75));asset('Strawberry_Sofa',lambda:berry_sofa(.35,1.15));asset('Strawberry_Lamp',lambda:lamp('BerryLamp',2.4,1.05,'blush'));asset('Strawberry_Rug',lambda:rug(.75,-1.0));save('08_Strawberry_Collection')
def mushroom(n,x,y,z,s=1,mat='honey'):
 cyl(n+'_stem',.17*s,.51*s,x,y,z+.255*s,'milk');ell(n+'_cap',x,y,z+.57*s,[.46*s,.46*s,.23*s],mat);ell(n+'_underside',x,y,z+.47*s,[.36*s,.36*s,.10*s],'cream')
 for i in range(5):
  a=i*math.pi*2/5;ell(n+'_spot'+str(i),x+.24*s*math.cos(a),y+.24*s*math.sin(a),z+.765*s,[.065*s,.065*s,.035*s],'milk')
def forest_table(x,y):
 cyl('ForestTable_pedestal',.24,.92,x,y,.55,'oak');cyl('ForestTable_foot',.58,.12,x,y,.06,'oak');cyl('ForestTable_bark',.79,.23,x,y,1.10,'wood');cyl('ForestTable_top',.74,.10,x,y,1.25,'woodlight')
 for i,r in enumerate([.22,.40,.58]):
  pts=[(x+r*math.cos(a),y+r*math.sin(a),1.303) for a in np.linspace(0,2*math.pi,30)];tube('ForestTable_ring'+str(i),pts,.009,'oak')
def forest_stool(x,y):
 cyl('ForestStool_stem',.25,.50,x,y,.26,'wood');ell('ForestStool_seat',x,y,.60,[.52,.48,.20],'moss');ell('ForestStool_pad',x,y,.72,[.41,.37,.09],'mint')
def forest_bench(x,y):
 legs('ForestBench',x,y,.76,.32,.38);box('ForestBench_base',2.0,.89,.19,x,y,.46,'oak',.21,.07);box('ForestBench_seat',1.87,.80,.22,x,y,.66,'moss',.25,.10)
 for i in [-1,1]:box('ForestBench_post'+str(i),.12,.13,.78,x+i*.82,y+.32,.93,'wood',.05,.035)
 box('ForestBench_back',1.98,.18,.55,x,y+.36,1.13,'woodlight',.18,.07);ell('ForestBench_pillow',x-.54,y+.15,.94,[.25,.15,.23],'cream')
def forest_shelf(x,y):
 for i in [-1,1]:box('ForestShelf_side'+str(i),.18,.62,1.73,x+i*.63,y,.90,'oak',.08,.05)
 for j in range(3):box('ForestShelf_shelf'+str(j),1.32,.66,.13,x,y,.18+j*.62,'woodlight',.12,.05)
 box('ForestShelf_back',1.33,.12,1.68,x,y+.29,.91,'sage',.10,.045);plant('ForestShelf_plant',x-.34,y,1.49,.65)
 for j,c in enumerate(['cream','moss','honey']):box('ForestShelf_book'+str(j),.14,.31,.40,x+.09+j*.15,y-.01,.445,c,.035,.018)
 mushroom('ForestShelf_ornament',x+.31,y-.02,.87,.40,'red')
reset();asset('Forest_Table',lambda:forest_table(-2.4,1.2));asset('Forest_Stool',lambda:forest_stool(-2.4,-.65));asset('Forest_Bench',lambda:forest_bench(.1,1.1));asset('Forest_Bookshelf',lambda:forest_shelf(2.25,1.05));asset('Forest_Mushroom_Lamp',lambda:lamp('ForestLamp',.25,-1.15,'honey'));asset('Forest_Mushroom_Decor',lambda:mushroom('ForestDecor',2.25,-1.1,0,1,'red'));save('09_Forest_Collection')
def espresso(x,y):
 box('Espresso_body',1.55,.94,1.20,x,y,.65,'cream',.25,.12);box('Espresso_front',1.33,.10,.74,x,y-.48,.81,'steel',.17,.045);box('Espresso_top',1.45,.87,.13,x,y,1.30,'sage',.20,.05);box('Espresso_tray',1.22,.49,.13,x,y-.62,.14,'steel',.13,.05)
 for i in [-1,1]:
  cyl('Espresso_group'+str(i),.17,.12,x+i*.34,y-.54,.69,'dark');tube('Espresso_spout'+str(i),[(x+i*.34,y-.55,.65),(x+i*.34,y-.55,.51)],.036,'steel');ell('Espresso_button'+str(i),x+i*.27,y-.55,1.03,[.075,.035,.075],'sage')
 tube('Espresso_steam',[(x+.63,y-.53,.66),(x+.76,y-.69,.45),(x+.69,y-.75,.35)],.035,'steel')
def cup(n,x,y,c='cream'):
 cyl(n+'_saucer',.31,.055,x,y,.027,c);cyl(n+'_body',.19,.28,x,y,.19,c);cyl(n+'_coffee',.16,.015,x,y,.335,'cocoa');tube(n+'_handle',[(x+.15,y,.27),(x+.30,y,.26),(x+.32,y,.13),(x+.16,y,.11)],.035,c)
 for i in [-1,1]:ell(n+'_foam'+str(i),x+i*.045,y,.346,[.061,.045,.008],'milk')
 ell(n+'_foam_tip',x,y-.04,.347,[.055,.065,.008],'milk')
def showcase(x,y):
 box('Display_base',1.76,.96,.22,x,y,.14,'sage',.19,.08);box('Display_back',1.68,.09,1.00,x,y+.43,.73,'cream',.09,.03)
 for s in [-1,1]:
  for t in [-1,1]:box('Display_post'+str(s)+str(t),.09,.09,.95,x+s*.81,y+t*.42,.73,'wood',.035,.025)
 box('Display_top',1.76,.96,.10,x,y,1.23,'cream',.17,.04);box('Display_shelf',1.60,.81,.06,x,y,.70,'woodlight',.09,.02)
 for j in range(2):
  for i in range(3):
   xx=x+(i-1)*.48;zz=.24+j*.49;ell('Display_pastry'+str(i)+str(j),xx,y,zz+.12,[.18,.16,.12],'toast');ell('Display_topping'+str(i)+str(j),xx,y,zz+.22,[.12,.11,.05],'blush' if j else 'cream')
def menu_sign(x,y):
 for i in [-1,1]:box('MenuSign_leg'+str(i),.12,.17,1.52,x+i*.52,y,.77,'wood',.05,.035)
 box('MenuSign_frame',1.26,.17,1.03,x,y-.03,.94,'woodlight',.12,.07);box('MenuSign_board',1.07,.045,.85,x,y-.135,.94,'forest',.07,.016)
 for i in range(3):box('MenuSign_line'+str(i),.58-.08*i,.013,.055,x+.10,y-.165,1.18-i*.22,'milk',.025,.006);ell('MenuSign_icon'+str(i),x-.32,y-.17,1.18-i*.22,[.065,.012,.065],'honey')
def register(x,y):
 box('Register_base',.98,.65,.18,x,y,.10,'sage',.18,.07);box('Register_body',.91,.56,.42,x,y+.03,.36,'cream',.16,.10);box('Register_screen',.75,.10,.40,x,y-.23,.46,'screen',.09,.035)
 for i in range(2):box('Register_line'+str(i),.51,.012,.044,x,y-.287,.51-.10*i,'mint',.02,.005)
 box('Register_drawer',.63,.032,.12,x,y-.30,.12,'woodlight',.05,.012)
reset();asset('Espresso_Machine',lambda:espresso(-2.15,1.05));asset('Pastry_Display',lambda:showcase(.25,1.05));asset('Cafe_Menu_Board',lambda:menu_sign(2.35,1.05));asset('Latte_Cup',lambda:cup('Latte',-2.0,-.95));asset('Pink_Latte_Cup',lambda:cup('PinkLatte',-.95,-.95,'blush'));asset('Cash_Register',lambda:register(.45,-1.0));asset('Counter_Plant',lambda:plant('CafePlant',2.1,-1.0,0,1.05));save('10_Cafe_Accessories')
(out/'manifest.json').write_text(json.dumps({'collections':manifest,'individual_assets':sorted(p.name for p in individual.glob('*.glb'))},indent=2))
