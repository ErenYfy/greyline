"""Classic clothing atlas. Coordinates are zero-based, from the wearer's perspective."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

LAYOUT = {
    'T': dict(U=(231,8), R=(165,74), F=(231,74), L=(361,74), B=(427,74), D=(231,204)),
    'R': dict(U=(217,289), L=(19,355), B=(85,355), R=(151,355), F=(217,355), D=(217,485)),
    'L': dict(U=(308,289), F=(308,355), L=(374,355), B=(440,355), R=(506,355), D=(308,485)),
}
METAL = (157,148,121)


def field(rng, w, h, scale, *, tile=False):
    grid = rng.standard_normal((max(2,round(h/scale)),max(2,round(w/scale)))).astype('f')
    if tile:
        # Bicubic interpolation needs two neighbours beyond each boundary.
        rows, cols = grid.shape
        padded = Image.fromarray(np.pad(grid, 2, mode='wrap'))
        return np.asarray(padded.resize((w,h), Image.Resampling.BICUBIC,
                                        box=(2,2,cols+2,rows+2)))
    # Repeat the first column across the wrap seam.
    grid = np.pad(grid, ((0,0),(1,1)), mode='wrap')
    return np.asarray(Image.fromarray(grid).resize((w,h), Image.Resampling.BICUBIC,
                      box=(1,0,grid.shape[1]-1,grid.shape[0])))


def cloth(rng, w, h, colors, digital, *, tile_scale=None):
    rgb = np.full((h,w,3),colors[0],dtype='uint8')
    scale = tile_scale or 1
    for i, color in enumerate(colors[1:]):
        size = (31,23,17)[i] * scale
        n = sum(weight*field(rng,w,h,size/div,tile=bool(tile_scale))
                for weight,div in [(1,1),(.48,2),(.27,4),(.16,8),(.09,16)])
        if digital:
            step = 4 * scale
            n = n[::step,::step].repeat(step,0).repeat(step,1)
        rgb[n > (.08,.56,1.08)[i]] = color
    if tile_scale:
        padded = np.pad(rgb, ((4,4),(4,4),(0,0)), mode='wrap')
        return Image.fromarray(padded).filter(ImageFilter.GaussianBlur(.8)).crop((4,4,w+4,h+4))
    return Image.fromarray(rgb).filter(ImageFilter.GaussianBlur(.42))


def finish(im, rng, dirty, gather, *, tile=False):
    w,h = im.size
    y,x = np.mgrid[:h,:w]
    noise = lambda s: field(rng,w,h,s,tile=tile)
    light = 6*noise(22)+3*noise(6)+4.2*noise(1)
    light += 4*np.cos((x+2*y)*np.pi/2)+2*(-1.)**x
    if tile:
        # Yarn relief and slight variation in thread spacing across the twill.
        u = x + .19*noise(9)
        v = y + .19*noise(9)
        warp = np.cos(np.pi*u/2)
        weft = np.cos(np.pi*v/2)
        over = np.sin(np.pi*(u-v)/4)
        light += 5*noise(72) + 4*((1+over)*warp + (1-over)*weft)
    else:
        light -= 20*np.exp(-np.minimum(x,w-x-1)/5)+13*np.exp(-np.minimum(y,h-y-1)/4)
    if h==128 and not tile:
        # Soft ridges and occlusion where cloth bunches at joints and hems.
        for j in range(15):
            u = x if j%2 else w-1-x
            at = rng.choice([51,75,93,99]) if gather and j<9 else rng.uniform(5,119)
            v = (y-at-u*rng.uniform(-.45,.45)-2*np.sin(u/10))/rng.uniform(1.2,3.8)
            light += (19*np.exp(-(v+1.4)**2)-32*np.exp(-v*v))*np.exp(-(u/rng.uniform(14,48))**2)
    dust = np.clip(noise(13)+.52*noise(4)+.26*noise(1)-(.55 if dirty else 1.25),0,1)
    rgb = np.asarray(im,dtype=float)
    rgb += (np.array([142,109,76])-rgb)*dust[:,:,None]*(.52 if dirty else .22)
    rgb += light[:,:,None]*(.55+rgb/206)
    return Image.fromarray(np.clip(rgb,0,255).astype('uint8'))


def face(style, part, f, pants, im, rng, *, raw=False):
    torso, front, back, outer = part=='T', f=='F', f=='B', f==part
    hood, track, work = style=='hoodie',style=='tracksuit',style=='workwear'
    op = not (hood or track or work)
    w,h = im.size
    d = ImageDraw.Draw(im,'RGBA')
    line,box,poly,roundbox = d.line,d.rectangle,d.polygon,d.rounded_rectangle
    shade,shine = (6,5,4,125),(247,233,200,88)
    ink = (22,21,19)
    trim = dict(olive=(66,66,45),tan=(123,101,70),grey=(59,62,65),
                hoodie=(57,53,43),tracksuit=(38,43,51),workwear=(83,57,38))[style]

    def seam(x,y,a,b):
        vertical = x==a
        dx,dy = (1,0) if vertical else (0,1)
        line((x,y,a,b),shade,2)
        line((x+dx,y+dy,a+dx,b+dy),shine)
        for i in range(0,max(b-y,a-x),4):
            u,v = x+3*dx+i*dy,y+3*dy+i*dx
            line((u,v,u+dy,v+dx),(231,216,180,118))

    def pocket(x,y,a,b,velcro=False):
        piece = im.crop((x,y,a+1,b+1)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        roundbox((x-2,y+2,a+2,b+4),5,(0,0,0,135))
        im.paste(piece,(x,y))
        box((x,y,a,b),(195,178,132,46))
        seam(x,y,x,b)
        seam(a-3,y,a-3,b)
        seam(x,b-3,a,b-3)
        if velcro:
            roundbox((x+6,y+14,a-6,b-4),2,trim,ink)
            for k in range(y+16,b-5,2):
                line((x+8,k,a-8,k),(0,0,0,60))
        else:
            seam((x+a)//2-3,y,(x+a)//2-3,b-4)
        box((x,y+8,a,y+13),shade)
        box((x-1,y,a+1,y+10),(*trim,142))
        seam(x,y+8,a,y+8)
        line((x,y,a,y),shine)
        if not velcro:
            for k in (x+7,a-7):
                d.ellipse((k-2,y+3,k+2,y+7),ink)
                line((k-1,y+4,k+1,y+4),shine)

    def stripe():
        box((0,72,w,83),(116,86,42))
        box((0,74,w,80),(175,172,148))
        seam(0,81,w,81)

    leather = (43,39,34) if op else (79,60,42)
    if h==64:
        if not torso and f=='D':
            box((0,0,w,h),ink if pants else leather)
            if not pants:
                thumb = 13 if part=='R' else 50
                d.ellipse((thumb-15,15,thumb+15,54),shade,shine)
                roundbox((7,4,56,17),5,shade,ink)
                seam(8,19,55,19)
                line((8,43,33,49,56,43),shade,3)
                line((8,45,33,51,56,45),shine)
            else:
                for i in range(4,60,10):
                    line((5,i,32,i+6,59,i),(53,49,43),5)
                    line((6,i,32,i+6,58,i),shine)
        elif torso and f=='U' and not pants:
            d.ellipse((24,1,103,63),trim,ink,2)
            d.ellipse((30,6,97,60),ink,shine,2)
        elif f=='U':
            if track and not pants:
                box((0,0,w,h),(129,46,38))
            seam(1,30,w-2,30)
    elif pants and torso:
        if front:
            seam(62,23,62,113)
        if back:
            for x in (9,75):
                pocket(x,41,x+43,84)
        box((0,5,w,26),ink)
        box((0,7,w,22),(49,45,38))
        seam(0,7,w,7)
        for x in range(9,w,36):
            box((x,3,x+8,26),trim)
            seam(x,3,x,26)
        if front:
            roundbox((48,5,80,24),3,ink,(126,119,99),3)
            box((55,11,71,18),(67,65,56))
            line((68,14,80,14),METAL,2)
    elif pants:
        if outer:
            seam(30,0,30,102)
            if not hood:
                pocket(8,7,55,45)
            else:
                seam(34,0,34,101)
        if front:
            line((3,4,18,16,35,20),shade,3)
            line((3,6,18,18,35,22),shine)
        if op:
            for y in (51,78):
                box((0,y,w,y+8),ink)
                box((0,y+1,w,y+6),(56,53,46))
                line((0,y+1,w,y+1),shine)
            if front:
                roundbox((8,43,55,94),10,ink)
                roundbox((10,44,53,90),9,trim,shine)
                poly([(14,55),(22,48),(42,48),(50,55),(46,80),(39,87),(24,87),(17,80)],(42,42,39),ink,2)
                line((15,66,15,55,22,49,42,49,49,55),shine)
                for y in (54,62,70,78):
                    line((20,y,32,y+4,44,y),ink,4)
                    line((20,y+2,32,y+6,44,y+2),shine)
        elif hood and front:
            for i in range(46):
                x,y = int(rng.integers(8,32)),int(rng.normal(66,6))
                line((x,y,x+int(rng.integers(6,24)),y-2),shine)
        elif work and front:
            roundbox((6,51,57,89),5,(56,47,38,195),shine)
            seam(8,54,55,54)
            seam(8,84,55,84)
        box((0,102,w,128),ink)
        box((0,106,w,121),(54,43,34))
        seam(0,100,w,100)
        if front:
            box((16,105,47,121),(33,29,25))
            for y in (106,112):
                line((17,y,46,y+6),METAL,2)
                line((17,y+6,46,y),(119,103,81),2)
        for x in range(0,64,7):
            box((x,124,x+3,127),(46,42,36))
    elif torso:
        if track:
            point = 52 if front or back else 30
            poly([(0,0),(w,0),(w,30),(w//2,point),(0,30)],(129,46,38))
            line((0,30,w//2,point,w,30),(212,204,176),5)
        else:
            seam(0,22,w-1,22)
            for x in (8,w-12):
                seam(x,23,x,116)
        if work:
            stripe()
            if front:
                pocket(12,29,50,62)
                pocket(77,29,115,62)
        if hood and back:
            poly([(13,0),(114,0),(102,45),(64,70),(24,45)],shade)
            poly([(15,0),(112,0),(98,40),(64,62),(29,40)],(*trim,165))
            seam(62,0,62,60)
            line((25,8,36,32,61,52),shade,5)
        if front:
            if hood:
                poly([(35,69),(93,69),(111,99),(111,116),(16,116),(16,99)],shade)
                seam(35,69,93,69)
                for x,a in [(35,16),(93,111)]:
                    line((x,69,a,99),trim,7)
                    line((x,69,a,99),shine,2)
                poly([(20,0),(108,0),(64,39)],trim)
                poly([(34,0),(94,0),(64,29)],ink)
                for x,y in [(47,59),(81,51)]:
                    line((x,17,x-3,y,x,y+6),ink,5)
                    line((x,17,x-3,y,x,y+6),METAL,2)
            else:
                for x,a in [(14,33),(113,94)]:
                    line((x,108,a,85),shade,6)
                    line((x,106,a,83),shine)
                box((57,0,70,120),(*trim,202))
                seam(55,0,55,117)
                box((62,0,65,117),ink)
                for y in range(16,117,3):
                    line((62,y,65,y+1),METAL)
                poly([(34,0),(94,0),(64,25)],ink)
                for x,a in [(31,49),(97,79)]:
                    poly([(x,0),(a,0),(64,24),(x,16)],trim)
                    line((x,0,x,16,64,24),shine,2)
                roundbox((61,22,66,33),1,ink,METAL)
        box((0,116,w,127),(*trim,175))
        seam(0,116,w,116)
        if track or hood:
            for x in range(0,w,3):
                line((x,119,x,127),shade)
    else:
        seam(3,0,3,102)
        if track:
            box((0,0,w,30),(129,46,38))
            box((0,30,w,34),(212,204,176))
            if outer:
                for x in (22,34):
                    box((x,0,x+6,96),(207,199,173))
        if work:
            stripe()
        if outer and op:
            pocket(9,10,54,49,True)
        if back or (outer and op):
            a = 55 if back else 18 if part=='R' else 63
            x = 8 if back else 0 if part=='R' else 45
            roundbox((x,53,a,86),5,(*trim,195),shade,2)
            seam(x+1,56,a-1,56)
            seam(x+1,81,a-1,81)
        box((0,94,w,105),(*trim,209))
        seam(0,93,w,93)
        seam(0,102,w,102)
        if outer:
            roundbox((14,96,46,103),2,trim,ink)
        box((0,106,w,127),leather)
        seam(0,106,w,106)
        if outer or front:
            for x in range(5,56,14):
                roundbox((x,112,x+11,121),3,ink)
                roundbox((x+1,112,x+10,118),2,tuple(c+14 for c in leather))
                line((x+3,113,x+8,113),shine)
        else:
            seam(0,118,w,118)
    return im if raw else finish(im,rng,not op,not torso)


def make(folder, top, bottom):
    path = Path(folder).resolve().parent
    name = path.name
    style = name.split('_')[1]
    rng = np.random.default_rng(list(name.encode()))
    preview = Image.new('RGB',(1170,855),(33,36,37))
    for pants,base in enumerate((top,bottom)):
        atlas = Image.new('RGBA',(585,559))
        for part,faces in LAYOUT.items():
            width = 128 if part=='T' else 64
            strip = cloth(rng,128+2*width,128,base,style=='grey')
            left = dict(R=0,F=64,L=64+width,B=128+width)
            for f,xy in faces.items():
                if f in 'UD':
                    piece = cloth(rng,width,64,base,style=='grey')
                else:
                    x0 = left[f]
                    piece = strip.crop((x0,0,x0+(width if f in 'FB' else 64),128))
                panel = face(style,part,f,pants,piece,rng)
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
