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


def bake(o, px=1024):
    """Запечь повторяющиеся текстуры в одну развёртку."""
    me = o.data
    src = next((l.name for l in me.uv_layers if l.active_render), me.uv_layers[0].name)
    me.uv_layers.new(name='bake')
    me.uv_layers['bake'].active = True
    me.uv_layers[src].active_render = True
    pick(o)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    im = bpy.data.images.new('baked', px, px)
    for m in me.materials:
        nt = m.node_tree
        for n in nt.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                n.inputs['Metallic'].default_value = 0
                for l in list(n.inputs['Metallic'].links):
                    nt.links.remove(l)
        n = nt.nodes.new('ShaderNodeTexImage')
        n.image = im
        nt.nodes.active = n
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.samples = 2
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, margin=4, use_clear=True)
    im.pack()
    for n in [l.name for l in me.uv_layers if l.name != 'bake']:
        me.uv_layers.remove(me.uv_layers[n])
    m = bpy.data.materials.new('baked')
    m.use_nodes = True
    t = m.node_tree.nodes.new('ShaderNodeTexImage')
    t.image = im
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value = .85
    m.node_tree.links.new(t.outputs[0], b.inputs['Base Color'])
    k = len(me.materials)
    me.materials.clear()
    me.materials.append(m)
    for p in me.polygons:
        p.material_index = 0
    print('## bake', k, '-> 1')


