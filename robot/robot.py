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
MAT=dict(O=mat('Orange',((255,80,36),(222,56,26),(136,34,24)),(255,108,62),(.55,.61,.70,.77)),D=mat('Bleu_nuit',((62,68,98),(33,36,54),(20,22,33)),(84,91,122),(.58,.64,.86,.91)),K=mat('Noir',((32,34,50),(22,24,36),(14,15,23)),(50,54,74)),G=mat('Gris',((132,127,132),(96,91,98),(58,54,62)),(168,162,166)),H=mat('Gris_fonce',((92,87,94),(66,62,70),(42,39,47)),(134,128,134)),T=lum('Cyan',(98,246,236)),W=lum('Blanc',(240,244,244)),L=lum('Lumiere',(120,250,245)))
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
    hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.70,-.42,7.30),(.70,.55,7.32),(1.16,-.44,7.0),(1.16,.55,7.0),(1.34,-.40,6.62),(1.30,.60,6.6),(1.16,-.46,6.10),(1.10,.5,6.1),(.96,-.40,5.76),(.90,.45,5.76),(.40,-.42,5.72),(.40,.42,5.72),(.48,-.76,6.72))],'D',.045)
    plate([(-.66,7.16),(.66,7.16),(.92,6.72),(.62,6.2),(.2,5.9),(-.2,5.9),(-.62,6.2),(-.92,6.72)],-.64,.10,'K',.03,.05)
    for s in(0,1):
        with tf(MIR if s else Matrix()):
            plate([(.10,6.94),(.42,7.14),(.76,7.02),(.46,6.70),(.12,6.50)],-.74,.07,'T',0,.08)
            plate([(.16,6.40),(.50,6.66),(.80,6.60),(.56,6.22),(.22,6.02)],-.74,.07,'T',0,.08)
            for xi,z0,z1,x1,w in((.18,7.14,7.30,1.06,.19),(.26,6.84,6.96,.94,.15),(.14,6.46,6.72,1.12,.19),(.42,6.04,6.42,1.02,.17)):
                bar((xi,-.96,z0),(x1,-.64,z1),w,.15);bar((x1-.03,-.64,z1),(1.26,-.12,z1+.05),w,.15,t=.8)
            plate([(.30,7.36),(.62,7.50),(1.02,7.40),(.96,7.22),(.5,7.26)],-.46,.18,'O',.03,.05)
            hull([(.25,-.52,7.32),(.62,-.32,7.62),(.72,.35,7.6),(.3,-.2,7.7),(.2,.3,7.4),(.8,.3,7.35)],'O')
            spike([(1.06,-.56,7.26),(1.10,-.6,6.80),(1.30,-.1,6.8),(1.24,-.1,7.3),(1.0,-.35,7.05)],(1.84,-.95,7.46),'G')
            hull([(1.0,-.1,6.95),(1.05,.4,7.0),(1.5,-.12,6.95),(1.47,.3,6.95),(1.05,-.1,6.6),(1.45,.2,6.65)],'H')
    plate([(-.27,7.34),(0,7.20),(.27,7.34),(.29,7.06),(.0,6.44),(-.29,7.06)],-.88,.17,'O',.05,0,.10)
    plate([(-.27,6.52),(0,6.66),(.27,6.52),(.18,6.22),(0,5.64),(-.18,6.22)],-.86,.17,'O',.05,0,.10)
    for i,(z,w) in enumerate(((5.70,.42),(5.50,.40),(5.30,.43))):
        for x in(-1,0,1):box((x*w*.62,-.20+.06*abs(x),z),(w*.6,.55,.18),'G',R(-x*8,'Y'),.03)
    hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.3,-.2,5.8),(.3,.4,5.8),(.34,-.2,5.1),(.34,.4,5.1))],'K')
torso()
def tete():
    with tf(T(0,-.44,7.50)@Matrix.Scale(1.06,4)):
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
                    plate([(.08,.34),(.28,.24),(.62,.40),(.66,.70),(.98,1.20),(.52,.84),(.36,.60)],0,.13,'D',.03)
                    plate([(.08,.40),(.17,.36),(.38,.60),(.54,.82),(.985,1.24),(.48,.92),(.31,.70)],-.03,.14,'O',.015)
