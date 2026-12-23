# Robot-dragon à bras-canon transformable. Usage : python robot.py <mode> <sortie> [options]
import bpy,bmesh,math,sys,random
from mathutils import Vector as V,Matrix,Euler
from math import sin,cos,pi,radians as rad
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;D=bpy.data
def lin(c):return tuple((x/255/12.92 if x/255<=.04045 else ((x/255+.055)/1.055)**2.4) for x in c)+(1,)
SOLEIL=V((-.52,-.60,.62)).normalized()
def mat(n,ton,arete,s=(.53,.58,.72,.78)):
    """Peinture façon dessin animé : 3 tons nets selon la lumière, arêtes éclaircies, grain de pinceau."""
    m=D.materials.new(n);m.use_nodes=True;t=m.node_tree;N=t.nodes;l=t.links.new;N.clear();ou=N.new('ShaderNodeOutputMaterial');em=N.new('ShaderNodeEmission');l(em.outputs[0],ou.inputs[0])
    g=N.new('ShaderNodeNewGeometry');d=N.new('ShaderNodeVectorMath');d.operation='DOT_PRODUCT';d.inputs[1].default_value=SOLEIL;l(g.outputs['Normal'],d.inputs[0])
    c=N.new('ShaderNodeTexCoord');mp=N.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(1.6,1.6,.55);mp.inputs['Rotation'].default_value=(.3,.5,.2);l(c.outputs['Object'],mp.inputs[0]);n=N.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=2.3;n.inputs['Detail'].default_value=5;n.inputs['Distortion'].default_value=.6;l(mp.outputs[0],n.inputs[0])
    def ma(op,a,b,q=None):
        x=N.new('ShaderNodeMath');x.operation=op
        for i,v in enumerate((a,b,q)):
            if v is None:continue
            if isinstance(v,(int,float)):x.inputs[i].default_value=v
            else:l(v,x.inputs[i])
        return x.outputs[0]
    v=ma('ADD',ma('MULTIPLY_ADD',d.outputs['Value'],.5,.5),ma('MULTIPLY',ma('SUBTRACT',n.outputs[0],.5),.26))
    ra=N.new('ShaderNodeValToRGB');e=ra.color_ramp.elements;e.new(.3);e.new(.5);e.new(.6)
    for el,(p,k) in zip(e,((s[0],2),(s[1],1),(s[2],1),(s[3],0),(1,0))):el.position=p;el.color=lin(ton[k])
    l(v,ra.inputs[0])
    at=N.new('ShaderNodeAttribute');at.attribute_name='arete';rb=N.new('ShaderNodeValToRGB');rb.color_ramp.elements[0].position=.45;rb.color_ramp.elements[1].position=.75;rb.color_ramp.elements[0].color=lin(tuple(int(a*.55+b*.45) for a,b in zip(ton[2],arete)));rb.color_ramp.elements[1].color=lin(arete);l(v,rb.inputs[0])
    mx=N.new('ShaderNodeMix');mx.data_type='RGBA';l(at.outputs['Fac'],mx.inputs[0]);l(ra.outputs[0],mx.inputs[6]);l(rb.outputs[0],mx.inputs[7])
    n2=N.new('ShaderNodeTexNoise');n2.inputs['Scale'].default_value=7;n2.inputs['Detail'].default_value=6;l(mp.outputs[0],n2.inputs[0]);mu=N.new('ShaderNodeVectorMath');mu.operation='SCALE';l(mx.outputs[2],mu.inputs[0]);l(ma('MULTIPLY_ADD',n2.outputs[0],.5,.75),mu.inputs['Scale']);l(mu.outputs[0],em.inputs[0])
    m.diffuse_color=lin(ton[0]);return m
def lum(n,c,e=1):
    m=D.materials.new(n);m.use_nodes=True;N=m.node_tree.nodes;N.clear();ou=N.new('ShaderNodeOutputMaterial');em=N.new('ShaderNodeEmission');em.inputs[0].default_value=lin(c);em.inputs[1].default_value=e;m.node_tree.links.new(em.outputs[0],ou.inputs[0]);m.diffuse_color=lin(c);return m
MAT=dict(O=mat('Orange',((255,80,36),(222,56,26),(142,38,26)),(255,128,84)),D=mat('Bleu_nuit',((62,68,98),(33,36,54),(20,22,33)),(84,91,122),(.56,.62,.83,.88)),K=mat('Noir',((32,34,50),(22,24,36),(14,15,23)),(50,54,74)),G=mat('Gris',((132,127,132),(96,91,98),(58,54,62)),(168,162,166)),H=mat('Gris_fonce',((92,87,94),(66,62,70),(42,39,47)),(134,128,134)),T=lum('Cyan',(98,246,236)),W=lum('Blanc',(240,244,244)),L=lum('Lumiere',(120,250,245)))
# ---------- outils de forme : tout est accumulé par (noeud, matière) ----------
NODES={};GEO={}
def node(name,loc=(0,0,0),parent=None,rot=(0,0,0)):
    o=D.objects.new(name,None);sc.collection.objects.link(o);o.empty_display_size=.2;o.location=loc;o.rotation_euler=rot
    if parent:o.parent=NODES[parent]
    NODES[name]=o;return o
MX=[Matrix()]
class tf:
    def __init__(s,m):s.m=m
    def __enter__(s):MX.append(MX[-1]@s.m)
    def __exit__(s,*a):MX.pop()
MIR=Matrix.Scale(-1,4,(1,0,0))
def T(*l):return Matrix.Translation(l)
def R(a,ax):return Matrix.Rotation(rad(a),4,ax)
CUR=['Corps']
def commit(bm,m,bev):
    la=bm.faces.layers.float.new('a')
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-4);bmesh.ops.dissolve_limit(bm,angle_limit=rad(1.5),verts=bm.verts,edges=bm.edges)
    if bev:
        try:
            rr=bmesh.ops.bevel(bm,geom=[e for e in bm.edges if e.is_manifold and e.calc_face_angle(0)>rad(18)],offset=bev,segments=1,profile=.5,affect='EDGES',clamp_overlap=True)
            for q in rr['faces']:q[la]=1
        except Exception:pass
    bm.transform(MX[-1]);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.verts.index_update()
    v,f,h=GEO.setdefault((CUR[0],m),([],[],[]));n=len(v);v+=[x.co.copy() for x in bm.verts];f+=[[x.index+n for x in q.verts] for q in bm.faces];h+=[q[la] for q in bm.faces];bm.free()
def hull(p,m='D',bev=.022):
    bm=bmesh.new()
    for q in p:bm.verts.new(q)
    r=bmesh.ops.convex_hull(bm,input=bm.verts);x=list({g for g in r['geom_interior']+r['geom_unused'] if isinstance(g,bmesh.types.BMVert)})
    if x:bmesh.ops.delete(bm,geom=x,context='VERTS')
    commit(bm,m,bev)
def box(c,s,m='D',rot=None,bev=.022,taper=1):
    x,y,z=[a/2 for a in s]
    with tf(T(*c)@(rot or Matrix())):hull([(i*x*(taper if k>0 else 1),j*y*(taper if k>0 else 1),k*z) for i in(-1,1) for j in(-1,1) for k in(-1,1)],m,bev)
def plate(poly,y,d,m='O',inset=.05,ybend=0,ridge=0,bev=0):
    """Plaque d'armure dessinée de face (x,z), biseautée. ybend : recul selon |x|."""
    bm=bmesh.new();la=bm.faces.layers.float.new('a');f=bm.faces.new([bm.verts.new((x,y,z)) for x,z in poly]);f.normal_update()
    if f.normal.y>0:f.normal_flip()
    r=bmesh.ops.extrude_face_region(bm,geom=[f]);top=[g for g in r['geom'] if isinstance(g,bmesh.types.BMFace)]
    for q in {q for t in top for q in t.verts}:q.co.y-=d*.55
    if inset:
        rr=bmesh.ops.inset_region(bm,faces=top,thickness=inset,use_even_offset=True)
        for q in rr['faces']:q[la]=1
        for q in {q for t in top for q in t.verts}:q.co.y-=d*.45
    if ridge:
        r2=bmesh.ops.poke(bm,faces=top)
        for q in r2['verts']:q.co.y-=ridge
    if ybend:
        for q in bm.verts:q.co.y+=ybend*abs(q.co.x)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.transform(MX[-1]);bm.normal_update()
    if MX[-1].determinant()<0:bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.verts.index_update();v,fa,h=GEO.setdefault((CUR[0],m),([],[],[]));n=len(v);v+=[x.co.copy() for x in bm.verts];fa+=[[x.index+n for x in q.verts] for q in bm.faces];h+=[q[la] for q in bm.faces];bm.free()
