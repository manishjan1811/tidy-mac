"""Tidy jewel construction: pearlescent inset, colour well, glass cap."""
def lens_body(key,g,pal):
    # Rear wall and dyed well. The whole glyph lies between the well
    # at y=0.06 and the inner surface of the glass near y=-0.40.
    core=mat(key+' • dark return',[pal[0],pal[0],pal[1],pal[2]],.22,.36,.36)
    bed=mat(key+' • saturated cavity',[pal[0],pal[0],pal[1],pal[2]],.28,.18,.27)
    rim=mat(key+' • edge light',pal[1:],.16,.42,.69)
    extrude('Back of lens',silhouette(key,1.977),.36,(0,.335,0),core,g,.139)
    extrude('Colour well',silhouette(key,1.94),.112,(0,.128,0),bed,g,.049)
    # Continuous rolled perimeter. Controlled dome falloff gives a broad
    # migrating highlight even where the camera looks straight at the face.
    border=silhouette(key,2)
    if sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(border,border[1:]+border[:1]))<0:border.reverse()
    def surface(name,profile,ma,cap=False):
        vs=[(x*r,y,z*r) for r,y in profile for x,z in border]
        n=len(border)
        fs=[(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i) for j in range(len(profile)-1) for i in range(n)]
        if cap:fs.append(tuple(range(len(vs)-n,len(vs))))
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
        obj=bpy.data.objects.new(name,mesh);sc.collection.objects.link(obj)
        return finish(obj,name,(0,0,0),ma,g)
    wall=glaze('Smoked wall',pal[1],.79,.16,.21,.8,.53)
    surface('Translucent edge',[(.96,.29),(.996,.22),(1,.105),(1,-.21),(.993,-.274),(.971,-.297),(.952,-.255),(.944,.104)],wall)
    surface('Thin internal highlight',[(.9998,-.22),(1.0006,-.241),(.998,-.254)],rim)
    # Actual clear optical front. Thin transmission is mixed with a
    # transparent lobe so the raised inlay remains readable at steep yaw.
    cap=glaze('Crystal • '+key,pal[2],.205,.225,.17,.78,.68)
    bs=cap.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Coat Roughness'].default_value=.24
    surface('Glass over inlay',[(.996,-.23),(.992,-.28),(.981,-.332),(.961,-.371),(.936,-.398),(.89,-.433),(.78,-.476),(.6,-.518),(.38,-.545),(.18,-.557),(.018,-.56)],cap,True)
    # Pearl has reflected colour at its lower edge.
    glyph=mat(key+' • inset pearl',[pal[2],pal[3],'FEFBFF'],.38,.035,.2,lit=.17)
    return core,glyph