tete()
def aile():
    for (rx,rz),(tx,tz),ty,w,ro in(((.74,7.05),(3.35,9.35),1.9,.86,.62),((.90,6.90),(3.75,8.35),2.15,.66,.8),((.95,6.70),(3.70,7.45),2.2,.52,.95)):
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
plate([(-.32,5.24),(0,5.04),(.32,5.24),(.38,4.92),(0,4.16),(-.38,4.92)],-.50,.17,'O',.05,0,.10)
def jambe():
    bar((.02,-.60,5.18),(.62,-.44,5.50),.2,.15);bar((.60,-.45,5.49),(.90,-.05,5.54),.2,.15,t=.7)
    hull([(.38,-.45,5.0),(.60,-.42,5.12),(.66,-.4,4.70),(.42,-.42,4.62),(.45,-.2,4.9),(.55,-.2,4.6)],'G')
    # cuisse
    hull([(.36,-.38,5.0),(1.0,-.36,5.35),(.4,.42,5.0),(1.05,.42,5.25),(1.60,-.24,4.55),(1.56,.4,4.5),(.30,-.46,4.60),(.34,.46,4.5),(.96,-.76,4.62),(.80,-.42,3.72),(1.58,-.38,3.74),(.84,.36,3.7),(1.54,.36,3.72),(1.18,-.66,3.95)],'D',.04)
    hull([(.50,-.66,4.76),(.96,-.82,4.74),(1.14,-.74,4.20),(1.02,-.66,3.86),(.70,-.62,4.18),(.8,-.3,4.4)],'D',.025)
    plate([(.66,5.28),(.86,5.62),(1.22,5.40),(1.70,4.78),(1.60,4.02),(1.40,4.12),(1.36,4.66),(1.10,5.04)],-.54,.24,'O',.055)
    hull([(1.44,-.48,5.0),(1.66,-.1,5.0),(1.70,.40,4.8),(1.70,-.40,4.5),(1.68,.3,4.1),(1.40,-.1,5.35),(1.60,.2,4.0),(1.46,-.2,4.3),(1.62,-.34,4.0)],'O')
    cyl((.86,-.02,3.60),(1.60,-.02,3.60),.24,.24,'G',12)
    # tibia : genouillère large, puis mollet qui s'affine
    hull([(.74,-.36,3.62),(1.70,-.36,3.70),(.72,.55,3.66),(1.72,.58,3.74),(.56,-.32,3.18),(1.80,-.34,3.20),(.58,.62,3.1),(1.82,.66,3.1),(.82,-.50,2.50),(1.72,-.48,2.50),(.84,.55,2.4),(1.72,.58,2.4),(1.28,-.64,3.10),(.96,-.48,2.05),(1.68,-.46,2.05)],'D',.04)
    hull([(1.72,-.18,3.62),(1.92,-.12,3.56),(1.74,.62,3.66),(1.96,.62,3.60),(2.08,-.10,3.2),(2.10,.60,3.1),(1.90,-.10,2.74),(1.90,.62,2.66),(1.70,-.18,2.70),(1.7,.6,2.66)],'D',.035)
    hull([(.96,-.48,2.55),(1.70,-.46,2.55),(.98,.48,2.4),(1.70,.5,2.4),(1.04,-.54,1.10),(1.92,-.54,1.10),(1.04,.60,1.05),(1.92,.60,1.0),(1.42,-.66,1.7)],'D',.035)
    # rotule : V fin, pointe sombre derrière
    plate([(.92,3.60),(1.36,3.06),(1.72,3.74),(1.74,3.16),(1.42,2.36),(1.02,3.14)],-.60,.20,'O',.05,0,0)
    spike([(1.12,-.36,3.40),(1.62,-.36,3.40),(1.38,-.58,3.10),(1.38,-.10,3.5)],(1.42,-.86,4.22))
    bar((.76,-.42,3.24),(.92,-.52,2.94),.055,.07,'T',(1,0,0),0)
    plate([(.86,2.80),(1.14,2.64),(1.36,1.92),(1.20,1.98),(.84,2.42)],-.50,.18,'O',.04,.0)
    # disques lumineux
    for c,a in(((.98,-.34,2.02),-42),((1.86,-.10,2.42),52)):
        with tf(T(*c)@R(a,'Z')):
            cyl((0,.40,0),(0,-.16,0),.24,.24,'G',18,.02);ring((0,-.165,0),(0,1,0),.085,.16,.035,'T',24);cyl((0,-.1,0),(0,-.17,0),.085,.085,'K',14,0);ring((0,-.16,0),(0,1,0),.16,.20,.03,'K',24)
    cyl((1.04,.05,1.0),(.86,-.10,1.0),.17,.15,'G',14)
    # flammes de cheville
    plate([(1.70,2.10),(1.84,1.60),(2.08,1.22),(2.46,.84),(2.42,1.22),(2.22,1.54)],-.46,.20,'O',.045)
    hull([(1.82,-.42,1.72),(2.04,-.3,1.76),(2.20,-.42,1.40),(2.36,-.38,1.1),(2.40,.10,.9),(2.0,.2,1.5),(2.1,.3,1.0),(2.0,-.4,1.3)],'O',.03)
    plate([(1.60,1.50),(1.98,1.20),(2.04,.90),(1.62,1.16),(1.22,.86),(1.36,1.28)],-.68,.18,'O',.045)
    hull([(.84,-.42,1.66),(1.12,-.50,1.66),(1.20,-.54,1.12),(.88,-.46,1.22),(.84,-.1,1.6),(.90,-.1,1.2),(1.1,-.2,1.4)],'O',.03)
    spike([(.88,-.30,1.62),(.88,.02,1.62),(.86,-.05,1.28),(.86,-.34,1.28)],(.46,-.12,1.84))
    hull([(.94,-.10,.74),(1.12,-.10,.74),(.96,.24,.7),(1.12,.24,.7),(.72,-.24,.10),(1.04,-.24,.10),(.74,.26,.08),(1.06,.26,.08)],'O',.03)
    hull([(2.24,.10,.60),(2.36,.10,.60),(2.2,.7,.5),(2.4,.7,.5),(2.30,.05,.04),(2.50,.05,.04),(2.26,.86,.04),(2.52,.86,.04)],'O')
    # pied : 3 gros orteils
    hull([(1.10,-.46,.60),(2.26,-.46,.60),(1.16,.70,.66),(2.24,.70,.66),(1.06,-.52,0),(2.34,-.52,0),(1.12,.80,0),(2.30,.80,0),(1.18,-.50,1.20),(1.92,-.50,1.20),(1.18,.5,1.2),(1.92,.5,1.2)],'D',.035)
    for x,a in((1.32,-14),(1.78,2),(2.22,20)):
        with tf(T(x,-.46,0)@R(a,'Z')):
            hull([(-.21,.1,.58),(.21,.1,.58),(-.22,-.40,.50),(.22,-.40,.50),(-.23,.1,0),(.23,.1,0),(-.21,-.54,0),(.21,-.54,0)],'D',.03)
            for q in(-1,1):hull([(0,-.14,.86),(0,-.50,.78),(0,-.58,.62),(q*.22,-.12,.60),(q*.25,-.42,.48),(q*.25,-.44,.32),(q*.20,-.52,.36),(0,-.2,.6)],'O',.025)
            cl=[(.17,-.52,.40,.20),(.15,-.80,.40,.17),(.10,-1.02,.26,.11),(0,-1.14,.0,0)]
            for (w0,y0,z0,h0),(w1,y1,z1,h1) in zip(cl,cl[1:]):hull([p for w,y,z,h in((w0,y0,z0,h0),(w1,y1,z1,h1)) for p in((w,y,z),(-w,y,z),(0,y-.05*(h>0),z+h*.55),(w*.6,y+.10*(h>0),z-h),(-w*.6,y+.10*(h>0),z-h))],'H',.012)
