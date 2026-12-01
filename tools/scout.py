"""Поиск свободных моделей (CC0, CC-BY) по названию; вытащенное из чужих игр отсеивается."""
import gzip, json, os, re, urllib.request, concurrent.futures as cf
B = 'https://huggingface.co/datasets/allenai/objaverse/resolve/main/'
G = {
    'arms': r'(fps|first person|1st person|fp)[ _-]*(arms?|hands?)|gloved hands?|tactical gloves?|arms? rig|hands? rig',
    'granny': r'grandma|granny|grandmother|old (woman|lady)|elderly (woman|lady)|babushka',
    'grandpa': r'grandpa|grandfather|elderly man|old man (character|rig)',
    'sol': r'(modern|army|military|special forces|tactical|infantry|combat) (soldier|operator|man)|soldier',
    'medic': r'medic\b|stretcher|first aid',
    'truck': r'military truck|army truck|ural[- ]?4320|mrap|humvee|hmmwv|armored (car|truck)|bushmaster|cougar|kozak',
    'house': r'panel (house|building)|soviet (apartment|building|house|block)|khrush|brezhnev|apartment (building|block)',
    'tx': r'(radio ?master|taranis|rc (transmitter|controller)|radio transmitter|drone (remote|controller))',
    'helm': r'(ballistic|tactical|combat|fast|ach|mich) helmet',
}
BAD = re.compile(r'fortnite|call of duty|\bcod\b|tf2|pubg|minecraft|halo|csgo|counter|fallout|roblox|battlefield|overwatch|apex|valorant|rainbow|star ?wars|marvel|gta|metro|stalker|half.?life|resident|zombie|undead|nazi|\bss\b|roman|medieval|fantasy|toy|lego|low ?poly|cartoon|anime|print', re.I)
R = {k: re.compile(v, re.I) for k, v in G.items()}


def meta(i):
    u = f'{B}metadata/000-{i:03d}.json.gz'
    for _ in range(3):
        try:
            d = json.loads(gzip.decompress(urllib.request.urlopen(u, timeout=90).read()))
            break
        except Exception:
            d = {}
    o = []
    for k, v in d.items():
        n = v.get('name') or ''
        t = ' '.join(x.get('name') or '' for x in v.get('tags') or [])
        if v.get('license') not in ('by', 'cc0') or BAD.search(n) or BAD.search(t):
            continue
        f = v.get('faceCount') or 0
        if not 1500 < f < 260000:
            continue
        for g, r in R.items():
            if r.search(n):
                o.append((g, v.get('likeCount') or 0, k, n, f, v.get('animationCount') or 0, (v.get('user') or {}).get('username'), v['license'], t[:80]))
                break
    return o


with cf.ThreadPoolExecutor(12) as ex:
    L = [x for l in ex.map(meta, range(160)) for x in l]
P = json.loads(gzip.decompress(urllib.request.urlopen(B + 'object-paths.json.gz', timeout=200).read()))
os.makedirs('raw', exist_ok=True)
J = []
for g in G:
    top = sorted([x for x in L if x[0] == g], key=lambda x: -x[1])[:12 if g in ('arms', 'sol', 'granny') else 7]
    for j, x in enumerate(top):
        print(f'{g}{j:02d}', *x[1:], flush=True)
        J.append((f'raw/{g}{j:02d}.glb', P[x[2]]))
for k, u in {'zk0': 'd537595d', 'zk1': '6449c711', 'zk2': '4c759da8', 'zk3': 'e86a62f4', 'zk4': '67468672', 'zk5': 'cc995450', 'zk6': 'a1eaff36', 'zk7': '09823ece'}.items():
    q = [p for p in P if p.startswith(u)]
    if q:
        print(k, q[0])
        J.append((f'raw/{k}.glb', P[q[0]]))


def get(j):
    try:
        urllib.request.urlretrieve(B + j[1], j[0])
    except Exception as e:
        print('FAIL', j, e)


with cf.ThreadPoolExecutor(8) as ex:
    list(ex.map(get, J))
