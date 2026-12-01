import json,os,urllib.request,concurrent.futures as cf
H={'User-Agent':'asset-fetch'}
def g(u,p):
    if os.path.exists(p): return
    os.makedirs(os.path.dirname(p),exist_ok=True)
    for a in range(4):
        try: d=urllib.request.urlopen(urllib.request.Request(u,headers=H),timeout=120).read();break
        except Exception as e: err=e
    else: print('FAIL',u,err);return
    open(p,'wb').write(d)
S=json.load(open('tools/sources.json'))
if any(v['path']=='?' for v in S.values()):
    import gzip
    P=json.loads(gzip.decompress(urllib.request.urlopen('https://huggingface.co/datasets/allenai/objaverse/resolve/main/object-paths.json.gz',timeout=300).read()))
    for v in S.values():
        if v['path']=='?': v['path']=P[v['uid']]
J=[('https://huggingface.co/datasets/allenai/objaverse/resolve/main/'+v['path'],f'raw/{k}.glb') for k,v in S.items()]
[os.remove(p) for p in ['raw/ual.glb'] if os.path.exists(p) and os.path.getsize(p)<9999]
[os.remove(f'raw/{k}.glb') for k in ['mtlb'] if os.path.exists('raw/mtlb.glb') and not os.path.exists('raw/t80.glb')]
J.append(('https://media.githubusercontent.com/media/clintcan/3d-fighter/HEAD/assets/animations/UAL1_Standard.glb','raw/ual.glb'))
def api(a):
    p=f'raw/ph/{a}.json';g('https://api.polyhaven.com/files/'+a,p);return json.load(open(p)) if os.path.exists(p) else {}
for m in 'tree_small_02 island_tree_02 pine_tree_01 fir_tree_01 shrub_01 shrub_03 grass_medium_01 grass_medium_02 dandelion_01 portable_generator modular_electricity_poles concrete_road_barrier metal_jerrycan_green wooden_military_crate covered_car old_tyre dead_tree_trunk_02 rock_moss_set_01 classic_laptop vintage_radio_transceiver steel_frame_shelves_01 caged_hanging_light plastic_thermos'.split():
    f=api(m).get('gltf',{}).get('1k',{}).get('gltf')
    if not f: print('NO',m);continue
    J.append((f['url'],f'raw/ph/{m}/{m}.gltf'))
    J+=[(v['url'],f'raw/ph/{m}/{k}') for k,v in f.get('include',{}).items()]
for t in 'brown_mud_leaves_01 grass_path_2 aerial_grass_rock dirt_aerial_03 forest_leaves_02 asphalt_02 brick_wall_006 grey_plaster_02 concrete_debris preconcrete_wall_001 clay_roof_tiles_02 corrugated_iron burned_ground_01 damaged_plaster concrete_wall_006 brown_planks_03 dry_ground_01 leafy_grass'.split():
    f=api(t)
    if not f: print('NO',t)
    J+=[(f[n]['1k']['jpg']['url'],f'raw/ph/tex/{t}_{n}.jpg') for n in ('Diffuse','nor_gl','arm') if n in f]
for h in 'kloofendal_48d_partly_cloudy_puresky overcast_soil_puresky belfast_sunset_puresky'.split():
    f=api(h)
    if f: J.append((f['hdri']['2k']['hdr']['url'],f'raw/ph/sky/{h}.hdr'))
    else: print('NO',h)
with cf.ThreadPoolExecutor(8) as ex: list(ex.map(lambda j:g(*j),J))
