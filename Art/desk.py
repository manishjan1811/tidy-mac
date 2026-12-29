"""Tidy Studio — desktop, wiper and pastry jar. Executed in studio.py's scene."""
def spun(name,profile,ma,parent):
    verts=[];faces=[];n=96
    for r,z in profile:
        verts.extend((r*cos(2*pi*i/n),r*sin(2*pi*i/n),z) for i in range(n))
    for j in range(len(profile)-1):
        for i in range(n):
            a=j*n+i;b=j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
    obj=bpy.data.objects.new(name,mesh);sc.collection.objects.link(obj)
    return finish(obj,name,(0,0,0),ma,parent)

def glaze(name,col,alpha,rough=.16,metal=.08,coat=.8,trans=.35):
    m=mat(name,col,rough,metal,coat,trans)
    nodes=m.node_tree.nodes;links=m.node_tree.links
    bs=nodes.get('Principled BSDF')
    blend=nodes.new('ShaderNodeMixShader')
    clear=nodes.new('ShaderNodeBsdfTransparent')
    links.new(clear.outputs[0],blend.inputs[1])
    links.new(bs.outputs[0],blend.inputs[2])
    blend.inputs[0].default_value=alpha
    links.new(blend.outputs[0],nodes.get('Material Output').inputs[0])
    return m

