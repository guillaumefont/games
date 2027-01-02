from kit import *
RB=.85
class Style:
    # ---- shared fixing logic, restyled by pin()/pad()
    def ringpart(s,k,angs,R,z0,z1,m): 
        if len(angs)==1: k.cyl(pol(R,angs[0],z0),pol(R,angs[0],z1),.2,m,n=s.padn)
        else: k.arc(angs[0]-16,angs[-1]+16,R,.19,z0,z1,m,step=s.step)
    def chassis(s,k,pts):
        """plain hub under the body, no counted fixing points"""
        k.cyl((0,0,-.2),(0,0,0),.56,s.M['plate'],r1=.68,n=s.padn*2)
        for p in pts: k.beam((p[0]*.25,p[1]*.25,-.11),(p[0],p[1],-.13),.13,.065,s.M['plate'])
    def armmount(s,k,angs,rt):
        s.ringpart(k,angs,rt,.0,.12,s.M['plate'])
        for a in angs: s.pin(k,pol(rt,a,.12),.09)
    def bodymount(s,k,rt,n,h,neck=.3):
        k.cyl((0,0,0),(0,0,.12),RB-.12,s.M['dark'],n=s.padn*2)
        for i in range(n): s.socket(k,pol(rt,i*360/n+(45 if n==4 else 0),h-.05),.08)
        k.cyl((0,0,h-.02),(0,0,h+.14),neck,s.M['dark'])
    def socket(s,k,c,t):
        k.cyl(c,c+V((0,0,t)),.2,s.M['plate'],n=s.padn)
        k.tor(c+V((0,0,t)),(0,0,1),.125,.035,s.M['pin'],n=s.padn if not CFG['smooth'] else 32,m=8 if CFG['smooth'] else 4)
        k.cyl(c+V((0,0,t-.01)),c+V((0,0,t+.012)),.115,s.M['hole'],n=s.padn,bevel=0)
    def shoulder(s,phi,rt,out=.62):   # outer anchor of an arm
        p=pol(rt,phi,.06);sg=1 if p.x>=0 else -1
        return p,V((sg*max(abs(p.x)+.35,rt+out),p.y*.8,-.05)),sg