def atlas(o, px=1024):
    """Все материалы модели в одну текстуру: один вызов отрисовки вместо двадцати."""
    me = o.data
    mats = list(me.materials)
    used = sorted({p.material_index for p in me.polygons})
    if len(used) < 2:
        return
    if not me.uv_layers:
        me.uv_layers.new(name='UVMap')
    uvl = me.uv_layers.active or me.uv_layers[0]
    uv = np.empty(len(me.loops) * 2)
    uvl.data.foreach_get('uv', uv)
    uv = uv.reshape(-1, 2)
    layers = {}
    for l in me.uv_layers:
        a = np.empty(len(me.loops) * 2)
        l.data.foreach_get('uv', a)
        layers[l.name] = a.reshape(-1, 2)
    main = next((l.name for l in me.uv_layers if l.active_render), me.uv_layers[0].name)
    uvn = {}
    for k in used:
        m = mats[k] if k < len(mats) else None
        nm = main
        for nd in (m.node_tree.nodes if m and m.use_nodes else []):
            if nd.type == 'UVMAP' and nd.uv_map in layers:
                nm = nd.uv_map
        uvn[k] = nm
    pm = np.empty(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get('material_index', pm)
    ls = np.empty(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get('loop_start', ls)
    lt = np.empty(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get('loop_total', lt)
    lm = np.empty(len(me.loops), dtype=np.int32)
    for i in range(len(pm)):
        sl = slice(ls[i], ls[i] + lt[i])
        lm[sl] = pm[i]
        src = layers[uvn[pm[i]]][sl]
        if np.ptp(src) < 1e-9:
            # у приклеенных частей (автомат) развёртка лежит в другом слое
            for a in layers.values():
                if np.ptp(a[sl]) > 1e-9:
                    src = a[sl]
                    break
        uv[sl] = src
        uv[sl] -= np.floor(uv[sl].mean(0) + 1e-6)
    info = {}
    for k in used:
        m = mats[k] if k < len(mats) else None
        img, col, al, masked = None, (.5, .5, .5), 1.0, False
        if m and m.use_nodes:
            for nd in m.node_tree.nodes:
                if nd.type == 'BSDF_PRINCIPLED':
                    col = tuple(nd.inputs['Base Color'].default_value[:3])
                    al = nd.inputs['Alpha'].default_value
                    if nd.inputs['Base Color'].links:
                        n = nd.inputs['Base Color'].links[0].from_node
                        while n and n.type != 'TEX_IMAGE':
                            q = [i.links[0].from_node for i in n.inputs if i.links]
                            n = q[0] if q else None
                        img = n.image if n and n.image and n.image.size[0] else None
                        masked = bool(nd.inputs['Alpha'].links)
        if img is not None:
            u = uv[lm == k]
            if len(u) and (u.min() < -.12 or u.max() > 1.12):
                print('## atlas tiling', o.name, m.name, u.min(), u.max())
                return bake(o, px)
                uv[lm == k] = np.clip(u, 0, 1)
        if al < .6:
            col, img = (.015, .018, .022), None
        info[k] = (img, col, masked)
    n = math.ceil(math.sqrt(len(used)))
    T = px // n
    A = np.ones((px, px, 4), dtype=np.float32)
    for j, k in enumerate(used):
        img, col, masked = info[k]
        x, y = j % n, j // n
        if img is not None:
            w, h = img.size
            a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, -1)
            st = max(1, int(min(w, h) / T / 2))
            iy = (np.arange(T) * h // T)
            ix = (np.arange(T) * w // T)
            t = a[iy][:, ix]
            if st > 1:
                t = (t + a[np.minimum(iy + st, h - 1)][:, ix] + a[iy][:, np.minimum(ix + st, w - 1)] + a[np.minimum(iy + st, h - 1)][:, np.minimum(ix + st, w - 1)]) / 4
            t = t[:, :, :4] if t.shape[2] >= 4 else np.dstack([t[:, :, :3], np.ones((T, T))])
            if not masked:
                t[:, :, 3] = 1
            A[y * T:y * T + T, x * T:x * T + T] = t
            s_ = lm == k
            pad = 1.5 / T
            uv[s_] = (np.array([x, y]) + pad + np.clip(uv[s_], 0, 1) * (1 - 2 * pad)) * T / px
        else:
            c = [(12.92 * v if v <= .0031308 else 1.055 * v ** (1 / 2.4) - .055) for v in col]
            A[y * T:y * T + T, x * T:x * T + T, :3] = c
            uv[lm == k] = (np.array([x, y]) + .5) * T / px
    keep = uvl.name
    for n_ in [l.name for l in me.uv_layers if l.name != keep]:
        me.uv_layers.remove(me.uv_layers[n_])
    me.uv_layers[keep].data.foreach_set('uv', uv.reshape(-1))
    im = bpy.data.images.new('atlas', px, px, alpha=True)
    im.pixels[:] = A.reshape(-1)
    im.pack()
    hasmask = any(v[2] for v in info.values())
    m = bpy.data.materials.new('atlas')
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value = .82
    t = m.node_tree.nodes.new('ShaderNodeTexImage')
    t.image = im
    m.node_tree.links.new(t.outputs[0], b.inputs['Base Color'])
    if hasmask:
        r = m.node_tree.nodes.new('ShaderNodeMath')
        r.operation = 'GREATER_THAN'
        r.inputs[1].default_value = .5
        m.node_tree.links.new(t.outputs[1], r.inputs[0])
        m.node_tree.links.new(r.outputs[0], b.inputs['Alpha'])
    me.materials.clear()
    me.materials.append(m)
    for p in me.polygons:
        p.material_index = 0
    print('## atlas', len(used), '-> 1', 'mask' if hasmask else '')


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
    else:
        atlas(o, max(px, 512))
    export(n, o, max(px, 512) if len(o.data.materials) == 1 else px)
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
    decimate(o, 11000)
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
    atlas(o, 256)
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
    decimate(o, 6000)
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


def fpv():
    """Свой FPV-квадрокоптер: рама X, моторы, винты, батарея, камера, заряд. Он же на иконке."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = {}
    for n, c, r, me in (('carbon', (.018, .018, .02), .42, .2), ('metal', (.35, .36, .38), .3, .9), ('org', (.85, .30, .03), .4, 0), ('bat', (.04, .045, .05), .6, 0),
                        ('lens', (.01, .02, .05), .05, .4), ('prop', (.05, .055, .05), .35, 0), ('wire', (.5, .03, .02), .5, 0), ('warh', (.16, .18, .09), .6, .1)):
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = m.node_tree.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = (*c, 1)
        b.inputs['Roughness'].default_value = r
        b.inputs['Metallic'].default_value = me
        M[n] = m

    def fin(m, bev=.0015):
        o = bpy.context.object
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if bev:
            x = o.modifiers.new('b', 'BEVEL')
            x.width, x.segments = bev, 2
            bpy.ops.object.modifier_apply(modifier='b')
        o.data.materials.append(M[m])
        return o

    def box(m, p, d, rz=0, rx=0, bev=.0015):
        bpy.ops.mesh.primitive_cube_add(size=1, location=p, rotation=(rx, 0, rz), scale=d)
        return fin(m, bev)

    def cyl(m, p, r, h, rot=(0, 0, 0), seg=28, bev=.001):
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=seg, location=p, rotation=rot)
        return fin(m, bev)
    box('carbon', (0, 0, .03), (.06, .2, .004))
    box('carbon', (0, 0, .062), (.052, .19, .003))
    for x in (-.02, .02):
        for y in (-.08, -.02, .04, .085):
            cyl('org', (x, y, .046), .003, .03)
    box('wire', (0, -.01, .042), (.036, .036, .008))
    box('carbon', (0, .04, .042), (.03, .03, .012))
    for a in range(4):
        t = math.pi / 4 + a * math.pi / 2
        c, s_ = math.cos(t), math.sin(t)
        box('carbon', (c * .085, s_ * .085, .03), (.17, .022, .006), t)
        x, y = c * .16, s_ * .16
        cyl('carbon', (x, y, .033), .022, .006)
        cyl('metal', (x, y, .044), .0165, .018)
        cyl('org', (x, y, .052), .0168, .004)
        cyl('metal', (x, y, .064), .004, .016)
        for k in range(3):
            q = t * 3 + k * 2.094
            for j in range(5):
                r = .012 + j * .0165
                w = (.012, .017, .018, .015, .009)[j]
                box('prop', (x + math.cos(q) * (r + .008), y + math.sin(q) * (r + .008), .066), (.018, w, .0022), q, .28 - j * .04, 0)
        box('wire', (c * .07, s_ * .07, .0345), (.12, .004, .003), t, 0, 0)
    box('bat', (0, -.005, .085), (.05, .13, .038), bev=.004)
    box('org', (0, -.005, .085), (.0515, .014, .0395), bev=.002)
    box('org', (0, .045, .085), (.0515, .010, .0395), bev=.002)
    box('carbon', (-.02, .105, .05), (.003, .03, .034))
    box('carbon', (.02, .105, .05), (.003, .03, .034))
    box('bat', (0, .112, .05), (.024, .022, .024), 0, .35)
    cyl('metal', (0, .126, .054), .009, .012, (math.pi / 2 + .35, 0, 0))
    cyl('lens', (0, .133, .0565), .0075, .004, (math.pi / 2 + .35, 0, 0))
    cyl('warh', (0, .03, .0), .022, .16, (math.pi / 2, 0, 0))
    bpy.ops.mesh.primitive_cone_add(radius1=.022, radius2=.004, depth=.05, location=(0, .135, 0), rotation=(-math.pi / 2, 0, 0), vertices=28)
    fin('warh')
    cyl('carbon', (0, -.13, .075), .002, .08, (.5, 0, 0))
    cyl('org', (0, -.15, .112), .012, .006, (.5, 0, 0))
    o = join()
    bpy.ops.object.shade_smooth_by_angle(angle=.6)
    sc = bpy.context.scene
    # иконка: дрон на закатном поле
    for nm, alpha in (('icon_fg', True),):
        sc.render.engine = 'CYCLES'
        sc.cycles.samples = 160
        sc.cycles.use_denoising = False
        sc.render.film_transparent = True
        sc.render.resolution_x = sc.render.resolution_y = 864
        sc.view_settings.view_transform = 'Standard'
        w = bpy.data.worlds.new('w')
        sc.world = w
        w.use_nodes = True
        w.node_tree.nodes['Background'].inputs[0].default_value = (.35, .42, .55, 1)
        for loc, e, col in (((.5, .6, .7), 14, (1, .55, .22)), ((-.6, .2, .5), 5, (.4, .6, 1)), ((0, .9, .15), 3, (1, .8, .6))):
            l = bpy.data.lights.new('l', 'AREA')
            l.energy, l.color, l.size = e, col, .5
            lo = bpy.data.objects.new('l', l)
            sc.collection.objects.link(lo)
            lo.location = loc
            lo.rotation_euler = (Vector((0, 0, .04)) - lo.location).to_track_quat('-Z', 'Y').to_euler()
        cam = bpy.data.cameras.new('c')
        co_ = bpy.data.objects.new('c', cam)
        sc.collection.objects.link(co_)
        sc.camera = co_
        cam.lens = 60
        co_.location = (.34, .72, .42)
        co_.rotation_euler = (Vector((0, 0, .04)) - co_.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.abspath('out/fpv_0.png')
        bpy.ops.render.render(write_still=True)
    export('fpv', o)


def goggles():
    """FPV-очки: закрытый корпус, наличник, линзы, антенны, ремень с толщиной. Линзы смотрят в +Y."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = {}
    for n, c, r, me in (('shell', (.022, .024, .024), .42, 0), ('panel', (.05, .053, .05), .6, 0), ('foam', (.010, .010, .010), 1, 0), ('lens', (.02, .03, .05), .04, .2),
                        ('strap', (.030, .033, .026), .95, 0), ('org', (.80, .28, .03), .45, 0), ('metal', (.4, .4, .4), .3, .9), ('led', (.1, .8, .25), .3, 0), ('white', (.6, .6, .56), .6, 0)):
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = m.node_tree.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = (*c, 1)
        b.inputs['Roughness'].default_value = r
        b.inputs['Metallic'].default_value = me
        M[n] = m

    def fin(m, bev=.0, seg=3):
        o = bpy.context.object
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if bev:
            x = o.modifiers.new('b', 'BEVEL')
            x.width, x.segments = bev, seg
            bpy.ops.object.modifier_apply(modifier='b')
        o.data.materials.append(M[m])
        return o

    def box(m, p, d, rot=(0, 0, 0), bev=.002, seg=3):
        bpy.ops.mesh.primitive_cube_add(size=1, location=p, rotation=rot, scale=d)
        return fin(m, bev, seg)

    def cyl(m, p, r, h, rot=(0, 0, 0), bev=.0008, seg=32):
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=seg, location=p, rotation=rot)
        return fin(m, bev, 2)
    X, Y = (0, math.pi / 2, 0), (math.pi / 2, 0, 0)
    box('shell', (0, 0, .05), (.168, .070, .092), bev=.015, seg=5)
    box('panel', (0, -.036, .05), (.128, .010, .066), bev=.004)
    box('shell', (0, -.0405, .05), (.094, .004, .044), bev=.0015)
    box('org', (-.030, -.0428, .035), (.020, .001, .005), bev=0)
    for i in range(5):
        box('foam', (.040, -.0425, .040 + i * .006), (.018, .0012, .0022), bev=0)
    cyl('led', (-.052, -.0405, .076), .0022, .004, Y)
    for x in (-.034, .0, .034):
        cyl('panel', (x, 0, .0965), .0055, .006)
    cyl('metal', (.058, 0, .0975), .0075, .007)
    # наличник: рамка с вырезом под нос и стенки к лицу
    for x in (-1, 1):
        box('foam', (x * .076, .050, .05), (.017, .042, .090), (0, 0, x * -.16), bev=.006)
    box('foam', (0, .050, .0905), (.152, .040, .016), (.10, 0, 0), bev=.006)
    for x in (-1, 1):
        box('foam', (x * .046, .050, .0105), (.062, .038, .016), (0, x * -.18, 0), bev=.006)
        box('foam', (x * .0115, .049, .025), (.012, .032, .032), (0, x * .34, 0), bev=.004)
    box('shell', (0, .0345, .05), (.146, .004, .082), bev=.001)
    for x in (-.033, .033):
        cyl('panel', (x, .040, .053), .0265, .012, Y)
        cyl('foam', (x, .0435, .053), .0245, .010, Y)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=.0228, segments=32, ring_count=16, location=(x, .044, .053), scale=(1, .28, 1))
        fin('lens')
    # антенны: «грибки»
    for x, t in ((-.066, -.30), (.066, .30)):
        cyl('metal', (x, -.022, .100), .0048, .012)
        cyl('foam', (x + math.sin(t) * .022, -.022, .122), .0018, .046, (0, t, 0))
        cyl('org' if x < 0 else 'white', (x + math.sin(t) * .050, -.022, .150), .015, .013, (0, t, 0), .004)
    cyl('foam', (.060, -.030, .016), .003, .02, Y)
    # ремень: лента по эллипсу вокруг головы и лента через макушку, с толщиной
    def band(pts, w, th, up):
        V, F = [], []
        n = len(pts)
        for i, p in enumerate(pts):
            a, b = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, n - 1)])
            t = (b - a).normalized()
            u = up(Vector(p), t).normalized()
            o = t.cross(u).normalized()
            c = Vector(p)
            V += [c + u * w / 2 + o * th / 2, c - u * w / 2 + o * th / 2, c - u * w / 2 - o * th / 2, c + u * w / 2 - o * th / 2]
            if i:
                k = i * 4
                for j in range(4):
                    F.append((k - 4 + j, k - 4 + (j + 1) % 4, k + (j + 1) % 4, k + j))
        F += [(3, 2, 1, 0), (n * 4 - 4, n * 4 - 3, n * 4 - 2, n * 4 - 1)]
        me = bpy.data.meshes.new('band')
        me.from_pydata(V, [], F)
        ob = bpy.data.objects.new('band', me)
        bpy.context.scene.collection.objects.link(ob)
        pick(ob)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode='OBJECT')
        me.materials.append(M['strap'])
    side = [(.084 * math.cos(a), .020 + .165 * math.sin(a), .05 + .012 * math.sin(a)) for a in np.linspace(0, math.pi, 41)]
    band(side, .030, .0032, lambda p, t: Vector((0, 0, 1)))
    top = [(0, .092 - .093 * math.cos(a), .088 + .072 * math.sin(a) - .022 * (a / math.pi)) for a in np.linspace(.08, math.pi, 31)]
    band(top, .026, .0032, lambda p, t: Vector((1, 0, 0)))
    for x in (-1, 1):
        box('panel', (x * .0845, .018, .05), (.007, .030, .038), bev=.002)
        cyl('metal', (x * .0885, .018, .05), .006, .003, X)
    box('shell', (0, .186, .062), (.050, .007, .034), bev=.0025)
    box('org', (0, .1905, .062), (.020, .001, .008), bev=0)
    o = join()
    bpy.ops.object.shade_smooth_by_angle(angle=.7)
    place(o, 0, scale=1.15)
    atlas(o, 256)
    render('headset', [o], eye=Vector((.8, 1, .5)), path='out/headset_0.png')
    render('headset', [o], eye=Vector((-.9, -1, .5)), path='out/headset_1.png')
    export('headset', o)


