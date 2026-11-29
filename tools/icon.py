# иконка из рендера дрона
from PIL import Image, ImageDraw, ImageFilter
import random, math
random.seed(3)
W = 864
bg = Image.new('RGB', (W, W))
px = bg.load()
for y in range(W):
    t = y / W
    a, b = ((24, 34, 46), (196, 112, 48)) if t < .62 else ((60, 44, 24), (16, 15, 11))
    k = t / .62 if t < .62 else (t - .62) / .38
    k = k ** 1.7 if t < .62 else k ** .7
    for x in range(W):
        px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3))
d = ImageDraw.Draw(bg)
x = 0
while x < W:
    h = random.randint(8, 46)
    d.ellipse((x - 16, 536 - h, x + 22, 552), fill=(20, 18, 14))
    x += random.randint(7, 20)
glow = Image.new('RGB', (W, W))
ImageDraw.Draw(glow).ellipse((300, 400, 620, 720), fill=(150, 78, 20))
glow = glow.filter(ImageFilter.GaussianBlur(90))
bg = Image.blend(bg, Image.composite(glow, bg, glow.convert('L')), .6)
fg = Image.open('out/fpv_0.png').convert('RGBA')
bb = fg.getchannel('A').getbbox()
fg = fg.crop(bb)
k = 590 / max(fg.size)
fg = fg.resize((int(fg.width * k), int(fg.height * k)), Image.LANCZOS)
pos = ((W - fg.width) // 2, (W - fg.height) // 2 - 10)
sh = Image.new('RGBA', (W, W))
sh.paste((0, 0, 0, 150), (pos[0] + 10, pos[1] + 70), fg)
sh = sh.filter(ImageFilter.GaussianBlur(26))
full = Image.alpha_composite(bg.convert('RGBA'), sh)
layer = Image.new('RGBA', (W, W))
layer.paste(fg, pos, fg)
out = Image.alpha_composite(full, layer).convert('RGB')
out.resize((432, 432), Image.LANCZOS).save('icon.png')
bg.resize((432, 432), Image.LANCZOS).save('icon_bg.png')
layer.resize((432, 432), Image.LANCZOS).save('icon_fg.png')
out.save('out/icon.jpg', quality=88)
