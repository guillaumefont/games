# python3 tools/model/alike.py [id] : how much of one board's plan lies on another's, mirrored too, kind by kind, between the
# slingshots and the top lanes (Guillaume, 2027-01-01: "all boards should be originals"). Above .5 they are too much alike; two unrelated boards share .2 to .35
# of it, because of the walls they all need. tests/board_test.gd (_originals) holds the same measure.
import json,glob,math,os,sys
Y0,Y1=44.0,98.0;TOL=.9
def line(pts,step=.5,closed=False):
    o=[];ps=pts+[pts[0]] if closed else pts
    for a,b in zip(ps,ps[1:]):
        L=math.dist(a,b);n=max(1,int(L/step))
        o+=[(a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n) for i in range(n)]
    return o
def ink(s):
    o={'ramp':[],'block':[],'bumper':[],'target':[],'hole':[]}
    for r in s.get('ramps',[]):o['ramp']+=line([p[:2] for p in r['path']])*2           # a ramp is two rails wide
    for b in s.get('blocks',[]):
        # the thin cabinet wall of the start lane is on every board
        o['block']+=[p for p in line([p[:2] for p in b['pts']],closed=True) if .4<p[0]<46.9 and not(p[0]>38.5 and p[1]>82 )]
    for p in s.get('bumpers',[]):o['bumper']+=[(p[0]+p[2]*math.cos(a*.25),p[1]+p[2]*math.sin(a*.25)) for a in range(25)]
    for k in s.get('banks',[]):
        n=k['n'];t=(-n[1],n[0]);h=k['count']*k['w']/2
        if k.get('line'):h=k['w']/2
        o['target']+=line([(k['c'][0]-t[0]*h,k['c'][1]-t[1]*h),(k['c'][0]+t[0]*h,k['c'][1]+t[1]*h)])*2
    for k in s.get('standups',[]):
        n=k['n'];t=(-n[1],n[0]);h=k['w']/2;o['target']+=line([(k['c'][0]-t[0]*h,k['c'][1]-t[1]*h),(k['c'][0]+t[0]*h,k['c'][1]+t[1]*h)])*2
    if s.get('scoop'):x,y=s['scoop']['p'][:2];o['hole']+=[(x+1.6*math.cos(a*.3),y+1.6*math.sin(a*.3)) for a in range(21)]
    for k,v in s.items():                                                                 # each board's own part
        if k in('puff','cat','sails','whale','dive','clock','captive'):
            at=v.get('at') if isinstance(v,dict) else None
            if at and not isinstance(at[0],list):o['bumper']+=[(at[0]+2*math.cos(a*.25),at[1]+2*math.sin(a*.25)) for a in range(25)]
    return {k:[p for p in v if Y0<p[1]<Y1] for k,v in o.items()}
def grid(pts):
    g={}
    for p in pts:g.setdefault((int(p[0]//TOL),int(p[1]//TOL)),[]).append(p)
    return g
def hit(p,g):
    a,b=int(p[0]//TOL),int(p[1]//TOL)
    return any(math.dist(p,q)<=TOL for i in(-1,0,1) for j in(-1,0,1) for q in g.get((a+i,b+j),()))
def share(A,gB,mir):
    n=t=0
    for k,v in A.items():
        for p in v:t+=1;n+=hit((48-p[0],p[1]) if mir else p,gB[k])
    return n/max(1,t)
def table(specs):
    I={s['id']:ink(s) for s in specs};G={k:{c:grid(v) for c,v in i.items()} for k,i in I.items()};out=[]
    ids=list(I)
    for i,a in enumerate(ids):
        for b in ids[i+1:]:
            for m in(0,1):out.append((round((share(I[a],G[b],m)+share(I[b],G[a],m))/2,2),a,b,'mirrored' if m else ''))
    return sorted(out,reverse=True)
# boards drawn before the rule that still share more than half their plan with another: redraw them and take them off; never add one
OLD = 'baleine castor costaud coucou hippodrome jean kangourou moulin mouton papillon paquebot piano piquenique plongeoir rapide renard singe stade swing taupe toucan tournesol volcan'.split()
if __name__=='__main__':
    sp=[json.load(open(f)) for f in sorted(glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../boards/*.json')))]
    t=table([s for s in sp if isinstance(s,dict) and 'blocks' in s])
    if '--check' in sys.argv:                                                              # run by .github/workflows/zinc-test.yml
        bad=[x for x in t if x[0]>=.5 and x[1] not in OLD and x[2] not in OLD]
        done=[k for k in OLD if not any(x[0]>=.5 and k in x for x in t)]
        for x in bad:print('FAIL too much alike:',*x)
        for k in done:print('FAIL take off OLD:',k)
        print('%d boards, %d still to redraw'%(len(sp),len(OLD)));sys.exit(bool(bad or done))
    if len(sys.argv)>1:t=[x for x in t if sys.argv[1] in x]
    for x in t[:25]:print(*x)