# ============================================================ C  mecha
class C(Style):
    key='C';name='Mécha blindé';padn=6;step=30
    bg='8FA3BD';ink='0F1B33'
    def init(s):
        CFG.update(smooth=True,bevel=.018,seg=24,bs=2)
        s.M=dict(main=mat('w','CCD4E0',.32,coat=.4),blue=mat('b','3B4A63',.32,coat=.5),red=mat('r','FF6A1F',.3,coat=.5),yel=mat('y','B8F23C',.3,coat=.5),dark=mat('d','2A2E38',.42,.6),plate=mat('p','4B5262',.35,.7),pin=mat('pi','22E6FF',.3,em=3.2),hole=mat('h','07121C',.5),eye=mat('e','6BFF9A',.3,em=6),steel=mat('s','A9B2C0',.25,.95))
    def pin(s,k,c,h): k.cyl(c,c+V((0,0,h)),.15,s.M['dark'],n=6);k.cyl(c+V((0,0,h-.03)),c+V((0,0,h+.02)),.115,s.M['pin'],n=6,bevel=.005)
    def leg(s,k):
        """Bent backwards like a bird's. Two plates, two joints, one foot. The first two pieces are the thigh, the rest turns round the knee."""
        M=s.M;P=cham(.3);H,N,A=V((.84,0,-.32)),V((.98,-.46,-.98)),V((1.0,.3,-1.62))
        k.cyl(H-V((.24,0,0)),H+V((.36,0,0)),.26,M['dark'],n=10)
        k.slab([(-.36,-.04),(.3,.04),(.4,-.36),(-.16,-1.0),(-.6,-.92),(-.56,-.5)],0,.92,.34,M['main'])
        k.cyl(N-V((.37,0,.04)),N+V((.37,0,-.04)),.17,M['dark'],n=8)
        k.slab([(-.86,-.5),(-.66,-1.12),(.06,-1.72),(.46,-1.6),(.2,-.98),(-.3,-.84)],0,1.0,.32,M['main'],.35,.66)
        k.loft(A+V((0,.02,.16)),(1.0,.1,-1.95),[(0,.17,.17),(1,.24,.27)],P,M['dark'])
        k.slab([(.66,-2.0),(.5,-1.78),(.08,-1.7),(-.42,-1.84),(-.5,-2.06),(.6,-2.07)],0,1.0,.33,M['main'],.6,.8)
        for x in(-1,1): k.loft((1.0+x*.17,-.4,-1.95),(1.0+x*.24,-.96,-2.05),[(0,.14,.12),(.4,.15,.11),(1,.02,.02)],SQ,M['main'],.015,False)
    def wheel(s,k,phi):
        """Three pieces of mudguard, then the three of the wheel."""
        M=s.M;c=V(phi);P=cham(.35)
        k.slab([(y+c.y,z+c.z) for y,z in [(-.92,.12),(-.42,.5),(.0,.66),(.5,.62),(.72,.4),(.3,.42),(-.4,.32)]],0,c.x,.4,M['main'],.7,.8)
        for x in(-.33,.33): k.beam(c+V((x,0,.4)),c+V((x,0,-.02)),.05,.18,M['dark'],.05,.1)
        k.tor(c,(1,0,0),.4,(.13,.2),M['dark'],n=48,sq=cham(.45),bevel=.01)
        for x in(-1,1): k.cyl(c+V((x*.1,0,0)),c+V((x*.2,0,0)),.27,M['steel'],r1=.2,n=6)
    def insect(s,k,a):
        M=s.M;P=cham(.4);k.sph(pol(RB+.08,a,-.18),.15,M['dark'])
        k.loft(pol(RB+.1,a,-.17),pol(1.68,a,.4),[(0,.07,.07),(.5,.19,.17),(1,.02,.03)],SQ,M['main'],.02,False)
        k.loft(pol(1.5,a,.3),pol(2.0,a,-.61),[(0,.07,.08),(.22,.13,.13),(1,.01,.012)],P,M['dark'])
    def helm(s,k):
        """A wedge with one angry look."""
        M=s.M;P=cham(.35);k.slab([(-.34,.12),(.3,.1),(.5,.42),(.86,1.06),(.1,.98),(-.5,.74),(-.62,.6),(-.42,.5)],0,0,.52,M['main'],.45,.7)
        k.loft((0,-.26,.06),(0,-.42,.56),[(0,.16,.12),(1,.4,.16)],P,M['dark'])
        k.beam((0,-.44,.5),(0,-.5,.62),.4,.1,M['dark'],.42,.08)
        for x in(-1,1): k.beam((x*.05,-.6,.47),(x*.38,-.53,.6),.03,.05,M['eye'],.03,.035,bevel=.004)
        k.slab([(-.7,.6),(-.5,.86),(.1,1.1),(.95,1.4),(.3,.94),(-.4,.66)],0,0,.07,M['red'],.5,.7,.01)
    def ant(s,k):
        """One eye between two blades."""
        M=s.M;k.slab([(-.28,.1),(.34,.1),(.62,.5),(.3,.72),(-.3,.66),(-.46,.4)],0,0,.44,M['main'],.45,.66)
        k.cyl((0,-.2,.36),(0,-.47,.36),.21,M['dark'],n=10);k.cyl((0,-.44,.36),(0,-.5,.36),.13,M['eye'],n=10)
        for x in(-1,1): k.loft((x*.36,.0,.3),(x*.72,.5,1.34),[(0,.06,.16),(.3,.07,.2),(1,.01,.015)],SQ,M['red'],.015,False)