for s in(0,1):
    with tf(MIR if s else Matrix()):
        jambe()
# ================= BRAS GAUCHE (griffes) =================
def epaule():
    hull([(1.32,-.38,7.10),(1.32,.4,7.10),(1.86,-.34,7.08),(1.86,.36,7.08),(2.06,-.30,6.86),(2.06,.34,6.86),(2.06,-.30,6.52),(2.04,.3,6.52),(1.40,-.38,6.46),(1.40,.36,6.46),(1.66,-.48,6.78)],'D',.04)
node('BrasGauche',(1.7,0,6.65),'Corps');CUR[0]='BrasGauche'
with tf(T(-1.7,0,-6.65)):
    epaule();cyl((1.62,-.40,6.44),(1.62,.36,6.44),.17,.17,'G',16);ring((1.62,-.41,6.44),(0,1,0),.07,.12,.04,'K',18)
    hull([(1.44,-.30,6.60),(2.0,-.30,6.60),(1.44,.30,6.60),(2.0,.30,6.60),(1.42,-.28,6.10),(1.52,-.28,5.90),(2.06,-.28,5.92),(1.52,.28,5.90),(2.06,.28,5.92)],'D',.035)
    hull([(1.84,-.34,6.46),(2.04,-.30,6.50),(2.10,-.26,6.16),(1.96,-.36,6.22),(2.0,-.1,6.4)],'O')
    cyl((1.92,-.36,5.98),(1.92,.34,5.98),.18,.18,'G',16);ring((1.92,-.37,5.98),(0,1,0),.08,.13,.04,'K',18)
    hull([(1.62,-.30,5.92),(2.24,-.30,5.92),(1.62,.30,5.92),(2.24,.30,5.92),(1.72,-.42,5.52),(2.52,-.38,5.52),(1.74,.36,5.5),(2.5,.36,5.5),(2.18,-.28,4.98),(2.76,-.28,5.0),(2.18,.26,4.98),(2.76,.26,5.0)],'D',.04)
    hull([(1.80,-.44,5.74),(2.10,-.46,5.72),(2.44,-.40,5.16),(2.26,-.38,5.08),(1.92,-.46,5.40),(2.0,-.2,5.4)],'D',.02)
    plate([(1.86,6.14),(2.12,6.08),(2.20,6.46),(2.48,5.98),(2.60,5.58),(2.96,4.98),(2.68,5.12),(2.24,5.76)],-.36,.20,'O',.04)
    hull([(2.30,-.30,5.95),(2.52,-.2,5.90),(2.66,.1,5.55),(2.96,-.1,5.02),(2.5,.3,5.7),(2.8,.24,5.1),(2.4,0,5.5)],'O')
    hull([(2.24,-.24,5.06),(2.70,-.24,5.06),(2.24,.22,5.06),(2.70,.22,5.06),(2.42,-.22,4.62),(2.98,-.22,4.60),(2.42,.2,4.62),(2.98,.2,4.60)],'D',.03)
    plate([(2.46,5.14),(2.94,4.98),(3.12,4.46),(2.94,4.62),(2.62,4.86)],-.26,.16,'O',.035)
    # trois longues griffes + pouce
    for i,P in enumerate((((2.48,4.64),(2.43,4.26),(2.26,4.04),(1.84,3.90)),((2.74,4.60),(2.74,4.14),(2.52,3.86),(2.00,3.66)),((2.96,4.56),(2.99,4.06),(2.78,3.72),(2.20,3.42)),((2.32,4.96),(2.20,4.54),(2.26,4.34),(2.46,4.18)))):
        y=(-.16,-.04,.10,-.30)[i];p=[V((P[0][0],y,P[0][1])),V((P[1][0],y-.16,P[1][1])),V((P[2][0],y-.24,P[2][1])),V((P[3][0],y-.22,P[3][1]))]
        cyl(p[0],p[1],.055,.045,'G',8);cyl(p[0]+V((0,-.02,.03)),p[0]+V((0,-.02,-.05)),.082,.082,'G',8)
        for (a0,w0),(a1,w1) in(((p[1],.085),(p[2],.075)),((p[2],.075),(p[3],.004))):
            d=(p[3]-p[1]).normalized();n=V((0,-1,0)).cross(d).normalized();hull([a+n*(u*w)+V((0,v*w,0)) for a,w in((a0,w0),(a1,w1)) for u,v in((1,0),(-1,0),(.2,-.9),(.2,.9))],'H',.006)