def cyl(a,b,r0,r1,m='G',n=12,bev=.015,roll=0):
    a,b=V(a),V(b);d=(b-a);q=d.to_track_quat('Z','Y').to_matrix();p=[]
    for c,r in((a,r0),(b,r1)):
        p+= [c+q@V((r*cos(2*pi*i/n+roll),r*sin(2*pi*i/n+roll),0)) for i in range(n)] if r>1e-3 else [c]
    hull(p,m,bev)
def ring(c,ax,r0,r1,h,m='T',n=24,roll=0):
    q=V(ax).to_track_quat('Z','Y').to_matrix();c=V(c);bm=bmesh.new();L=[[bm.verts.new(c+q@V((r*cos(2*pi*i/n+roll),r*sin(2*pi*i/n+roll),z))) for i in range(n)] for r,z in((r1,-h/2),(r1,h/2),(r0,h/2),(r0,-h/2))]
    for k in range(4):
        for i in range(n):bm.faces.new((L[k][i],L[k][(i+1)%n],L[(k+1)%4][(i+1)%n],L[(k+1)%4][i]))
    commit(bm,m,0)
def bar(a,b,w,d,m='O',up=(0,0,1),bev=.025,t=1):
    a,b=V(a),V(b);x=(b-a).normalized();u=V(up);u=(u-x*u.dot(x)).normalized();o=x.cross(u);hull([p+u*i*w*s/2+o*j*d*s/2 for p,s in((a,1),(b,t)) for i in(-1,1) for j in(-1,1)],m,bev)
def spike(base,tip,m='O',bev=.012):hull([*base,tip],m,bev)
# ================= CORPS =================
node('Racine');node('Corps',parent='Racine')
def torso():
    hull([(x,y,z) for s in(-1,1) for x,y,z in((s*.72,-.42,7.18),(s*.72,.55,7.2),(s*1.12,-.42,6.82),(s*1.12,.55,6.85),(s*1.02,-.62,6.3),(s*1.0,.55,6.2),(s*.5,-.42,5.62),(s*.48,.42,5.6),(s*.45,-.74,6.55))],'D',.04)
    plate([(-.62,6.98),(.62,6.98),(.78,6.55),(.5,6.0),(.16,5.72),(-.16,5.72),(-.5,6.0),(-.78,6.55)],-.63,.10,'K',.03,.05)
    # coeur lumineux
    for s in(0,1):
        with tf(MIR if s else Matrix()):
            plate([(.10,6.72),(.42,6.92),(.62,6.80),(.36,6.52),(.12,6.30)],-.72,.07,'T',0,.08)
            plate([(.12,6.24),(.50,6.48),(.66,6.42),(.42,6.08),(.16,5.84)],-.72,.07,'T',0,.08)
            # côtes
            for z0,z1,x1,w in((6.88,7.03,1.02,.18),(6.60,6.78,.92,.14),(6.24,6.50,1.10,.18),(5.90,6.27,1.02,.16)):
                xi=.2 if z0>6.1 else .42
                bar((xi,-.94,z0),(x1,-.62,z1),w,.13);bar((x1-.03,-.62,z1),(1.17,-.12,z1+.05),w,.13,t=.8)
            plate([(.30,7.12),(.62,7.24),(.98,7.12),(.9,6.98),(.5,7.02)],-.45,.16,'O',.03,.05)
            hull([(.25,-.52,7.12),(.62,-.32,7.42),(.72,.35,7.4),(.3,-.2,7.5),(.2,.3,7.2),(.8,.3,7.15)],'O')
            spike([(1.0,-.55,7.08),(1.02,-.6,6.62),(1.2,-.1,6.6),(1.16,-.1,7.1),(.95,-.35,6.85)],(1.72,-.95,7.14),'G')
            hull([(.95,-.1,6.75),(1.0,.4,6.8),(1.45,-.12,6.75),(1.42,.3,6.75),(1.0,-.1,6.4),(1.4,.2,6.45)],'H')
            # flanc
            hull([(.98,-.5,6.2),(1.12,.2,6.3),(.62,-.45,5.62),(.66,.3,5.62),(.8,-.6,6.1)],'D')
    plate([(-.24,7.1),(.24,7.1),(.26,6.82),(.0,6.12),(-.26,6.82)],-.86,.16,'O',.05,0,.09)
    plate([(-.24,6.12),(0,6.28),(.24,6.12),(.17,5.84),(0,5.32),(-.17,5.84)],-.84,.16,'O',.05,0,.09)
    # taille segmentée
    for i,(z,w) in enumerate(((5.58,.42),(5.38,.40),(5.18,.43))):
        for x in(-1,0,1):box((x*w*.62,-.18+.06*abs(x),z),(w*.6,.55,.18),'G',R(-x*8,'Y'),.03)
    hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.3,-.2,5.6),(.3,.4,5.6),(.34,-.2,5.0),(.34,.4,5.0))],'K')
torso()
def tete():
    with tf(T(0,-.42,7.36)):
        cyl((0,.25,-.3),(0,-.02,.05),.2,.17,'G',8)
        hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.16,-.12,.40),(.24,.18,.34),(.25,-.05,.16),(.20,-.28,.17),(.12,-.44,.06),(.10,-.40,-.02),(.2,.15,.0),(.05,-.30,.34))],'D',.018)
        hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.13,-.30,-.10),(.07,-.42,-.12),(.17,.05,-.02),(.09,-.36,-.2),(.14,.05,-.17))],'D',.014)
        hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.11,-.30,.0),(.07,-.36,-.10),(.12,-.1,-.05))],'K',0)
        spike([(-.05,-.30,.33),(.05,-.30,.33),(0,-.05,.42),(0,-.38,.22)],(0,-.34,.66))
        for s in(0,1):
            with tf(MIR if s else Matrix()):
                hull([(.045,-.385,.17),(.20,-.29,.245),(.205,-.27,.175),(.07,-.365,.125),(.06,-.34,.15),(.19,-.24,.2)],'T',0)
                bar((.03,-.42,.2),(.23,-.28,.31),.055,.09,'D')
                for i in range(3):
                    x=.03+.045*i;y=-.425+.05*i;cyl((x,y,.0),(x,y-.01,-.085+.015*(i%2)),.02,0,'W',5,0);cyl((x+.02,y+.02,-.12),(x+.02,y+.005,-.045),.017,0,'W',5,0)
                spike([(.2,-.18,.14),(.22,.0,.2),(.2,-.02,.02),(.17,-.2,.02)],(.52,.02,.30))
                spike([(.18,-.1,-.02),(.2,.06,.02),(.16,.0,-.12)],(.40,.1,-.02))
                # cornes
                with tf(T(0,.02,0)@R(-14,'X')):
                    plate([(.07,.30),(.24,.22),(.44,.50),(.64,1.16),(.34,.78),(.24,.56)],0,.12,'D',.03)
                    plate([(.07,.36),(.13,.33),(.27,.56),(.37,.77),(.645,1.20),(.31,.82),(.20,.60)],-.03,.13,'O',.012)
