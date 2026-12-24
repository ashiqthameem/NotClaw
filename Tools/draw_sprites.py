"""Draws Clawd's extra moves on the same pixel grid as sprites/done. Run from the project folder; needs Pillow."""
import os
from PIL import Image
O=(221,119,91,255);K=(0,0,0,255);GR=(150,156,168,255);GD=(104,110,122,255);W=(245,240,230,255)
R=(214,52,60,255);RD=(168,34,48,255);BR=(150,100,60,255);Y=(255,200,80,255);T=(100,205,190,255);P=(145,155,255,255)
X=8  # 48-wide canvas; the 32-wide body art sits in the middle; feet end at row 29
class C:
    def __init__(s): s.i=Image.new('RGBA',(48,32))
    def r(s,x0,y0,x1,y1,c):
        for y in range(max(y0,0),min(y1,32)):
            for x in range(max(x0+X,0),min(x1+X,48)): s.i.putpixel((x,y),c)
        return s
def body(c,y=12,legs=(5,5,5,5),arms='out',eyes='open',ex=0,ey=0,x=0,h=12):
    for lx,l in zip((8,12,18,22),legs): c.r(lx+x,y+h,lx+2+x,y+h+l,O)
    c.r(7+x,y,25+x,y+h,O)
    a=arms if isinstance(arms,tuple) else (arms,arms)
    for side,k in enumerate(a):
        if k=='out': b=[(3,4,7,8)]
        elif k=='low': b=[(4,6,7,10)]
        elif k=='mid': b=[(4,4,7,8)]
        elif k=='down': b=[(4,4,7,8),(4,8,6,13)]
        elif k=='up': b=[(4,4,7,8),(4,-3,6,4)]
        else: b=[]
        for x0,y0,x1,y1 in b:
            if side: x0,x1=32-x1,32-x0
            c.r(x0+x,y+y0,x1+x,y+y1,O)
    for e in (9,21):
        e+=ex+x
        if eyes=='open': c.r(e,y+2+ey,e+2,y+5+ey,K)
        elif eyes=='wide': c.r(e-1,y+1+ey,e+3,y+5+ey,W).r(e,y+2+ey,e+2,y+4+ey,K)
        elif eyes=='shut': c.r(e-(e>x+15),y+4+ey,e+3-(e>x+15),y+5+ey,K)
        elif eyes=='half': c.r(e,y+3+ey,e+2,y+5+ey,K)
    return c
def save(n,fs):
    d=f'Resources/sprites/{n}';os.makedirs(d,exist_ok=True)
    for i,f in enumerate(fs,1): (f.i if isinstance(f,C) else f).save(f'{d}/{i:02d}.png')
# --- work: behind a laptop, tapping, little bits of code floating up
def work(arms,eyes='half',ex=0,bits=(),y=12):
    c=body(C(),y,(29-12-y,)*4,arms,eyes,ex,1)
    c.r(9,19,23,27,GR).r(9,19,23,20,W).r(15,22,17,24,W).r(6,27,26,29,GD)
    for x,yy,col in bits: c.r(x,yy,x+2,yy+1,col)
    return c
save('work',[work(('mid','low'),bits=[(27,14,T),(1,9,Y)]),work(('low','mid'),bits=[(27,11,T),(1,6,Y),(29,16,P)]),
 work(('mid','low'),bits=[(27,8,T),(1,3,Y),(29,13,P)],y=13),work(('low','mid'),bits=[(27,5,T),(29,10,P),(0,14,T)]),
 work(('mid','low'),bits=[(29,7,P),(0,11,T)]),work(('low','mid'),bits=[(29,4,P),(0,8,T),(28,14,Y)],y=13),
 work(('low','low'),'shut',bits=[(0,5,T),(28,11,Y)])])
# --- walk (facing right; mirrored in code)
save('walk',[body(C(),11,(6,4,6,4),ex=1),body(C(),12,ex=1),body(C(),11,(4,6,4,6),ex=1),body(C(),12,ex=1)])
# --- headstand
def flip(c,wig=0):
    i=c.i.crop((0,0,48,29)).transpose(Image.FLIP_TOP_BOTTOM);bb=i.getbbox();o=Image.new('RGBA',(48,32));o.paste(i,(0,29-bb[3]))
    if wig:
        t=o.crop((0,29-17,48,29-14));o.paste((0,0,0,0),(0,29-17,48,29-14));o.paste(t,(wig,29-17))
    return o
