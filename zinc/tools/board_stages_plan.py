"""Plan views of Le Grand Café in each stage, with flaps, shot arrows and the upper flipper:
   godot ... tools/board_patterns.gd -- /tmp/pat none le_grand_cafe; python3 tools/board_stages_plan.py out.png [board id]"""
import json, sys, math, subprocess
from PIL import Image, ImageDraw, ImageFont
d = json.load(open('/tmp/pat/%s_dump.json' % (sys.argv[2] if len(sys.argv) > 2 else 'le_grand_cafe') + ''))
spec = d['spec']
S=12; H=130
def P(x,y): return (20+x*S, 20+(H-2-y)*S)
names = [st['name'].title()+': '+st['sub'].lower() for st in spec['stages']]
imgs=[]
N=len(spec['stages'])
for si in range(1,N+1):
    dd = json.loads(json.dumps(d)); dd['flips']=[]; dd['shots']={}
    # drop stage walls not in this stage (dump segs are in build order; match by coordinates)
    drop=set()
    for w in spec['walls']:
        lo,hi=w['stage']
        if not (lo<=si<=hi):
            for i in range(len(w['pts'])-1):
                drop.add(tuple(round(v,3) for v in (*w['pts'][i],*w['pts'][i+1])))
    tog=set()
    for t in spec.get('toggles',[]):
        for k in ('a','b'):
            a=math.radians(t[k]); p=t['pivot']
            tog.add(tuple(round(v,3) for v in (p[0],p[1],p[0]+math.cos(a)*t['len'],p[1]+math.sin(a)*t['len'])))
    dd['segs']=[sg for sg in dd['segs'] if tuple(round(v,3) for v in sg[:4]) not in drop|tog]
    json.dump(dd,open(f'/tmp/pat/gc{si}.json','w'))
    subprocess.run(['python3','tools/board_plan.py',f'/tmp/pat/gc{si}.json',f'/tmp/pat/gc{si}.png'],check=True)
    im=Image.open(f'/tmp/pat/gc{si}.png'); dr=ImageDraw.Draw(im,'RGBA')
    for t in spec.get('toggles',[]):
        p=t['pivot']
        for k,col in (('a',(30,140,60,255)),('b',(30,140,60,110))):
            a=math.radians(t[k]); q=(p[0]+math.cos(a)*t['len'],p[1]+math.sin(a)*t['len'])
            dr.line([P(*p),P(*q)],fill=col,width=8)
        x,y=P(*p); dr.ellipse([x-7,y-7,x+7,y+7],fill=(30,140,60,255))
    for a in spec.get('arrows',[]):
        p=a['p']; t=math.radians(a['deg'])
        tip=(p[0]+math.cos(t)*2.2,p[1]+math.sin(t)*2.2); l=(p[0]+math.cos(t+2.5)*1.2,p[1]+math.sin(t+2.5)*1.2); r=(p[0]+math.cos(t-2.5)*1.2,p[1]+math.sin(t-2.5)*1.2)
        dr.polygon([P(*tip),P(*l),P(*r)],fill=(220,120,30,230))
    u=spec.get('upper')
    if u and u['stage'][0]<=si<=u['stage'][1]:
        p=u['pivot']; a=math.radians(u['rest']); q=(p[0]+math.cos(a)*u['len'],p[1]+math.sin(a)*u['len'])
        dr.line([P(*p),P(*q)],fill=(200,60,50,255),width=22)
    dk=spec.get('deck')
    if dk:
        # the mezzanine: a raised floor (tan), its rails, flippers and bottles
        dr.polygon([P(*q) for q in dk['poly']],fill=(205,170,120,150),outline=(120,80,40,255))
        for sg in d['segs']:
            if sg[6]==50:
                col={'bottle':(30,110,70,255)}.get(sg[5],(60,45,35,255))
                dr.line([P(sg[0],sg[1]),P(sg[2],sg[3])],fill=col,width=max(4,int(2*sg[4]*S)) if sg[5]!='bottle' else 10)
        for f in dk['flippers']:
            p=f['pivot']; a=math.radians(f['rest']); a=math.pi-a if f['right'] else a
            q=(p[0]+math.cos(a)*f['len'],p[1]+math.sin(a)*f['len'])
            dr.line([P(*p),P(*q)],fill=(200,60,50,255),width=16)
        for sd in dk.get('sensors',[]):
            dr.line([P(*sd['a']),P(*sd['b'])],fill=(220,120,30,255),width=4)
    for w in spec['walls']:
        lo,hi=w['stage']
        if lo<=si<=hi and w['style']!='wall':
            col={'crates':(150,95,50,200),'panel':(90,120,100,170)}[w['style']]
            pts=[P(*q) for q in w['pts']]
            if w['style']=='panel' or len(pts)>2: dr.polygon(pts,fill=col)
            else: dr.line(pts,fill=col,width=26)
    imgs.append(im)
w,h=imgs[0].size
out=Image.new('RGB',(w*N+20*(N-1),int(h*0.86)+70),'white'); dr=ImageDraw.Draw(out); f=ImageFont.load_default(size=40)
for i,im in enumerate(imgs):
    out.paste(im.crop((0,0,w,int(h*0.86))),(i*(w+20),70)); dr.text((i*(w+20)+20,15),f'{i+1}. '+names[i],fill='black',font=f)
out.resize((out.width*2//3,out.height*2//3)).save(sys.argv[1])