tete()
def aile():
    for (rx,rz),(tx,tz),ty,w,ro in(((.72,6.92),(3.25,9.15),1.9,.74,.62),((.88,6.72),(3.55,8.0),2.15,.60,.8),((.9,6.5),(3.4,7.02),2.2,.48,.95)):
        a=V((rx,ro,rz));b=V((tx,ty,tz));x=(b-a);L=x.length;x.normalize();u=V((0,0,1));u=(u-x*u.dot(x)).normalized();y=u.cross(x);M=Matrix((x,y,u)).transposed().to_4x4();M.translation=a
        with tf(M):
            plate([(0,-w*.35),(L*.28,-w*.62),(L*.66,-w*.42),(L,0),(L*.62,w*.34),(L*.3,w*.46),(0,w*.3)],.03,.07,'D',.05)
            for k in(.0,-.22):plate([(L*.12,w*k),(L*.6,w*(k*.6+.02)),(L*.6,w*(k*.6-.03)),(L*.12,w*(k-.06))],-.04,.03,'K',0)
            plate([(0,w*.18),(L*.28,w*.34),(L*.60,w*.24),(L*1.01,0),(L*.64,w*.52),(L*.30,w*.72),(.0,w*.5)],.06,.15,'O',.035)
            plate([(L*.55,-w*.50),(L*.66,-w*.44),(L*1.0,-.0),(L*.72,-w*.2)],.05,.12,'O',.015)
    hull([(.5,.45,7.0),(1.1,.5,7.05),(1.15,.75,6.4),(.5,.6,6.3),(.6,.85,6.9),(1.05,.95,6.8)],'H')
for s in(0,1):
    with tf(MIR if s else Matrix()):aile()
# ================= BASSIN + JAMBES =================
hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.5,-.35,5.1),(.5,.4,5.1),(.62,-.25,4.75),(.6,.4,4.7),(.16,-.3,4.3),(.16,.3,4.3))],'K')
plate([(-.30,5.02),(0,4.86),(.30,5.02),(.36,4.72),(0,3.98),(-.36,4.72)],-.46,.17,'O',.05,0,.10)
def jambe():
    bar((.02,-.56,4.99),(.62,-.40,5.34),.2,.15);bar((.60,-.41,5.33),(.86,-.05,5.38),.2,.15,t=.7)
    hull([(.36,-.45,4.88),(.56,-.42,4.95),(.6,-.4,4.55),(.4,-.42,4.45),(.45,-.2,4.8),(.55,-.2,4.5)],'G')
    # cuisse
    hull([(.42,-.36,4.92),(.95,-.34,5.0),(.45,.38,4.9),(1.0,.36,4.95),(1.22,-.18,4.35),(1.2,.3,4.3),(.36,-.42,4.25),(.42,.4,4.2),(.78,-.62,4.42),(.66,-.38,3.42),(1.16,-.36,3.42),(.7,.3,3.4),(1.14,.3,3.4)],'D',.03)
    hull([(.62,-.60,4.62),(.92,-.58,4.6),(.98,-.58,4.05),(.84,-.52,3.7),(.66,-.55,4.0),(.8,-.3,4.2)],'D',.02)
    # plaque de hanche
    plate([(.62,5.22),(.86,5.30),(1.30,4.86),(1.40,4.3),(1.36,3.74),(1.18,3.80),(1.14,4.36),(1.02,4.66),(.60,4.98)],-.44,.18,'O',.05,.0)
    hull([(1.22,-.36,4.9),(1.42,-.1,4.8),(1.44,.3,4.7),(1.40,-.3,4.2),(1.42,.2,3.9),(1.3,-.1,5.05),(1.26,.2,4.1),(1.2,-.2,4.2)],'O')
    # genou
    cyl((.62,-.02,3.3),(1.28,-.02,3.3),.24,.24,'G',12)
    # tibia
    with tf(T(1.0,0,0)):
        hull([(-.42,-.36,3.16),(.42,-.36,3.16),(-.44,.42,3.2),(.44,.42,3.2),(-.52,-.30,2.72),(.56,-.30,2.72),(-.5,.5,2.6),(.54,.5,2.6),(-.30,-.46,2.0),(.36,-.46,2.0),(-.3,.40,1.9),(.38,.4,1.9),(0,-.54,2.7)],'D',.03)
        hull([(-.26,-.40,2.1),(.34,-.40,2.1),(-.26,.36,2.0),(.36,.36,2.0),(-.2,-.42,1.0),(.62,-.42,.95),(-.2,.5,.95),(.62,.5,.9),(.2,-.52,1.5)],'D',.03)
        for x in(-.47,.50):hull([(x-.05,-.3,3.0),(x+.05,-.3,3.0),(x-.06,.35,3.0),(x+.06,.35,3.0),(x-.05,-.2,2.4),(x+.05,-.2,2.4),(x,.3,2.35)],'K')
        plate([(-.46,3.22),(-.30,3.26),(0,2.80),(.30,3.26),(.46,3.22),(.42,2.86),(.04,2.18),(-.04,2.18),(-.42,2.86)],-.50,.15,'O',.045,.12,0)
        spike([(-.17,-.56,2.98),(.17,-.56,2.98),(0,-.72,2.66),(0,-.36,3.14)],(.03,-1.02,3.86))
        plate([(-.40,2.46),(-.12,2.12),(-.08,1.66),(-.36,1.98)],-.44,.12,'O',.03,.1);plate([(.26,2.1),(.46,2.36),(.50,1.98),(.32,1.74)],-.42,.12,'O',.03,.1)
        for x,q in((.40,1),(-.36,-1)):bar((x,-.42,2.92),(x-.05*q,-.47,2.62),.045,.05,'T',(1,0,0),0)
        for sx,x in((-1,-.40),(1,.52)):
            with tf(T(x,-.08,1.72)@R(-sx*52,'Z')):   # disques lumineux
                cyl((0,.2,0),(0,-.12,0),.2,.2,'G',16);ring((0,-.125,0),(0,1,0),.075,.13,.03,'T',20);cyl((0,-.1,0),(0,-.135,0),.075,.075,'K',14,0)
        cyl((.34,.30,1.35),(.34,.62,1.35),.16,.16,'G',12)
        # cheville
        with tf(T(.18,0,0)):
            for s in(0,1):
                with tf(MIR if s else Matrix()):
                    plate([(.42,1.66),(.60,1.42),(.92,.56),(.70,.46),(.52,.78),(.30,1.06)],-.42,.17,'O',.04,.10)
                    spike([(.44,-.32,1.36),(.52,.05,1.4),(.5,-.05,1.0),(.40,-.36,1.0)],(.88,.18,1.76))
                    hull([(.55,-.3,.95),(.72,.1,1.0),(.92,-.35,.42),(1.0,.2,.4),(.62,-.3,.4),(.7,.4,.45)],'O')
            plate([(-.40,1.02),(-.18,1.30),(0,1.10),(.18,1.30),(.40,1.02),(.34,.70),(.16,.92),(0,.72),(-.16,.92),(-.34,.70)],-.54,.15,'O',.035)
            # pied
            hull([(-.62,-.62,.46),(.62,-.62,.46),(-.5,.62,.6),(.5,.62,.6),(-.72,-.72,0),(.72,-.72,0),(-.6,.72,0),(.6,.72,0),(-.3,-.35,.98),(.3,-.35,.98),(-.3,.4,1.0),(.3,.4,1.0)],'D',.03)
            for i,a in enumerate((-24,-8,8,24)):
                with tf(T((i-1.5)*.40,-.58,0)@R(a,'Z')):
                    hull([(-.18,0,.40),(.18,0,.40),(-.19,-.28,.36),(.19,-.28,.36),(-.19,0,0),(.19,0,0),(-.18,-.42,0),(.18,-.42,0)],'D')
                    hull([(-.18,-.02,.46),(.18,-.02,.46),(0,-.02,.62),(-.21,-.34,.28),(.21,-.34,.28),(0,-.42,.45),(-.2,-.05,.26),(.2,-.05,.26),(0,-.50,.24)],'O')
                    hull([(-.13,-.36,.27),(.13,-.36,.27),(0,-.36,.36),(-.14,-.36,.02),(.14,-.36,.02),(-.04,-.66,.18),(.04,-.66,.18),(0,-.96,-.0)],'H',.012)
            with tf(T(0,.62,0)):spike([(-.16,0,.4),(.16,0,.4),(-.16,0,.02),(.16,0,.02)],(0,.55,0),'H')