side=body(C(),12).i.crop((X,0,X+32,32)).rotate(-90);bb=side.getbbox();sd=Image.new('RGBA',(48,32));sd.paste(side.crop(bb),(24-(bb[2]-bb[0])//2,29-(bb[3]-bb[1])))
save('headstand',[sd,flip(body(C(),12,eyes='open')),flip(body(C(),12,eyes='wide'),-1),flip(body(C(),12,eyes='shut'),1)])
# --- superhero (flying right)
def hero(k):
    c=C()
    for i in range(11):                                   # cape
        y=[0,0,1,1,0,-1,-1,0,1,1,0][(i+k*3)%11]
        c.r(8-i,11+y,9-i,17+y-(i>8),R if i%4 else RD)
    for ly in (18,21): c.r(2,ly+k%2,8,ly+2+k%2,O)          # legs trail behind
    c.r(7,12,25,24,O).r(25,16,33,20,O).r(6,11,10,14,R)
    return c.r(13,14,15,17,K).r(22,14,24,17,K)
stand=lambda k:body(C().r(4,14,28,26+k,R).r(4,25+k,28,26+k,RD),12,arms=('low','low')).r(7,12,25,13,R)
save('hero',[hero(0),hero(1),hero(2),stand(0),stand(1)])
# --- nap
def z(c,x,y,s):
    return c.r(x,y,x+3,y+1,W).r(x+1,y+1,x+2,y+2,W).r(x,y+2,x+3,y+3,W) if s else c
save('nap',[body(C(),14,(3,)*4,'low','half'),body(C(),16,(1,)*4,'low','shut'),z(body(C(),16,(1,)*4,'low','shut'),25,11,1),
 z(z(body(C(),16,(1,)*4,'low','shut'),25,11,1),29,6,1),body(C(),8,(6,)*4,'up','wide')])
# --- fishing
def fish(bend,tight,eyes,heart=False,lean=0):
    c=body(C(),15,(2,)*4,('low','mid'),eyes,1,x=-6+lean)
    for i,(x,y) in enumerate([(21,19),(23,17),(25,15),(27,13+bend),(29,11+2*bend)]): c.r(x+lean,y,x+2+lean,y+2,BR)
    x=31+lean;top=11+2*bend
    if heart:
        c.r(x,top,x+1,top+4,W);hx,hy=x-3,top+4
        c.r(hx,hy,hx+3,hy+3,R).r(hx+4,hy,hx+7,hy+3,R).r(hx,hy+1,hx+7,hy+3,R).r(hx+1,hy+3,hx+6,hy+4,R).r(hx+2,hy+4,hx+5,hy+5,R).r(hx+3,hy+5,hx+4,hy+6,R)
    else: c.r(x,top,x+1,29,W if tight else GR)
    return c
save('fish',[fish(0,False,'open'),fish(0,False,'shut'),fish(2,True,'wide'),fish(3,True,'wide',lean=-1),fish(-1,False,'open',True)])
# --- puff of pixels
def puff(k):
    c=C();import random;r=random.Random(4)
    for i in range(26):
        a,b=r.uniform(-1,1),r.uniform(-1,1);s=(3,2,1)[k]
        x,y=int(16+a*(7+5*k)),int(19+b*(5+4*k)-k);c.r(x,y,x+s,y+s,(W,O,Y,P,T)[i%5])
    return c
save('puff',[puff(0),puff(1),puff(2)])
# --- power: floating with dangling legs, looking right at the ring; eyes normal, glowing, then happy
def power(legs,eyes):
    c=body(C(),12,legs,eyes='shut' if eyes=='shut' else 'open',ex=0 if eyes=='shut' else 1)
    if eyes=='glow':
        for e in (10,22): c.r(e,14,e+2,17,(120,255,150,255)).r(e,15,e+2,16,(235,255,240,255))
    return c
a,b=(3,5,4,5),(5,4,5,3)
save('power',[power(a,'open'),power(b,'open'),power(a,'glow'),power(b,'glow'),power(a,'shut'),power(b,'shut')])
# --- hang: gripping a bar at rows 7-9, legs dangling; frames 2 and 4 let go with one hand to reach along
def hang(free,sway,eyes='open',ex=0):
    c=C();y=11
    for i,lx in enumerate((8,12,18,22)): c.r(lx,y+12,lx+2,y+14,O).r(lx+sway,y+14,lx+2+sway,y+16-(i%2),O)
    c.r(7,y,25,y+12,O)
    for side in (0,1):
        for a,b,d,e in ([(4,y+3,7,y+7),(3,y+1,5,y+4)] if free==side else [(4,y+3,7,y+7),(4,y-5,6,y+3),(3,y-5,7,y-3)]):
            if side: a,d=32-d,32-a
            c.r(a,b,d,e,O)
    for e in (9+ex,21+ex):
        if eyes=='open': c.r(e,y+2,e+2,y+5,K)
        elif eyes=='shut': c.r(e,y+4,e+3,y+5,K)
        else: c.r(e-1,y+1,e+3,y+5,W).r(e,y+2,e+2,y+4,K)
    return c
save('hang',[hang(None,1,ex=1),hang(1,0,ex=1),hang(None,-1,ex=1),hang(0,0,ex=1),hang(None,0,'shut'),hang(None,1,'wide')])
# --- jump, facing right (mirrored in code): crouch, push off, tuck, reach for the ground, land
def leap(y,legs,arms,ey=0):
    c=C()
    for lx,(dx,l) in zip((8,12,18,22),legs):
        c.r(lx,y+12,lx+2,y+12+(l+1)//2,O).r(lx+dx,y+12+(l+1)//2,lx+2+dx,y+12+l,O)
    c.r(7,y,25,y+12,O)
    for side in (0,1):
        a,b,d,e=arms[side];c.r(*( (a,y+b,d,y+e) if side==0 else (32-d,y+b,32-a,y+e) ),O)
    for e in (10,22): c.r(e,y+2+ey,e+2,y+5+ey,K)
    return c
save('jump',[leap(14,[(0,3)]*4,((4,6,7,10),(4,6,7,10)),1),leap(12,[(-1,5),(-1,5),(-1,5),(-1,4)],((4,6,7,10),(4,5,7,9)),-1),
 leap(13,[(0,3),(0,2),(0,3),(0,2)],((3,4,7,8),(3,4,7,8))),leap(12,[(0,4),(0,5),(1,4),(1,5)],((3,2,7,6),(3,2,7,6)),1),leap(15,[(0,2)]*4,((3,7,7,11),(3,7,7,11)),1)])
