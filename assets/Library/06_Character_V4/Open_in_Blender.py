# Run in Blender 4.x or 5.x: Scripting > Open > Run Script.
import bpy
from pathlib import Path
from mathutils import Vector
import sys
base=Path(__file__).resolve().parent if '__file__' in globals() else Path(bpy.path.abspath('//'))
model=base/'BasakToast_Girl_v4.glb'
if not model.exists():
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    if args: model=Path(args[0]).expanduser().resolve()
if not model.is_file(): raise FileNotFoundError('Place this script next to BasakToast_Girl_v4.glb and run it again.')
# Do not delete existing work: open a new General file before running if you want an empty scene.
before=set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(model))
objects=[o for o in bpy.data.objects if o not in before and o.type=='MESH']
col=bpy.data.collections.new('BASAK TOAST | Girl 04');bpy.context.scene.collection.children.link(col)
for obj in objects:
    for old in list(obj.users_collection): old.objects.unlink(obj)
    col.objects.link(obj)
    for p in obj.data.polygons: p.use_smooth=True
# Blender glTF importer transforms glTF Y-up into Z-up. Geometry was authored Z-up;
# rotate as a group only if measured vertical axis is not Z.
coords=[o.matrix_world@Vector(v) for o in objects for v in o.bound_box]
lo=Vector(tuple(min(v[i] for v in coords) for i in range(3))); hi=Vector(tuple(max(v[i] for v in coords) for i in range(3)))
if hi.y-lo.y>hi.z-lo.z:
    from mathutils import Matrix
    R=Matrix.Rotation(-1.5707963267948966,4,'X')
    for obj in objects:
        if obj.parent is None: obj.matrix_world=R@obj.matrix_world
    # glTF Z-up becomes negative Y in Blender; -90 degrees maps negative Y to positive Z.
    bpy.context.view_layer.update()
coords=[o.matrix_world@Vector(v) for o in objects for v in o.bound_box]
lo=Vector(tuple(min(v[i] for v in coords) for i in range(3)));hi=Vector(tuple(max(v[i] for v in coords) for i in range(3)))
center=(hi+lo)*.5
# Set view toward character; original front points -Y.
scene=bpy.context.scene
cam_data=bpy.data.cameras.new('Basak Preview Camera');cam=bpy.data.objects.new('Basak Preview Camera',cam_data);scene.collection.objects.link(cam)
cam.location=center+Vector((3.1,-7.8,.8));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam_data.type='ORTHO';cam_data.ortho_scale=(hi.z-lo.z)*1.17;scene.camera=cam
for name,offset,power,size,color in [('Key',(-3,-4,5),500,4,(1,.91,.80)),('Fill',(4,-3,2),300,4,(.85,.91,1)),('Rim',(1,3,4),420,3,(1,.84,.68))]:
    dat=bpy.data.lights.new('Basak '+name,'AREA');dat.energy=power;dat.shape='DISK';dat.size=size;dat.color=color
    ob=bpy.data.objects.new('Basak '+name,dat);scene.collection.objects.link(ob);ob.location=center+Vector(offset);ob.rotation_euler=(center-ob.location).to_track_quat('-Z','Y').to_euler()
scene.render.engine='CYCLES';scene.cycles.samples=32;scene.render.resolution_x=900;scene.render.resolution_y=1000;scene.render.resolution_percentage=100
for area in bpy.context.screen.areas if bpy.context.screen else []:
    if area.type=='VIEW_3D':
        area.spaces.active.shading.type='MATERIAL';area.spaces.active.region_3d.view_location=center;area.spaces.active.region_3d.view_distance=5
bpy.ops.file.pack_all();bpy.ops.wm.save_as_mainfile(filepath=str(model.with_name('BasakToast_Girl_v4.blend')))