for s in(0,1):
    with tf(MIR if s else Matrix()):
        with tf(T(.12,0,0)):jambe()
# ================= BRAS GAUCHE (griffes) =================
def epaule():
    hull([(1.22,-.36,6.92),(1.25,.4,6.95),(1.72,-.28,6.86),(1.74,.32,6.86),(1.86,-.26,6.45),(1.86,.3,6.45),(1.36,-.36,6.3),(1.36,.36,6.3),(1.55,-.42,6.62)],'D',.035)
node('BrasGauche',(1.6,0,6.45),'Corps');CUR[0]='BrasGauche'
with tf(T(-1.6,0,-6.45)):
    epaule();cyl((1.62,-.36,6.22),(1.62,.36,6.22),.17,.17,'G',14);ring((1.62,-.37,6.22),(0,1,0),.07,.12,.04,'K',16)
    hull([(1.40,-.26,6.36),(1.84,-.26,6.36),(1.40,.28,6.36),(1.84,.28,6.36),(1.52,-.24,5.72),(1.92,-.24,5.72),(1.52,.26,5.72),(1.92,.26,5.72)],'D',.03)
    cyl((1.74,-.34,5.68),(1.74,.34,5.68),.18,.18,'G',14);ring((1.74,-.35,5.68),(0,1,0),.08,.13,.04,'K',16)
    hull([(1.52,-.28,5.55),(1.98,-.28,5.62),(1.52,.28,5.55),(1.98,.28,5.62),(1.66,-.36,5.05),(2.26,-.34,5.1),(1.66,.34,5.05),(2.26,.34,5.1),(2.02,-.24,4.36),(2.36,-.24,4.42),(2.02,.22,4.36),(2.36,.22,4.42)],'D',.035)
    plate([(1.92,5.56),(2.06,6.12),(2.18,5.66),(2.40,5.36),(2.44,4.98),(2.62,4.36),(2.40,4.52),(2.18,5.0),(2.08,5.32)],-.33,.18,'O',.035)
    hull([(2.1,-.2,5.6),(2.42,-.1,5.35),(2.46,.25,5.0),(2.62,-.1,4.4),(2.3,.3,5.4),(2.4,.2,4.5),(2.2,0,5.2)],'O')
    cyl((2.2,0,4.42),(2.27,-.02,4.16),.15,.15,'G',10);hull([(2.06,-.2,4.22),(2.50,-.2,4.26),(2.06,.18,4.22),(2.5,.18,4.26),(2.12,-.16,3.96),(2.56,-.16,3.98),(2.12,.14,3.96),(2.56,.14,3.98)],'H')
    with tf(T(2.3,0,4.12)@Matrix.Scale(1.45,4)@T(-2.3,0,-4.12)):
        for i in range(4):
            x=2.12+.145*i;y=-.10+.03*i;p=[(x,y,4.0),(x+.06,y-.16,3.74),(x+.04,y-.24,3.48)];cyl(p[0],p[1],.055,.05,'G',7);cyl(p[1],p[2],.05,.045,'G',7)
            for q in p[1:]:cyl((q[0]-.06,q[1],q[2]),(q[0]+.06,q[1],q[2]),.058,.058,'H',8)
            q=p[2];hull([(q[0]-.05,q[1]+.03,q[2]),(q[0]+.05,q[1]+.03,q[2]),(q[0],q[1]-.06,q[2]),(q[0]-.05,q[1]-.02,q[2]-.24),(q[0]-.19,q[1]+.10,q[2]-.58)],'H',.008)
        cyl((2.08,-.14,4.14),(1.92,-.26,3.92),.055,.05,'G',7);hull([(1.87,-.24,3.94),(1.97,-.24,3.94),(1.92,-.32,3.94),(1.93,-.28,3.45)],'H',.008)
# ================= BRAS DROIT : CANON =================
EL=(-2.62,.25,6.45)
CUR[0]='Corps'
with tf(MIR):
    epaule()
    hull([(1.6,-.2,6.75),(1.6,.3,6.75),(2.2,-.15,6.7),(2.2,.3,6.7),(1.6,-.2,6.35),(1.6,.3,6.35),(2.2,-.15,6.4),(2.2,.3,6.4)],'D');cyl((1.75,-.32,6.92),(1.75,.3,6.92),.15,.15,'G',14);ring((1.75,-.33,6.92),(0,1,0),.06,.1,.04,'K',14)
node('Canon',EL,'Corps');CUR[0]='Canon'
# repère local : -Y = avant du canon, Z = dessus
def oct(v0,v1,r0,r1,m,bev=.02,n=8):cyl((0,-v0,0),(0,-v1,0),r0,r1,m,n,bev,pi/8)
with tf(R(0,'X')):
    hull([(.62,.12,.36),(.62,-.42,.36),(-.55,.12,.30),(-.55,-.35,.30),(.74,.1,-.12),(.74,-.35,-.12),(-.62,.1,-.2),(-.62,-.3,-.2)],'O');spike([(.4,-.2,.3),(.62,-.2,.3),(.62,.1,.3),(.4,.1,.3)],(.62,-.12,.78))
    for x in(-.42,-.14,.14,.42):cyl((x,-.28,.12),(x,-.72,.12),.11,.11,'G',10);cyl((x,-.28,-.22),(x,-.72,-.22),.11,.11,'G',10)
    oct(.55,2.3,.60,.60,'D');oct(.0,.6,.34,.40,'H')
    for a in range(0,360,45):
        with tf(R(a+22.5,'Y')):box((0,-1.45,.565),(.16,1.5,.07),'K',bev=.01)
    for s in(-1,1):
        hull([(s*.56,-.7,.16),(s*.78,-.7,.12),(s*.78,-2.3,.12),(s*.56,-2.4,.16),(s*.56,-.7,-.2),(s*.78,-.75,-.16),(s*.78,-2.2,-.16),(s*.56,-2.4,-.2)],'D');box((s*.79,-1.45,0),(.05,1.0,.1),'G')
        for k in range(3):cyl((s*(.45+.12*k),.55,-.05-.12*k),(s*(.45+.12*k),-.4,-.05-.12*k),.05,.05,'G',8);cyl((s*(.45+.12*k),.66,-.05-.12*k),(s*(.45+.12*k),.5,-.05-.12*k),.075,.075,'H',8)
SEG=[(.62,1.40),(1.36,2.14),(2.10,2.88)]
def chevron(v0,wx,zt,back=False):   # chevron cyan sur le dessus
    for s in(-1,1):hull([(0,-v0-.20,zt),(0,-v0-.07,zt),(s*wx,-v0-.00,zt),(s*wx,-v0+.13,zt),(0,-v0-.20,zt-.05),(0,-v0-.07,zt-.05),(s*wx,-v0,zt-.05),(s*wx,-v0+.13,zt-.05)],'T',0)
node('TeteDragon',(0,0,0),'Canon')
for i,(a,b) in enumerate(SEG):
    CUR[0]='TeteDragon'
    hull([(s*x,-y,z) for s in(-1,1) for x,y,z in((.50,a,.94),(.50,b,.98),(.80,a,.80),(.84,b,.82),(.86,a,.12),(.90,b,.14),(.5,a,.45),(.5,b,.45))],'D',.03)
    chevron((a+b)/2+.02,.46,1.0)
    for s in(-1,1):
        hull([(s*.48,-a,1.05),(s*.48,-b,1.10),(s*.78,-a,1.02),(s*.82,-b-.04,1.06),(s*.94,-a,.74),(s*1.0,-b-.05,.70),(s*.78,-a,.70),(s*.8,-b,.66),(s*.98,-(a+b)/2,.60)],'O')
        for (v0,z0,x0),(v1,z1,x1) in(((.36,.62,.885),(.36,.38,.905)),((.36,.38,.905),(.14,.15,.885))):hull([(s*(x+o),-a-v-w,z) for v,z,x in((v0,z0,x0),(v1,z1,x1)) for o in(0,.045) for w in(-.06,.06)],'T',0)
    n='Epine%d'%(i+1);node(n,(0,-(a+b)/2,.98),'TeteDragon');CUR[0]=n
    for s in(-1,1):spike([(s*.06,-.34,0),(s*.52,-.32,.0),(s*.52,.30,.0),(s*.06,.32,0),(s*.3,-.1,.12)],(s*.34,.72,.62+.1*i))