# ---------- люди ----------
MAP = {'Hips': 'pelvis', 'Spine': 'spine_01', 'Spine1': 'spine_02', 'Spine2': 'spine_03', 'Neck': 'neck_01', 'Head': 'Head'}
for S, s in (('Left', 'l'), ('Right', 'r')):
    MAP.update({f'{S}Shoulder': f'clavicle_{s}', f'{S}Arm': f'upperarm_{s}', f'{S}ForeArm': f'lowerarm_{s}', f'{S}Hand': f'hand_{s}',
                f'{S}UpLeg': f'thigh_{s}', f'{S}Leg': f'calf_{s}', f'{S}Foot': f'foot_{s}', f'{S}ToeBase': f'ball_{s}'})
NEXT = {f'{S}{a}': f'{S}{b}' for S in ('Left', 'Right') for a, b in (('Arm', 'ForeArm'), ('ForeArm', 'Hand'), ('UpLeg', 'Leg'), ('Leg', 'Foot'))}
CLIPS = {'Idle': 'Idle_Loop', 'Walk': 'Walk_Loop', 'Jog': 'Jog_Fwd_Loop', 'Sprint': 'Sprint_Loop', 'Aim': 'Pistol_Idle_Loop', 'Crouch': 'Crouch_Idle_Loop', 'Death': 'Death01', 'Ride': 'Driving_Loop',
         'Talk': 'Idle_Talking_Loop', 'Phone': 'Idle_Torch_Loop', 'Drink': 'Interact', 'Fix': 'Fixing_Kneeling', 'Hit': 'Hit_Chest'}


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


