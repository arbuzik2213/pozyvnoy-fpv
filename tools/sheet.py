import glob,sys
from PIL import Image,ImageDraw
F=sorted(glob.glob('out/*_0.png'));n=20
for p in range(0,len(F),n):
    q=F[p:p+n];S=Image.new('RGB',(4*400,((len(q)+3)//4)*165),(20,20,20));d=ImageDraw.Draw(S)
    for i,f in enumerate(q):
        x,y=i%4*400,i//4*165
        for j in (0,1):
            try: S.paste(Image.open(f.replace('_0.png',f'_{j}.png')).convert('RGB').resize((198,145)),(x+j*199,y))
            except Exception: pass
        d.text((x+3,y+147),f.split('/')[-1][:-6],fill='white')
    S.save(f'out/sheet{p//n}.jpg',quality=82)
