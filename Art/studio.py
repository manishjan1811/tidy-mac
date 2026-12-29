"""Original, separately modelled Tidy interface studies. Blender 5 with Cycles."""
import bpy, math, os, sys
from mathutils import Vector
from math import sin,cos,pi,radians
args=sys.argv[sys.argv.index('--')+1:]
root=os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='CYCLES'
# Metal is used only by the offline renderer, never required by the app.
if os.environ.get("TIDY_RENDER_METAL")=="1":
    prefs=bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type="METAL"
    devices=prefs.get_devices_for_type("METAL")
    for d in devices:d.use=(d.type=="METAL")
    if any(d.use for d in devices):sc.cycles.device="GPU"
sc.cycles.samples=int(os.environ.get("SAMPLES","10"))
sc.cycles.use_denoising=True
sc.cycles.max_bounces=5
sc.cycles.transmission_bounces=3
sc.cycles.transparent_max_bounces=3
sc.render.film_transparent=True
sc.render.resolution_x=sc.render.resolution_y=int(os.environ.get("SIDE","760"))
sc.render.resolution_percentage=100
sc.render.image_settings.file_format='PNG';sc.render.image_settings.color_mode='RGBA'
sc.view_settings.view_transform='AgX'
sc.view_settings.look='AgX - Medium High Contrast'
sc.view_settings.exposure=-0.48
sc.world=bpy.data.worlds.new('Light tent');sc.world.use_nodes=True
sc.world.node_tree.nodes.get('Background').inputs[0].default_value=(.48,.41,.77,1)
sc.world.node_tree.nodes.get('Background').inputs[1].default_value=.52
def rgb(s):
    return tuple((int(s[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
def mat(name,colors,rough=.24,metal=.06,coat=.45,trans=0,lit=0,axis='Z'):
    m=bpy.data.materials.new(name);m.use_nodes=True
    tree=m.node_tree;n=tree.nodes;l=tree.links
    bs=n.get("Principled BSDF")
    for k,v in [('Roughness',rough),('Metallic',metal),('Coat Weight',coat),('Coat Roughness',.13),('Transmission Weight',trans),('IOR',1.47)]:
        bs.inputs[k].default_value=v
    if isinstance(colors,str):bs.inputs['Base Color'].default_value=rgb(colors)
    else:
        gen=n.new('ShaderNodeTexCoord')
        xyz=n.new('ShaderNodeSeparateXYZ');l.new(gen.outputs['Generated'],xyz.inputs[0])
        ramp=n.new('ShaderNodeValToRGB');rs=ramp.color_ramp
        rs.elements[0].color=rgb(colors[0]);rs.elements[1].color=rgb(colors[-1])
        for i,c in enumerate(colors[1:-1]):rs.elements.new((i+1)/(len(colors)-1)).color=rgb(c)
        l.new(xyz.outputs[axis],ramp.inputs[0]);l.new(ramp.outputs[0],bs.inputs['Base Color'])
    if lit:
        bs.inputs['Emission Color'].default_value=rgb(colors if isinstance(colors,str) else colors[-1]);bs.inputs['Emission Strength'].default_value=lit
    return m
def group(n,loc=(0,0,0),rot=(0,0,0),p=None):
    o=bpy.data.objects.new(n,None);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=[radians(a) for a in rot];o.parent=p;return o
def finish(o,name,loc,ma,p=None,bevel=0):
    o.name=name;o.location=loc;o.parent=p;o.data.materials.append(ma)
    for f in o.data.polygons:f.use_smooth=True
    if bevel:
        b=o.modifiers.new('Soft polished edge','BEVEL');b.width=bevel;b.segments=6;b.limit_method='ANGLE';b.angle_limit=.44;b.harden_normals=True
        w=o.modifiers.new('Weighted surfaces','WEIGHTED_NORMAL');w.keep_sharp=True
    return o
def extrude(name,pts,depth,loc,ma,p=None,b=.04):
    if sum(a[0]*d[1]-d[0]*a[1] for a,d in zip(pts,pts[1:]+pts[:1]))<0:pts=list(reversed(pts))
    n=len(pts)
    vs=[(x,y,z) for y in (-depth/2,depth/2) for x,z in pts]
    fs=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    fs+=[(i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n)]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    o=bpy.data.objects.new(name,mesh);sc.collection.objects.link(o)
    return finish(o,name,loc,ma,p,b)
def slab(name,w,h,depth,r,loc,ma,p=None,b=.04):
    pts=[]
    for x,y,a in [(1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)]:
        for i in range(17):
            t=radians(a+90*i/16)
            pts.append((x*(w/2-r)+r*cos(t),y*(h/2-r)+r*sin(t)))
    return extrude(name,pts,depth,loc,ma,p,b)
def bead(loc,r,ma,p=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=24,radius=r)
    return finish(bpy.context.object,'Bead',loc,ma,p)
def stroke(name,pts,r,ma,p=None,ends=True):
    d=bpy.data.curves.new(name,'CURVE');d.dimensions='3D';d.resolution_u=24;d.bevel_depth=r;d.bevel_resolution=6
    poly=d.splines.new('POLY');poly.points.add(len(pts)-1)
    for v,c in zip(poly.points,pts):v.co=(*c,1)
    o=bpy.data.objects.new(name,d);sc.collection.objects.link(o);d.materials.append(ma);o.parent=p
    if ends:
        for v in [pts[0],pts[-1]]:bead(v,r,ma,p)
    return o
def ring(loc,r,t,ma,p):
    bpy.ops.mesh.primitive_torus_add(major_radius=r,minor_radius=t,major_segments=112,minor_segments=24)
    o=finish(bpy.context.object,'Lens rim',loc,ma,p);o.rotation_euler.x=pi/2;return o
def sparkle(loc,r,ma,p=None):
    pts=[]
    for i in range(128):
        t=i*2*pi/128
        pts.append((cos(t)**3*r+.075*r*cos(t),sin(t)**3*r*1.12+.075*r*sin(t)))
    return extrude('Four point star',pts,r*.36,loc,ma,p,r*.075)
def light(loc,power,tint,w,h,target=(0,0,0)):
    d=bpy.data.lights.new('Strip','AREA');d.shape='RECTANGLE';d.energy=power;d.size=w;d.size_y=h;d.color=tint
    o=bpy.data.objects.new('Strip',d);sc.collection.objects.link(o);o.location=loc
    o.rotation_euler=(Vector(target)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
def camera(location,target,scale):
    d=bpy.data.cameras.new('Studio lens');d.type='ORTHO';d.ortho_scale=scale
    o=bpy.data.objects.new('Studio lens',d);sc.collection.objects.link(o);o.location=location
    o.rotation_euler=(Vector(target)-Vector(location)).to_track_quat('-Z','Y').to_euler();sc.camera=o
def render(name):
    sc.render.filepath=os.path.join(root,'media',name+'.png')
    bpy.ops.render.render(write_still=True)
def reset():
    for o in list(sc.objects):bpy.data.objects.remove(o,do_unlink=True)
def studio():
    # Offset softbox, narrow edge kicker and dark lower return.
    light((-3.8,-4.6,6.5),920,(1,.90,.96),5.4,3.1)
    light((5,-1.8,2.2),505,(.52,.76,1),1.25,5.5)
    light((-.5,3,4.7),1260,(.94,.62,1),4.7,.7)
    light((-4,.6,-1),360,(.58,.45,1),.72,4)
    light((-.4,-5,-2.3),52,(.79,.78,1),4,1.2)
    light((1.6,.1,7.2),345,(1,.93,.98),5.7,1.5)
white=mat('Pearl','F9F7FF',.23,.14,.5,lit=.13)
ice=mat('Ice aluminium',['7872CC','ECEAFF','B5B6F6','FDFBFF'],.24,.63,.42)
indigo=mat('Ultraviolet',['210465','4621E0','BB76FF'],.17,.28,.6)
blue=mat('Anodized sky',['1323A4','1769FF','51E2FF'],.21,.28,.54)
pink=mat('Candy',['89095D','F91B92','FF8CDA'],.20,.16,.65)
peach=mat('Citrus',['E04208','FF921B','FFDD60'],.22,.16,.45)
turq=mat('Jade',['008F8E','0AECBA','93FFEB'],.18,.15,.62)
glow=mat('Porcelain light','FFF7FF',.20,.05,.5,lit=1.8)
glass=mat('Cool quartz','97D8FF',.09,.05,.9,.88)
def folder(x,y,z,k,parent):
    a=group('Document wallet',(x,y,z),(-10,-7,15),parent);a.scale=(k,k,k)
    slab('Folder back',1.56,1.02,.14,.125,(0,0,.03),peach,a,.05)
    slab('Tab',.82,.36,.13,.095,(-.37,0,.46),peach,a,.05)
    for j in range(3):
        o=slab('Notes',1.28,.96,.068,.09,(0,-.13-.075*j,.14-.035*j),[indigo,white,white][j],a,.024);o.rotation_euler.y=radians(11-6*j)
    slab('Front',1.56,.84,.15,.145,(0,-.39,-.09),peach,a,.065)
    slab('Label',.40,.105,.032,.05,(-.39,-.47,.065),white,a,.012)
    for i in range(2):bead((.43+i*.12,-.48,-.29),.029,white,a)
def lens(loc,p,k=1):
    g=group('Magnifier',loc,(-12,0,8),p);g.scale=(k,k,k)
    ring((0,0,0),.60,.105,blue,g);ring((0,-.071,0),.566,.033,ice,g)
    o=bead((0,.015,0),.568,glass,g);o.scale.y=.18
    stroke('Chrome stem',[(.42,0,-.42),(.67,0,-.67)],.091,ice,g)
    stroke('Handle',[(.66,0,-.66),(1.035,0,-1.035)],.147,indigo,g)
    stroke('Glint',[(.435*cos(i*pi/180),-.1,.435*sin(i*pi/180)) for i in range(100,155)],.024,glow,g)
def tidy_mark(parent,loc,k):
    # A squeegee blade forms the cap of a T. The stroke curls up into a check.
    mark=group('Tidy • Sweep',loc,(0,-11,0),parent)
    mark.scale=(k,k,k)
    pearl=mat('Sweep • pearl',['C8D6FF','F5FEFF','FFFFFF'],.24,.08,.42,lit=.25)
    aqua=mat('Sweep • aqua',['4383FF','30E7F1','CCFFFF'],.21,.18,.53,lit=.28)
    slab('Tidy • blade',1.86,.14,.11,.068,(0,0,.803),aqua,mark,.042)
    slab('Tidy • bar',1.70,.315,.16,.156,(0,0,.50),pearl,mark,.069)
    path=[(-.205,.48),(-.205,-.295)]
    def curve(c1,c2,end):
        a=path[-1]
        for i in range(1,23):
            t=i/22
            path.append(tuple((1-t)**3*a[d]+3*(1-t)**2*t*c1[d]+3*(1-t)*t*t*c2[d]+t**3*end[d] for d in range(2)))
    curve((-.205,-.88),(.325,-1.02),(.775,-.47))
    curve((.905,-.304),(.742,-.191),(.611,-.273))
    curve((.348,-.424),(.185,-.495),(.185,-.20))
    path.append((.185,.48))
    extrude('Tidy • handle',path,.15,(0,.016,0),pearl,mark,.052)
    bead((-.596,0,-.243),.126,aqua,mark)
    bead((-.82,0,-.488),.068,pearl,mark)
    return mark

def overview():
    studio();camera((2.4,-18,6.0),(0,0,.16),6.24)
    g=group('Tidy workstation',(-.1,.25,-.04),(0,0,-4))
    body=group('Display',(0,0,.55),(4,-3,2),g)
    slab('Monitor',4.58,3.04,.34,.34,(0,0,0),ice,body,.12)
    slab('Inner seal',4.47,2.94,.095,.29,(0,-.166,.016),indigo,body,.042)
    screen=mat('Sunset panel',['510483','B009AC','F42FA5','FF98D7'],.21,.13,.72)
    slab('Screen',4.36,2.80,.061,.248,(0,-.22,.02),screen,body,.028)
    # Three raised light paths track volume history on the glass.
    for j,(color,offset) in enumerate([(pink,-.23),(indigo,-.44),(blue,-.69)]):
        pts=[(x/40,-.247-j*.005,offset+.22*sin(x/30-.6)+.045*x/10) for x in range(-85,86)]
        stroke('Wave',pts,.027 if j else .02,color,body)
    tidy_mark(body,(0,-.386,.32),.866)
    slab('Neck',1.08,1.32,.27,.17,(0,.15,-1.28),ice,g,.10)
    base=slab('Foot',2.48,1.16,.16,.22,(0,-.03,-1.89),ice,g,.07);base.rotation_euler.x=pi/2
    folder(-1.55,-.63,-1.22,1.03,g)
    lens((1.50,-.9,-.68),g,1.17)
    bead((-2.72,.35,1.56),.16,turq,g)
    bead((-2.65,-.13,1.13),.076,white,g)
    bead((2.49,.02,.41),.125,pink,g)
    sparkle((1.87,.19,2.38),.25,glow,g)
    sparkle((-1.79,-.35,2.595),.14,peach,g)
    sparkle((-2.62,-.36,-.63),.18,glow,g)
    # A fine raised edge catches the key as the display turns.
    stroke('Display rim',[(x/40,-.26,1.365-.018*(x/80)**2) for x in range(-76,77)],.011,ice,body)
    light((-1.7,-3.5,3.4),128,(1,.63,.87),3.3,.52)
    # An illuminated inspection rail and three tiny floating file tokens.
    rail=mat('Frosted highlight','F9F5FF',.22,.28,.62,lit=.42)
    stroke('Edge glint',[(-1.82,-.262,1.31),(-.99,-.262,1.31)],.012,rail,body)
    for i,(x,z,col,tilt) in enumerate([(-2.03,-.03,blue,-21),(-1.61,.13,pink,4),(-1.16,-.02,peach,20)]):
        a=group('Token',(x,-.9,z),(-5,tilt,-3),g)
        slab('Pearl frame',.48,.49,.096,.105,(0,0,0),white,a,.04)
        slab('File tile',.397,.402,.04,.08,(0,-.052,0),col,a,.018)
        if i==0:
            for j in range(3):slab('Line',.246-j*.024,.036,.021,.014,(0,-.082,.085-.082*j),white,a,.009)
        elif i==1:
            extrude('Play',[(-.065,-.112),(-.065,.112),(.121,0)],.043,(0,-.086,0),white,a,.014)
        else:sparkle((0,-.086,0),.118,white,a)
    for i in range(2):bead((-.40+.29*i,-1,-1.81),.13 if not i else .09,[pink,turq][i],g)
def crest(n,r,amp,phase=0):
    pts=[]
    for i in range(192):
        t=2*pi*i/192
        a=r*(1+amp*cos(n*t+phase))
        pts.append((a*cos(t),a*sin(t)))
    return pts
def arrow(pts,r,ma,g):
    for i in range(len(pts)-1):
        stroke('Soft stroke',[pts[i],pts[i+1]],r,ma,g)
def soft_polygon(vertices,cut=.24):
    # Round each corner along the incoming and outgoing edges.
    points=[]
    for j,(x,z) in enumerate(vertices):
        u,v=vertices[j-1]
        a,b=vertices[(j+1)%len(vertices)]
        for k in range(17):
            t=k/16
            points.append((x+cut*((u-x)*(1-t)**2+(a-x)*t*t),
                           z+cut*((v-z)*(1-t)**2+(b-z)*t*t)))
    return points

def silhouette(key,r):
    if key in ('protect','apps'):
        sides,offset=(8,pi/8) if key=='protect' else (6,pi/2)
        points=[(1.075*r*cos(offset+i*2*pi/sides),1.05*r*sin(offset+i*2*pi/sides)) for i in range(sides)]
        return soft_polygon(points,.24 if sides==8 else .28)
    if key=='growth':
        return soft_polygon([(x*r,z*r) for x,z in [(0,1.12),(-.96,.57),(-1,-1.04),(0,-.55),(1,-1.04),(.96,.57)]],.17)
    if key=='files':return crest(4,r,.138,pi)
    if key=='cloud':return crest(4,r,.11)
    if key=='map':return soft_polygon([(r,r),(-r,r),(-r,-r),(r,-r)],.49)
    n,amp,ph={'clean':(6,.012,0),'tools':(8,.038,0),'activity':(4,.08,pi)}[key]
    return crest(n,r,amp,ph)

def badge(key):
    studio();camera((3.2,-17,6.4),(0,0,0),5.32)
    g=group(key,(0,0,0),(-39,-3,4))
    palettes={'clean':['00391A','00852F','30DF59','BDFF9D'],'protect':['620033','BD0060','FF429A','FFADD9'],'growth':['8B2102','F55704','FF9609','FFE676'],'apps':['190689','1247FB','0EB8FE','83EEFF'],'files':['063863','018184','00CEBA','94FFF0'],'map':['220851','4823C3','8455FF','B9A5FF'],'cloud':['0D1770','0056D3','219DFF','6CEAFF'],'tools':['4B077B','9336D5','BC63E8','F5C6FF'],'activity':['332265','5F4DA7','8F7ED5','D7C4FF']}
    pal=palettes[key]
    core=mat(key+' enamel',pal,.23,.28,.60)
    top=mat(key+' lacquer',pal,.21,.04,.65,.52)
    trim=mat(key+' rim',pal[1:],.145,.58,.80,.16)
    if key in ('protect','growth','apps','files','cloud'):
        g.rotation_euler=[radians(v) for v in (-42,-2,5)]
        if key=='growth':
            g.location.z=-.07
    for i,(r,depth,y,material,bevel) in enumerate([(2.00,.57,.16,core,.165),(1.998,.089,-.101,trim,.039),(1.97,.285,-.186,top,.136)]):
        extrude(['Deep edge','Light seam','Glass face'][i],silhouette(key,r),depth,(0,y,0),material,g,bevel)
    # The front softbox shapes the raised symbol without bleaching the lower glass.
    keylight=next(o for o in sc.objects if o.type=='LIGHT' and o.location.x < -3 and o.location.y < -4)
    keylight.visible_glossy=False
    # Keep the raised mark separate from the bevel and its contact shadow.
    if key=='clean':
        h=group('Cleaning brush',(0,-.61,0),(0,19,0),g)
        slab('Handle',.39,1.24,.35,.18,(0,0,.62),white,h,.13)
        slab('Brush',1.83,.54,.36,.19,(0,0,.00),white,h,.12)
        for j in range(7):
            slab('Bristle',.232,.74,.29,.097,((j-3)*.254,0,-.56),[ice,white,white,white,white,white,ice][j],h,.083)
        sparkle((-.94,-.54,.84),.34,glow,g);sparkle((-.51,-.54,1.12),.13,glow,g)
    if key=='protect':
        p=[(0,-1.18),(.23,-1.05),(.5,-.83),(.72,-.55),(.88,-.21),(.94,.17),(.94,.78),(.56,.86),(0,1.13),(-.56,.86),(-.94,.78),(-.94,.17),(-.88,-.21),(-.72,-.55),(-.5,-.83),(-.23,-1.05)]
        extrude('Shield',p,.32,(0,-.53,.02),white,g,.111)
        arrow([(-.48,-.73,.10),(-.14,-.73,-.21),(.48,-.73,.44)],.104,core,g)
    if key=='growth':
        for j,height in enumerate([.64,1.01,1.47]):
            slab('Column',.43,height*.76,.31,.20,(-.72+.67*j,-.53,-.43+height*.38),white,g,.12)
        arrow([(-1,-.53,.36),(-.46,-.53,.83),(-.03,-.53,.72),(.74,-.53,1.19)],.087,white,g)
        arrow([(.26,-.53,1.19),(.74,-.53,1.19),(.70,-.53,.78)],.087,white,g)
    if key=='apps':
        for j in range(4):
            h=group('Tile',(-.54+1.08*(j%2),-.56,.55-1.08*(j//2)),(0,16 if j==1 else 0,0),g)
            slab('App',.9,.9,.30,.267,(0,0,0),white if j!=1 else ice,h,.122)
            if j==1:sparkle((0,-.185,0),.214,blue,h)
    if key=='files':
        h=group('Project folder',(0,-.55,0),(0,4,0),g)
        slab('Rear',2.18,1.38,.19,.19,(0,0,0),ice,h,.076)
        slab('Tab',1.04,.48,.19,.13,(-.56,0,.635),ice,h,.065)
        slab('Document',1.84,.94,.13,.09,(.08,-.15,.27),turq,h,.05)
        slab('Pocket',2.19,1.23,.26,.202,(0,-.31,-.146),white,h,.112)
        slab('Label',.53,.13,.06,.06,(.58,-.444,-.42),core,h,.029)
    if key=='map':
        for j,(start,end) in enumerate([(2,88),(91,202),(205,357)]):
            pts=[(1.15*cos(radians(t)),1.15*sin(radians(t))) for t in range(start,end+1)]+[(.57*cos(radians(t)),.57*sin(radians(t))) for t in range(end,start-1,-1)]
            extrude('Radial map',pts,.31,(0,-.535-.061*j,0),[turq,ice,white][j],g,.062)
        bead((0,-.52,0),.291,white,g)
    if key=='cloud':
        # A continuous cloud silhouette, rounded at the sides.
        pts=[(-.75,-.44),(.72,-.44)]
        for start,ctrl1,ctrl2,end in [((.72,-.44),(1.39,-.42),(1.39,.53),(.75,.55)),((.75,.55),(.61,1.18),(-.22,1.34),(-.51,.71)),((-.51,.71),(-.82,.74),(-1.00,.53),(-1.00,.29)),((-1.00,.29),(-1.43,.08),(-1.21,-.44),(-.75,-.44))]:
            for i in range(1,25):
                a=i/24
                pts.append(tuple(start[n]*(1-a)**3+3*ctrl1[n]*a*(1-a)**2+3*ctrl2[n]*a*a*(1-a)+end[n]*a**3 for n in range(2)))
        pts.pop()
        extrude('Cloud',pts,.415,(0,-.57,.05),white,g,.14)
        for x in [-.45,.07,.59]:bead((x,-.54,-.73),.106,white,g)
    if key=='tools':
        for i in range(3):
            slab('Switch rail',2.1,.19,.12,.09,(0,-.46,.72-i*.72),ice,g,.045)
            bead(([-.446,.634,-.088][i],-.65,.72-i*.72),.259,white,g)
    if key=='activity':
        ring((0,-.52,0),1.09,.149,ice,g)
        arrow([(0,-.62,.66),(0,-.62,0),(.50,-.62,-.21)],.115,white,g)
        bead((0,-.64,0),.17,white,g)
    # Wide strip light on the top bevel.
    light((1.7,-4.7,3.3),156,(.81,.92,1),5.2,.82)
    light((-5,.8,2.1),590,(.55,.88,1),1.9,.39)
if __name__=='__main__':
    for key in args:
        if key=='home':overview()
        else:badge(key)
        render(key)
        reset()
