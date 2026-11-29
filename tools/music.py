# Музыка для радио: только CC0, лицензия проверяется на странице.
import json, os, re, subprocess, urllib.parse, urllib.request
H = {'User-Agent': 'Mozilla/5.0 asset-fetch'}


def g(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers=H), timeout=120).read()


os.makedirs('assets/music', exist_ok=True)
for f in os.listdir('assets/music'):
    os.remove('assets/music/' + f)
CR = []


def save(url, name, title, author):
    out = f'assets/music/{name}.ogg'
    try:
        open('/tmp/m.bin', 'wb').write(g(url))
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', '/tmp/m.bin', '-vn', '-t', '200', '-af', 'loudnorm=I=-21:TP=-3:LRA=9,afade=t=in:d=1.2', '-ac', '2', '-ar', '44100', '-c:a', 'libvorbis', '-q:a', '1.5', out], check=True)
        CR.append(f'{title} — opengameart.org/content/{title.replace(chr(32), chr(45))}, CC0')
        print('## music', name, os.path.getsize(out) >> 10, 'KB')
        return True
    except Exception as e:
        print('## music ERR', name, str(e)[:120])
        return False


for cat, pages in {'ruins': ['village-ruins', 'laments-of-the-war', 'at-the-end-of-hope', 'bleeding-out', 'sad-orchestral-theme', 'emptycity-background-music', 'long-winter'],
                   'guitar': ['etirwer', 'in-the-middle-of-nowhere', 'sunset-plains', 'small-things', 'dark-forest-theme'],
                   'lofi': ['chill-lofi-inspired', 'lofi-hip-hop', 'lofi-again', 'broken-glimmers', 'lofi-compilation'],
                   'piano': ['sadness', 'eye-of-the-storm', 'emotional-piano-loop', 'snowfall', 'calm-piano-1-vaporware', 'next-to-you']}.items():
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
        if n < 5 and save(files[0], f'{cat}_{n}', p.replace('-', ' '), au.group(1) if au else 'OpenGameArt'):
            n += 1
open('assets/music/credits.txt', 'w').write('\n'.join(CR) + '\n')
