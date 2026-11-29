# Blender: сырые модели -> облегчённые GLB для телефона. Перёд модели = +Y (в Godot это -Z).
import bpy, math, os, random, traceback
import numpy as np
from mathutils import Vector, Matrix, Quaternion, noise

OUT = os.path.abspath('assets/models')
os.makedirs(OUT, exist_ok=True)
os.makedirs('out', exist_ok=True)


def load(n):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    p = f'raw/{n}.glb' if os.path.exists(f'raw/{n}.glb') else f'raw/ph/{n}/{n}.gltf'
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(p))
    for o in list(bpy.data.objects):
        if o.name.startswith('Icosphere'):
            bpy.data.objects.remove(o)


def lit():
    """Сканы приходят без освещения (unlit): переделать в обычный материал."""
    for m in bpy.data.materials:
        if not m.use_nodes or any(n.type == 'BSDF_PRINCIPLED' for n in m.node_tree.nodes):
            continue
        nt = m.node_tree
        tx = [n for n in nt.nodes if n.type == 'TEX_IMAGE' and n.image]
        out = [n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL'][0]
        b = nt.nodes.new('ShaderNodeBsdfPrincipled')
        b.inputs['Roughness'].default_value = .85
        if tx:
            nt.links.new(tx[0].outputs[0], b.inputs['Base Color'])
        nt.links.new(b.outputs[0], out.inputs[0])


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == 'MESH']