def person(n, src, H, rigged, flip=False, gun=False, n_tri=7000, rider=False, elder=None, drop=(), px=1024):
    load(src)
    for x in [x for x in meshes() if any(d in x.name for d in drop)]:
        bpy.data.objects.remove(x)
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
    FW, RT, UP = Vector((0, -1, 0)), Vector((-1, 0, 0)), Vector((0, 0, 1))

    def local(k, W):
        bone = arm.data.bones[tb[k]]
        p = bone.parent
        pk = key(p.name) if p else None
        pw = W[pk] if pk in W else (arm.matrix_world @ p.matrix_local).to_quaternion() if p else Quaternion()
        rl = ((p.matrix_local.inverted() if p else Matrix()) @ bone.matrix_local).to_quaternion()
        return rl.inverted() @ pw.inverted() @ W[k]

    def apply(W, hip):
        for k in order:
            pb = arm.pose.bones[tb[k]]
            pb.rotation_quaternion = local(k, W)
            if k == 'Hips':
                pb.location = rest[k].to_quaternion().inverted() @ (hip - rest[k].translation)
        bpy.context.view_layer.update()

    def at(k):
        return (arm.matrix_world @ arm.pose.bones[tb[k]].matrix).translation

    def ik(W, up, lo, end, T, pole):
        s0, e0, h0 = at(up), at(lo), at(end)
        l1, l2 = (e0 - s0).length, (h0 - e0).length
        v = T - s0
        d = min(max(v.length, abs(l1 - l2) + .01), (l1 + l2) * .995)
        n = v.normalized()
        c = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
        q = (pole - n * pole.dot(n)).normalized()
        E = s0 + n * (l1 * c) + q * (l1 * math.sqrt(max(0, 1 - c * c)))
        W[up] = (e0 - s0).rotation_difference(E - s0) @ W[up]
        W[lo] = (h0 - e0).rotation_difference(s0 + n * d - E) @ W[lo]

    def retarget(f):
        pose(f)
        G = {x: wp(src_a, x) for x in sb}
        W = {}
        for k in order:
            d = G[MAP[k]].to_quaternion() @ ref[MAP[k]].to_quaternion().inverted()
            W[k] = d @ align[k] @ rest[k].to_quaternion()
            if elder and k not in ('Hips',) and 'Leg' not in k and 'Foot' not in k and 'Toe' not in k:
                # сутулость: спина вперёд, голова поднята
                W[k] = Quaternion((1, 0, 0), math.radians({'Spine': 8, 'Spine1': 17, 'Spine2': 25, 'Neck': 22, 'Head': 6}.get(k, 20))) @ W[k]
        return W, rest['Hips'].translation + (G['pelvis'].translation - ref['pelvis'].translation) * ratio

    arm.animation_data_clear()
    setact(src_a, bpy.data.actions['Pistol_Idle_Loop'])
    H0 = retarget(1)[0]['RightHand']
    LF = rest['LeftForeArm'].to_quaternion().inverted() @ rest['LeftHand'].to_quaternion()
    RF = rest['RightForeArm'].to_quaternion().inverted() @ rest['RightHand'].to_quaternion()
    clips = {'Ride': 'Driving_Loop'} if rider else {k: v for k, v in CLIPS.items() if k != 'Ride' and v in bpy.data.actions}
    done = {}
    for clip, sn in clips.items():
        a0 = bpy.data.actions[sn]
        setact(src_a, a0)
        f0, f1 = (int(round(x)) for x in a0.frame_range)
        if rider:
            f1 = f0
        step = 2 if f1 - f0 > 8 else 1
        fr = list(range(f0, f1 + 1, step))
        if fr[-1] != f1:
            fr.append(f1)
        rec = []
        for f in fr:
            W, hip = retarget(f)
            if rider:
                hip = Vector((0, 0, 0))
                for k in order:
                    if not any(x in k for x in ('Leg', 'Foot', 'Toe', 'Hips')):
                        lean = {'Spine': 14, 'Spine1': 20, 'Spine2': 26, 'Neck': 12, 'Head': 2}.get(k, 26)
                        W[k] = Quaternion((1, 0, 0), math.radians(lean)) @ (rest[k].to_quaternion() if k in ('Spine', 'Spine1', 'Spine2', 'Neck', 'Head') else W[k])
                W['Hips'] = Quaternion((1, 0, 0), math.radians(8)) @ rest['Hips'].to_quaternion()
                apply(W, hip)
                for S, sg in (('Right', 1), ('Left', -1)):
                    ik(W, f'{S}Arm', f'{S}ForeArm', f'{S}Hand', FW * .50 + UP * .30 + RT * sg * .34, RT * sg * .8 - UP * .5)
                    W[f'{S}Hand'] = W[f'{S}ForeArm'] @ (RF if S == 'Right' else LF)
                    ik(W, f'{S}UpLeg', f'{S}Leg', f'{S}Foot', FW * .10 - UP * .50 + RT * sg * .19, FW + RT * sg * .35 + UP * .3)
                    W[f'{S}Foot'] = rest[f'{S}Foot'].to_quaternion()
                    W[f'{S}ToeBase'] = rest[f'{S}ToeBase'].to_quaternion()
            elif gun and clip != 'Death':
                apply(W, hip)
                C = at('Spine2')
                if clip == 'Aim':
                    rh, gd, lf = C + RT * .12 + FW * .22 + UP * .15, FW, .30
                elif clip == 'Crouch':
                    rh, gd, lf = C + RT * .12 + FW * .24 + UP * .06, (FW - UP * .25).normalized(), .28
                else:
                    rh, gd, lf = C + RT * .13 + FW * .21 - UP * .06, (FW * .62 - RT * .62 - UP * .42).normalized(), .26
                ik(W, 'RightArm', 'RightForeArm', 'RightHand', rh, RT * .6 - UP)
                W['RightHand'] = FW.rotation_difference(gd) @ H0
                ik(W, 'LeftArm', 'LeftForeArm', 'LeftHand', rh + gd * lf - UP * .03, -RT * .7 - UP)
                W['LeftHand'] = W['LeftForeArm'] @ LF
            rec.append((f, {k: local(k, W) for k in order}, rest['Hips'].to_quaternion().inverted() @ (hip - rest['Hips'].translation)))
        act = bpy.data.actions.new(clip)
        arm.animation_data_create()
        arm.animation_data.action = act
        last = {}
        for f, Q, loc in rec:
            for k, q in Q.items():
                if k in last and last[k].dot(q) < 0:
                    q = -q
                last[k] = q
                pb = arm.pose.bones[tb[k]]
                pb.rotation_quaternion = q
                pb.keyframe_insert('rotation_quaternion', frame=f - f0 + 1)
            pb = arm.pose.bones[tb['Hips']]
            pb.location = loc
            pb.keyframe_insert('location', frame=f - f0 + 1)
        if clip in ('Walk', 'Jog', 'Sprint'):
            # скорость опорной стопы: сколько метров в секунду реально шагает анимация
            bpy.context.view_layer.update()
            ys, zs = [], []
            for f_, Q, l_ in rec:
                pose(f_ - f0 + 1)
                v_ = at('LeftFoot')
                ys.append(v_.y)
                zs.append(v_.z)
            sp = [(ys[i + 1] - ys[i]) / step * sc.render.fps for i in range(len(ys) - 1) if zs[i] < min(zs) + .05]
            print('## gait', n, clip, round(float(np.median(sp)), 2) if sp else None)
        done[clip] = act
        arm.animation_data_clear()
        for pb in arm.pose.bones:
            pb.matrix_basis = Matrix()
    for x in list(bpy.data.actions):
        if x not in done.values():
            bpy.data.actions.remove(x)
    bpy.data.objects.remove(src_a)
    if elder:
        ex = []

        def add(col, grp):
            x = bpy.context.object
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            m_ = bpy.data.materials.new('e')
            m_.use_nodes = True
            m_.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*col, 1)
            m_.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .95
            x.data.materials.append(m_)
            x.vertex_groups.new(name=tb[grp]).add(list(range(len(x.data.vertices))), 1, 'REPLACE')
            ex.append(x)
        hd = rest['Head'].translation
        hz = co(o)[:, 2].max()
        cz, rr = (hd.z + hz) / 2 + .02, (hz - hd.z) * .56
        if elder == 'f':
            a_ = co(o)
            top = a_[:, 2] > hd.z - .015
            v_ = a_[top] - np.array([0, hd.y + .02, cz])
            q_ = np.linalg.norm(v_ / np.array([rr * .80, rr * .90, rr * 1.02]), axis=1)
            face = (v_[:, 1] < -rr * .35)
            f_ = np.where((q_ > 1) & ~face, 1 / np.maximum(q_, 1e-6), 1.0)
            a_[top] = np.array([0, hd.y + .02, cz]) + v_ * f_[:, None]
            body = (a_[:, 2] < hd.z - .02) & (a_[:, 2] > rest['Hips'].translation.z - .1) & (np.abs(a_[:, 0]) < .20)
            a_[body, 1] = hd.y + (a_[body, 1] - hd.y) * 1.22
            a_[body, 0] *= 1.10
            # волосы, что свисают ниже платка, прижать к шее
            low = (a_[:, 2] > hd.z - .16) & (a_[:, 2] <= hd.z - .015) & (np.abs(a_[:, 0]) < .15) & ((a_[:, 2] > hd.z - .10) | (np.abs(a_[:, 0]) < .09))
            r_ = np.hypot(a_[low, 0], a_[low, 1] - hd.y)
            g_ = np.minimum(1, .062 / np.maximum(r_, 1e-6))
            g_ = np.where(a_[low, 2] > hd.z - .085, g_, np.minimum(1, g_ * 1.9))
            l_ = a_[low]
            l_[:, 0] *= g_
            l_[:, 1] = hd.y + (l_[:, 1] - hd.y) * g_
            a_[low] = l_
            put(o, a_)
            # платок и длинная юбка
            bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=20, ring_count=12, location=(0, hd.y + .025, cz), scale=(rr * 1.0, rr * 1.12, rr * 1.16))
            x = bpy.context.object
            x.location.y += .012
            import bmesh
            bm = bmesh.new()
            bm.from_mesh(x.data)
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < -.45 and v.co.z < .40], context='VERTS')
            bm.to_mesh(x.data)
            bm.free()
            add((.34, .10, .09), 'Head')
            # концы платка лежат на плечах
            bpy.ops.mesh.primitive_cone_add(radius1=.175, radius2=.082, depth=.17, vertices=28, end_fill_type='NOTHING', location=(0, hd.y + .012, hd.z - .07))
            bpy.context.object.scale = (1.0, .82, 1.0)
            add((.34, .10, .09), 'Neck')
            # кофта на пуговицах поверх рубашки
            sp_ = rest['Spine1'].translation
            bpy.ops.mesh.primitive_cylinder_add(radius=.172, depth=.36, vertices=28, end_fill_type='NOTHING', location=(0, sp_.y + .0, sp_.z + .02))
            bpy.context.object.scale = (1.0, .84, 1.0)
            add((.16, .12, .10), 'Spine1')
            hp_ = rest['Hips'].translation
            bpy.ops.mesh.primitive_cone_add(radius1=.27, radius2=.16, depth=.72, vertices=24, end_fill_type='NOTHING', location=(0, hp_.y, hp_.z - .27))
            add((.10, .11, .19), 'Hips')
        else:
            # кепка и седая борода
            bpy.ops.mesh.primitive_cylinder_add(radius=rr * .92, depth=.055, vertices=24, location=(0, hd.y - .01, hz - .035))
            add((.12, .11, .10), 'Head')
            bpy.ops.mesh.primitive_cylinder_add(radius=rr * .62, depth=.012, vertices=20, location=(0, hd.y - rr * .72, hz - .055))
            add((.10, .09, .08), 'Head')
            bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=14, ring_count=8, location=(0, hd.y - .075, hd.z + .015), scale=(.052, .040, .062))
            add((.55, .54, .52), 'Head')
        # палка
        if elder == 'm':
            ha = rest['RightHand'].translation
            bpy.ops.mesh.primitive_cylinder_add(radius=.013, depth=.85, vertices=8, location=(ha.x - .06, ha.y - .02, ha.z - .40))
            add((.16, .09, .04), 'RightHand')
        for x in ex:
            x.data.transform(Matrix())
        pick(*ex, o)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.join()
    if gun:
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.abspath('raw/ak.glb'))
        new = [x for x in bpy.context.scene.objects if x not in before and x.type == 'MESH' and not x.name.startswith(('Round', 'Shell'))]
        for x in [x for x in bpy.context.scene.objects if x not in before and x.type == 'MESH' and x not in new]:
            bpy.data.objects.remove(x)
        g = join(new)
        decimate(g, 900)
        # начало координат в рукоятке, ствол +Y -> вперёд (-Y человека)
        a = (co(g) - np.array([-.8, -15.5, -8.0])) * .01
        a[:, 0] *= -1
        a[:, 1] *= -1
        put(g, a)
        hb = tb['RightHand']
        mr = arm.matrix_world @ arm.data.bones[hb].matrix_local
        g.data.transform(mr @ H0.to_matrix().to_4x4().inverted() @ Matrix.Translation(H0 @ Vector((0, .07, 0))))
        g.vertex_groups.new(name=hb).add(list(range(len(g.data.vertices))), 1, 'REPLACE')
        pick(g, o)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.join()
    for clip in (('Ride',) if rider else ('Idle', 'Walk', 'Jog', 'Sprint', 'Aim', 'Crouch')):
        setact(arm, done[clip])
        for i, fr in enumerate((1, 9)):
            pose(fr)
            render(f'{n}_{clip}', [o], eye=Vector((-.9, -1, .25)), w=300, h=300, path=f'out/{n}_{clip}_{i}.png')
    atlas(o, px)
    setact(arm, done['Ride' if rider else 'Idle'])
    pose(1)
    for x in list(bpy.context.scene.objects):
        if x not in (o, arm):
            bpy.data.objects.remove(x)
    export(n, None, px, anim=True)


