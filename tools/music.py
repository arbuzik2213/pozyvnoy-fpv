# Музыка для радио: только CC0, лицензия проверяется на странице.
import json, os, re, subprocess, urllib.parse, urllib.request
H = {'User-Agent': 'Mozilla/5.0 asset-fetch'}


def g(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers=H), timeout=120).read()


os.makedirs('assets/music', exist_ok=True)
CR = []


def save(url, name, title, author):
    out = f'assets/music/{name}.ogg'
    try:
        open('/tmp/m.bin', 'wb').write(g(url))
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', '/tmp/m.bin', '-vn', '-t', '200', '-af', 'loudnorm=I=-18:TP=-2,afade=t=in:d=0.4', '-ac', '2', '-ar', '44100', '-c:a', 'libvorbis', '-q:a', '1.5', out], check=True)
        CR.append(f'{title} — {author}, CC0')
        print('## music', name, os.path.getsize(out) >> 10, 'KB')
        return True
    except Exception as e:
        print('## music ERR', name, str(e)[:120])
        return False


for cat, pages in {'calm': ['snowfall', 'next-to-you', 'the-field-of-dreams', 'tragic-ambient-main-menu', 'mysterious-ambience-song21'],
                   'beat': ['battle-theme-a', 'fast-fight-battle-music', 'cyberpunk-moonlight-sonata', 'bossa-nova', 'loading-screen-loop', 'menu-music']}.items():
    n = 0
    for p in pages:
        try:
            h = g('https://opengameart.org/content/' + p).decode('utf8', 'ignore')
        except Exception as e:
            print('## music page', p, e)
            continue
        lic = re.findall(r"license-name'?\"?>([^<]+)<", h)
        files = re.findall(r'href="(https://opengameart\.org/sites/default/files/[^"]+\.(?:mp3|ogg|wav|flac))"', h)
        au = re.search(r'username"[^>]*>([^<]+)<', h)
        if 'CC0' not in lic or not files:
            print('## music skip', p, lic, len(files))
            continue
        if n < 4 and save(files[0], f'{cat}_{n}', p.replace('-', ' '), au.group(1) if au else 'OpenGameArt'):
            n += 1
n = 0
for item, pat, au in (('OpenGoldbergVariations', r'\.(mp3|ogg)$', 'Kimiko Ishizaka'), ('musopen-chopin', r'(Nocturne|Prelude|Waltz|Ballade).*\.(mp3|ogg)$', 'Musopen')):
    try:
        m = json.loads(g('https://archive.org/metadata/' + item))
        assert 'zero/1.0' in m['metadata'].get('licenseurl', '')
        k = 0
        for f in m['files']:
            if re.search(pat, f['name']) and k < 2 and int(f.get('size', 0)) < 3e7:
                if save(f"https://archive.org/download/{item}/{urllib.parse.quote(f['name'])}", f'classic_{n}', f.get('title') or f['name'], au):
                    n += 1
                    k += 1
    except Exception as e:
        print('## music', item, e)
open('assets/music/credits.txt', 'w').write('\n'.join(CR) + '\n')