def pick(*objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def join(ms=None):
    ms = ms or meshes()
    pick(*ms)
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in ms:
        o.modifiers.clear()
    if len(ms) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    for x in list(bpy.context.scene.objects):
        if x != o and x.type == 'EMPTY':
            bpy.data.objects.remove(x)
    return o


def co(o):
    a = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get('co', a)
    return a.reshape(-1, 3)


def put(o, a):
    o.data.vertices.foreach_set('co', a.reshape(-1))
    o.data.update()


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def weld(o):
    """Срастить вершины на швах развёртки, иначе упрощение рвёт сканы."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    a = co(o)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=float(np.ptp(a, axis=0).max()) * 1e-5)
    bm.to_mesh(o.data)
    bm.free()
    if o.data.has_custom_normals:
        pick(o)
        bpy.ops.mesh.customdata_custom_splitnormals_clear()


def decimate(o, n):
    t = tris(o)
    if t > n:
        if t > n * 2 and not o.vertex_groups:
            weld(o)
            t = max(tris(o), n)
        pick(o)
        m = o.modifiers.new('d', 'DECIMATE')
        m.ratio = n / t
        bpy.ops.object.modifier_apply(modifier=m.name)


def cut(o, keep):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co)], context='VERTS')
    bm.to_mesh(o.data)
    bm.free()


def place(o, yaw=0, size=None, axis=1, scale=None, ground=0.0):
    a = co(o)
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    a = a @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]).T
    k = scale or (size / (a[:, axis].max() - a[:, axis].min()) if size else 1)
    a *= k
    lo, hi = a.min(0), a.max(0)
    a -= [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, np.percentile(a[:, 2], ground) if ground else lo[2]]
    put(o, a)


def images(px):
    for im in bpy.data.images:
        if im.size[0] > px or im.size[1] > px:
            k = px / max(im.size)
            im.scale(max(1, int(im.size[0] * k)), max(1, int(im.size[1] * k)))
            im.pack()


def export(n, o=None, px=512, anim=False):
    images(px)
    if o:
        pick(o)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{n}.glb', export_format='GLB', use_selection=bool(o), export_yup=True, export_tangents=False, export_vertex_color='ACTIVE' if o and o.data.color_attributes and o.data.materials[0].name.startswith('paint') else 'NONE',
                              export_animations=anim, **({'export_animation_mode': 'ACTIONS', 'export_force_sampling': True, 'export_optimize_animation_size': True} if anim else {}))
    print('##', n, sum(tris(m) for m in meshes()), 'tris', os.path.getsize(f'{OUT}/{n}.glb') >> 10, 'KB')


def render(n, o_list=None, alpha=False, ortho=None, w=300, h=220, eye=Vector((1, 1.1, .55)), path=None):
    s = bpy.context.scene
    ms = o_list or meshes()
    dg = bpy.context.evaluated_depsgraph_get()
    P = [m.matrix_world @ Vector(c) for m in ms for c in m.evaluated_get(dg).bound_box]
    lo = Vector([min(p[i] for p in P) for i in range(3)])
    hi = Vector([max(p[i] for p in P) for i in range(3)])
    c, r = (lo + hi) / 2, (hi - lo).length / 2
    s.render.engine = 'CYCLES'
    s.cycles.samples = 12
    s.cycles.use_denoising = False
    s.cycles.transparent_max_bounces = 32
    s.render.film_transparent = alpha
    s.render.resolution_x, s.render.resolution_y = w, h
    s.view_settings.view_transform = 'Standard'
    if not s.world:
        s.world = bpy.data.worlds.new('w')
        s.world.use_nodes = True
        s.world.node_tree.nodes['Background'].inputs[0].default_value = (.7, .78, .9, 1)
    cam = bpy.data.cameras.new('c')
    cam.clip_start, cam.clip_end = r / 100, r * 60
    ob = bpy.data.objects.new('c', cam)
    s.collection.objects.link(ob)
    s.camera = ob
    if ortho:
        cam.type = 'ORTHO'
        cam.ortho_scale = ortho
    sun = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN'))
    sun.data.energy = 2.2
    sun.rotation_euler = (.8, .2, 2.4)
    s.collection.objects.link(sun)
    ob.location = c + eye.normalized() * r * 2.9
    ob.rotation_euler = (c - ob.location).to_track_quat('-Z', 'Y').to_euler()
    s.render.filepath = os.path.abspath(path or f'out/{n}_0.png')
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(ob)
    bpy.data.objects.remove(sun)


def paint(o, base, blot, mud=(.23, .19, .13), k=.55):
    """Камуфляж и грязь в цветах вершин, для моделей без текстур."""
    m = bpy.data.materials.new('paint')
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value = .82
    v = m.node_tree.nodes.new('ShaderNodeVertexColor')
    v.layer_name = 'Col'
    m.node_tree.links.new(v.outputs[0], b.inputs['Base Color'])
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.material_index = 0
    for a in list(o.data.color_attributes):
        o.data.color_attributes.remove(a)
    ca = o.data.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
    H = co(o)[:, 2].max()
    for i, vt in enumerate(o.data.vertices):
        p = vt.co
        n = noise.noise(p * k) + .4 * noise.noise(p * k * 3)
        c = Vector(blot if n > .12 else base) * (.86 + .28 * (noise.noise(p * 4) * .5 + .5))
        g = max(0, min(1, 1.15 - p.z / (H * .42))) * (.6 + .5 * noise.noise(p * 2.5))
        c = c.lerp(Vector(mud), max(0, min(.9, g)))
        c *= .72 + .28 * max(0, vt.normal.z * .5 + .5)
        ca.data[i].color = (*c, 1)
    o.data.color_attributes.active_color = ca
    pick(o)
    bpy.ops.object.shade_smooth_by_angle(angle=.6)


def olive():
    """Яркую краску в хаки: насыщенные цвета текстур и материалов."""
    T = np.array([.36, .37, .22])
    done = set()
    for m in bpy.data.materials:
        for nd in (m.node_tree.nodes if m.use_nodes else []):
            if nd.type == 'BSDF_PRINCIPLED':
                c = nd.inputs['Base Color'].default_value
                if max(c[:3]) - min(c[:3]) > .15:
                    l = .25 + .5 * max(c[:3])
                    nd.inputs['Base Color'].default_value = (.13 * l, .14 * l, .07 * l, 1)
                nd.inputs['Roughness'].default_value = max(.6, nd.inputs['Roughness'].default_value)
                for lk in nd.inputs['Base Color'].links:
                    n = lk.from_node
                    while n and n.type != 'TEX_IMAGE':
                        q = [i.links[0].from_node for i in n.inputs if i.links]
                        n = q[0] if q else None
                    if n and n.image and n.image.name not in done:
                        done.add(n.image.name)
                        im = n.image
                        a = np.array(im.pixels[:]).reshape(-1, 4)
                        mx, mn = a[:, :3].max(1), a[:, :3].min(1)
                        k = np.clip(((mx - mn) / (mx + .02) - .25) * 4, 0, 1)[:, None]
                        a[:, :3] = a[:, :3] * (1 - k) + (T * (mx * .9 + .1)[:, None]) * k
                        im.pixels[:] = a.reshape(-1).astype(np.float32)
                        im.pack()


def simple(n, src, yaw=0, size=None, axis=1, scale=None, n_tri=9000, px=512, drop=(), sink=0.0, camo=None, army=False):
    load(src)
    lit()
    if army:
        olive()
    for o in meshes():
        if any(m and m.name.split('.')[0] in drop for m in o.data.materials):
            bpy.data.objects.remove(o)
    o = join()
    decimate(o, n_tri)
    place(o, yaw, size, axis, scale, sink)
    if camo:
        paint(o, *camo)
    export(n, o, px)
    render(n, [o])


GREEN = ((.115, .14, .075), (.075, .09, .05))
SAND = ((.16, .165, .09), (.24, .2, .12))


def t72():
    load('t72')
    o = join()
    decimate(o, 26000)
    a = co(o)
    # поворот по минимальному прямоугольнику корпуса
    z0, z1 = np.percentile(a[:, 2], 25), np.percentile(a[:, 2], 70)
    h = a[(a[:, 2] > z0) & (a[:, 2] < z1)][:, :2]
    best = min((np.ptp(h @ [math.cos(t), math.sin(t)]) * np.ptp(h @ [-math.sin(t), math.cos(t)]), t) for t in np.linspace(0, math.pi / 2, 90))
    t = best[1]
    place(o, -math.degrees(t), None, scale=1)
    a = co(o)
    if np.ptp(a[:, 0]) > np.ptp(a[:, 1]):
        place(o, 90, scale=1)
        a = co(o)
    # ствол: самый дальний от медианы конец
    md = np.median(a[:, 1])
    if a[:, 1].max() - md < md - a[:, 1].min():
        place(o, 180, scale=1)
    place(o, 0, size=9.5)
    a = co(o)
    H = a[:, 2].max()
    cut(o, lambda v: not (v.z < .16 * H and (abs(v.x) > 1.9 or abs(v.y) > 3.6)))
    print('## t72 size', np.ptp(co(o), axis=0))
    decimate(o, 18000)
    place(o, 0, size=9.5, ground=4)
    export('t72', o, 1024)
    render('t72', [o])


def kamaz():
    load('kamaz')
    o = join()
    decimate(o, 9000)
    place(o, -90, size=7.8)
    for m in o.data.materials:
        b = m.node_tree.nodes.get('Principled BSDF') if m and m.use_nodes else None
        if b:
            c = b.inputs['Base Color'].default_value
            if c[0] > .3 and c[0] > c[2] * 2:
                b.inputs['Base Color'].default_value = (.10, .125, .07, 1)
            elif min(c[:3]) > .5 or c[2] > c[0] * 1.25:
                b.inputs['Base Color'].default_value = (.012, .016, .02, 1)
                b.inputs['Roughness'].default_value = .12
                b.inputs['Alpha'].default_value = 1
                continue
            else:
                b.inputs['Base Color'].default_value = tuple(x * .3 for x in c[:3]) + (1,)
            b.inputs['Roughness'].default_value = .75
    # кунг
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -1.35, 2.15), scale=(2.45, 4.7, 2.0))
    k = bpy.context.object
    bpy.ops.object.transform_apply(scale=True, location=True)
    bv = k.modifiers.new('b', 'BEVEL')
    bv.width, bv.segments = .12, 2
    bpy.ops.object.modifier_apply(modifier='b')
    m = bpy.data.materials.new('kung')
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.095, .115, .065, 1)
    m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .85
    k.data.materials.append(m)
    parts = [o, k]
    dk = bpy.data.materials.new('dark')
    dk.use_nodes = True
    dk.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.01, .012, .014, 1)
    for x in (-1.235, 1.235):
        for y in (-2.6, -1.4, -.2):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, 2.5), scale=(.02, .6, .4))
            w = bpy.context.object
            w.data.materials.append(dk)
            parts.append(w)
    o = join(parts)
    place(o, 0, scale=1)
    export('kamaz', o)
    render('kamaz', [o])


def uaz():
    load('uaz')
    o = join()
    place(o, 0, size=4.1)
    for m in o.data.materials:
        for nd in (m.node_tree.nodes if m and m.use_nodes else []):
            if nd.type == 'BSDF_PRINCIPLED':
                nd.inputs['Roughness'].default_value = .7
    export('uaz', o)
    render('uaz', [o])


def sandbags():
    load('sandbags')
    o = join()
    cut(o, lambda v: v.x > .4 and v.y < -.2)
    decimate(o, 1400)
    place(o, 0, size=3.2, axis=0)
    export('sandbags', o)
    render('sandbags', [o])


def wreck2():
    load('wreck2')
    o = join()
    # центр корпуса: самое высокое место; вырезать круг с рваным краем
    a = co(o)
    z = a[:, 2]
    c = a[z > z.min() + .55 * np.ptp(z)][:, :2].mean(0)
    cut(o, lambda v: math.hypot((v.x - c[0]) / 8.2, (v.y - c[1]) / 6.2) < 1 + .12 * noise.noise(Vector(v) * .9))
    decimate(o, 13000)
    place(o, 0, scale=.55, ground=8)
    export('wreck2', o, 1024)
    render('wreck2', [o])


def antenna():
    load('antenna')
    for m in meshes():
        if '88' not in m.name:
            bpy.data.objects.remove(m)
    o = join()
    decimate(o, 1800)
    place(o, 0, size=4.2, axis=2)
    export('antenna', o, 256)
    render('antenna', [o])


def far(n, o):
    """Силуэт дальнего дерева: два скрещённых квадрата с рендером модели."""
    a = co(o)
    H, W = np.ptp(a[:, 2]), max(np.ptp(a[:, 0]), np.ptp(a[:, 1]))
    S = max(H, W)
    path = f'out/{n}_imp.png'
    render(n, [o], alpha=True, ortho=S, w=192, h=192, eye=Vector((0, -1, 0)), path=path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    im = bpy.data.images.load(os.path.abspath(path))
    px = np.array(im.pixels[:]).reshape(-1, 4)
    k = px[:, 3] > .4
    if k.any():
        mean = px[k][:, :3].mean(0)
        px[~k, :3] = mean
        px[:, 3] = k
        im.pixels[:] = px.reshape(-1)
    im.pack()
    V, F, U = [], [], []
    for ang in (0, math.pi / 2):
        x, y = math.cos(ang) * S / 2, math.sin(ang) * S / 2
        b = len(V)
        V += [(-x, -y, H / 2 - S / 2), (x, y, H / 2 - S / 2), (x, y, H / 2 + S / 2), (-x, -y, H / 2 + S / 2)]
        F.append((b, b + 1, b + 2, b + 3))
        U += [(0, 0), (1, 0), (1, 1), (0, 1)]
    me = bpy.data.meshes.new(n)
    me.from_pydata(V, [], F)
    uv = me.uv_layers.new()
    for i, u in enumerate(U):
        uv.data[i].uv = u
    me.normals_split_custom_set([Vector((0, -.3, 1)).normalized()] * len(me.loops))
    q = bpy.data.objects.new(n, me)
    bpy.context.scene.collection.objects.link(q)
    m = bpy.data.materials.new(n)
    m.use_nodes = True
    nt = m.node_tree
    t = nt.nodes.new('ShaderNodeTexImage')
    t.image = im
    b = nt.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value = 1
    nt.links.new(t.outputs[0], b.inputs['Base Color'])
    r = nt.nodes.new('ShaderNodeMath')
    r.operation = 'GREATER_THAN'
    r.inputs[1].default_value = .5
    nt.links.new(t.outputs[1], r.inputs[0])
    nt.links.new(r.outputs[0], b.inputs['Alpha'])
    m.use_backface_culling = False
    me.materials.append(m)
    export(n + '_far', q, 256)


def tree(n, src, names, height, n_tri=4200):
    load(src)
    for m in meshes():
        if not any(m.name.startswith(x) for x in names):
            bpy.data.objects.remove(m)
    o = join()
    decimate(o, n_tri)
    place(o, 0, size=height, axis=2)
    # крона с нормалями от центра выглядит объёмной
    export(n, o, 512)
    render(n, [o])
    far(n, o)


def leafy(n, src, pref, height, leaves, grow, wood):
    """Тяжёлое дерево: оставить часть листьев, увеличив их, и упростить ветки."""
    import bmesh
    load(src)
    o = join([m for m in meshes() if not pref or m.name.startswith(pref)])
    pick(o)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.separate(type='MATERIAL')
    bpy.ops.object.mode_set(mode='OBJECT')
    parts = meshes()
    random.seed(4)
    for p in parts:
        name = p.data.materials[0].name if p.data.materials else ''
        if any(k in name for k in ('leav', 'twig', '_le', '_tw')) or any(m and m.blend_method != 'OPAQUE' for m in p.data.materials):
            bm = bmesh.new()
            bm.from_mesh(p.data)
            seen, isl = set(), []
            for v in bm.verts:
                if v.index in seen:
                    continue
                st, g = [v], []
                seen.add(v.index)
                while st:
                    x = st.pop()
                    g.append(x)
                    for e in x.link_edges:
                        y = e.other_vert(x)
                        if y.index not in seen:
                            seen.add(y.index)
                            st.append(y)
                isl.append(g)
            random.shuffle(isl)
            print('##', n, name, 'islands', len(isl))
            keep = isl[:leaves]
            ks = set()
            for g in keep:
                c = sum((v.co for v in g), Vector()) / len(g)
                for v in g:
                    v.co = c + (v.co - c) * grow
                    ks.add(v.index)
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in ks], context='VERTS')
            bm.to_mesh(p.data)
            bm.free()
            decimate(p, 3400)
        else:
            decimate(p, wood)
    o = join(parts)
    place(o, 0, size=height, axis=2)
    export(n, o, 512)
    render(n, [o])
    far(n, o)


def shrub(n, src, size, n_tri):
    load(src)
    o = join()
    a = co(o)
    # сложить варианты в один куст
    xs = a[:, 0].copy()
    step = np.ptp(xs) / 4
    idx = np.minimum(((xs - xs.min()) / step).astype(int), 3)
    for i in range(4):
        s = idx == i
        if s.any():
            a[s, 0] -= a[s, 0].mean() - math.cos(i * 1.57) * .1
            a[s, 1] += math.sin(i * 1.57) * .1
    put(o, a)
    decimate(o, n_tri)
    place(o, 0, size=size, axis=2)
    export(n, o, 512)
    render(n, [o])


def grass():
    load('grass_medium_02')
    ms = meshes()
    random.seed(1)
    o = None
    for i, m in enumerate(ms):
        a = co(m)
        a[:, :2] -= a[:, :2].mean(0) - np.array([math.cos(i * 1.26), math.sin(i * 1.26)]) * .22
        m.location = (0, 0, 0)
        put(m, a)
    o = join(ms)
    decimate(o, 420)
    place(o, 0, size=.42, axis=2)
    export('grass', o, 256)
    render('grass', [o])


# ---------- люди ----------
MAP = {'Hips': 'pelvis', 'Spine': 'spine_01', 'Spine1': 'spine_02', 'Spine2': 'spine_03', 'Neck': 'neck_01', 'Head': 'Head'}
for S, s in (('Left', 'l'), ('Right', 'r')):
    MAP.update({f'{S}Shoulder': f'clavicle_{s}', f'{S}Arm': f'upperarm_{s}', f'{S}ForeArm': f'lowerarm_{s}', f'{S}Hand': f'hand_{s}',
                f'{S}UpLeg': f'thigh_{s}', f'{S}Leg': f'calf_{s}', f'{S}Foot': f'foot_{s}', f'{S}ToeBase': f'ball_{s}'})
NEXT = {f'{S}{a}': f'{S}{b}' for S in ('Left', 'Right') for a, b in (('Arm', 'ForeArm'), ('ForeArm', 'Hand'), ('UpLeg', 'Leg'), ('Leg', 'Foot'))}
CLIPS = {'Idle': 'Idle_Loop', 'Walk': 'Walk_Loop', 'Jog': 'Jog_Fwd_Loop', 'Sprint': 'Sprint_Loop', 'Aim': 'Pistol_Idle_Loop', 'Crouch': 'Crouch_Idle_Loop', 'Death': 'Death01', 'Ride': 'Driving_Loop'}


def key(n):
    return n.split(':')[-1].split('_')[0]


def build_rig(o, H):
    """Скелет по пропорциям для людей без рига; веса по расстоянию до костей."""
    a = co(o)
    J = {}
    hipz, knee, ank, neck, head = .52 * H, .285 * H, .05 * H, .835 * H, .88 * H
    foot = a[a[:, 2] < .12 * H]
    lx = np.abs(foot[:, 0]).mean()
    J['Hips'] = ((0, 0, hipz), (0, 0, .58 * H))
    J['Spine'] = ((0, 0, .58 * H), (0, 0, .65 * H))
    J['Spine1'] = ((0, 0, .65 * H), (0, 0, .73 * H))
    J['Spine2'] = ((0, 0, .73 * H), (0, 0, neck))
    J['Neck'] = ((0, 0, neck), (0, 0, head))
    J['Head'] = ((0, 0, head), (0, 0, H))
    par = {'Spine': 'Hips', 'Spine1': 'Spine', 'Spine2': 'Spine1', 'Neck': 'Spine2', 'Head': 'Neck'}
    for S, s in (('Left', 1), ('Right', -1)):
        side = a[a[:, 0] * s > 0]
        tip = side[np.argsort(-side[:, 0] * s)[:60]].mean(0)
        sh = np.array([s * .105 * H, 0, .80 * H])
        hand = sh + (tip - sh) * .80
        el = (sh + hand) / 2
        J[f'{S}Shoulder'] = ((s * .02 * H, 0, .805 * H), tuple(sh))
        J[f'{S}Arm'] = (tuple(sh), tuple(el))
        J[f'{S}ForeArm'] = (tuple(el), tuple(hand))
        J[f'{S}Hand'] = (tuple(hand), tuple(tip))
        hx = s * .052 * H
        J[f'{S}UpLeg'] = ((hx, 0, .50 * H), ((hx + s * lx) / 2, 0, knee))
        J[f'{S}Leg'] = (((hx + s * lx) / 2, 0, knee), (s * lx, .01 * H, ank))
        J[f'{S}Foot'] = ((s * lx, .01 * H, ank), (s * lx, -.07 * H, .015 * H))
        J[f'{S}ToeBase'] = ((s * lx, -.07 * H, .015 * H), (s * lx, -.11 * H, .015 * H))
        par.update({f'{S}Shoulder': 'Spine2', f'{S}Arm': f'{S}Shoulder', f'{S}ForeArm': f'{S}Arm', f'{S}Hand': f'{S}ForeArm',
                    f'{S}UpLeg': 'Hips', f'{S}Leg': f'{S}UpLeg', f'{S}Foot': f'{S}Leg', f'{S}ToeBase': f'{S}Foot'})
    arm = bpy.data.objects.new('rig', bpy.data.armatures.new('rig'))
    bpy.context.scene.collection.objects.link(arm)
    pick(arm)
    bpy.ops.object.mode_set(mode='EDIT')
    for n, (h, t) in J.items():
        b = arm.data.edit_bones.new(n)
        b.head, b.tail = h, t
    for c, p in par.items():
        arm.data.edit_bones[c].parent = arm.data.edit_bones[p]
    bpy.ops.object.mode_set(mode='OBJECT')
    N = list(J)
    D = []
    for n in N:
        h, t = np.array(J[n][0]), np.array(J[n][1])
        u = np.clip(((a - h) @ (t - h)) / ((t - h) @ (t - h)), 0, 1)[:, None]
        d = np.linalg.norm(a - (h + u * (t - h)), axis=1) + .004 * H
        sg = 1 if n.startswith('Left') else -1 if n.startswith('Right') else 0
        if sg:
            d = d + np.maximum(0, -a[:, 0] * sg) * 6
        if n in ('Hips', 'Spine', 'Spine1', 'Spine2'):
            d *= .62
        D.append(d)
    W = 1 / np.array(D).T ** 7
    # кисти и предплечья не должны тянуть бёдра
    for j, n in enumerate(N):
        g = o.vertex_groups.new(name=n)
    top = np.argsort(-W, 1)[:, :4]
    for i in range(len(a)):
        w = W[i, top[i]]
        w /= w.sum()
        for j, x in zip(top[i], w):
            if x > .02:
                o.vertex_groups[N[j]].add([i], float(x), 'REPLACE')
    o.modifiers.new('a', 'ARMATURE').object = arm
    o.parent = arm
    return arm


def person(n, src, H, rigged, flip=False, gun=False, n_tri=7000):
    load(src)
    if rigged:
        arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
        ms = meshes()
        pick(*ms)
        bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        # снять вращения родителей: всё в мировые координаты
        for x in (arm, o):
            mw = x.matrix_world.copy()
            x.parent = None
            x.matrix_world = mw
        pick(arm, o)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        o.parent = arm
        o.modifiers.clear()
        o.modifiers.new('a', 'ARMATURE').object = arm
        k = H / np.ptp(co(o)[:, 2])
        for x in (arm, o):
            x.data.transform(Matrix.Scale(k, 4))
    else:
        o = join()
        place(o, 180 if flip else 0, size=H, axis=2)
        decimate(o, n_tri)
        arm = build_rig(o, H)
    decimate(o, n_tri)
    for x in list(bpy.context.scene.objects):
        if x not in (o, arm):
            bpy.data.objects.remove(x)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath('raw/ual.glb'))
    src_a = [x for x in bpy.context.scene.objects if x.type == 'ARMATURE' and x != arm][0]
    dump = [x for x in bpy.context.scene.objects if x not in (o, arm, src_a)]
    for x in dump:
        bpy.data.objects.remove(x)
    sc = bpy.context.scene
    tb = {key(b.name): b.name for b in arm.data.bones}
    sb = {b.name for b in src_a.data.bones}

    def setact(ob, act):
        ob.animation_data_create()
        ob.animation_data.use_nla = False
        ob.animation_data.action = act
        if act is not None and hasattr(ob.animation_data, 'action_slot') and act.slots:
            ob.animation_data.action_slot = act.slots[0]

    def pose(f):
        sc.frame_set(f)
        bpy.context.view_layer.update()

    def wp(ob, b):
        return ob.matrix_world @ ob.pose.bones[b].matrix
    setact(src_a, bpy.data.actions['A_TPose'])
    pose(1)
    ref = {s: wp(src_a, s) for s in sb}
    rest = {k: arm.matrix_world @ arm.data.bones[v].matrix_local for k, v in tb.items()}
    ratio = rest['Hips'].translation.z / ref['pelvis'].translation.z
    # выровнять направления конечностей (T-поза, A-поза)
    align = {}
    for k in MAP:
        q = Quaternion()
        c = NEXT.get(k)
        if c and c in rest:
            dt = rest[c].translation - rest[k].translation
            ds = ref[MAP[c]].translation - ref[MAP[k]].translation
            q = dt.rotation_difference(ds)
        align[k] = q
    for S in ('Left', 'Right'):
        align[f'{S}Hand'] = align[f'{S}ForeArm']
    order = [k for k in ('Hips', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head', *[f'{S}{p}' for S in ('Left', 'Right') for p in
             ('Shoulder', 'Arm', 'ForeArm', 'Hand', 'UpLeg', 'Leg', 'Foot', 'ToeBase')]) if k in tb]
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    done = {}
    for clip, sn in CLIPS.items():
        a0 = bpy.data.actions[sn]
        setact(src_a, a0)
        f0, f1 = (int(round(x)) for x in a0.frame_range)
        act = bpy.data.actions.new(clip)
        arm.animation_data_create()
        arm.animation_data.action = act
        step = 2 if f1 - f0 > 8 else 1
        fr = list(range(f0, f1 + 1, step))
        if fr[-1] != f1:
            fr.append(f1)
        for f in fr:
            pose(f)
            G = {s: wp(src_a, s) for s in sb}
            W = {}
            for k in order:
                d = G[MAP[k]].to_quaternion() @ ref[MAP[k]].to_quaternion().inverted()
                W[k] = d @ align[k] @ rest[k].to_quaternion()
            hip = rest['Hips'].translation + (G['pelvis'].translation - ref['pelvis'].translation) * ratio
            for k in order:
                pb = arm.pose.bones[tb[k]]
                bone = pb.bone
                p = bone.parent
                pk = key(p.name) if p else None
                # мировая ориентация родителя в позе
                pw = W[pk] if pk in W else (arm.matrix_world @ p.matrix_local).to_quaternion() if p else Quaternion()
                rl = ((p.matrix_local.inverted() if p else Matrix()) @ bone.matrix_local).to_quaternion()
                pb.rotation_quaternion = rl.inverted() @ pw.inverted() @ W[k]
                pb.keyframe_insert('rotation_quaternion', frame=f - f0 + 1)
                if k == 'Hips':
                    pb.location = rest[k].to_quaternion().inverted() @ (hip - rest[k].translation)
                    pb.keyframe_insert('location', frame=f - f0 + 1)
        done[clip] = act
    for x in list(bpy.data.actions):
        if x not in done.values():
            bpy.data.actions.remove(x)
    bpy.data.objects.remove(src_a)
    if gun:
        before = set(bpy.context.scene.objects)
        setact(arm, done['Aim'])
        pose(1)
        bpy.ops.import_scene.gltf(filepath=os.path.abspath('raw/ak.glb'))
        new = [x for x in bpy.context.scene.objects if x not in before and x.type == 'MESH' and not x.name.startswith(('Round', 'Shell'))]
        for x in [x for x in bpy.context.scene.objects if x not in before and x.type == 'MESH' and x not in new]:
            bpy.data.objects.remove(x)
        g = join(new)
        decimate(g, 1500)
        # начало координат в рукоятке, ствол +Y -> вперёд (-Y человека)
        a = (co(g) - np.array([-.8, -15.5, -8.0])) * .01
        a[:, 0] *= -1
        a[:, 1] *= -1
        put(g, a)
        hb = tb['RightHand']
        mp = wp(arm, hb)
        mr = arm.matrix_world @ arm.data.bones[hb].matrix_local
        hp = mp.translation + (mp.to_3x3() @ Vector((0, .07, 0)))
        g.data.transform(mr @ mp.inverted() @ Matrix.Translation(hp))
        g.vertex_groups.new(name=hb).add(list(range(len(g.data.vertices))), 1, 'REPLACE')
        setact(arm, None)
        pick(g, o)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.join()
    for clip in ('Sprint', 'Aim'):
        setact(arm, done[clip])
        pose(6)
        render(f'{n}_{clip}', [o], eye=Vector((.9, -1, .25)), w=220, h=220)
    setact(arm, done['Idle'])
    pose(1)
    for x in list(bpy.context.scene.objects):
        if x not in (o, arm):
            bpy.data.objects.remove(x)
    export(n, None, 512, anim=True)


JOBS = [
    ('t72', t72), ('kamaz', kamaz), ('uaz', uaz), ('sandbags', sandbags), ('antenna', antenna), ('grass', grass),
    ('t80', lambda: simple('t80', 't80', 0, 9.6, n_tri=16000, camo=GREEN)),
    ('btr70', lambda: simple('btr70', 'btr70', 90, 7.5, n_tri=13000, camo=GREEN)),
    ('mtlb', lambda: simple('mtlb', 'mtlb', -90, 6.4, n_tri=13000, camo=SAND)),
    ('btr80', lambda: simple('btr80', 'btr80', 180, 7.6, n_tri=13000, px=256)),
    ('m777', lambda: simple('m777', 'm777', -90, 9.5, n_tri=9000, camo=SAND)),
    ('vaz', lambda: simple('vaz', 'vaz', 180, 4.1, n_tri=7000)),
    ('lada', lambda: simple('lada', 'lada', 180, 4.1, n_tri=7000)),
    ('covered_car', lambda: simple('covered_car', 'covered_car', 180, 4.4, n_tri=3500)),
    ('chicken', lambda: simple('chicken', 'chicken', 90, .42, axis=1, n_tri=2200, px=256)),
    ('house_scan', lambda: simple('house_scan', 'house_scan', 0, scale=1.35, n_tri=9000, px=1024)),
    ('house_wood', lambda: simple('house_wood', 'house_wood', 0, scale=.0105, n_tri=6000, drop=('Material__251',))),
    ('house_old', lambda: simple('house_old', 'house_old', 0, scale=1.1, n_tri=7000, drop=('trees', 'fences', 'ground_tile', 'rock'))),
    ('ruin_small', lambda: simple('ruin_small', 'ruin_small', 0, scale=4.2, n_tri=3400, px=1024)),
    ('ruin_wall', lambda: simple('ruin_wall', 'ruin_wall', 0, scale=1.2, n_tri=9000, px=1024)),
    ('wreck2', wreck2),
    ('crate', lambda: simple('crate', 'crate', 0, 1.1, axis=0, n_tri=1100, px=512)),
    ('crate2', lambda: simple('crate2', 'wooden_military_crate', 0, 1.2, axis=0, n_tri=1200)),
    ('generator', lambda: simple('generator', 'portable_generator', 0, 1.0, axis=0, n_tri=3000)),
    ('barrier', lambda: simple('barrier', 'concrete_road_barrier', 0, 2.2, axis=0, n_tri=700)),
    ('tyre', lambda: simple('tyre', 'old_tyre', 0, .9, axis=0, n_tri=700, px=256)),
    ('jerrycan', lambda: simple('jerrycan', 'metal_jerrycan_green', 0, .5, axis=2, n_tri=1500, px=256)),
    ('laptop', lambda: simple('laptop', 'classic_laptop', 0, .4, axis=0, n_tri=5000)),
    ('radio', lambda: simple('radio', 'vintage_radio_transceiver', 0, .55, axis=0, n_tri=6000)),
    ('shelf', lambda: simple('shelf', 'steel_frame_shelves_01', 0, 2.0, axis=2, n_tri=2500)),
    ('lamp', lambda: simple('lamp', 'caged_hanging_light', 0, 1.1, axis=0, n_tri=3000, px=256)),
    ('thermos', lambda: simple('thermos', 'plastic_thermos', 0, .3, axis=2, n_tri=1500, px=256)),
    ('quad', lambda: simple('quad', 'drone', 0, .5, axis=0, n_tri=12000, px=1024)),
    ('pitbike', lambda: simple('pitbike', 'pitbike', 90, 1.75, n_tri=6000, px=512, army=True)),
    ('moto', lambda: simple('moto', 'moto', -90, 2.05, n_tri=7000, army=True)),
    ('atv', lambda: simple('atv', 'atv', 180, 2.1, n_tri=6000, army=True)),
    ('pickup', lambda: simple('pickup', 'pickup', 180, 4.8, n_tri=9000, px=1024, army=True)),
    ('pickup_red', lambda: simple('pickup_red', 'pickup', 180, 4.8, n_tri=9000, px=1024)),
    ('bus', lambda: simple('bus', 'bus', 0, 9.5, n_tri=9000)),
    ('headset', lambda: simple('headset', 'headset', 0, .2, axis=0, n_tri=4000)),
    ('ak', lambda: simple('ak', 'ak', 0, .94, n_tri=4000)),
    ('birch_a', lambda: tree('birch_a', 'birch', ('birch-1',), 13)),
    ('birch_b', lambda: tree('birch_b', 'birch', ('birch-4',), 11)),
    ('birch_c', lambda: tree('birch_c', 'birch', ('birch-2',), 15)),
    ('pine_a', lambda: tree('pine_a', 'pines', ('Cylinder.001',), 15)),
    ('shrub_a', lambda: shrub('shrub_a', 'shrub_01', 1.3, 900)),
    ('shrub_b', lambda: shrub('shrub_b', 'shrub_03', 1.0, 900)),
    ('sol_ua', lambda: person('sol_ua', 'sol_ua', 1.82, True, gun=True)),
    ('sol_ru', lambda: person('sol_ru', 'sol_ru', 1.82, True, gun=True)),
    ('civ_f', lambda: person('civ_f', 'civ_f', 1.70, False)),
    ('civ_w', lambda: person('civ_w', 'civ_w', 1.78, False)),
    ('civ_m', lambda: person('civ_m', 'civ_m', 1.78, False, flip=True)),
]
only = [x for x in os.environ.get('ONLY', '').replace(',', ' ').split() if x]
for n, f in JOBS:
    if only and n not in only:
        continue
    try:
        f()
    except Exception as e:
        print('## ERR', n, e, '|', traceback.format_exc()[-420:].replace('\n', ' / '))
