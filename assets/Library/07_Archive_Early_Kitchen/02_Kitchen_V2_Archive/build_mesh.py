import numpy as np, trimesh, math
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
# appliance (x width, y depth; front = negative y)
box('Griddle_Body',5.65,3.05,.64,0,0,.48,'butter',.39,.24)
box('Griddle_Lower_Trim',5.40,2.83,.13,0,0,.20,'cream',.33,.06)
box('Griddle_Steel_Deck',5.48,2.86,.15,0,.04,.865,'cream',.30,.065)
box('Griddle_Cast_Iron',5.13,2.58,.16,0,.06,.99,'iron',.24,.065)
box('Griddle_Back_Splash',5.24,.17,.34,0,1.34,1.15,'edge',.08,.07)
for x in [-2.59,2.59]:box('Griddle_Side_Rail_'+str(x),.15,2.60,.17,x,.04,1.02,'edge',.07,.05)
box('Griddle_Divider',.055,2.50,.055,-.83,.06,1.10,'steel',.025,.009)
# no grid grooves on main surface; 6 subtle cooking position indicators are omitted
box('Griddle_Grease_Trough',4.92,.19,.045,0,-1.23,1.08,'dark',.05,.008)
box('Griddle_Grease_Tray',.60,.30,.12,2.35,-1.51,.65,'steel',.06,.026)
box('Griddle_Grease_Handle',.36,.12,.11,2.35,-1.71,.65,'sage',.05,.025)
for i,x in enumerate([-1.85,0,1.85]):
    ell(f'Control_{i}_Bezel',x,-1.49,.48,[.255,.085,.255],'cream');ell(f'Control_{i}_Knob',x,-1.59,.48,[.177,.115,.177],'sage')
    box(f'Control_{i}_Indicator',.035,.025,.10,x,-1.70,.53,'dark',.014,.007)
    ell(f'Control_{i}_LED',x+.35,-1.535,.48,[.045,.025,.045],'light')
for i,x in enumerate([-2.2,2.2]):
    for j,y in enumerate([-1.1,1.1]):ell(f'Griddle_Foot_{i}_{j}',x,y,.11,[.23,.23,.13],'dark')
# hollow rounded rectangular egg rings constructed as four-ring surfaces
# face orientation repaired
def ring(name,x,y,z,w=.78,d=.78,height=.22):
    outer=outline(w,d,.18);inner=outline(w-.10,d-.10,.13);n=len(outer)
    v=np.vstack([np.column_stack([p,np.full(n,zz)]) for p,zz in [(outer,z),(outer,z+height),(inner,z+height),(inner,z)]])
    v[:,:2]+=[x,y];f=[]
    for j in range(4):
        k=(j+1)%4
        for i in range(n):
            q=(i+1)%n;f.extend([(j*n+i,j*n+q,k*n+q),(j*n+i,k*n+q,k*n+i)])
    m=trimesh.Trimesh(v,f,process=True);m.fix_normals();add(name,m,'edge')
for i,y in enumerate([-.78,.12,1.02]):
    ring('Egg_Mold_'+str(i),-1.75,y,1.075,.91,.79,.20)
    box('Egg_Mold_Handle_'+str(i),.34,.17,.115,-2.30,y,1.24,'sage',.08,.045)
# prep board adjacent, not fixed to equipment
box('Assembly_Board',3.0,2.37,.20,4.52,0,.28,'wood',.36,.095)
box('Assembly_Board_Top',2.91,2.28,.055,4.52,0,.395,'woodlight',.32,.025)
# decorative wood lines shallow
for i,(y,l) in enumerate([(-.85,2.30),(-.58,1.8),(.62,2.2),(.86,2.4)]):
    box(f'Board_Grain_{i}',l,.011,.002,4.5,y,.424,'wood',.005,.0005)
