"""Classic clothing atlas. Coordinates are zero-based, from the wearer's perspective."""
from pathlib import Path
from random import Random
from math import sin, pi
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageOps

LAYOUT = {
    'T': dict(U=(231,8), R=(165,74), F=(231,74), L=(361,74), B=(427,74), D=(231,204)),
    'R': dict(U=(217,289), L=(19,355), B=(85,355), R=(151,355), F=(217,355), D=(217,485)),
    'L': dict(U=(308,289), F=(308,355), L=(374,355), B=(440,355), R=(506,355), D=(308,485)),
}
INK = (24,23,21)
METAL = (157,148,121)
BOOT = (44,38,34)


def tint(c, n):
    return tuple(max(0, min(255, v+n)) for v in c)


def finish(im, rng, dirty, skin):
    """Layer broad dye variation, dirt, rim shading and fine thread grain."""
    w,h = im.size
    def noise(size, sigma):
        data = bytes(max(0,min(255,round(rng.gauss(128,sigma)))) for _ in range(size[0]*size[1]))
        return Image.frombytes('L',size,data).resize(im.size, Image.Resampling.BICUBIC)

    im = ImageChops.add(im, noise((w//9,h//9),6 if dirty else 4).convert('RGB'), offset=-128)
    mask = Image.new('L', im.size)
    d = ImageDraw.Draw(mask)
    for _ in range(6 if dirty else 2):
        x,y = rng.randrange(w),rng.randrange(h//3,h)
        for j in range(45):
            a,b = int(rng.gauss(x,6)),int(rng.gauss(y,7))
            r = rng.choice([0,0,1,2,4])
            d.ellipse((a-r,b-r,a+r,b+r),rng.randrange(25,126 if dirty else 60))
    if skin is not None:
        d.rectangle((0,skin,w,h),0)
    im = Image.composite(Image.new('RGB',im.size,(45,31,16)),im,mask.filter(ImageFilter.GaussianBlur(.85)))
    light = noise(im.size,5 if dirty else 4)
    for y in range(h):
        for x in range(w):
            edge = min(x,w-1-x)
            value = 8*sin(pi*x/w)-14*max(0,1-edge/9)-8*max(0,1-min(y,h-y)/5)
            if (x+y)%4 == 0:
                value += 3
            light.putpixel((x,y),int(light.getpixel((x,y))+value))
    return ImageChops.add(im,light.convert('RGB'),offset=-128)


def face(style, part, f, pants, base, skin, rng):
    torso = part == 'T'
    front,back,outer = f == 'F', f == 'B', f == part
    hood,track,work = style == 'hoodie',style == 'tracksuit',style == 'workwear'
    grey,tan,olive = style == 'grey',style == 'tan',style == 'olive'
    dirty = hood or track or work
    w = 128 if torso and f in 'FBUD' else 64
    h = 64 if f in 'UD' else 128
    c = tint(base, 6 if f == 'U' else -14 if f == 'D' else 0)
    im = Image.new('RGB',(w,h),c)
    d = ImageDraw.Draw(im)
    rect,poly = d.rectangle,d.polygon

    def line(points,color,width=1):
        d.line(points,color,width,joint='curve')

    def seam(x,y,a,b,color=c):
        line((x,y,a,b),tint(color,-23),2)
        dx,dy = (2,0) if x==a else (0,2)
        for i in range(0,max(a-x,b-y),5):
            u,v = (x+i,y) if y==b else (x,y+i)
            line((u+dx,v+dy,u+dx+2*(y==b),v+dy+2*(x==a)),tint(color,24))

    def snap(x,y):
        d.ellipse((x-3,y-2,x+3,y+4),INK)
        d.ellipse((x-2,y-2,x+2,y+2),tint(METAL,-57))
        line((x-1,y-2,x+1,y-2),METAL)

    def pocket(x,y,size,height,color):
        a,b = x+size,y+height
        poly([(x-2,y),(a+2,y),(a+2,b-2),(a-4,b+4),(x+3,b+4),(x-2,b-2)],tint(color,-32))
        rect((x,y,a,b),color)
        seam(x+2,y,x+2,b,color)
        seam(x+3,b-3,a-2,b-3,color)
        if not hood:
            rect((x+size//2-4,y,x+size//2+4,b-4),tint(color,-10))
            seam(x+size//2-4,y,x+size//2-4,b-4,color)
        for off,col in [(3,tint(color,-33)),(0,tint(color,10))]:
            poly([(x-1,y+off),(a+1,y+off),(a,y+10+off),(x+size//2,y+15+off),(x,y+10+off)],col)
        line((x,y,a,y),tint(color,32))
        snap(x+size//2,y+8)

    def tape(y):
        rect((0,y-3,w,y+13),(87,66,34))
        rect((0,y-2,w,y+12),(186,146,61))
        rect((0,y,w,y+9),(176,175,149))
        line((0,y+1,w,y+1),(221,216,185))

    def zipline(x,y,a,b):
        line((x,y,a,b),INK,6)
        line((x,y,a,b),(101,99,87),2)
        rect((x-2,y,x+2,y+7),METAL)
        rect((x-1,y+3,x+1,y+5),INK)

    if h == 64:
        if track and not pants and f == 'U':
            rect((0,0,w,h),(125,52,40))
        if not torso and f == 'D':
            im.paste(INK if pants else skin,(0,0,w,h))
            if pants:
                for i in range(4,63,10):
                    line((5,i,32,i+5,59,i),tint(BOOT,7),5)
        elif torso and not pants and f == 'U':
            d.ellipse((33,4,94,67),tint(c,-24))
            d.ellipse((41,10,86,66),INK)
        elif track and not pants:
            seam(2,29,w-3,29,(125,52,40))
        elif f == 'U':
            seam(2,29,w-3,29)
    else:
        # Tapered creases gathered along the side seams.
        for i in range(12):
            x = rng.choice([0,w-1])
            y = rng.randrange(9,124)
            a = x+(1 if x==0 else -1)*rng.randint(12,w//2+6)
            b = y+rng.randint(-12,12)
            poly([(x,y-4),(x,y+4),(a,b)],tint(c,-13))
            poly([(x,y-5),(x,y-2),(a,b)],tint(c,12))
        if pants and torso:
            for x in range(8,w,38):
                seam(x,0,x,127)
            if back:
                for x in (11,77):
                    pocket(x,69,39,39,c)
            if front:
                zipline(64,58,64,109)
            rect((0,35,w,55),INK)
            rect((0,37,w,51),BOOT)
            for x in range(10,w,34):
                rect((x,33,x+8,56),tint(c,7))
            if front:
                rect((51,36,77,52),INK,METAL,3)
        elif pants:
            if outer:
                seam(30,0,30,104)
                if track:
                    rect((20,0,36,105),(134,130,104))
                    rect((31,0,34,105),c)
                elif not hood:
                    pocket(7,17,49,30 if olive else 44,tint(c,9))
            if front:
                line((3,8,19,23,34,26),tint(c,-22),3)
                line((4,11,18,25,34,28),tint(c,17))
            if hood and (front or back):
                for i in range(16):
                    y = rng.randrange(41,81)
                    x = rng.randrange(10,33)
                    line((x,y,x+rng.randrange(5,25),y-2),tint(c,rng.randrange(10,39)))
            if olive or work:
                if olive:
                    for y in (52,79):
                        rect((0,y,w,y+7),INK)
                        line((0,y+1,w,y+1),tint(c,6))
                if front:
                    d.rounded_rectangle((7,42,56,91),10,INK)
                    d.rounded_rectangle((9,44,54,88),9,tint(c,-10),tint(c,12),2)
                    if olive:
                        poly([(15,56),(23,49),(41,49),(49,56),(46,77),(39,84),(24,84),(17,77)],(75,73,61))
                        for y in (57,65,73):
                            line((20,y,32,y+3,44,y),INK,3)
                            line((20,y+2,32,y+5,44,y+2),METAL)
                if work:
                    tape(92)
            if grey:
                for y in (51,61,72,82):
                    seam(3,y,60,y)
            rect((0,104,w,127),BOOT)
            rect((0,103,w,107),INK)
            rect((0,122,w,127),INK)
            if front:
                for y in (109,115):
                    line((17,y,46,y+4),tint(BOOT,44),2)
                    line((17,y+4,46,y),tint(BOOT,44),2)
            elif outer:
                seam(5,110,56,110,BOOT)
        elif torso:
            if track:
                poly([(0,0),(w,0),(w,33),(w//2,54 if front or back else 33),(0,33)],(125,52,40))
                line((0,33,w//2,54 if front or back else 33,w,33),(187,177,142),5)
            if work:
                tape(64)
            if front or back:
                if not track:
                    seam(0,21,127,21)
                    for x in (9,116):
                        seam(x,22,x,116)
                if hood:
                    if back:
                        poly([(18,0),(109,0),(102,39),(66,66),(26,43)],tint(c,-36))
                        poly([(18,0),(109,0),(97,36),(66,60),(30,39)],tint(c,12))
                        seam(63,0,63,59)
                        line((24,9,37,29,60,48),tint(c,-12),4)
                    else:
                        poly([(20,0),(108,0),(94,20),(64,37),(34,20)],tint(c,14))
                        poly([(32,0),(96,0),(63,29)],INK)
                        for x,y in [(49,59),(79,50)]:
                            snap(x,22)
                            line((x,23,x-3,y,x,y+5),INK,4)
                            line((x,23,x-3,y,x,y+5),METAL,2)
                        poly([(37,70),(91,70),(97,88),(110,99),(110,116),(17,116),(17,99),(31,88)],tint(c,-9))
                        for x,a in [(37,17),(91,110)]:
                            line((x,70,a,99),tint(c,-38),6)
                            line((x,70,a,99),tint(c,17),2)
                        seam(37,69,91,69)
                elif front:
                    if grey:
                        for x in (15,79):
                            zipline(x+31,32,x,47) if x == 15 else zipline(x,32,x+31,47)
                            seam(x,55,x+31,55)
                    elif not track:
                        pocket(11,28,37,29 if work else 35,c)
                        if not tan:
                            pocket(80,28,37,29 if work else 35,c)
                    for x,a in [(15,34),(113,94)]:
                        if not tan:
                            line((x,109,a,82),tint(c,19),9)
                            line((x,109,a,82),INK,5)
                    rect((57,0,71,117),tint(c,-11))
                    if tan or olive:
                        seam(56,24,56,117)
                        for y in range(38,117,22):
                            snap(64,y)
                    else:
                        zipline(64,19,64,117)
                    poly([(36,0),(92,0),(64,34)],INK)
                    for x,a in [(32,52),(96,76)]:
                        poly([(x,0),(a,0),(64,28),(x,19)],tint(c,-32))
                        poly([(x,0),(a,0),(64,24),(x,15)],tint(c,17))
                        line((x,0,x,15,64,24),tint(c,30))
            else:
                seam(31,0,31,116)
            rect((0,116,w,127),tint(c,-20))
            seam(0,116,w,116)
            if track or hood:
                for x in range(0,w,4):
                    line((x,119,x,127),c)
        else:
            seam(4,0,4,103)
            if track:
                rect((0,0,w,32),(125,52,40))
                rect((0,31,w,35),(187,177,142))
                if outer:
                    rect((20,0,36,105),(134,130,104))
                    rect((31,0,34,105),c)
            if work:
                tape(64)
            if hood and back:
                poly([(10,49),(50,44),(56,83),(16,89)],(62,54,46),INK,2)
                for i in range(6):
                    for x in (12,51):
                        line((x+i-2,53+i*5,x+i+3,51+i*5),METAL)
            if outer and (olive or grey):
                pocket(10,13,43,38,tint(c,-5))
            cuff = 57 if tan else 94
            rect((0,cuff,w,cuff+15),tint(c,16 if tan else -15))
            seam(0,cuff,w,cuff)
            seam(0,cuff+13,w,cuff+13)
            if tan:
                line((0,64,w,64),tint(c,-12),3)
            if outer and not (track or hood):
                snap(31,cuff+7)
            rect((0,cuff+16,w,127),skin)
    bare = None
    if not torso and not pants and not dirty and f != 'U':
        bare = 0 if f == 'D' else cuff+16
    im = finish(im,rng,dirty,bare)
    if part == 'L' and f in 'FB':
        im = ImageOps.mirror(im)
    return im


def make(folder, top, bottom, skin=INK):
    path = Path(folder).resolve().parent
    name = path.name
    style = name.split('_')[1]
    rng = Random(name)
    preview = Image.new('RGB',(1170,855),(33,36,37))
    for pants,base in enumerate((top,bottom)):
        atlas = Image.new('RGBA',(585,559))
        for part,faces in LAYOUT.items():
            for f,xy in faces.items():
                panel = face(style,part,f,pants,base,skin,rng)
                atlas.paste(panel,xy)
                if f in 'FB' and not (pants and part=='T'):
                    center = 340 if f=='F' else 830
                    right = (part=='R') == (f=='F')
                    x = center-64 if part=='T' else center + (-128 if right else 64)
                    if pants:
                        x = center-64 if right else center
                    preview.paste(panel,(x,20+128*pants))
        kind = 'pants' if pants else 'shirt'
        atlas.save(path/f'{name}_{kind}.png')
        preview.paste(atlas,(585*pants,296),atlas)
    preview.save(path/f'{name}_preview.png')