def overview():
    studio()
    camera((.44,-18,3.05),(0,0,-.06),6.78)
    sc.cycles.transparent_max_bounces=12
    for lamp in sc.objects:
        if lamp.type=='LIGHT' and lamp.location.y<0:lamp.visible_glossy=False
    g=group('Tidy • sweeper')
    display=group('Rose glass',(0,.34,.56),(-13,-1.4,1.4),g)
    rose=mat('Raspberry anodised edge',['950057','EE00A7','FF70D6','FFBAE9'],.18,.32,.7)
    candy=mat('Screen dye',['890066','BD007D','F407A4','FF53C5','FF96D6'],.29,.02,.18,lit=.035)
    shine=glaze('Window reflection','FF93DE',.105,.24,.015,.22,.02)
    def face(w,h):
        return soft_polygon([(-w,-h),(w,-h),(w*.792,h),(-w*.792,h)],.119)
    extrude('Pink chassis',face(2.78,1.40),.37,(0,.05,0),rose,display,.146)
    extrude('Screen face',face(2.765,1.365),.122,(0,-.143,.026),candy,display,.055)
    # A swept reflection on the coated screen. Curves are modelled in local coordinates.
    pts=[(-2.615,-.89),(-2.226,.945),(-2.16,1.14),(-2.07,1.24),(-1.93,1.31),(1.92,1.31),(2.1,1.235),(2.21,1.09),(2.51,-.31)]
    for i in range(65):
        t=i/64
        pts.append((2.5-5.10*t,-.31-1.45*t+.87*t*t))
    extrude('Soft sweep',pts,.002,(0,-.207,0),shine,display,0)
    silver=mat('Polished aluminium',['7360AD','BDBBE9','FDF9FF','B6B9EB'],.22,.66,.53)
    snow=mat('Porcelain silver',['B9B5ED','FCF9FF','FFFFFF'],.21,.38,.64,lit=.08)
    # Weighted pedestal, slim lower lip, and small embossed Tidy mark.
    stand=soft_polygon([(-1.10,-2.09),(1.10,-2.09),(.83,-.61),(-.83,-.61)],.096)
    extrude('Pedestal',stand,.25,(0,.50,0),silver,g,.085)
    base=slab('Bevelled foot',2.28,.98,.145,.16,(0,.18,-2.08),silver,g,.064);base.rotation_euler.x=pi/2
    tidy_mark(g,(0,.316,-1.505),.274)
    def beam(name,a,b,w,d,ma,bias):
        x,z=a;xx,zz=b
        o=slab(name,math.hypot(xx-x,zz-z)+w,w,d,w*.49,((x+xx)/2,bias,(z+zz)/2),ma,display,.038)
        o.rotation_euler.y=-math.atan2(zz-z,xx-x)
    beam('Wiper rubber',(1.58,1.02),(2.29,-.89),.17,.078,indigo,-.314)
    beam('Ceramic blade',(1.56,1.06),(2.27,-.83),.217,.12,snow,-.40)
    beam('Wiper link',(.08,1.30),(1.96,.34),.196,.18,silver,-.548)
    beam('Pivot arm',(1.96,.34),(2.22,-.62),.13,.11,silver,-.56)
    for x,z in [(.08,1.30),(1.96,.34)]:
        for y,r,ma in [(-.61,.142,indigo),(-.675,.12,snow)]:
            o=bead((x,y,z),r,ma,display);o.scale.y=.47
    # The vessel has a hollow wall, a rolled neck, a return inside and an inset base.
    jar=group('Glass jar',(-1.68,-.80,-1.98),(0,0,0),g)
    wall=glaze('Clear blown glass','E4C8FF',.235,.065,.03,.74,.92)
    lip=glaze('Dense lip','EAD8FF',.48,.103,.09,.71,.78)
    spun('Cookie jar',[(.015,.008),(.55,.008),(.63,.026),(.677,.095),(.685,.20),(.685,1.52),(.675,1.61),(.621,1.66),(.538,1.675),(.52,1.78),(.54,1.84),(.54,1.89),(.485,1.89),(.482,1.76),(.487,1.66),(.63,1.56),(.641,1.48),(.64,.205),(.618,.13),(.52,.10),(.015,.10)],wall,jar)
    for z,r,t in [(.066,.605,.032),(1.81,.541,.026),(1.877,.54,.033)]:
        ring((0,0,z),r,t,lip,jar).rotation_euler.x=0
    streak=glaze('Softbox streaks','FFF0FF',.57,.2,0,.1,0)
    for x,y,w in [(-.617,-.294,.026),(-.572,-.385,.012),(.58,-.359,.014)]:
        o=bead((x,y,.99),1,streak,jar);o.scale=(w,.01,.52)
    ginger=mat('Toasted biscuit',['9E3D07','EC852A','FFB95A'],.35,.025,.11)
    frosting=mat('Vanilla icing','FFF5DD',.29,.01,.25,lit=.12)
    red=mat('Strawberry jam','EB1741',.22,.12,.36)
    mint=mat('Pistachio',['007949','10BB61','73E69B'],.25,.03,.36)
    def cookie(base,loc,rot,kind,k):
        c=group('Biscuit • '+kind,loc,rot,base);c.scale=(k,k,k)
        if kind=='gear':
            pts=[((.405 if i%4 in (0,1) else .338)*cos(i*pi/16),(.405 if i%4 in (0,1) else .338)*sin(i*pi/16)) for i in range(32)]
            extrude('Gear biscuit',pts,.16,(0,0,0),ginger,c,.027)
            extrude('Pistachio glaze',[(x*.94,z*.94) for x,z in pts],.039,(0,-.084,0),mint,c,.015)
            ring((0,-.124,0),.138,.032,frosting,c)
        elif kind=='button':
            o=bead((0,0,0),.342,ginger,c);o.scale.y=.31
            o=bead((0,-.065,0),.268,mint,c);o.scale.y=.22
            for z in [-.11,.11]:bead((0,-.13,z),.033,frosting,c)
        else:
            slab('Cookie',.72,.54,.15,.102,(0,0,0),ginger,c,.055)
            slab('Icing',.626,.452,.06,.075,(0,-.084,0),frosting if kind=='mail' else red if kind=='photo' else peach,c,.025)
            if kind=='mail':
                for pts in [[(-.275,.16),(0,-.04),(.275,.16)],[(-.26,-.18),(-.092,-.001)],[(.26,-.18),(.092,-.001)]]:
                    stroke('Envelope piping',[(x,-.126,z) for x,z in pts],.021,ginger,c)
                bead((.244,-.14,.19),.095,red,c)
            elif kind=='photo':
                extrude('Hills',[(-.24,-.145),(-.06,.04),(.054,-.04),(.14,.03),(.27,-.145)],.03,(0,-.13,0),frosting,c,.01)
                bead((-.151,-.13,.117),.034,frosting,c)
            else:
                for i in range(3):stroke('Piping',[(-.184,-.131,.111-.112*i),(.085+.048*i,-.131,.111-.112*i)],.02,frosting,c)
    for i in range(10):
        cookie(jar,((i%2-.5)*.49,.13,.225+.285*(i//2)),(70+i%3*8,16*(-1)**i,29*i),['note','button','mail'][i%3],.83)
    for i,(x,z,ang,name) in enumerate([(.01,.39,-21,'mail'),(-.241,.937,17,'button'),(.241,1.24,-26,'note'),(-.11,1.594,23,'photo'),(.22,2.126,19,'photo'),(-.075,2.255,-12,'note'),(-.239,1.91,-31,'button'),(.194,1.926,18,'gear')]):
        cookie(jar,(x,-.32 if i<4 else (.16 if i<6 else -.17),z),(-8,ang,-13+i*3),name,.92 if i==0 else .827)
    for x,y,z,ang,k,name in [(-2.63,-1.26,-1.84,-16,.88,'note'),(-.26,-.52,-1.97,12,.68,'mail'),(.15,-.77,-1.98,28,.77,'photo'),(1.97,-.69,-2.02,12,.82,'gear'),(1.85,-.85,-1.90,-21,.87,'gear')]:
        cookie(g,(x,y,z),(-61,0,ang),name,k)
    # Chromed wire coils around the arm with small self-lit porcelain bulbs.
    cord=mat('Silver wire','C4ABE8',.17,.68,.64,lit=.19)
    bulb=mat('Lilac glow','F7DFFF',.14,.05,.39,lit=4.5)
    for line in range(2):
        pts=[]
        for i in range(281):
            t=i/280
            if not line:
                a=t*9*pi-.55
                x=-.18+2.85*t+.46*cos(a)
                z=1.96-1.67*t*t+.33*sin(a)
                y=-.66+.238*cos(a+.6)
            else:
                a=t*6*pi
                x=2.30+.43*cos(3.7*t+.36)+.325*cos(a)
                z=.43-1.92*t+.235*sin(a)
                y=-.62-.286*sin(a)
            pts.append((x,y,z))
            if i%18==4:
                o=bead((x,y,z),.041,bulb,g);o.scale.x=1.28
        stroke('Festoon',pts,.010,cord,g,False)
    pts=[(-2.77+.006*i+.36*sin(i/24),-1.37+.22*cos(i/24),-1.92+.214*sin(i/22)) for i in range(215)]
    stroke('Jar lights',pts,.011,cord,g,False)
    for i in range(8):bead(pts[i*26],.046,bulb,g)
    light((-2.9,-3,1.7),45,(1,.68,.89),1.1,3.1)
    light((2,-3,.83),38,(.65,.46,1),.51,2.1)