# Bread: gently domed top, pinch at the waist, rounded corners and baked edge.
def bread_piece(name,w,d,h,x,y,z,mat,r,b):
    m=loft(w,d,h,r,b,np.array([0.,0.,0.]))
    v=m.vertices.copy(); yn=v[:,1]/(d/2); xn=v[:,0]/(w/2)
    v[:,0]*=1+0.095*np.exp(-((yn-.48)/.38)**2)-.055*np.exp(-((yn+.58)/.45)**2)
    v[:,1]+=.040*np.maximum(yn,0)**2*(1-.65*np.exp(-(xn/.23)**2))
    # a little crown on each face, leaving rim flatter
    v[:,2]+=np.sign(v[:,2])*.016*np.maximum(0,1-xn*xn)*np.maximum(0,1-yn*yn)
    m.vertices=v+np.array([x,y,z]);m.fix_normals();return add(name,m,mat)
for label,x,y,mat in [('Raw',3.70,.55,'crumb'),('Golden',4.60,.55,'toast'),('Burnt',5.49,.55,'burn')]:
    bread_piece('Bread_'+label+'_Crust',.78,.81,.22,x,y,.54,'crust' if label!='Burnt' else 'burn',.21,.085)
    bread_piece('Bread_'+label+'_FaceTop',.67,.70,.055,x,y,.645,mat,.18,.022)
    bread_piece('Bread_'+label+'_FaceBottom',.67,.70,.055,x,y,.435,mat,.18,.022)
    rng=np.random.default_rng(12+len(label))
    for j in range(11):
        px,py=rng.uniform(-.23,.23,2);rr=rng.uniform(.008,.014)
        ell(f'Bread_{label}_Pore_{j}',x+px,y+py,.684,[rr,rr*.75,.002],'crust' if label!='Burnt' else 'dark')
# egg sample inside front ring, square and corn-studded
box('Corn_Egg',.77,.64,.125,-1.75,-.78,1.142,'egg',.15,.052)
rng=np.random.default_rng(5)
for i in range(18):
    x,y=rng.uniform(-.31,.31),rng.uniform(-.25,.25);ell('Egg_Corn_'+str(i),-1.75+x,-.78+y,1.208,[.044,.032,.019],'corn')
box('Ham_Slice',.76,.72,.055,3.67,-.55,.46,'ham',.19,.025)
box('Cheese_Slice',.75,.74,.035,4.58,-.55,.45,'cheese',.10,.015)
# bacon waves on board
for j in range(2):
    y=-.68+j*.20; pts=[(5.08+i*.11,y+.038*math.sin(i*1.5),.462+.012*math.sin(i*1.7)) for i in range(8)]
    tube('Bacon_'+str(j),pts,.065,'bacon');tube('Bacon_Fat_'+str(j),[(x,yy+.022,z+.048) for x,yy,z in pts],.020,'fat')
