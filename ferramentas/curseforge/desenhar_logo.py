# Desenha o logo da Engenhoca (512x512). Uso: python -I desenhar_logo.py logo.png  (precisa do Pillow)
import math, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageOps, ImageChops
S=4; W=512*S; C=W//2
def lin(w,h,c1,c2,angle=0):
    g=Image.linear_gradient("L").resize((max(w,h)*2,max(w,h)*2)).rotate(angle,resample=Image.BICUBIC)
    g=g.crop((g.width//2-w//2,g.height//2-h//2,g.width//2-w//2+w,g.height//2-h//2+h))
    return ImageOps.colorize(g,c1,c2).convert("RGBA")
def rad(w,h,c1,c2):
    g=Image.radial_gradient("L").resize((w,h))
    return ImageOps.colorize(g,c1,c2).convert("RGBA")
def paste_mask(base,fill,mask):
    base.paste(fill,(0,0),mask)
def shadow(base,mask,off=(0,10),blur=14,alpha=150):
    sh=Image.new("RGBA",base.size,(0,0,0,0))
    m=mask.point(lambda v:v*alpha//255)
    sh.putalpha(m); sh=sh.filter(ImageFilter.GaussianBlur(blur*S))
    base.alpha_composite(sh,(off[0]*S,off[1]*S))
img=Image.new("RGBA",(W,W),(0,0,0,0))
# fundo: quadrado arredondado azul-noite com vinheta
m=Image.new("L",(W,W),0); ImageDraw.Draw(m).rounded_rectangle([0,0,W-1,W-1],80*S,fill=255)
bg=rad(W,W,(46,52,70),(12,13,20)); img.paste(bg,(0,0),m)
# raios de luz atrás
rays=Image.new("L",(W,W),0); rd=ImageDraw.Draw(rays)
for i in range(16):
    a=i*2*math.pi/16; b=a+0.09
    rd.polygon([(C,C-20*S),(C+W*math.cos(a),C-20*S+W*math.sin(a)),(C+W*math.cos(b),C-20*S+W*math.sin(b))],fill=26)
rays=rays.filter(ImageFilter.GaussianBlur(6*S)); rays=ImageChops.multiply(rays,m)
img.paste(Image.new("RGBA",(W,W),(255,200,90,255)),(0,0),rays)
glow=Image.new("L",(W,W),0); ImageDraw.Draw(glow).ellipse([C-190*S,C-210*S,C+190*S,C+170*S],fill=90)
glow=glow.filter(ImageFilter.GaussianBlur(50*S)); img.paste(Image.new("RGBA",(W,W),(255,190,80,255)),(0,0),glow)
CY=C-20*S
# chaves cruzadas atrás
def wrench_mask(angle):
    L=Image.new("L",(W,W),0); d=ImageDraw.Draw(L)
    w=30*S; ln=205*S
    d.rounded_rectangle([C-w//2,CY-ln,C+w//2,CY+ln],w//2,fill=255)
    for sgn in (-1,1):
        hy=CY+sgn*ln; R=52*S
        d.ellipse([C-R,hy-R,C+R,hy+R],fill=255)
        # boca
        d.rectangle([C-17*S,hy+sgn*5*S-(0 if sgn>0 else 60*S),C+17*S,hy+sgn*5*S+(60*S if sgn>0 else 0)],fill=0)
        d.ellipse([C-17*S,hy-17*S,C+17*S,hy+17*S],fill=0)
    return L.rotate(angle,resample=Image.BICUBIC,center=(C,CY))
for ang in (45,-45):
    wm=wrench_mask(ang)
    shadow(img,wm,(0,8),10,140)
    steel=lin(W,W,(95,105,120),(215,222,232),angle=ang+90)
    img.paste(steel,(0,0),wm)
    edge=wm.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.MaxFilter(5))
    img.paste(Image.new("RGBA",(W,W),(40,44,52,255)),(0,0),ImageChops.multiply(edge,wm))
# engrenagem
def gear_mask(cx,cy,R,teeth,depth,rot=0,hole=0):
    L=Image.new("L",(W,W),0); d=ImageDraw.Draw(L)
    pts=[]
    for i in range(teeth):
        base=rot+2*math.pi*i/teeth; step=2*math.pi/teeth
        for f,rr in ((0.0,R-depth),(0.18,R-depth),(0.30,R),(0.70,R),(0.82,R-depth)):
            a=base+f*step; pts.append((cx+rr*math.cos(a),cy+rr*math.sin(a)))
    d.polygon(pts,fill=255)
    if hole: d.ellipse([cx-hole,cy-hole,cx+hole,cy+hole],fill=0)
    return L
R=150*S
gm=gear_mask(C,CY,R,14,30*S,rot=0.05)
shadow(img,gm,(0,12),14,170)
gold=lin(W,W,(176,112,20),(255,238,150),angle=-60)
img.paste(gold,(0,0),gm)
# bisel: anel interno mais escuro e anel claro
ring=Image.new("L",(W,W),0); rd=ImageDraw.Draw(ring)
r1=R-30*S-14*S; rd.ellipse([C-r1,CY-r1,C+r1,CY+r1],fill=255); r2=r1-16*S; rd.ellipse([C-r2,CY-r2,C+r2,CY+r2],fill=0)
img.paste(lin(W,W,(255,236,160),(120,70,10),angle=-60),(0,0),ring)
# furos (janelas) na engrenagem
for j in range(6):
    a=j*2*math.pi/6+0.3; rr=78*S; hx,hy=C+rr*math.cos(a),CY+rr*math.sin(a); hr=17*S
    hm=Image.new("L",(W,W),0); ImageDraw.Draw(hm).ellipse([hx-hr,hy-hr,hx+hr,hy+hr],fill=255)
    img.paste(lin(W,W,(25,22,20),(70,55,35),angle=120),(0,0),hm)
# contorno escuro da engrenagem
edge=gm.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.MaxFilter(5))
img.paste(Image.new("RGBA",(W,W),(90,55,10,255)),(0,0),edge)
# pedra verde no centro (toque goblin)
gr=46*S
setm=Image.new("L",(W,W),0); ImageDraw.Draw(setm).ellipse([C-gr-10*S,CY-gr-10*S,C+gr+10*S,CY+gr+10*S],fill=255)
img.paste(lin(W,W,(110,70,15),(240,205,110),angle=60),(0,0),setm)
gem=Image.new("L",(W,W),0); ImageDraw.Draw(gem).ellipse([C-gr,CY-gr,C+gr,CY+gr],fill=255)
gemfill=Image.new("RGBA",(W,W),(0,0,0,0)); gemfill.paste(rad(2*gr,2*gr,(120,255,120),(10,90,30)),(C-gr,CY-gr))
img.paste(gemfill,(0,0),gem)
hl=Image.new("L",(W,W),0); ImageDraw.Draw(hl).ellipse([C-gr*0.55,CY-gr*0.7,C-gr*0.05,CY-gr*0.3],fill=200)
hl=hl.filter(ImageFilter.GaussianBlur(4*S)); img.paste(Image.new("RGBA",(W,W),(255,255,255,255)),(0,0),hl)
# faíscas
def spark(x,y,s,col=(255,240,180)):
    L=Image.new("L",(W,W),0); d=ImageDraw.Draw(L)
    d.polygon([(x,y-s),(x+s*0.22,y-s*0.22),(x+s,y),(x+s*0.22,y+s*0.22),(x,y+s),(x-s*0.22,y+s*0.22),(x-s,y),(x-s*0.22,y-s*0.22)],fill=255)
    g=L.filter(ImageFilter.GaussianBlur(3*S)); img.paste(Image.new("RGBA",(W,W),col+(255,)),(0,0),g.point(lambda v:v//2))
    img.paste(Image.new("RGBA",(W,W),col+(255,)),(0,0),L)
for x,y,s in ((392,92,22),(118,120,14),(420,250,11),(84,300,12),(360,60,9)):
    spark(x*S,y*S,s*S)
# faixa com o nome
f=ImageFont.truetype("C:/Windows/Fonts/georgiab.ttf",46*S)
t="ENGENHOCA"
tmp=ImageDraw.Draw(img); bb=tmp.textbbox((0,0),t,font=f); tw,th=bb[2]-bb[0],bb[3]-bb[1]
by=396*S; bh=64*S; bw=tw+56*S; bx=C-bw//2
rib=Image.new("L",(W,W),0); d=ImageDraw.Draw(rib)
# pontas dobradas
for sgn in (-1,1):
    ex=bx if sgn<0 else bx+bw
    d.polygon([(ex,by+14*S),(ex+sgn*46*S,by+14*S),(ex+sgn*28*S,by+bh/2+14*S),(ex+sgn*46*S,by+bh+14*S),(ex,by+bh+14*S)],fill=255)
ends=rib.copy()
shadow(img,ends,(0,6),8,150)
img.paste(lin(W,W,(70,12,12),(130,28,24),angle=0),(0,0),ends)
main=Image.new("L",(W,W),0); ImageDraw.Draw(main).rectangle([bx,by,bx+bw,by+bh],fill=255)
shadow(img,main,(0,8),10,170)
img.paste(lin(W,W,(120,22,20),(200,50,40),angle=0),(0,0),main)
bord=Image.new("L",(W,W),0); d=ImageDraw.Draw(bord)
d.rectangle([bx,by,bx+bw,by+bh],outline=255,width=5*S)
img.paste(lin(W,W,(170,110,25),(255,225,120),angle=-90),(0,0),bord)
tx=C-tw//2-bb[0]; ty=by+(bh-th)//2-bb[1]
d=ImageDraw.Draw(img)
d.text((tx+3*S,ty+4*S),t,font=f,fill=(40,5,5,200))
tm=Image.new("L",(W,W),0); ImageDraw.Draw(tm).text((tx,ty),t,font=f,fill=255)
img.paste(lin(W,W,(255,200,60),(255,245,190),angle=-90),(0,0),tm)
# moldura do quadrado
fr=Image.new("L",(W,W),0); ImageDraw.Draw(fr).rounded_rectangle([3*S,3*S,W-4*S,W-4*S],78*S,outline=255,width=7*S)
img.paste(lin(W,W,(120,80,20),(240,200,100),angle=-60),(0,0),fr)
img=img.resize((512,512),Image.LANCZOS)
img.save(sys.argv[1])
print("ok")