# ================= BRAS DROIT : CANON =================
EL=(-2.62,.25,6.62)
CUR[0]='Corps'
with tf(MIR):
    epaule()
    hull([(1.7,-.2,6.95),(1.7,.3,6.95),(2.3,-.15,6.9),(2.3,.3,6.9),(1.7,-.2,6.5),(1.7,.3,6.5),(2.3,-.15,6.5),(2.3,.3,6.5)],'D');cyl((1.75,-.36,7.16),(1.75,.3,7.16),.16,.16,'G',16);ring((1.75,-.37,7.16),(0,1,0),.06,.1,.04,'K',16)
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
        hull([(s*.50,-.7,.16),(s*.70,-.7,.12),(s*.70,-2.3,.12),(s*.50,-2.4,.16),(s*.50,-.7,-.2),(s*.70,-.75,-.16),(s*.70,-2.2,-.16),(s*.50,-2.4,-.2)],'D');box((s*.70,-1.45,0),(.05,1.05,.17),'G');box((s*.72,-1.45,0),(.05,.85,.07),'K',bev=0)
W=.78   # demi-largeur du caisson
SEG=[(.80,1.56),(1.54,2.30),(2.28,3.56)]
def chevron(vc,zt,wx=.50):   # V cyan : la pointe regarde la bouche du canon
    for s in(-1,1):hull([(s*x,-vc-v,z) for x,v in((0,.17),(0,.31),(wx,-.03),(wx,.11)) for z in(zt,zt-.05)],'T',0)
def arete(vc,L,s,k=1):   # plaque orange d'angle + lèvre sombre
    a,b=-L/2-.03,L/2-.10
    hull([(s*x,-vc-v,k*z) for v,g in((a,0),(b-.12,.05),(b,.02)) for x,z in((.46,.80+g),(.66+g,.90+g),(.86+g,.70+g),(.84+g,.42),(.60,.55))],'O',.03)
    hull([(s*x,-vc-v,k*z) for v,g in((b-.10,0),(b+.16,.02)) for x,z in((.50,.76),(.66+g,.84),(.80+g,.66),(.79,.46),(.60,.55))],'D',.02)
def barrettes(v0,zt):
    for x in(-.34,-.20,.14,.28):box((x+.03,-v0,zt),(.065,.26,.05),'T',bev=0)
node('TeteDragon',(0,0,0),'Canon')
for i,(a,b) in enumerate(SEG):
    n='Dos%d'%(i+1);node(n,(0,-(a+b)/2,0),'TeteDragon');CUR[0]=n;h=(b-a)/2;vc=-h+.36
    hull([(s*x,-v,z) for s in(-1,1) for v in(-h,h) for x,z in((.60,.66),(.56,.80),(.60,.5))],'K',.02);chevron(vc-.06,.825)
    for s in(-1,1):
        hull([(s*x,-v,z) for v in(-h,h) for x,z in((.64,.60),(.79,.60),(.79,-.50),(.64,-.62))],'K',.02)
        for (v0,z0),(v1,z1) in(((-.10,.56),(-.02,.0)),((-.02,.0),(-.22,-.46))):hull([(s*x,-vc-v-w,z) for x in(.76,.815) for v,z in((v0,z0),(v1,z1)) for w in(-.07,.07)],'T',0)
        if i<2:arete(0,2*h,s)
        else:arete(-h+.38,.76,s);arete(h-.26,.56,s)
    if i==2:barrettes(.36,.82)
    e='Epine%d'%(i+1);node(e,(0,0,.84),n);CUR[0]=e
    for s in(-1,1):
        hull([(s*.46,-.30,.02),(s*.80,-.28,-.10),(s*.46,.34,.02),(s*.80,.34,-.10),(s*.60,-.22,.14),(s*.62,.86,.92)],'O',.012)
        hull([(s*.40,-.18,.0),(s*.50,.42,.0),(s*.42,.42,-.02),(s*.56,.84,.80)],'D',.008)
