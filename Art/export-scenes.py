"""Save the same artwork rigs used by poses.py as editable Blender scenes."""
from pathlib import Path
from runpy import run_path
import bpy

folder=Path(__file__).resolve().parent
assert bpy.app.background, "Use a fresh background Blender process"
studio=run_path(str(folder/'studio.py'))
base=studio['sc']
scenes=[]
rig_scenes=[base]+[base.copy() for _ in range(9)]
for i,(key,name) in enumerate([
    ('home','Mac overview'),('clean','Cleanup'),('protect','Protection'),
    ('growth','Growth'),('apps','Applications'),('files','Files'),
    ('map','Storage map'),('cloud','Cloud files'),('tools','All tools'),('activity','Activity')
],1):
    s=rig_scenes[i-1]
    s.use_fake_user=True
    s.name=f'{i:02d} · {name}'
    bpy.context.window.scene=s
    studio['badge'].__globals__['sc']=s
    if key=='home':studio['overview']()
    else:studio['badge'](key)
    s.render.resolution_x=s.render.resolution_y=1280 if key=='home' else 1024
    s.cycles.samples=24
    s.cycles.seed=17
    s.cycles.max_bounces=4
    s.render.filepath='//renders/'+key+'.png'
    bpy.context.view_layer.update()
    assert s.camera and any(o.type=='MESH' for o in s.objects)
    bpy.ops.object.select_all(action='DESELECT')
    rig=next(o for o in s.objects if o.type=='EMPTY' and not o.parent)
    rig.name='Tidy · '+name
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    scenes.append(s)
bpy.context.window.scene=scenes[0]
for m in bpy.data.materials:
    if not m.node_tree:continue
    nodes=m.node_tree.nodes
    ramp=next((n for n in nodes if n.type=='VALTORGB'),None)
    shader=next((n for n in nodes if n.type=='BSDF_PRINCIPLED'),None)
    if ramp:m.diffuse_color=ramp.color_ramp.evaluate(.60)
    elif shader:m.diffuse_color=shader.inputs['Base Color'].default_value
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.region_3d.view_perspective='CAMERA'
        space.overlay.show_overlays=False
        space.shading.type='SOLID'
        space.shading.color_type='MATERIAL'
        space.shading.show_cavity=True
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'Tidy Studio.blend'),compress=True)
