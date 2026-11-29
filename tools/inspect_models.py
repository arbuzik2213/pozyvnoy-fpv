import bpy,glob,os,math,sys
from mathutils import Vector
os.makedirs('out',exist_ok=True)
for f in sorted(glob.glob('raw/*.glb')+glob.glob('raw/ph/*/*.gltf')):
    k=os.path.basename(f).split('.')[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    try: bpy.ops.import_scene.gltf(filepath=os.path.abspath(f))
    except Exception as e: print('##',k,'ERR',e);continue
    M=[o for o in bpy.data.objects if o.type=='MESH' and not o.name.startswith('Icosphere')]
    print('##',k,'acts',len(bpy.data.actions),[a.name for a in bpy.data.actions][:60])
    for o in bpy.data.objects:
        if o.type=='ARMATURE': print('##   ARM',[b.name for b in o.data.bones])
    if not M: continue
    A=[]
    for o in M[:40]:
        P=[o.matrix_world@Vector(c) for c in o.bound_box]
        lo=[round(min(p[i] for p in P),2) for i in range(3)];hi=[round(max(p[i] for p in P),2) for i in range(3)];A+=[lo,hi]
        print('##  ',o.name[:26],len(o.data.polygons),lo,hi,[m.name[:16] for m in o.data.materials if m][:4])
    lo=Vector([min(a[i] for a in A) for i in range(3)]);hi=Vector([max(a[i] for a in A) for i in range(3)])
    c=(lo+hi)/2;r=(hi-lo).length/2 or 1
    s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=6;s.cycles.use_denoising=False;s.cycles.max_bounces=2;s.cycles.transparent_max_bounces=8
    s.render.resolution_x=300;s.render.resolution_y=220;s.view_settings.view_transform='Standard'
    w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.75,.8,.9,1)
    cam=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',cam);s.collection.objects.link(co);s.camera=co;cam.clip_end=r*50;cam.clip_start=r/100
    # вид 1: из +X-Y, вид 2: строго сверху (+Y вверх кадра)
    for i,d in enumerate([Vector((.8,-1,.5)),Vector((0,-.001,1))]):
        co.location=c+d.normalized()*r*2.9;co.rotation_euler=(c-co.location).to_track_quat('-Z','Y').to_euler()
        s.render.filepath=os.path.abspath(f'out/{k}_{i}.png')
        try: bpy.ops.render.render(write_still=True)
        except Exception as e: print('##',k,'render',e)