# museau du dragon : plaques orange en escalier qui descendent vers l'avant
node('Museau',(0,-.60,.0),'Dos3');CUR[0]='Museau'
hull([(s*x,y,z) for s in(-1,1) for x,y,z in((.62,.1,.72),(.74,.1,.40),(.74,.1,-.40),(.60,-.60,.40),(.66,-.55,-.20),(.44,-1.06,.10),(.46,-1.0,-.22))],'D',.03)
for s in(-1,1):
    hull([(s*x,y,z) for x,y,z in((.24,.10,.84),(.74,.10,.80),(.86,.08,.52),(.30,-.40,.66),(.74,-.42,.60),(.82,-.36,.36),(.5,.0,.5))],'O',.03)
    hull([(s*x,y,z) for x,y,z in((.26,-.34,.60),(.64,-.36,.56),(.76,-.34,.32),(.28,-.86,.36),(.58,-.88,.30),(.68,-.80,.10),(.4,-.4,.2))],'O',.03)
    hull([(s*x,y,z) for x,y,z in((.16,-.80,.36),(.50,-.84,.30),(.58,-.80,.08),(.20,-1.26,.14),(.42,-1.24,.10),(.44,-1.14,-.06))],'O',.025)
    hull([(s*x,y,z) for x,y,z in((.70,-.44,.22),(.745,-.10,.30),(.76,-.12,.19),(.69,-.50,.13))],'T',0)
    hull([(s*x,y,z) for x,y,z in((.22,-1.10,.0),(.44,-1.08,-.02),(.60,-.60,-.24),(.60,-.10,-.40),(.40,-.10,-.52),(.24,-1.02,-.20),(.46,-.98,-.22))],'K',.02)
    for v,z in((-1.04,-.16),(-.80,-.20)):spike([(s*.30,v,z),(s*.46,v+.02,z),(s*.38,v+.14,z)],(s*.40,v+.02,z-.42),'H')
    hull([(s*.42,.16,-.30),(s*.62,.16,-.30),(s*.42,-.30,-.32),(s*.62,-.30,-.32),(s*.46,.0,-.92),(s*.58,.0,-.92),(s*.46,-.20,-.88),(s*.58,-.20,-.88)],'H')
# coque du bas
node('MachoireBas',(0,0,0),'Canon');CUR[0]='MachoireBas'
for a,b in((.80,1.56),(1.54,2.30),(2.28,2.95),(2.93,3.56)):
    for s in(-1,1):arete((a+b)/2,b-a,s,-1)
    hull([(s*x,-v,-z) for s in(-1,1) for v in(a,b) for x,z in((.60,.60),(.56,.80))],'K',.02)
for v in(1.16,1.90,2.64):
    for s in(-1,1):hull([(s*x,-v-q,-z) for x,q in((0,.11),(0,.25),(.5,-.09),(.5,.05)) for z in(.775,.825)],'T',0)
node('MachoireAvant',(0,0,0),'Canon');CUR[0]='MachoireAvant'
for a in(1.2,1.8,2.4):
    hull([(s*x,-v,-z) for s in(-1,1) for v,g in((a,0),(a+.56,.05)) for x,z in((.20,.60),(.46,.60),(.52+g,.72),(.30,.76+g))],'O',.03)
hull([(s*x,-v,-z) for s in(-1,1) for v in(.9,3.1) for x,z in((.36,.56),(.36,.66))],'K',.02)
# supports entre le tube et le dos
node('Supports',(0,0,0),'Canon');CUR[0]='Supports'
for v in(.7,1.9,2.9,3.9):
    for s in(-1,1):bar((s*.36,-v-.10,.42),(s*.46,-v+.12,1.38),.18,.12,'H',(0,1,0))
    for s in(-1,1):bar((s*.30,-v-.1,-.42),(s*.34,-v+.05,-.92),.16,.12,'H',(0,1,0))
# ailerons orange qui se déplient à l'arrière
for s,n in((-1,'FlancExt'),(1,'FlancInt')):
    node(n,(s*.70,-.95,.30),'Canon');CUR[0]=n
    for L,h,o in((2.15,1.05,.0),(1.55,.42,.10)):
        hull([(s*(x+o),y,z) for x,y,z in((.0,-.55,.02),(.10,-.50,.0),(.0,.30,-.22),(.10,.30,-.20),(.02,.55,.42*h+.06),(.12,.50,.40*h+.04),(.10,L,h),(.16,L*.55,h*.42))],'O',.02)
        hull([(s*(x+o),y,z) for x,y,z in((.07,-.2,-.10),(.13,-.1,-.10),(.07,.3,-.24),(.13,.3,-.22),(.10,L*.7,h*.58),(.15,L*.45,h*.22))],'D',.012)
# tiges arrière
node('Tiges',(0,0,0),'Canon');CUR[0]='Tiges'
for s in(-1,1):
    for z in(.24,-.02,-.28):cyl((s*.50,.9,z),(s*.50,-.4,z),.055,.055,'G',8);cyl((s*.50,1.04,z),(s*.50,.62,z),.085,.085,'H',8)
    hull([(s*x,y,z) for x in(.36,.62) for y,z in((.20,-.40),(1.05,-.46),(.20,-.62),(.95,-.70))],'O')
# --- fût télescopique + anneaux
for k in range(1,4):
    node('Fut%d'%k,(0,-1.7,0),'Canon');CUR[0]='Fut%d'%k;r=.56-.025*k;oct(-.1,1.42,r,r,'D',.02,16)
    for a in range(0,360,30):
        with tf(R(a,'Y')):box((0,-.70,r-.005),(.07,1.2,.04),'K',bev=0)
