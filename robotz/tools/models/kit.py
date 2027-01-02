import bpy,bmesh,math,sys
from mathutils import Vector as V
def rnd(n,rot=0): return [(math.cos(2*math.pi*(i/n)+rot),math.sin(2*math.pi*(i/n)+rot)) for i in range(n)]
SQ=[(1,1),(-1,1),(-1,-1),(1,-1)]
def cham(c=.3): 
    k=1-c; return [(1,k),(k,1),(-k,1),(-1,k),(-1,-k),(-k,-1),(k,-1),(1,-k)]
def sup(n=32,e=.55):
    f=lambda x: math.copysign(abs(x)**e,x)
    return [(f(math.cos(2*math.pi*i/n)),f(math.sin(2*math.pi*i/n))) for i in range(n)]
CFG=dict(smooth=True,bevel=.02,seg=32,bs=3)
def pol(r,a,z=0): a=math.radians(a); return V((r*math.cos(a),r*math.sin(a),z))
class K:
    """draws in a parent empty; o = origin offset, m = mirror x"""
    def __init__(s,parent,o=(0,0,0),m=1): s.p=parent;s.o=V(o);s.m=m
    def at(s,o,m=None): return K(s.p,s.o+V((o[0]*s.m,o[1],o[2])),m if m else s.m)
    def mesh(s,vs,fs,mat,bevel=None,smooth=None):
        vs=[(s.o.x+v[0]*s.m,s.o.y+v[1],s.o.z+v[2]) for v in vs]
        me=bpy.data.meshes.new('m');me.from_pydata(vs,[],fs)
        bm=bmesh.new();bm.from_mesh(me);bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free()
        ob=bpy.data.objects.new('m',me);bpy.context.scene.collection.objects.link(ob);ob.parent=s.p
        me.materials.append(mat)
        sm=CFG['smooth'] if smooth is None else smooth
        if sm:
            me.polygons.foreach_set('use_smooth',[True]*len(me.polygons));me.set_sharp_from_angle(angle=math.radians(38))
        b=CFG['bevel'] if bevel is None else bevel
        if b:
            md=ob.modifiers.new('b','BEVEL');md.width=b;md.segments=CFG['bs'];md.limit_method='ANGLE';md.angle_limit=math.radians(38);md.harden_normals=sm
        return ob
    def loft(s,p0,p1,secs,prof,mat,bevel=None,smooth=None):
        p0,p1=V(p0),V(p1);d=p1-p0;dn=d.normalized()
        u=V((1,0,0)) if abs(dn.z)>.93 else V((0,0,1)).cross(dn).normalized()
        u=(u-dn*u.dot(dn)).normalized();v=dn.cross(u)
        n=len(prof);vs=[];fs=[]
        for t,a,b in secs:
            c=p0+d*t
            for x,y in prof: vs.append(c+u*x*a+v*y*b)
        for i in range(len(secs)-1):
            for j in range(n):
                k=(j+1)%n;fs.append((i*n+j,i*n+k,(i+1)*n+k,(i+1)*n+j))
        if secs[0][1]>1e-4: fs.append(tuple(range(n)))
        if secs[-1][1]>1e-4: fs.append(tuple(range((len(secs)-1)*n,len(secs)*n)))
        return s.mesh(vs,fs,mat,bevel,smooth)
    def cyl(s,p0,p1,r,mat,r1=None,n=None,**k):
        r1=r if r1 is None else r1
        return s.loft(p0,p1,[(0,r,r),(1,r1,r1)],rnd(n or CFG['seg'],math.pi/(n or 32)),mat,**k)
    def beam(s,p0,p1,a,b,mat,a1=None,b1=None,prof=SQ,**k):
        return s.loft(p0,p1,[(0,a,b),(1,a1 or a,b1 or b)],prof,mat,**k)
    def box(s,c,sz,mat,tx=1,ty=1,prof=SQ,**k):
        c=V(c);h=V((0,0,sz[2]/2));return s.loft(c-h,c+h,[(0,sz[0]/2,sz[1]/2),(1,sz[0]/2*tx,sz[1]/2*ty)],prof,mat,**k)
    def sph(s,c,r,mat,n=None,m=None,cut=(0,1),**k):
        r=(r,r,r) if not hasattr(r,'__len__') else r;n=n or CFG['seg'];m=m or max(4,n//2);c=V(c)
        secs=[]
        for i in range(m+1):
            t=cut[0]+(cut[1]-cut[0])*i/m;a=math.pi*t;secs.append(((1-math.cos(a))/2,max(r[0]*math.sin(a),1e-5),max(r[1]*math.sin(a),1e-5)))
        return s.loft(c-V((0,0,r[2])),c+V((0,0,r[2])),secs,rnd(n),mat,bevel=k.pop('bevel',0),**k)
    def slab(s,pts,ax,c,d,mat,d0=.5,shrink=.72,bevel=.02):
        """A faceted plate: an outline (seen along axis ax: 0 from the side as y,z - 1 from the front as x,z), 2*d thick at c.
        Full size over the middle (d0 of the thickness), its two sides smaller: sharp edges all round."""
        n=len(pts);mx=sum(p[0] for p in pts)/n;mz=sum(p[1] for p in pts)/n;vs=[]
        for w,g in((-1,shrink),(-d0,1),(d0,1),(1,shrink)):
            for a,b in pts:
                a,b=mx+(a-mx)*g,mz+(b-mz)*g;vs.append((c+w*d,a,b) if ax==0 else (a,c+w*d,b))
        fs=[tuple(range(n)),tuple(range(3*n,4*n))]+[(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j) for i in range(3) for j in range(n)]
        return s.mesh(vs,fs,mat,bevel,False)
    def cap(s,p0,p1,r,mat,r1=None,m=8,n=None):
        """capsule"""
        r1=r1 or r;L=(V(p1)-V(p0)).length;S=[]
        for i in range(m+1):
            a=math.pi/2*i/m;S.append((-math.cos(a)*r/L,max(r*math.sin(a),1e-5)))
        for i in range(m+1):
            a=math.pi/2*(1-i/m);S.append((1+math.cos(a)*r1/L,max(r1*math.sin(a),1e-5)))
        return s.loft(p0,p1,[(t,x,x) for t,x in S],rnd(n or CFG['seg']),mat,bevel=0)
    def tor(s,c,ax,R,r,mat,n=None,m=12,bevel=0,sq=None):
        c=V(c);ax=V(ax).normalized();u=ax.orthogonal().normalized();v=ax.cross(u);n=n or 40;vs=[];fs=[]
        pf=sq or rnd(m);m=len(pf);rr=r if hasattr(r,'__len__') else (r,r)
        for i in range(n):
            a=2*math.pi*i/n;d=u*math.cos(a)+v*math.sin(a)
            for x,y in pf: vs.append(c+d*(R+x*rr[0])+ax*y*rr[1])
        for i in range(n):
            for j in range(m):
                k=(i+1)%n;l=(j+1)%m;fs.append((i*m+j,i*m+l,k*m+l,k*m+j))
        return s.mesh(vs,fs,mat,bevel)
    def pipe(s,pts,r,mat,n=None):
        for a,b in zip(pts,pts[1:]): s.cap(a,b,r,mat,m=4,n=n or 16)
    def spring(s,p0,p1,R,r,mat,turns=5):
        p0,p1=V(p0),V(p1);d=p1-p0;dn=d.normalized();u=dn.orthogonal().normalized();v=dn.cross(u);N=turns*14;vs=[];fs=[]
        pts=[p0+d*(i/N)+(u*math.cos(2*math.pi*turns*i/N)+v*math.sin(2*math.pi*turns*i/N))*R for i in range(N+1)]
        for i,p in enumerate(pts):
            t=(pts[min(i+1,N)]-pts[max(i-1,0)]).normalized();a=t.cross(dn).normalized();b=t.cross(a)
            for x,y in rnd(8): vs.append(p+a*x*r+b*y*r)
        for i in range(N):
            for j in range(8): k=(j+1)%8;fs.append((i*8+j,i*8+k,i*8+8+k,i*8+8+j))
        s.mesh(vs,fs,mat,0)
    def arc(s,a0,a1,R,w,z0,z1,mat,step=10,**k):
        n=max(1,round((a1-a0)/step));vs=[];fs=[]
        for i in range(n+1):
            a=a0+(a1-a0)*i/n
            vs+=[pol(R-w,a,z0),pol(R+w,a,z0),pol(R+w,a,z1),pol(R-w,a,z1)]
        for i in range(n):
            for j in range(4): l=(j+1)%4;fs.append((i*4+j,i*4+l,i*4+4+l,i*4+4+j))
        fs+=[(0,1,2,3),(n*4,n*4+1,n*4+2,n*4+3)]
        s.mesh(vs,fs,mat,**k)
def mat(name,c,rough=.5,metal=0,coat=0,em=0,rust=None,bump=0,wood=False):
    m=bpy.data.materials.new(name);m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF'];I=b.inputs
    lin=lambda h:tuple((int(h[i:i+2],16)/255)**2.2 for i in(0,2,4))+(1,)
    I['Base Color'].default_value=lin(c);I['Roughness'].default_value=rough;I['Metallic'].default_value=metal;I['Coat Weight'].default_value=coat;I['Coat Roughness'].default_value=.06
    if em: I['Emission Color'].default_value=lin(c);I['Emission Strength'].default_value=em
    N=nt.nodes.new;L=nt.links.new
    if rust is not None or wood:
        tc=N('ShaderNodeNewGeometry');n1=N('ShaderNodeTexNoise');n1.inputs['Scale'].default_value=2.6;n1.inputs['Detail'].default_value=9;n1.inputs['Roughness'].default_value=.68
        if wood:
            mp=N('ShaderNodeMapping');mp.inputs['Scale'].default_value=(9,9,.8);L(tc.outputs['Position'],mp.inputs['Vector']);L(mp.outputs[0],n1.inputs['Vector'])
        else: L(tc.outputs['Position'],n1.inputs['Vector'])
        r=N('ShaderNodeValToRGB');e=r.color_ramp.elements
        if wood: e[0].position=.35;e[1].position=.65;e[0].color=lin(c);e[1].color=lin('6B4526')
        else:
            e[0].position=rust;e[0].color=lin(c);e[1].position=rust+.05;e[1].color=lin('8A4B26');x=e.new(rust+.2);x.color=lin('4A2A1C')
            rr=N('ShaderNodeValToRGB');q=rr.color_ramp.elements;q[0].position=rust;q[1].position=rust+.05;q[0].color=(rough,)*3+(1,);q[1].color=(.9,.9,.9,1);L(n1.outputs[0],rr.inputs[0]);L(rr.outputs[0],I['Roughness'])
            if metal:
                mm=N('ShaderNodeValToRGB');q=mm.color_ramp.elements;q[0].position=rust;q[1].position=rust+.05;q[0].color=(metal,)*3+(1,);q[1].color=(0,0,0,1);L(n1.outputs[0],mm.inputs[0]);L(mm.outputs[0],I['Metallic'])
        L(n1.outputs[0],r.inputs[0]);L(r.outputs[0],I['Base Color'])
        bp=N('ShaderNodeBump');bp.inputs['Strength'].default_value=.25;bp.inputs['Distance'].default_value=.03;L(n1.outputs[0],bp.inputs['Height']);L(bp.outputs[0],I['Normal'])
    return m
def ao(obs, reach, dark, rays=40, tree_obs=None):
    """Darkens the corner colours of meshes where other surfaces are near: the folds of the metal read without any texture."""
    from mathutils.bvhtree import BVHTree
    import random
    rng=random.Random(3);vs=[];fs=[]
    for o in tree_obs or obs:
        n=len(vs);vs+=[o.matrix_world@v.co for v in o.data.vertices];fs+=[[n+i for i in p.vertices] for p in o.data.polygons]
    tree=BVHTree.FromPolygons(vs,fs);dirs=[]
    for i in range(rays):
        z=math.sqrt(1-(i+.5)/rays);a=i*2.39996;r=math.sqrt(1-z*z);dirs.append((r*math.cos(a),r*math.sin(a),z))
    for o in obs:
        me=o.data;ca=me.color_attributes['Col'];seen={};nm=me.corner_normals
        for l in me.loops:
            n=nm[l.index].vector.normalized();key=(l.vertex_index,round(n.x,1),round(n.y,1),round(n.z,1))
            if key not in seen:
                u=n.orthogonal().normalized();v=n.cross(u);p=o.matrix_world@me.vertices[l.vertex_index].co+n*.012;hit=0
                for d in dirs:
                    q=tree.ray_cast(p,u*d[0]+v*d[1]+n*d[2],reach)[3]
                    if q is not None: hit+=1-(q/reach)**1.5
                seen[key]=1-dark*hit/rays
            f=seen[key];c=ca.data[l.index].color;ca.data[l.index].color=(c[0]*f,c[1]*f,c[2]*f*.97+c[2]*.03,1)