def rc_tx():
    load('tx')
    lit()
    o = join()
    decimate(o, 9000)
    a = co(o)[:, :2]
    w, v = np.linalg.eigh(np.cov((a - a.mean(0)).T))
    ang = math.degrees(math.atan2(v[1, 1], v[0, 1]))
    # лицевая сторона смотрела в (+.8, -1): после поворота должна смотреть в -Y
    yaw = min((-ang + 180 * k for k in range(-2, 3)), key=lambda y: abs(y + 39))
    print('## tx yaw', round(yaw, 1))
    place(o, yaw, .20, axis=0)
    atlas(o, 1024)
    export('tx', o, 1024)
    render('tx', [o], eye=Vector((.3, -1, .4)), path='out/tx_0.png')
    render('tx', [o], eye=Vector((.2, -.2, 1)), path='out/tx_1.png')


def fpgun():
    """Вид от первого лица: автомат и две руки в перчатках на нём."""
    load('ak')
    for x in [x for x in meshes() if x.name.startswith(('Round', 'Shell'))]:
        bpy.data.objects.remove(x)
    g = join()
    a = co(g)
    k = .94 / np.ptp(a[:, 1])
    grip = Vector((np.array([-.8, -15.5, -8.0]) - 0) * k)
    put(g, a * k - np.array(grip))
    decimate(g, 9000)
    gun_mats = [g]
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath('raw/fparms.glb'))
    new = [x for x in bpy.context.scene.objects if x not in before]
    arm = [x for x in new if x.type == 'ARMATURE'][0]
    m = [x for x in new if x.type == 'MESH' and not x.name.startswith('Icosphere')][0]
    print('## arms bones', [(b.name, tuple(round(v, 3) for v in (arm.matrix_world @ b.head_local))) for b in arm.data.bones][:60])
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'

    def B(s):
        return [b for b in arm.pose.bones if b.name.startswith(s)]
    W = lambda pb: arm.matrix_world @ pb.head
    # пальцы сжать вокруг рукоятки: ось сгиба вдоль костяшек
    for S in 'LR':
        idx, pnk, wr = B(f'{S}_point1')[0], B(f'{S}_pink1')[0], B(f'{S}_wrist')[0]
        ax = (W(pnk) - W(idx)).normalized()
        palm = (W(idx) - W(wr)).normalized().cross(ax).normalized()
        tip = W(B(f'{S}_point3')[0]) - W(idx)
        sg = 1 if palm.dot(tip) > 0 else -1
        for f, degs in (('point', (30, 46, 30) if S == 'L' else (14, 30, 20)), ('middle', (46, 52, 34)), ('ring', (50, 54, 34)), ('pink', (52, 54, 34)), ('thumb', (6, 14, 18))):
            for i, d in enumerate(degs):
                pb = B(f'{S}_{f}{i + 1}')
                if not pb:
                    continue
                pb = pb[0]
                bpy.context.view_layer.update()
                mw = arm.matrix_world @ pb.matrix
                for s_ in ((1,) if f != 'thumb' else (1,)):
                    Rm = Matrix.Rotation(math.radians(d) * sg * s_, 4, ax)
                    T = Matrix.Translation(mw.translation)
                    pb.matrix = arm.matrix_world.inverted() @ (T @ Rm @ T.inverted() @ mw)
    bpy.context.view_layer.update()
    P = {S: (W(B(f'{S}_elbow')[0]).copy(), W(B(f'{S}_wrist')[0]).copy(), W(B(f'{S}_middle1')[0]).copy(), W(B(f'{S}_point1')[0]).copy(), W(B(f'{S}_pink1')[0]).copy()) for S in 'LR'}
    print('## arms pts', {k_: [tuple(round(c, 3) for c in v) for v in q] for k_, q in P.items()})
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(m.evaluated_get(dg))
    me.transform(m.matrix_world)
    sk = bpy.data.objects.new('hands', me)
    bpy.context.scene.collection.objects.link(sk)
    for x in new:
        try:
            bpy.data.objects.remove(x)
        except ReferenceError:
            pass
    parts = []
    mid = (P['L'][1].x + P['R'][1].x) / 2
    for S in 'LR':
        o = sk.copy()
        o.data = sk.data.copy()
        bpy.context.scene.collection.objects.link(o)
        side = 1 if P[S][1].x > mid else -1
        cut(o, lambda v: (v.x - mid) * side > 0)
        el, w, md, ix, pk = P[S]
        kk = .27 / (w - el).length
        # база руки: вперёд от локтя к запястью, вбок вдоль костяшек
        f0 = (md - w).normalized()
        l0 = (ix - pk).normalized()
        l0 = (l0 - f0 * l0.dot(f0)).normalized()
        M0 = Matrix((l0, f0, l0.cross(f0))).transposed()
        if S == 'R':
            # кисть сбоку рукоятки: пальцы вперёд-влево, указательный вверх
            f1, l1 = Vector((-.30, .90, .10)).normalized(), Vector((.10, .20, 1)).normalized()
            goal = Vector((.030, -.075, -.015))
        else:
            # ладонь снизу цевья: пальцы вправо-вперёд, костяшки вдоль ствола
            f1, l1 = Vector((.62, .55, .30)).normalized(), Vector((-.45, 1, .05)).normalized()
            goal = Vector((-.070, .205, .015))
        l1 = (l1 - f1 * l1.dot(f1)).normalized()
        M1 = Matrix((l1, f1, l1.cross(f1))).transposed()
        R = (M1 @ M0.inverted()).to_4x4()
        o.data.transform(Matrix.Translation(goal) @ R @ Matrix.Scale(kk, 4) @ Matrix.Translation(-w))
        parts.append(o)
    bpy.data.objects.remove(sk)
    o = join([g] + parts)
    atlas(o, 2048)
    export('fpgun', o, 2048)
    render('fpgun', [o], eye=Vector((.25, -1, .35)), path='out/fpgun_0.png', w=500, h=400)
    render('fpgun', [o], eye=Vector((-1, .3, .2)), path='out/fpgun_1.png', w=500, h=400)
    render('fpgun', [o], eye=Vector((.3, .1, 1)), path='out/fpgun2_0.png', w=500, h=400)
    render('fpgun', [o], eye=Vector((1, .2, -.2)), path='out/fpgun2_1.png', w=500, h=400)