for k in range(5):
    node('Anneau%d'%(k+1),(0,-1.9-.13*k,0),'Canon');CUR[0]='Anneau%d'%(k+1);ring((0,0,0),(0,1,0),.5,.645,.13,'T',32)
node('Bouche',(0,-2.55,0),'Canon');CUR[0]='Bouche'
oct(-.25,.08,.52,.60,'H');ring((0,-.16,0),(0,1,0),.34,.74,.34,'G',8,pi/8);ring((0,-.36,0),(0,1,0),.36,.62,.12,'H',8,pi/8);ring((0,-.42,0),(0,1,0),.36,.45,.05,'G',8,pi/8)
for a in range(4):
    with tf(R(45+90*a,'Y')):box((0,-.345,.60),(.36,.05,.095),'T',bev=0)
    with tf(R(90*a,'Y')):
        hull([(-.28,.0,.64),(.28,.0,.64),(-.28,-.30,.64),(.28,-.30,.64),(-.18,.0,.90),(.18,.0,.90),(-.18,-.28,.90),(.18,-.28,.90)],'H')
        for s in(-1,1):bar((0,-.32,.70),(s*.14,-.31,.85),.05,.04,'G',(0,0,1),0)
node('Lueur',(0,-.18,0),'Bouche');CUR[0]='Lueur';oct(0,.05,.37,.37,'L',0)
# --- embout gris fermé : 4 pétales + plaque marquée d'un X
node('Plaque',(0,-4.30,0),'Canon');CUR[0]='Plaque'
hull([(x*q,-y,z*q2) for x in(-1,1) for z in(-1,1) for q,q2 in((.53,.34),(.34,.53)) for y in(-.25,.06)],'G',.03)
hull([(x*q,-y,z*q2) for x in(-1,1) for z in(-1,1) for q,q2 in((.30,.20),(.20,.30)) for y in(0,.075)],'K',0)
for a in(45,-45):
    with tf(R(a,'Y')):box((0,-.085,0),(.56,.03,.05),'G',bev=0)
for a,n in enumerate(('Haut','Droite','Bas','Gauche')):
    node('PivotP'+n,(0,-3.50,0),'Canon',(0,rad(90*a),0));node('Petale'+n,(0,0,.78),'PivotP'+n);CUR[0]='Petale'+n
    hull([(q*x,-v,z) for q in(-1,1) for x,v,z in((.66,0,0),(.80,0,-.14),(.66,.30,.02),(.80,.30,-.12),(.46,.86,.0),(.56,.86,-.10),(.44,.86,-.12),(.60,0,-.14))],'G',.025)
    hull([(q*x,-v,z) for q in(-1,1) for x,v,z in((.56,.34,.045),(.40,.80,.03),(.56,.34,-.02),(.40,.80,-.02))],'H',.012)
    hull([(q*x,-v,z) for q in(-1,1) for x,v,z in((.50,.10,-.12),(.38,.78,-.11),(.50,.10,-.155),(.38,.78,-.135))],'K',0)
    for x in(-.30,-.10,.10,.30):hull([(x*g+w,-v,z) for v,g,z0 in((.14,1,-.15),(.74,.82,-.13)) for w in(-.055,.055) for z in(z0,z0-.035)],'T',0)
# --- 4 griffes diagonales courbes, à deux pointes
for a in range(4):
    node('PivotG%d'%(a+1),(0,-1.2,0),'Canon',(0,rad(45+90*a),0));node('Griffe%d'%(a+1),(0,0,.62),'PivotG%d'%(a+1));CUR[0]='Griffe%d'%(a+1)
    hull([(q*x,-v,z) for q in(-1,1) for x,v,z in((.15,-.15,.02),(.15,-.15,-.14),(.20,.9,.10),(.20,.9,-.14),(.16,1.35,.02))],'D',.025)
    hull([(q*x,-v,z) for q in(-1,1) for x,v,z in((.20,.20,.14),(.27,.75,.30),(.27,.80,.02),(.10,.60,.38),(.27,1.35,.40),(.25,1.35,.06),(.09,1.30,.50))],'O',.03)
    hull([(q*x,-v,z) for q in(-1,1) for x,v,z in((.27,1.32,.40),(.25,1.32,.06),(.09,1.28,.50),(.24,1.60,.54),(.22,1.64,.18),(.12,1.80,.56),(.10,1.80,.36))],'O',.025)
    hull([(x,-v,z) for x,v,z in((.22,.62,-.02),(.34,.66,.10),(.22,1.0,-.10),(.36,1.05,.06),(.40,1.62,.12))],'O',.012)
