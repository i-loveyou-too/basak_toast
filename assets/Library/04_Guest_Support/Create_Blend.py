"""Run using Blender's Python (Blender 4.x/5.x). Saves a native .blend next to this script."""
import bpy
from pathlib import Path
from mathutils import Vector
import sys

try:
    folder = Path(__file__).resolve().parent
except NameError:
    folder = Path(bpy.context.space_data.text.filepath).resolve().parent
if not (folder / 'Toast_Tycoon_Guest_Support.glb').exists():
    txt = getattr(bpy.context.space_data, 'text', None)
    if txt and txt.filepath:
        folder = Path(bpy.path.abspath(txt.filepath)).resolve().parent
source = folder / 'Toast_Tycoon_Guest_Support.glb'
if not source.is_file():
    raise FileNotFoundError('Keep the GLB and this Python script in the same folder: '+str(source))
# Avoid accidentally modifying another project: the script is intended for a fresh Blender session.
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
scene=bpy.context.scene
for obj in scene.objects: obj.select_set(obj.type=='MESH')
if bpy.context.selected_objects:
    bpy.context.view_layer.objects.active=bpy.context.selected_objects[0]
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')
assets=bpy.data.collections.new('Toast Tycoon | Guest Support')
scene.collection.children.link(assets)
groups={}
for obj in list(scene.objects):
    if obj.type!='MESH': continue
    key=obj.name.split('__')[0]
    if key not in groups:
        col=bpy.data.collections.new(key);assets.children.link(col);groups[key]=col
    col=groups[key]
    for old in list(obj.users_collection): old.objects.unlink(obj)
    col.objects.link(obj)
    obj['asset_group']=key
    for poly in obj.data.polygons: poly.use_smooth=True
    # Normals on the meshes are imported from GLB; leave geometry editable.
# Add per-asset root objects at floor center; preserve world transforms.
for key,col in groups.items():
    objs=list(col.objects)
    if not objs: continue
    pts=[o.matrix_world @ Vector(v) for o in objs for v in o.bound_box]
    center=Vector(((min(p.x for p in pts)+max(p.x for p in pts))/2,
                   (min(p.y for p in pts)+max(p.y for p in pts))/2,
                   min(p.z for p in pts)))
    root=bpy.data.objects.new(key+' | ROOT',None);col.objects.link(root);root.location=center;root.empty_display_type='PLAIN_AXES';root.empty_display_size=.35
    bpy.context.view_layer.update()
    for o in objs:
        m=o.matrix_world.copy();o.parent=root;o.matrix_world=m
    root['description']='Select root to move the complete furniture asset. Children are editable meshes.'
# Studio setup kept separate from the meshes for export.
studio=bpy.data.collections.new('Preview Studio (not for export)');scene.collection.children.link(studio)
def move(o):
    for c in list(o.users_collection): c.objects.unlink(o)
    studio.objects.link(o)
def area(n,loc,power,size,color,target):
    data=bpy.data.lights.new(n,'AREA');data.energy=power;data.shape='DISK';data.size=size;data.color=color
    o=bpy.data.objects.new(n,data);studio.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('Key softbox',(0,-10,16),2600,12,(1,.90,.77),(0,1,0))
area('Fill softbox',(-11,-2,10),1800,10,(.83,.92,1),(0,1,0))
area('Rim softbox',(6,10,12),2400,10,(1,.92,.82),(0,1,0))
camd=bpy.data.cameras.new('Guest support camera');cam=bpy.data.objects.new('Guest support camera',camd);studio.objects.link(cam);cam.location=(4,-20,24);cam.rotation_euler=(Vector((0,0,.7))-cam.location).to_track_quat('-Z','Y').to_euler();camd.type='ORTHO';camd.ortho_scale=22;scene.camera=cam
scene.world=bpy.data.worlds.new('Warm studio');scene.world.use_nodes=True;scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.72,.61,.5,1);scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.45
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.03));floor=bpy.context.object;floor.name='Preview floor';move(floor)
mat=bpy.data.materials.new('Warm cream studio');mat.diffuse_color=(.80,.64,.49,1);floor.data.materials.append(mat)
scene.render.engine='CYCLES';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.resolution_x=1800;scene.render.resolution_y=1100;scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX'
for o in bpy.context.selected_objects: o.select_set(False)
for screen in bpy.data.screens:
    for a in screen.areas:
        if a.type=='VIEW_3D':
            s=a.spaces.active;s.region_3d.view_distance=24;s.region_3d.view_location=(0,0,.8);s.region_3d.view_rotation=cam.rotation_euler.to_quaternion();s.shading.type='MATERIAL';s.clip_end=250
# Store output next to the input; never silently overwrite a pre-existing .blend.
output=folder/'Toast_Tycoon_Guest_Support.blend'; i=2
while output.exists():
    output=folder/f'Toast_Tycoon_Guest_Support_{i}.blend';i+=1
bpy.ops.wm.save_as_mainfile(filepath=str(output))
print('Saved native Blender project:',output)
