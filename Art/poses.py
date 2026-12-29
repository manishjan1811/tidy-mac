"""Offline yaw/pitch viewpoints for Tidy's interactive hero layer."""
from math import radians
from runpy import run_path
import bpy
from pathlib import Path
from mathutils import Matrix
folder=Path(__file__).resolve().parent
work=folder.parent/'rendered'
work.mkdir(exist_ok=True)
studio=run_path(str(folder/'studio.py'))
sc=studio['sc']
args=studio['args']
sc.render.use_persistent_data=True
sc.render.image_settings.compression=12
sc.cycles.samples=8
sc.cycles.seed=17
sc.cycles.max_bounces=4
for key in args:
    if key=='home':studio['overview']()
    else:studio['badge'](key)
    rig=next(o for o in sc.objects if o.type=='EMPTY' and not o.parent)
    bpy.context.view_layer.update()
    base=rig.matrix_world.copy()
    # Tilt about the camera axes, so lights stay fixed in the studio and
    # the raised foreground and glass edges travel by different amounts.
    camera_axes=sc.camera.matrix_world.to_3x3().normalized()
    right,up=camera_axes.col[0].copy(),camera_axes.col[1].copy()
    strength=.5 if key=='home' else 1.0
    side=832 if key=='home' else 704
    sc.render.resolution_x=sc.render.resolution_y=side
    def pose(name,yaw,pitch):
        turn=Matrix.Rotation(radians(yaw*strength),3,up) @ Matrix.Rotation(radians(-pitch*strength),3,right)
        rig.matrix_world=Matrix.Translation(base.translation) @ (turn @ base.to_3x3()).to_4x4()
        sc.render.filepath=str(work/(name+'.png'))
        bpy.ops.render.render(write_still=True)
    sc.render.resolution_x=sc.render.resolution_y=1280 if key=='home' else 1024
    sc.cycles.samples=24
    pose(key,0,0)
    if key in ('tools','activity'):
        studio['reset']()
        continue
    sc.render.resolution_x=sc.render.resolution_y=side
    sc.cycles.samples=10 if key=='home' else 8
    for y in (0,3,-3,1,-1,2,-2):
        for x in range(-4,5):
            if x or y:
                pose(f'{key}-p{x+4}{y+3}',x*2.5,y*2)
    studio['reset']()