# --- tambour arrière
node('Tambour',(-2.75,.90,7.05),'Corps');CUR[0]='Tambour'
cyl((0,.42,0),(0,-.42,0),.56,.56,'K',24)
for y in(-.40,.40):ring((0,y,0),(0,1,0),.40,.72,.24,'O',12)
for a in range(0,360,20):
    with tf(R(a,'Y')):box((0,0,.565),(.105,.60,.05),'T',bev=0)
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
            q=o.modifiers.new('Contour','SOLIDIFY');q.thickness=.036;q.offset=1;q.use_flip_normals=True;q.material_offset=c;q.use_rim=False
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
            co=[(w,w.co+w.normal*.036) for w in bm.verts]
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
    key('Canon',1,rot=(86,0,-3));key('Canon',22,rot=(90,0,-3));key('Canon',44,rot=(-4,0,0));key('Canon',49,rot=(0,0,0));key('Canon',193,rot=(0,0,0));key('Canon',202,rot=(-13,0,-8));key('Canon',208,rot=(-13,0,-8));key('Canon',220,rot=(0,0,0))
    B=(-2.75,.90,7.05)   # tambour : recule quand le tube s'allonge, puis tourne
    for f,p,ro in((1,B,(0,0,45)),(92,B,(0,0,45)),(120,(-2.70,1.75,6.85),(0,60,32)),(142,(-2.62,2.45,6.6),(0,300,14)),(180,(-2.62,2.45,6.6),(0,540,14)),(206,(-2.62,2.3,6.7),(0,700,20)),(250,(-2.62,2.3,6.7),(0,900,20))):key('Tambour',f,p,ro)
    # embout : la plaque rentre, les pétales s'ouvrent
    key('Plaque',1,(0,-4.30,0),sca=1);key('Plaque',58,(0,-4.30,0),sca=1);key('Plaque',66,(0,-3.3,0),sca=.8);key('Plaque',67,(0,-3.0,0),sca=.001)
    for i,n in enumerate(('Haut','Droite','Bas','Gauche')):
        p='Petale'+n;q='PivotP'+n;t=(0,3,2,1)[i]
        key(p,1,(0,0,.78),(17,0,0),1);key(p,56+t*2,(0,0,.78),(17,0,0),1);key(p,68+t,(0,0,.74),(-86,0,0),1)
        key(q,66,(0,-3.50,0));key(q,104,(0,-3.60,0));key(q,120,(0,-6.2,0));key(q,132,(0,-6.80,0));key(p,140,(0,0,.74),(-86,0,0),1);key(p,176,(0,0,.74),(-86,0,0),1);key(p,190,(0,0,.70),(-165,0,0),.8)
    # bouche + fût télescopique + anneaux
    for f,q in((1,2.7),(58,2.7),(70,3.45),(104,3.55),(120,6.2),(132,6.85),(250,6.85)):
        g=(q-2.7)/4.15;key('Bouche',f,(0,-q,0),sca=.8 if f<59 else 1)
        for k in range(1,4):key('Fut%d'%k,f,(0,-(1.0+4.15*g*k/3),0))
        for k in range(5):key('Anneau%d'%(k+1),f,(0,-(1.75+.15*k+g*(.35+.78*k)),0))
    for k in range(5):
        n='Anneau%d'%(k+1);key(n,1,sca=.9);key(n,72,sca=.9);key(n,82,sca=1)
    # les trois segments montent l'un après l'autre et forment le dos du dragon
    for i,(a,b) in enumerate(SEG):
        n='Dos%d'%(i+1);c=(a+b)/2;t=70+(2-i)*7;v=(.85,2.0,3.35)[i];z0=(0,0,0)
        key(n,1,(0,-c,0),z0);key(n,t,(0,-c,0),z0);key(n,t+7,(0,-(c+v)/2-.15,1.25),(-10,0,0));key(n,t+14,(0,-v,1.80),(0,0,0));key(n,108,(0,-v,1.76),(3,0,0))
        if i<2:key(n,130,(0,-v-.25*i,1.76),(3,0,0))
        e='Epine%d'%(i+1);key(e,1,sca=.001);key(e,t+10,sca=.001);key(e,t+16,sca=1.15);key(e,t+20,sca=1)
    key('Museau',1,(0,.35,.0),(0,0,0),.001);key('Museau',72,(0,.35,.0),sca=.001);key('Museau',73,(0,.30,.0),sca=.5);key('Museau',84,(0,-.60,.0),(14,0,0),1);key('Museau',96,(0,-.60,.0),(0,0,0),1)
    key('MachoireBas',1,(0,0,0));key('MachoireBas',74,(0,0,0));key('MachoireBas',90,(0,.1,-.12));key('MachoireBas',112,(0,.1,-.12));key('MachoireBas',134,(0,-.5,-.14))
    key('MachoireAvant',1,(0,0,.1));key('MachoireAvant',98,(0,0,.1));key('MachoireAvant',112,(0,-1.2,-.12));key('MachoireAvant',132,(0,-2.3,-.16))
    key('Supports',1,sca=.001);key('Supports',86,sca=.001);key('Supports',94,sca=1)
    key('Tiges',1,(0,-1.4,0),sca=.001);key('Tiges',78,(0,-1.4,0),sca=.001);key('Tiges',80,(0,-1.4,0),sca=1);key('Tiges',96,(0,.15,0))
    for s,n in((-1,'FlancExt'),(1,'FlancInt')):
        key(n,1,(s*.55,-1.2,.1),(0,0,0),.001);key(n,80,(s*.55,-1.2,.1),(0,0,0),.001);key(n,82,sca=.5);key(n,96,(s*.70,-.55,.30),(0,0,s*-14),1)
    for a in range(4):
        g='Griffe%d'%(a+1);p='PivotG%d'%(a+1)
        key(g,1,(0,0,.20),(0,0,0),.001);key(g,94,(0,0,.20),(0,0,0),.001);key(g,96,(0,0,.44),(0,0,0),.6);key(g,102,(0,0,.62),(0,0,0),.8)
        key(p,94,(0,-1.3,0));key(p,108,(0,-1.8,0));key(p,124,(0,-4.7,0));key(p,134,(0,-5.55,0))
        key(g,122,(0,0,.66),(-4,0,0),1);key(g,132,(0,0,.70),(-30,0,0),1);key(g,184,(0,0,.70),(-20,0,0),1);key(g,193,(0,0,.70),(-26,0,0),1);key(g,202,(0,0,.74),(-6,0,0),1);key(g,208,(0,0,.74),(-6,0,0),1);key(g,219,(0,0,.76),(-36,0,0),1)
    # respiration + lueur
    for f in range(1,251,40):key('Corps',f,(0,0,.0 if (f//40)%2 else -.035))
    L=next(n for n in MAT['L'].node_tree.nodes if n.type=='EMISSION').inputs
    for f,e in((1,.6),(150,.8),(190,2.2),(205,1.6),(225,3),(235,2.5),(250,3.4)):L[1].default_value=e;L[1].keyframe_insert('default_value',frame=f)
def camera(track=True):
    c=D.cameras.new('Camera');c.lens=50;c.sensor_fit='VERTICAL';c.sensor_height=36;c.clip_end=600;o=D.objects.new('Camera',c);sc.collection.objects.link(o);sc.camera=o
    # image, azimut (0 = face, 90 = côté canon), distance, hauteur, cible
    K=[(1,20,14.8,-.030,(-1.15,0,5.2)),(20,27,17.4,-.036,(-.95,0,5.1)),(38,35,18.6,-.003,(-.7,-.3,5.0)),(56,42,18.8,.10,(-.7,-.5,5.0)),(72,48,18.9,.179,(-.7,-.6,5.1)),(84,54,19.8,.195,(-.7,-.8,5.4)),(96,59,22,.151,(-.8,-1.1,5.5)),(112,66,25,.089,(-.9,-1.5,5.6)),(130,78,29,.115,(-.9,-1.8,5.6)),(150,89,31,.13,(-.9,-1.75,5.6)),(166,85,30,.112,(-.9,-1.8,5.6)),(176,75,29,.038,(-.8,-1.8,5.7)),(181,64,29,.010,(-.7,-1.5,5.8)),(185,51,29,-.014,(-.6,-1.2,5.8)),(189,30,27.5,-.040,(-.6,-.7,5.9)),(193,8,26.5,-.068,(-.7,-.3,6.0)),(198,1,25.8,-.088,(-.85,0,6.0)),(206,0,25,-.098,(-.95,0,6.0)),(226,0,25,-.107,(-.95,0,6.0)),(250,0,24.8,-.110,(-.95,0,5.95))]
    for f,az,d,h,tg in K:
        a=rad(az);tg=V(tg);o.location=(tg.x-sin(a)*d,tg.y-cos(a)*d,tg.z+h*d);o.rotation_mode='QUATERNION';q=(tg-o.location).to_track_quat('-Z','Y')
        if f>1 and q.dot(o.rotation_quaternion)<0:q.negate()
        o.rotation_quaternion=q;o.keyframe_insert('location',frame=f);o.keyframe_insert('rotation_quaternion',frame=f)
def decor():
    m=D.materials.new('Sol');m.use_nodes=True;t=m.node_tree;b=t.nodes['Principled BSDF'];b.inputs['Roughness'].default_value=1;b.inputs['Specular IOR Level'].default_value=0;c=t.nodes.new('ShaderNodeTexCoord');ck=t.nodes.new('ShaderNodeTexChecker');ck.inputs['Scale'].default_value=1/4.4;ck.inputs['Color1'].default_value=lin((118,113,130));ck.inputs['Color2'].default_value=lin((84,81,95));t.links.new(c.outputs['Object'],ck.inputs[0])
    br=t.nodes.new('ShaderNodeTexBrick');br.offset=0;br.squash=1;br.inputs['Scale'].default_value=1/1.1;br.inputs['Brick Width'].default_value=1;br.inputs['Row Height'].default_value=1;br.inputs['Mortar Size'].default_value=.022;br.inputs['Color1'].default_value=br.inputs['Color2'].default_value=(1,1,1,1);br.inputs['Mortar'].default_value=(.80,.80,.84,1);t.links.new(c.outputs['Object'],br.inputs[0]);mm=t.nodes.new('ShaderNodeMix');mm.data_type='RGBA';mm.blend_type='MULTIPLY';t.links.new(ck.outputs['Fac'],mm.inputs[0]);t.links.new(ck.outputs[0],mm.inputs[6]);t.links.new(br.outputs[0],mm.inputs[7]);t.links.new(mm.outputs[2],b.inputs['Base Color'])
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
    L.append('}')
    for nm in('RobotRoblox','RobotInfinity'):
        t=open(out+'/'+nm+'.modele.luau').read();open(out+'/'+nm+'.commande.luau','w').write(t.replace('--@@DONNEES@@','\n'.join(L)))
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