CUR[0]='TeteDragon'
for s in(-1,1):
    for k in(0,1):box((s*(.17+.13*k),-2.76,1.0),(.05,.18,.04),'T',bev=0)
node('Museau',(0,-2.86,.55),'TeteDragon');CUR[0]='Museau'
hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.56,0,.46),(.80,0,.30),(.78,0,-.40),(.42,-.72,.30),(.50,-.78,.02),(.62,-.4,-.30),(.3,-.95,.04))],'D',.03)
for s in(-1,1):
    hull([(s*.22,.02,.56),(s*.80,.02,.50),(s*.88,.0,.24),(s*.62,-.62,.36),(s*.30,-.66,.42),(s*.70,-.55,.20),(s*.3,0,.44)],'O')
    hull([(s*.30,-.60,.40),(s*.58,-.62,.34),(s*.60,-1.02,.10),(s*.34,-1.10,.12),(s*.62,-.9,-.10),(s*.42,-1.0,-.06),(s*.4,-.6,.1)],'O')
    hull([(s*.74,-.30,.16),(s*.80,-.12,.24),(s*.83,-.12,.12),(s*.74,-.38,.08)],'T',0)
    hull([(s*.34,-.98,.02),(s*.58,-.92,.0),(s*.60,-.62,-.26),(s*.36,-.70,-.30),(s*.48,-.98,-.42),(s*.52,-.7,.0)],'D')
    spike([(s*.4,-.96,-.32),(s*.55,-.9,-.3),(s*.5,-.78,-.34)],(s*.47,-.88,-.72),'H')
node('MachoireBas',(0,0,0),'Canon');CUR[0]='MachoireBas'
for a,b in SEG:
    hull([(s*x,-y,z) for s in(-1,1) for x,y,z in((.60,a,-.66),(.60,b,-.68),(.84,a,-.50),(.88,b+.04,-.52),(.5,a,-.90),(.5,b,-.94),(.86,(a+b)/2,-.86))],'O')
    box((0,-(a+b)/2,-.93),(.7,.35,.05),'D')
    for s in(-1,1):box((s*.2,-(a+b)/2,-.95),(.25,.06,.04),'T',bev=0)
for s,n in((-1,'FlancExt'),(1,'FlancInt')):
    node(n,(s*.86,-.72,-.1),'Canon');CUR[0]=n
    hull([(s*.06,0,.84),(s*.17,0,.76),(s*.06,-2.12,.86),(s*.19,-2.12,.78),(s*.06,0,-.46),(s*.17,0,-.40),(s*.06,-2.12,-.48),(s*.19,-2.12,-.42)],'D')
    for a in(.10,.82,1.54):
        for z in(.74,-.36):hull([(s*x,-a-v,q) for x in(.17,.215) for v,q in((.30,.19),(.43,.19),(.10,z),(.23,z))],'T',0)
    for a in(0,.74,1.48):
        for z,k in((.90,1),(-.50,-1)):hull([(s*x,-a-v,z+k*q) for x,q in((.02,.02),(.24,-.04)) for v in(0,.68)]+[(s*x,-a-v,z-k*.17) for x in(.10,.25) for v in(.04,.76)],'O')
    # aileron qui se déplie
    node(n+'Aileron',(s*.12,.0,.1),n);CUR[0]=n+'Aileron'
    plate_pts=[(0,0),(.9,.32),(1.75,.10),(1.0,-.02),(.4,-.2)]
    with tf(R(-90,'Z') if s<0 else R(-90,'Z')):plate(plate_pts,.06,.13,'O',.035)
# --- fût télescopique + anneaux
for k in range(1,4):
    node('Fut%d'%k,(0,-1.7,0),'Canon');CUR[0]='Fut%d'%k;r=.56-.035*k;oct(-.1,.85,r,r,'D',.02,16)
    for a in range(0,360,30):
        with tf(R(a,'Y')):box((0,-.55,r-.005),(.07,.8,.04),'K',bev=0)
for k in range(5):
    node('Anneau%d'%(k+1),(0,-1.9-.13*k,0),'Canon');CUR[0]='Anneau%d'%(k+1);ring((0,0,0),(0,1,0),.5,.635,.085,'T',32)
node('Bouche',(0,-2.55,0),'Canon');CUR[0]='Bouche'
oct(-.25,.08,.52,.60,'H');ring((0,-.16,0),(0,1,0),.34,.72,.34,'G',8,pi/8);ring((0,-.36,0),(0,1,0),.36,.60,.12,'H',8,pi/8);ring((0,-.42,0),(0,1,0),.36,.44,.05,'G',8,pi/8)
for a in range(4):
    with tf(R(45+90*a,'Y')):box((0,-.345,.60),(.34,.05,.085),'T',bev=0)
    with tf(R(90*a,'Y')):
        hull([(-.26,.0,.66),(.26,.0,.66),(-.26,-.28,.66),(.26,-.28,.66),(-.18,.0,.92),(.18,.0,.92),(-.18,-.26,.92),(.18,-.26,.92)],'H')
        for s in(-1,1):bar((0,-.30,.72),(s*.13,-.30,.86),.045,.04,'G',(0,0,1),0)
node('Lueur',(0,-.18,0),'Bouche');CUR[0]='Lueur';oct(0,.05,.37,.37,'L',0)
# --- coque de bouche : 4 pétales + plaque avant marquée d'un X
node('Plaque',(0,-3.62,0),'Canon');CUR[0]='Plaque'
hull([(x*q,y,z*q2) for x in(-1,1) for z in(-1,1) for q,q2 in((.44,.28),(.28,.44)) for y in(0,.10)],'H')
for a in(45,-45):
    with tf(R(a,'Y')):box((0,-.012,0),(.60,.03,.055),'K',bev=0)
for a,n in enumerate(('Haut','Droite','Bas','Gauche')):
    node('PivotP'+n,(0,-2.95,0),'Canon',(0,rad(90*a),0));node('Petale'+n,(0,0,.80),'PivotP'+n);CUR[0]='Petale'+n
    hull([(-.80,0,0),(.80,0,0),(-.80,.02,-.12),(.80,.02,-.12),(-.36,-.70,-.02),(.36,-.70,-.02),(-.34,-.70,-.10),(.34,-.70,-.10),(-.78,-.22,.03),(.78,-.22,.03)],'G',.02)
    hull([(-.62,-.14,.045),(.62,-.14,.045),(-.36,-.62,.0),(.36,-.62,.0),(-.62,-.14,-.02),(.62,-.14,-.02),(-.36,-.62,-.06),(.36,-.62,-.06)],'H',.012)
    for x in(-.24,-.08,.08,.24):hull([(x-.045,-.10,-.125),(x+.045,-.10,-.125),(x*.8-.035,-.60,-.105),(x*.8+.035,-.60,-.105),(x-.045,-.10,-.15),(x+.045,-.10,-.15),(x*.8-.035,-.60,-.13),(x*.8+.035,-.60,-.13)],'T',0)