def inlay(key,g,pal,core,pearl):
    def insert(name,pts,r=.082):
        return extrude(name,pts,.16,(0,-.094,0),pearl,g,min(.077,r))
    def oval(x,z,w,h,depth=.087,ma=None):
        o=bead((x,-.13,z),1,ma or pearl,g);o.scale=(w,depth,h);return o
    if key=='clean':
        disk=[(.91*cos(i*pi/72),.91*sin(i*pi/72)) for i in range(144)]
        insert('Cleaning disc',disk,.105)
        oval(0,.48,.138,.13,.028,core).location.y=-.177
        slab('Indicator',.25,.12,.022,.055,(0,-.18,-.46),core,g,.01)
    if key=='protect':
        # A single palm contour with rounded finger tips.
        pts=[(-.735,-.13)]
        for x,h in [(-.57,.72),(-.21,.96),(.15,1.03),(.51,.91)]:
            pts.extend([(x-.157*cos(a*pi/18),h+.182*sin(a*pi/18)) for a in range(19)])
            if x<.5:pts.extend([(x+.157,.157),(x+.18,.126),(x+.203,.157)])
        pts += [(.666,.09),(.7,.07),(.91,.403)]
        for i in range(16):
            a=radians(146-182*i/15)
            pts.append((1.047+.163*cos(a),.328+.165*sin(a)))
        pts += [(.536,-.649)]
        for i in range(37):
            a=radians(-36-144*i/36);pts.append((-.014+.721*cos(a),-.17+.792*sin(a)))
        hand=insert('Privacy hand',pts,.077)
        hand.location.x=-.13
    if key=='growth':
        pts=[(.36,1.01),(-.694,.06),(-.67,-.095),(-.165,-.10),(-.371,-.93),(-.264,-1.02),(.698,.17),(.615,.301),(.114,.301),(.43,.966)]
        insert('Power bolt',soft_polygon(pts,.14),.07)
    if key=='apps':
        for i in range(4):
            slab('Inlay tile',.79,.79,.215,.23,(-.48+.96*(i%2),-.131,.48-.96*(i//2)),pearl,g,.097)
        sparkle((.48,-.254,.48),.205,core,g)
    if key=='files':
        pts=[(-.94,-.726),(.94,-.726),(.94,.473),(-.11,.473),(-.25,.685),(-.94,.685)]
        insert('File folder',soft_polygon(pts,.126),.082)
        slab('Folder label',.52,.114,.021,.053,(.479,-.174,-.484),core,g,.009)
    if key=='map':
        ring((-.104,-.112,.189),.665,.184,pearl,g)
        stroke('Loupe handle',[(.718,-.162,-.59),(.896,-.162,-.802)],.153,pearl,g)
    if key=='cloud':
        pts=[]
        for start,c1,c2,end in [((-.415,-.55),(-1.15,-.55),(-1.1,.48),(-.42,.426)),((-.42,.426),(-.281,.417),(-.296,.279),(-.17,.493)),((-.17,.493),(.18,1.171),(1.035,.823),(1.019,.048)),((1.019,.048),(1.006,-.43),(.61,-.55),(.444,-.55)),((.444,-.55),(.16,-.55),(-.12,-.55),(-.415,-.55))]:
            for k in range(21):
                t=k/21
                pts.append(tuple(start[i]*(1-t)**3+3*c1[i]*(1-t)**2*t+3*c2[i]*(1-t)*t*t+end[i]*t**3 for i in (0,1)))
        insert('Cloud',pts,.104);oval(-.56,.79,.161,.175,.11)
    if key=='tools':
        for j in range(3):
            slab('Switch',2,.142,.105,.067,(0,-.05,.62-j*.62),pearl,g,.043)
            oval([-.49,.53,-.22][j],.62-j*.62,.21,.21,.17)
    if key=='activity':
        ring((0,-.145,0),1,.126,pearl,g)
        arrow([(0,-.17,.6),(0,-.17,0),(.42,-.17,-.19)],.094,pearl,g)

def badge(key):
    studio()
    camera((.8,-9.6,3.24),(0,0,.035),5.55)
    sc.camera.data.type='PERSP';sc.camera.data.lens=66
    g=group(key,(0,0,.028),(-54,0,3.8))
    pal=palettes[key]
    core,glyph=lens_body(key,g,pal)
    inlay(key,g,pal,core,glyph)
    for lamp in sc.objects:
        if lamp.type=='LIGHT':
            if lamp.location.z<4 or lamp.location.x<0:lamp.visible_glossy=False
            if lamp.location.z==7:lamp.data.energy=60
    # Broad softbox behind the crest, long edge strips and a lateral white card.
    light((-.43,3.1,5),560,(.97,.91,1),4.5,2.7)
    light((3.4,1.4,4.4),164,(.74,.87,1),.92,4.15)
    light((-4.5,-.4,1.7),172,(.52,.7,1),.65,3.55)
    light((.4,-4.2,1.27),50,(.78,.78,1),3.65,1.15)
    for o in sc.objects:
        if o.type=="LIGHT" and o.location.y<0:o.visible_glossy=False
