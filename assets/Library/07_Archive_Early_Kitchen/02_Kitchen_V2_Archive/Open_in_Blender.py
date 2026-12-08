"""Open via Blender's Scripting workspace, or execute with --python."""
import bpy
from pathlib import Path
from mathutils import Vector
# When running from a Blender text block, resolve the saved script path.
try:
    root=Path(__file__).resolve().parent
except NameError:
    root=Path(bpy.context.space_data.text.filepath).resolve().parent
source=root/'Basak_Kitchen_Round_02.glb'
if not source.exists():
    raise FileNotFoundError(f'Keep the GLB next to this script: {source}')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
# Group decorative pieces by asset while retaining independently editable meshes.
groups={
'01_Griddle':('Griddle_','Control_'), '02_Egg_Molds':('Egg_Mold_',),
'03_Assembly_Board':('Assembly_Board','Board_Grain'),
'04_Bread_Raw':('Bread_Raw_',),'05_Bread_Golden':('Bread_Golden_',),'06_Bread_Burnt':('Bread_Burnt_',),
'07_Corn_Egg':('Corn_Egg','Egg_Corn_'),'08_Ham':('Ham_',),'09_Cheese':('Cheese_',),'10_Bacon':('Bacon_',),'11_Spatula':('Spatula_',),'12_Sauce_Bottle':('Sauce_',),'13_Butter':('Butter_',)}
for name,prefixes in groups.items():
    coll=bpy.data.collections.new(name);bpy.context.scene.collection.children.link(coll)
    for obj in list(bpy.context.scene.objects):
        if obj.type=='MESH' and obj.name.startswith(prefixes):
            for old in list(obj.users_collection):old.objects.unlink(obj)
            coll.objects.link(obj)
            bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);bpy.context.view_layer.objects.active=obj
            bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS')
# Optional studio lighting and camera (separate collection).
studio=bpy.data.collections.new('14_Preview_Only');bpy.context.scene.collection.children.link(studio)
def move_to_studio(obj):
    for c in list(obj.users_collection):c.objects.unlink(obj)
    studio.objects.link(obj)
def point(obj,p):obj.rotation_euler=(Vector(p)-obj.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(location=(9,-11,12));cam=bpy.context.object;cam.name='Preview_Camera';point(cam,(1.65,-.25,.35));cam.data.type='ORTHO';cam.data.ortho_scale=13;move_to_studio(cam);bpy.context.scene.camera=cam
for name,loc,power,size in [('Key',(-4,-4,8),1700,7),('Fill',(6,-1,6),1000,6),('Rim',(0,5,7),1400,5)]:
    bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name=name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;point(o,(1.5,0,0));move_to_studio(o)
world=bpy.data.worlds.new('Preview World');world.use_nodes=True;world.node_tree.nodes['Background'].inputs[0].default_value=(.78,.72,.63,1);world.node_tree.nodes['Background'].inputs[1].default_value=.45;bpy.context.scene.world=world
sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=24;sc.render.resolution_x=1500;sc.render.resolution_y=1050;sc.render.resolution_percentage=100
bpy.ops.object.select_all(action='DESELECT')
# Set a useful starting viewport when opened interactively.
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            sp=area.spaces.active;sp.shading.color_type='MATERIAL';sp.region_3d.view_distance=13;sp.region_3d.view_location=(1.5,0,.4);sp.region_3d.view_rotation=cam.rotation_euler.to_quaternion()
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Basak_Kitchen_Round_02.blend'))