# spatula placed in front; thin broad blade with slots and handle
box('Spatula_Blade',.66,.70,.055,3.50,-2.0,.14,'steel',.09,.018)
# decorative dark slots represented as recessed-looking strips
for i in range(3):box('Spatula_Slot_'+str(i),.075,.32,.004,3.32+i*.18,-2.0,.169,'dark',.035,.001)
box('Spatula_Neck',.15,.43,.075,3.50,-2.53,.14,'steel',.06,.02)
box('Spatula_Handle',.31,.78,.23,3.50,-3.08,.17,'sage',.15,.105)
ell('Spatula_Handle_End',3.50,-3.39,.17,[.15,.13,.11],'sage')
# condiment bottle and butter tray behind board
box('Sauce_Bottle',.56,.52,.82,4.18,1.70,.47,'red',.25,.20);ell('Sauce_Shoulder',4.18,1.70,.82,[.22,.21,.15],'red');cyl('Sauce_Cap',.16,.12,4.18,1.70,.96,'cream');ell('Sauce_Nozzle',4.18,1.70,1.08,[.073,.073,.15],'cream');box('Sauce_Label',.35,.035,.28,4.18,1.43,.46,'cream',.015,.014);ell('Sauce_Label_Icon',4.18,1.405,.46,[.065,.014,.075],'red')
box('Butter_Tray',1.12,.78,.13,5.30,1.79,.14,'sage',.22,.06)
box('Butter_Block',.82,.54,.25,5.30,1.79,.33,'butter',.15,.085)
# export glTF Y-up; the mesh scene retains Z-up for preview
export=scene.copy();export.apply_transform(trimesh.transformations.rotation_matrix(-math.pi/2,[1,0,0]));(out/'Basak_Kitchen_Round_02.glb').write_bytes(export.export(file_type='glb',include_normals=True))
print('objects',len(objs),'triangles',sum(len(m.faces) for _,m,_ in objs),'bounds',scene.bounds)
# optional VTK offscreen render
if __name__=='__main__':
    import vtk
    from vtk.util.numpy_support import numpy_to_vtk, numpy_to_vtkIdTypeArray
    renderer=vtk.vtkRenderer();renderer.SetBackground(.98,.95,.90)
    for name,m,mat in objs:
        pts=vtk.vtkPoints();pts.SetData(numpy_to_vtk(np.asarray(m.vertices),deep=True));cells=vtk.vtkCellArray();faces=np.asarray(m.faces,dtype=np.int64);cells.SetData(numpy_to_vtkIdTypeArray(np.arange(0,3*len(faces)+1,3,dtype=np.int64),deep=True),numpy_to_vtkIdTypeArray(faces.ravel(),deep=True));poly=vtk.vtkPolyData();poly.SetPoints(pts);poly.SetPolys(cells)
        normals=vtk.vtkPolyDataNormals();normals.SetInputData(poly);normals.SetFeatureAngle(45);normals.SplittingOn();normals.Update();mapper=vtk.vtkPolyDataMapper();mapper.SetInputConnection(normals.GetOutputPort());actor=vtk.vtkActor();actor.SetMapper(mapper);p=actor.GetProperty();h,metal,rough=colors[mat];p.SetColor(*[int(h[i:i+2],16)/255 for i in (1,3,5)]);p.SetInterpolationToPhong();p.SetAmbient(.42);p.SetDiffuse(.65);p.SetSpecular(.27 if metal else .16);p.SetSpecularPower(22);renderer.AddActor(actor)
    # floor for presentation (not in export)
    floor=vtk.vtkPlaneSource();floor.SetOrigin(-30,-30,-.005);floor.SetPoint1(30,-30,-.005);floor.SetPoint2(-30,30,-.005);fm=vtk.vtkPolyDataMapper();fm.SetInputConnection(floor.GetOutputPort());fa=vtk.vtkActor();fa.SetMapper(fm);fa.GetProperty().SetColor(.97,.92,.84);fa.GetProperty().SetAmbient(.65);renderer.AddActor(fa)
    for pos,intensity in [((-5,-5,9),.85),((6,3,7),.45)]:
        light=vtk.vtkLight();light.SetLightTypeToSceneLight();light.SetPosition(*pos);light.SetFocalPoint(1,0,0);light.SetIntensity(intensity);renderer.AddLight(light)
    camera=renderer.GetActiveCamera();camera.SetPosition(9,-11,12);camera.SetFocalPoint(1.65,-.25,.35);camera.SetViewUp(0,0,1);camera.ParallelProjectionOn();camera.SetParallelScale(4.1)
    window=vtk.vtkRenderWindow();window.SetOffScreenRendering(1);window.SetSize(1500,1050);window.AddRenderer(renderer);window.Render();capture=vtk.vtkWindowToImageFilter();capture.SetInput(window);capture.Update();writer=vtk.vtkPNGWriter();writer.SetFileName(str(out/'Basak_Kitchen_Round_Preview.png'));writer.SetInputConnection(capture.GetOutputPort());writer.Write()