# --- 4 griffes diagonales
for a in range(4):
    node('PivotG%d'%(a+1),(0,-1.2,0),'Canon',(0,rad(45+90*a),0));node('Griffe%d'%(a+1),(0,0,.62),'PivotG%d'%(a+1));CUR[0]='Griffe%d'%(a+1)
    hull([(-.15,.15,.02),(.15,.15,.02),(-.15,.15,-.12),(.15,.15,-.12),(-.17,-1.0,.10),(.17,-1.0,.10),(-.17,-1.0,-.10),(.17,-1.0,-.10)],'D')
    hull([(-.19,-.35,.14),(.19,-.35,.14),(-.22,-.95,.20),(.22,-.95,.20),(-.22,-.95,-.06),(.22,-.95,-.06),(0,-.7,.27),(-.16,-1.5,.13),(.16,-1.5,.13),(-.03,-2.05,-.0),(.03,-2.05,-.0),(0,-1.4,.24),(-.16,-1.4,-.04),(.16,-1.4,-.04)],'O')
# --- tambour arrière
node('Tambour',(-2.62,1.15,6.75),'Corps');CUR[0]='Tambour'
cyl((0,.42,0),(0,-.42,0),.56,.56,'K',24)
for y in(-.40,.40):ring((0,y,0),(0,1,0),.40,.72,.24,'O',12)
for a in range(0,360,20):
    with tf(R(a,'Y')):box((0,0,.565),(.10,.60,.06),'T',bev=0)
cyl((0,-.40,0),(0,-.60,0),.44,.36,'G',14);cyl((0,-.55,0),(0,-.66,0),.26,.22,'H',14);cyl((0,.4,0),(0,.58,0),.46,.36,'H',14)
for a in range(0,360,60):
    with tf(R(a,'Y')):hull([(-.12,.28,.70),(.12,.28,.70),(-.12,.52,.70),(.12,.52,.70),(-.09,.32,.78),(.09,.32,.78),(-.09,.5,.78),(.09,.5,.78)],'O')
# ================= création des objets =================
OL=D.materials.new('Contour');OL.use_nodes=True;t=OL.node_tree;t.nodes.clear();ge=t.nodes.new('ShaderNodeNewGeometry');lp=t.nodes.new('ShaderNodeLightPath');s1=t.nodes.new('ShaderNodeMath');s1.operation='SUBTRACT';s1.inputs[0].default_value=1;s2=t.nodes.new('ShaderNodeMath');s2.operation='MAXIMUM';mx=t.nodes.new('ShaderNodeMixShader');em=t.nodes.new('ShaderNodeEmission');em.inputs[0].default_value=lin((14,12,22));tr=t.nodes.new('ShaderNodeBsdfTransparent');ou=t.nodes.new('ShaderNodeOutputMaterial')
for a,b in((lp.outputs['Is Camera Ray'],s1.inputs[1]),(s1.outputs[0],s2.inputs[0]),(ge.outputs['Backfacing'],s2.inputs[1]),(s2.outputs[0],mx.inputs[0]),(em.outputs[0],mx.inputs[1]),(tr.outputs[0],mx.inputs[2]),(mx.outputs[0],ou.inputs[0])):t.links.new(a,b)
def redresser():
    """Retourne les pièces dont les faces regardent vers l'intérieur (volume négatif)."""
    for v,f,h in GEO.values():
        par=list(range(len(v)))
        def fd(a):
            while par[a]!=a:par[a]=par[par[a]];a=par[a]
            return a
        for p in f:
            for q in p[1:]:par[fd(q)]=fd(p[0])
        vol={}
        for p in f:
            k=fd(p[0]);vol[k]=vol.get(k,0)+sum(v[p[0]].cross(v[p[i]]).dot(v[p[i+1]]) for i in range(1,len(p)-1))
        for i,p in enumerate(f):
            if vol[fd(p[0])]<0:f[i]=p[::-1]
redresser()
def build(outline=True):
    G={}
    for (n,m),(v,f,h) in GEO.items():
        q=G.setdefault((n,m in 'TL'),([],[],[],[],[]));k=len(q[0])
        if m not in q[4]:q[4].append(m)
        q[0].extend(v);q[1].extend([[i+k for i in p] for p in f]);q[2].extend(h);q[3].extend([q[4].index(m)]*len(f))
    for (n,glow),(v,f,h,mi,ms) in G.items():
        me=D.meshes.new(n+('_Lumiere' if glow else ''));me.from_pydata(v,[],f);me.update();o=D.objects.new(me.name+('' if glow else '_Peint'),me);sc.collection.objects.link(o);o.parent=NODES[n]
        for m in ms:me.materials.append(MAT[m])
        me.polygons.foreach_set('material_index',mi);me.attributes.new('arete','FLOAT','FACE').data.foreach_set('value',h)
        if outline and not glow:
            c=len(ms);me.materials.append(OL)
            for _ in range(c-1):me.materials.append(OL)
            q=o.modifiers.new('Contour','SOLIDIFY');q.thickness=.030;q.offset=1;q.use_flip_normals=True;q.material_offset=c;q.use_rim=False
def cuire(out,taille=2048):
    """Peint tout le robot dans une seule image, utilisable dans Roblox."""
    im=D.images.new('robot_texture',taille,taille);im.filepath_raw=out+'/robot_texture.png';im.file_format='PNG';ob=[o for o in D.objects if o.name.endswith('_Peint')]
    for o in ob:o.data.uv_layers.new(name='UV')
    bpy.ops.object.select_all(action='DESELECT')
    for o in ob:o.select_set(True)
    bpy.context.view_layer.objects.active=ob[0];bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.uv.smart_project(angle_limit=rad(50),island_margin=.0015);bpy.ops.object.mode_set(mode='OBJECT')
    for m in MAT.values():
        n=m.node_tree.nodes.new('ShaderNodeTexImage');n.image=im;m.node_tree.nodes.active=n
    sc.render.engine='CYCLES';sc.cycles.samples=4;sc.cycles.use_denoising=False;bpy.ops.object.bake(type='EMIT',margin=4);im.save()
    P=D.materials.new('Robot_peint');P.use_nodes=True;t=P.node_tree;b=t.nodes['Principled BSDF'];b.inputs['Roughness'].default_value=1;b.inputs['Specular IOR Level'].default_value=0;x=t.nodes.new('ShaderNodeTexImage');x.image=im;t.links.new(x.outputs[0],b.inputs['Base Color'])
    B=D.materials.new('Contour_noir');B.use_nodes=True;B.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=lin((14,12,22));B.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=1;B.use_backface_culling=True
    C=D.materials.new('Cyan_lumineux');C.use_nodes=True;q=C.node_tree.nodes['Principled BSDF'];q.inputs['Base Color'].default_value=q.inputs['Emission Color'].default_value=lin((98,246,236));q.inputs['Emission Strength'].default_value=1
    for o in [o for o in D.objects if o.type=='MESH']:
        me=o.data;k=o.name.endswith('_Peint');me.materials.clear();me.materials.append(P if k else C);me.polygons.foreach_set('material_index',[0]*len(me.polygons))
        if k:   # contour noir : coque retournée
            bm=bmesh.new();bm.from_mesh(me);bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5);bm.normal_update()
            co=[(w,w.co+w.normal*.03) for w in bm.verts]
            for w,z in co:w.co=z
            bmesh.ops.reverse_faces(bm,faces=bm.faces);m2=D.meshes.new(o.name.replace('_Peint','_Contour'));bm.to_mesh(m2);bm.free();m2.materials.clear();m2.materials.append(B);c=D.objects.new(m2.name,m2);sc.collection.objects.link(c);c.parent=o.parent
# ================= ANIMATION (30 i/s, 250 images comme la vidéo) =================
FPS=30
def key(n,f,loc=None,rot=None,sca=None):
    o=NODES[n]
    if loc is not None:o.location=loc;o.keyframe_insert('location',frame=f)
    if rot is not None:o.rotation_euler=[rad(a) for a in rot];o.keyframe_insert('rotation_euler',frame=f)
    if sca is not None:o.scale=(sca,)*3 if not hasattr(sca,'__len__') else sca;o.keyframe_insert('scale',frame=f)