JOBS = [
    ('t72', t72), ('kamaz', kamaz), ('uaz', uaz), ('sandbags', sandbags), ('antenna', antenna), ('grass', grass),
    ('t80', lambda: simple('t80', 't80', 0, 9.6, n_tri=10000, camo=GREEN)),
    ('btr70', lambda: simple('btr70', 'btr70', 90, 7.5, n_tri=8500, camo=GREEN)),
    ('mtlb', lambda: simple('mtlb', 'mtlb', -90, 6.4, n_tri=8500, camo=SAND)),
    ('btr80', lambda: simple('btr80', 'btr80', 180, 7.6, n_tri=9000, px=1024)),
    ('m777', lambda: simple('m777', 'm777', -90, 9.5, n_tri=9000, camo=SAND)),
    ('vaz', lambda: simple('vaz', 'vaz', 180, 4.1, n_tri=4500, px=1024)),
    ('lada', lambda: simple('lada', 'lada', 180, 4.1, n_tri=4500, px=1024)),
    ('covered_car', lambda: simple('covered_car', 'covered_car', 180, 4.4, n_tri=3500)),
    ('chicken', lambda: simple('chicken', 'chicken', 90, .42, axis=1, n_tri=2200, px=256)),
    ('house_scan', lambda: simple('house_scan', 'house_scan', 0, scale=1.35, n_tri=3800, px=1024)),
    ('house_wood', lambda: simple('house_wood', 'house_wood', 0, scale=.0105, n_tri=4200, px=1024, drop=('Material__251',))),
    ('house_old', lambda: simple('house_old', 'house_old', 0, scale=1.1, n_tri=4200, px=1024, drop=('trees', 'fences', 'ground_tile', 'rock'))),
    ('ruin_small', lambda: simple('ruin_small', 'ruin_small', 0, scale=4.2, n_tri=3400, px=1024)),
    ('ruin_wall', lambda: simple('ruin_wall', 'ruin_wall', 0, scale=1.2, n_tri=4500, px=1024)),
    ('wreck2', wreck2),
    ('crate', lambda: simple('crate', 'crate', 0, 1.1, axis=0, n_tri=1100, px=512)),
    ('crate2', lambda: simple('crate2', 'wooden_military_crate', 0, 1.2, axis=0, n_tri=1200)),
    ('generator', lambda: simple('generator', 'portable_generator', 0, 1.0, axis=0, n_tri=900)),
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
    ('bus', lambda: simple('bus', 'bus', 0, 9.5, n_tri=5000, px=1024)),
    ('headset', goggles),
    ('ak', lambda: simple('ak', 'ak', 0, .94, n_tri=4000)),
    ('birch_a', lambda: tree('birch_a', 'birch', ('birch-1',), 13)),
    ('birch_b', lambda: tree('birch_b', 'birch', ('birch-4',), 11)),
    ('birch_c', lambda: tree('birch_c', 'birch', ('birch-2',), 15)),
    ('pine_a', lambda: tree('pine_a', 'pines', ('Cylinder.001',), 15)),
    ('shrub_a', lambda: shrub('shrub_a', 'shrub_01', 1.3, 900)),
    ('shrub_b', lambda: shrub('shrub_b', 'shrub_03', 1.0, 900)),
    ('sol_ua', lambda: person('sol_ua', 'sol_ua', 1.82, True, gun=True, n_tri=11000, px=2048)),
    ('sol_ru', lambda: person('sol_ru', 'sol_ru', 1.82, True, gun=True, n_tri=11000, px=2048)),
    ('sol_x', lambda: person('sol_x', 'sol_x', 1.82, True, gun=True, n_tri=12000, drop=('ak74',), px=2048)),
    ('sol_cap', lambda: person('sol_cap', 'sol_cap', 1.82, True, gun=True, n_tri=9000, px=2048)),
    ('ural', lambda: simple('ural', 'ural', 180, 7.4, n_tri=8600, px=1024)),
    ('kamaz2', lambda: simple('kamaz2', 'kamaz2', 180, 7.6, n_tri=12000, px=1024)),
    ('tx', rc_tx),
    ('medkit', lambda: simple('medkit', 'medkit', 0, .26, axis=2, n_tri=1800, px=512)),
    ('fpgun', fpgun),
    ('rider_ua', lambda: person('rider_ua', 'sol_ua', 1.82, True, rider=True, n_tri=3800)),
    ('rider_ru', lambda: person('rider_ru', 'sol_ru', 1.82, True, rider=True, n_tri=3800)),
    ('fpv', fpv),
    ('old_f', lambda: person('old_f', 'civ_f', 1.56, False, n_tri=3600, elder='f')),
    ('old_m', lambda: person('old_m', 'civ_m', 1.66, False, flip=True, n_tri=3600, elder='m')),
    ('civ_f', lambda: person('civ_f', 'civ_f', 1.70, False, n_tri=4200)),
    ('civ_w', lambda: person('civ_w', 'civ_w', 1.78, False, n_tri=4200)),
    ('civ_m', lambda: person('civ_m', 'civ_m', 1.78, False, flip=True, n_tri=4200)),
]
only = [x for x in os.environ.get('ONLY', '').replace(',', ' ').split() if x]
for n, f in JOBS:
    if only and n not in only:
        continue
    try:
        f()
    except Exception as e:
        print('## ERR', n, e, '|', traceback.format_exc()[-420:].replace('\n', ' / '))