def anim():
    key('Canon',1,rot=(86,0,-3));key('Canon',22,rot=(90,0,-3));key('Canon',44,rot=(-4,0,0));key('Canon',49,rot=(0,0,0));key('Canon',198,rot=(0,0,0));key('Canon',206,rot=(-14,0,-9));key('Canon',214,rot=(-12,0,-8));key('Canon',224,rot=(0,0,0))
    # tambour : suit l'épaule, se détache, tourne et revient s'emboîter dans l'axe
    B=(-2.62,1.15,6.75);key('Tambour',1,B,(0,0,0));key('Tambour',122,B,(0,0,0));key('Tambour',138,(-2.62,2.15,6.6),(0,120,0));key('Tambour',156,(-2.62,2.0,6.45),(0,360,0));key('Tambour',178,(-2.62,.98,6.45),(0,540,0));key('Tambour',250,(-2.62,.98,6.45),(0,900,0))
    key('Plaque',1,(0,-3.62,0),sca=1);key('Plaque',58,(0,-3.62,0),sca=1);key('Plaque',66,(0,-2.7,0),sca=.6);key('Plaque',67,(0,-2.4,0),sca=.001)
    for i,n in enumerate(('Haut','Droite','Bas','Gauche')):
        p='Petale'+n;key(p,1,(0,0,.80),(33,0,0),1);key(p,58+i*2,(0,0,.80),(33,0,0),1);key(p,70+i*2,(0,0,.76),(-84,0,0),1);key('PivotP'+n,66,(0,-2.95,0));key('PivotP'+n,100,(0,-2.95,0));key('PivotP'+n,126,(0,-4.95,0));key('PivotP'+n,146,(0,-5.65,0));key(p,128,(0,0,.76),(-84,0,0),1);key(p,150,(0,0,.86),(-140,0,0),.8)
    # bouche + fût télescopique
    y=[(1,2.2),(60,2.2),(72,2.75),(100,2.80),(126,4.8),(146,5.5),(250,5.5)]
    for f,q in y:
        key('Bouche',f,(0,-q,0),sca=1+.38*min(1,max(0,(q-2.8)/1.8)))
        for k in range(1,4):key('Fut%d'%k,f,(0,-(1.45+(q-2.2)*k/3.3),0))
        for k in range(5):key('Anneau%d'%(k+1),f,(0,-(1.55+.1*k+max(0,q-2.75)*(.35+.16*k)*.98+(.95*min(1,max(0,q-2.2)/.55))),0))
    # tête de dragon
    key('TeteDragon',1,(0,0,0),(0,0,0),(1,1,1));key('TeteDragon',72,(0,0,0),(0,0,0),(1,1,1));key('TeteDragon',86,(0,-.55,.72),(-5,0,0),(1,1,1.6));key('TeteDragon',100,(0,-.35,.62),(7,0,0),(1,1,1.7))
    key('Museau',1,(0,-2.25,.55),(0,0,0),.001);key('Museau',72,(0,-2.25,.55),sca=.001);key('Museau',73,(0,-2.25,.55),sca=.6);key('Museau',86,(0,-2.86,.55),(16,0,0),1);key('Museau',98,(0,-2.86,.55),(0,0,0),1)
    for i in(1,2,3):n='Epine%d'%i;key(n,1,sca=.001);key(n,82+i*3,sca=.001);key(n,90+i*3,sca=(1.2,1.2,.85));key(n,94+i*3,sca=(1.15,1.15,.66))
    key('MachoireBas',1,(0,0,0));key('MachoireBas',76,(0,0,0));key('MachoireBas',92,(0,-.1,-.10));key('MachoireBas',118,(0,-.1,-.10));key('MachoireBas',140,(0,-1.0,-.10))
    for s,n in((-1,'FlancExt'),(1,'FlancInt')):
        A=(s*.86,-.72,-.1);key(n,1,A,(0,0,0));key(n,72,A,(0,0,0));key(n,86,(s*1.05,-.4,.35),(0,s*-25,0));key(n,98,(s*.36,-.45,1.35),(0,s*-86,0),(.8,1,.8));key(n,100,sca=(.8,1,.8))
        a=n+'Aileron';key(a,1,sca=.001);key(a,84,sca=.001);key(a,98,sca=.8);key(n,84,sca=(1,1,1))
    for a in range(4):
        g='Griffe%d'%(a+1);p='PivotG%d'%(a+1);key(g,1,(0,0,.30),(0,0,0),.001);key(g,108,(0,0,.45),(0,0,0),.001);key(g,110,(0,0,.62),(0,0,0),.7);key(p,108,(0,-1.4,0));key(p,128,(0,-3.8,0));key(p,146,(0,-4.6,0));key(g,126,(0,0,.74),(-4,0,0),1);key(g,140,(0,0,.88),(-30,0,0),1.3);key(g,186,(0,0,.88),(-26,0,0),1.3);key(g,200,(0,0,.92),(-46,0,0),1.3);key(g,206,(0,0,.92),(10,0,0),1.3);key(g,214,(0,0,.92),(10,0,0),1.3);key(g,224,(0,0,.95),(-58,0,0),1.3)
    # respiration + lueur
    for f in range(1,251,40):key('Corps',f,(0,0,.0 if (f//40)%2 else -.035))
    L=next(n for n in MAT['L'].node_tree.nodes if n.type=='EMISSION').inputs
    for f,e in((1,.6),(150,.8),(190,2.2),(205,1.6),(225,3),(235,2.5),(250,3.4)):L[1].default_value=e;L[1].keyframe_insert('default_value',frame=f)
def camera(track=True):
    c=D.cameras.new('Camera');c.lens=50;c.sensor_fit='VERTICAL';c.sensor_height=36;c.clip_end=600;o=D.objects.new('Camera',c);sc.collection.objects.link(o);sc.camera=o
    # image, azimut (0 = face, 90 = côté canon), distance, hauteur, cible
    K=[(1,20,14.5,4.7,(-1.15,0,5.1)),(20,27,17,5.0,(-.95,0,5.0)),(45,34,18.5,5.8,(-.7,-.4,5.0)),(66,45,18.5,7.2,(-.7,-.6,5.0)),(88,58,19.5,8.3,(-.7,-.8,5.4)),(105,64,22,8.8,(-.8,-1.2,5.5)),(125,74,24.5,8.2,(-.9,-1.8,5.6)),(150,80,26,8.2,(-.9,-1.9,5.6)),(172,78,25.5,7.5,(-.9,-1.8,5.8)),(188,45,24,6.0,(-.9,-.9,5.9)),(202,3,23.5,4.2,(-.8,0,5.9)),(222,3,25,4,(-.95,0,5.9)),(250,1,24.5,3.9,(-.95,0,5.8))]
    for f,az,d,h,tg in K:
        a=rad(az);tg=V(tg);o.location=(tg.x-sin(a)*d,tg.y-cos(a)*d,h);o.rotation_mode='QUATERNION';q=(tg-o.location).to_track_quat('-Z','Y')
        if f>1 and q.dot(o.rotation_quaternion)<0:q.negate()
        o.rotation_quaternion=q;o.keyframe_insert('location',frame=f);o.keyframe_insert('rotation_quaternion',frame=f)
def decor():
    m=D.materials.new('Sol');m.use_nodes=True;t=m.node_tree;b=t.nodes['Principled BSDF'];b.inputs['Roughness'].default_value=1;b.inputs['Specular IOR Level'].default_value=0;c=t.nodes.new('ShaderNodeTexCoord');ck=t.nodes.new('ShaderNodeTexChecker');ck.inputs['Scale'].default_value=1/3.2;ck.inputs['Color1'].default_value=lin((128,122,136));ck.inputs['Color2'].default_value=lin((98,95,106));t.links.new(c.outputs['Object'],ck.inputs[0])
    br=t.nodes.new('ShaderNodeTexBrick');br.offset=0;br.squash=1;br.inputs['Scale'].default_value=1/.8;br.inputs['Brick Width'].default_value=1;br.inputs['Row Height'].default_value=1;br.inputs['Mortar Size'].default_value=.022;br.inputs['Color1'].default_value=br.inputs['Color2'].default_value=(1,1,1,1);br.inputs['Mortar'].default_value=(.80,.80,.84,1);t.links.new(c.outputs['Object'],br.inputs[0]);mm=t.nodes.new('ShaderNodeMix');mm.data_type='RGBA';mm.blend_type='MULTIPLY';mm.inputs[0].default_value=1;t.links.new(ck.outputs[0],mm.inputs[6]);t.links.new(br.outputs[0],mm.inputs[7]);t.links.new(mm.outputs[2],b.inputs['Base Color'])
    me=D.meshes.new('Sol');me.from_pydata([(-300,-300,0),(300,-300,0),(300,300,0),(-300,300,0)],[],[(0,1,2,3)]);me.materials.append(m);sc.collection.objects.link(D.objects.new('Sol',me))
    w=D.worlds.new('Ciel');sc.world=w;w.use_nodes=True;t=w.node_tree;bg=t.nodes['Background'];c=t.nodes.new('ShaderNodeTexCoord');s=t.nodes.new('ShaderNodeSeparateXYZ');r=t.nodes.new('ShaderNodeValToRGB');t.links.new(c.outputs['Generated'],s.inputs[0]);t.links.new(s.outputs['Z'],r.inputs[0]);e=r.color_ramp.elements;e[0].color=lin((186,232,250));e[0].position=.0;e[1].color=lin((88,180,232));e[1].position=.35
    mp=t.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(1.3,1.3,6);n=t.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=2.6;n.inputs['Detail'].default_value=8;n.inputs['Distortion'].default_value=.5;t.links.new(c.outputs['Generated'],mp.inputs[0]);t.links.new(mp.outputs[0],n.inputs[0]);r2=t.nodes.new('ShaderNodeValToRGB');r2.color_ramp.elements[0].position=.54;r2.color_ramp.elements[1].position=.60;t.links.new(n.outputs[0],r2.inputs[0]);m=t.nodes.new('ShaderNodeMix');m.data_type='RGBA';t.links.new(r2.outputs[0],m.inputs[0]);t.links.new(r.outputs[0],m.inputs[6]);m.inputs[7].default_value=lin((236,232,242));t.links.new(m.outputs[2],bg.inputs[0]);bg.inputs[1].default_value=1.0
    l=D.lights.new('Soleil','SUN');l.energy=3.4;l.angle=.01;l.color=(1,.97,.92);o=D.objects.new('Soleil',l);sc.collection.objects.link(o);o.rotation_euler=V((-.50,-.62,.75)).to_track_quat('Z','Y').to_euler()
    sc.render.engine='CYCLES';c=sc.cycles;c.use_denoising=True;c.max_bounces=2;c.transparent_max_bounces=16;sc.view_settings.view_transform='Standard';sc.render.fps=FPS;sc.frame_start=1;sc.frame_end=250
# ================= VERSION ROBLOX
def roblox(out):
    """Chaque pièce dans son repère local + données d'animation : le script Luau assemble."""
    import json
    from mathutils import Matrix
    C=Matrix(((1,0,0),(0,0,1),(0,-1,0)));noms=list(NODES);cl={n:[] for n in noms};ref={}
    fr=list(range(1,250,3))+[250];ob=[o for o in D.objects if o.type=='MESH'];pi=[];bas=9
    for f in fr:
        sc.frame_set(f)
        for n in noms:
            l,q,s=NODES[n].matrix_world.decompose();q=(C@q.to_matrix()@C.transposed()).to_quaternion();l=C@l
            if cl[n] and q.dot(V4(cl[n][-1][4:8]))<0:q=-q
            cl[n].append([f,*l,q.x,q.y,q.z,q.w,s.x,s.z,s.y])
        if f in(1,91,130,250):
            ref[f]={o.name:[list(C@(o.matrix_world@v.co)) for v in list(o.data.vertices)[::37]] for o in ob}
        if f==1:bas=min((o.matrix_world@v.co).z for o in ob for v in o.data.vertices)
    def reduire(k):   # retire les clés que l'interpolation redonne
        r=[k[0]];i=0
        while i<len(k)-1:
            j=i+1
            while j+1<len(k) and all(max(abs(k[i][c]+(k[j+1][c]-k[i][c])*(k[m][0]-k[i][0])/(k[j+1][0]-k[i][0])-k[m][c]) for c in range(1,11))<.004 for m in range(i+1,j+1)):j+=1
            r.append(k[j]);i=j
        return r[:1] if len(r)==2 and max(abs(a-b) for a,b in zip(r[0][1:],r[1][1:]))<.001 else r
    nb=lambda x:('%.3f'%x).rstrip('0').rstrip('.').replace('-0.','-.') if abs(x)>=.0005 else '0'
    L=['D.fin = 250','D.bas = '+nb(bas),'D.noeuds = {']+[n+'={'+','.join('{'+','.join(map(nb,a)) +'}' for a in reduire(cl[n]))+'},' for n in noms]+['}','D.pieces = {'];loc={}
    for o in ob:
        P=[C@v.co for v in o.data.vertices];a=[min(p[i] for p in P) for i in range(3)];b=[max(p[i] for p in P) for i in range(3)]
        n,g=o.parent.name,'Lumiere' if o.name.endswith('_Lumiere') else o.name.rsplit('_',1)[1]
        L.append('%s={n="%s",g="%s",c=V(%s),t=V(%s)},'%(o.name,n,g,','.join(nb((x+y)/2) for x,y in zip(a,b)),','.join(nb(y-x) for x,y in zip(a,b))))
        loc[o.name]=[list(p) for p in P[::37]]
    L.append('}');t=open(out+'/RobotRoblox.modele.luau').read();open(out+'/RobotRoblox.commande.luau','w').write(t.replace('--@@DONNEES@@','\n'.join(L)))
    for o in ob:o.parent=None;o.matrix_world=Matrix();o.animation_data_clear();o.data.name=o.name
    bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT')
    for o in ob:o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=out+'/robot_roblox.fbx',use_selection=True,object_types={'MESH'},bake_anim=False,add_leaf_bones=False,path_mode='COPY',embed_textures=True,axis_forward='-Z',axis_up='Y',bake_space_transform=True)
    if len(sys.argv)>3:json.dump(dict(loc=loc,ref=ref),open(sys.argv[3],'w'))
def V4(k):
    from mathutils import Quaternion
    return Quaternion((k[3],k[0],k[1],k[2]))
if __name__=='__main__':
    mode,out=sys.argv[1:3];build(mode not in('export','roblox'))
    if mode in('export','roblox'):bpy.context.view_layer.update();cuire(out)
    anim()
    if mode=='roblox':roblox(out)
    elif mode=='export':
        sc.render.fps=FPS;sc.frame_start=1;sc.frame_end=250
        for f,nm in((1,'repos'),(250,'canon')):
            sc.frame_set(f);bpy.ops.export_scene.fbx(filepath=out+'/robot_'+nm+'.fbx',object_types={'EMPTY','MESH'},bake_anim=False,use_mesh_modifiers=True,add_leaf_bones=False,path_mode='COPY',embed_textures=True)
        bpy.ops.export_scene.gltf(filepath=out+'/robot_anime.glb',export_format='GLB',export_animations=True,export_animation_mode='SCENE',export_frame_range=True,export_force_sampling=True,export_anim_scene_split_object=False)
        n=sum(len(p.vertices)-2 for o in D.objects if o.type=='MESH' for p in o.data.polygons);print('objets',sum(o.type=='MESH' for o in D.objects),'triangles',n,'max',max(sum(len(p.vertices)-2 for p in o.data.polygons) for o in D.objects if o.type=='MESH'))
    else:
        camera();decor()
        W,H,smp=int(sys.argv[3]),int(sys.argv[4]),int(sys.argv[5]);sc.render.resolution_x=W;sc.render.resolution_y=H;sc.cycles.samples=smp
        if mode=='blend':bpy.ops.wm.save_as_mainfile(filepath=out,compress=True)
        else:
            sc.render.use_persistent_data=True
            for f in eval(sys.argv[6]):
                sc.frame_set(f);sc.render.filepath=out%f;bpy.ops.render.render(write_still=True)
