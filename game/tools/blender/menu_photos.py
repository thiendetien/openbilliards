# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_photos.py — photographs for the tiles and the grounds of the menu, taken in the halls of
# the game at their own tables, every one with a cloth of its own. Needs what stills.py needs, and the
# cups as a library (trophy_library.py):
#   blender -b --python tools/blender/menu_photos.py -- <game dir> <work> <cups.blend> <out> versus cupshot practice shop online rank two solo solo_ten row ell zigzag ring nine ten eight den club
# SK=0.4 in the environment: a quick look. Then menu_pictures.py puts them into assets/menu.
import sys,os,math
GAME,WK,CUPS,OUTD,*SH=sys.argv[sys.argv.index("--")+1:]
SRC=GAME+"/tools/blender/stills.py"; sys.argv=["b","--",WK,OUTD]; __file__=SRC
src=open(SRC,encoding="utf8").read(); exec(compile(src[:src.index("# ---- the pictures ---")],SRC,"exec"))
SK=float(os.environ.get("SK","1"))
W_={"prism":((.030,.030,.033),(.010,.010,.011),(.62,.61,.58)),"wedge":((.17,.18,.19),(.105,.115,.125),(.045,.047,.05)),"oak":((.13,.10,.075),(.13,.10,.075),(.6,.58,.55)),"taper":((.012,.011,.012),(.011,.010,.011),(.62,.52,.40)),"column":((.110,.036,.013),(.110,.036,.013),(.90,.56,.22)),"arch":((.01,.01,.012),)*2+((.62,.62,.64),)}
def hall(h):
    clear()
    p=GAME+"/tools/blender/%s.py"%h; sys.argv=["b","--","none"]; ns={"__name__":"__main__","__file__":p}
    exec(compile(open(p,encoding="utf8").read(),p,"exec"),ns)
    for o in list(scene.objects):
        if o.parent is None: o.location.z-=BED
    for o in [ns["TABLE"],*ns["TABLE"].children]: bpy.data.objects.remove(o)
    return ns
def real_table(m,felt):
    cloth(felt).node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value=.10
    w,b,c=W_[m]
    for name in ("cloth","lip","cushions","walls"):
        v,n=read(name,"v"),read(name,"n"); f=np.arange(len(v)).reshape(-1,3); g=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]); bk=(g*n[f].sum(1)).sum(1)<0; f[bk]=f[bk][:,::-1]
        me=bpy.data.meshes.new(name); me.from_pydata(v.tolist(),[],f.tolist()); me.polygons.foreach_set("use_smooth",[True]*len(f)); me.normals_split_custom_set_from_vertices(n.tolist()); me.materials.append(DARK() if name=="walls" else cloth(felt)); link(name,me)
    had=set(scene.objects); bpy.ops.import_scene.gltf(filepath=GAME+"/assets/table/table_%s.glb"%m)
    gr=lambda n,c:surface(n+m,c,.26,coat=.5,grain=(16,1.3,16,.45))
    mt={"BS_Black":gr("rail",w),"BS_Side":gr("side",b),"BS_Chrome":surface("metal"+m,c,.20,1.0),"BS_Diamond":surface("pearl",(.85,.83,.76),.3)}
    for o in set(scene.objects)-had:
        if o.type=="MESH":
            for s in o.material_slots: s.material=mt.get(s.material.name.split(".")[0],DARK())
def cup(i,at,tall):
    with bpy.data.libraries.load(CUPS) as (fr,to): to.collections=["cup%d"%i]
    c=to.collections[0]; top=max((o.matrix_basis@Vector(q)).z for o in c.objects for q in o.bound_box); k=tall/top
    for o in list(c.objects): scene.collection.objects.link(o); o.matrix_world=Matrix.Translation(at)@Matrix.Rotation(-.35,4,"Z")@Matrix.Scale(k,4)@o.matrix_basis
def snap(name,at,to,fov,focus,stop,w=1280,h=800,expo=0.8,n=220,roll=0.0,side=0.0,low=0.0):
    # side, low: what is looked at stands that far to the right and (less than 0) up, the words being on the left
    camera(V(*at),V(*to),fov,V(*focus),stop).rotation_euler.rotate_axis("Z",roll); scene.camera.data.shift_x,scene.camera.data.shift_y=-side,low; scene.camera.data.dof.aperture_blades=0
    hall_kit.develop(); scene.view_settings.exposure=expo; scene.view_settings.gamma=1
    r=scene.render; r.film_transparent=False; r.resolution_x,r.resolution_y=int(w*SK),int(h*SK); scene.cycles.samples=int(n*SK); scene.cycles.use_denoising=True; scene.cycles.sample_clamp_indirect=4
    r.image_settings.file_format="PNG"; r.image_settings.color_mode="RGB"; r.image_settings.color_depth="8"; r.filepath=OUTD+"/%s.png"%name; bpy.ops.render.render(write_still=True); print("SHOT",name,flush=True)
GREY=(.180,.186,.198)
def dim(k):
    for l in bpy.data.lights: l.energy*=k
# Every tile its own hall, its own cloth, its own angle: side by side they must not look alike.
BLUE,GREEN,VIOLET,RED,LEAF,WINE,AMBER=(.003,.030,.110),(.001,.038,.024),(.026,.007,.075),(.110,.003,.005),(.003,.042,.012),(.070,.003,.010),(.100,.034,.004)
def area(at,to,w,c,size=.5,**k): light("AREA",at,to,w,c,size=size,**k)
def lights(y,way,n,a,b):
    """Far lamps, out of focus: soft discs of colour where a hall would only be black."""
    for i in range(n):
        u,v,w=[(math.sin(i*k+1.3)*43758.5)%1 for k in (12.9898,78.233,37.719)]
        c=a if w<.6 else b; block(((u-.5)*5.5,way*y,.10+v*1.5),(.03,)*3,surface("bulb%d%.2f"%(i%4,c[2]),c,.5,emit=1.2+1.3*(i%4)))
def rank():
    # the break, seen from behind the rack; the right side is for the badge, the cloth below for the words
    hall("club"); real_table("prism",BLUE); dim(.9); eye=(.13,-.02,.115); lights(2.7,-1,46,(1,.66,.30),(.35,.65,1))
    scene.render.use_motion_blur=True; scene.render.motion_blur_shutter=.5; scene.frame_set(1)
    for n,x,y,vx,vy in ((1,.035,-.33,.010,.030),(2,-.16,-.47,-.060,.010),(3,.13,-.40,.035,.015),(4,-.27,-.62,-.05,-.02),(9,-.055,-.44,.004,.006),(5,.27,-.55,.075,.0),(6,-.10,-.72,-.03,-.05),(7,.17,-.70,.05,-.03),(8,-.02,-.60,.0,-.014)):
        o=ball(n,x,y,to=V(*eye),tilt=.3*math.sin(n*2.1)); at=o.location.copy()
        for t,k in ((0,-1),(2,1)): o.location=at+V(vx,vy)*k*.55; o.keyframe_insert("location",frame=t)
    ball(0,.03,-.80,to=V(*eye))
    area((-1.1,-1.3,.9),(0,-.5,0),34,(1,.62,.26)); area((1.2,-.9,.8),(0,-.5,0),30,(.30,.62,1)); area((.1,.3,1.0),(0,-.5,0),9,(1,.95,.88),.7)
    snap("rank",eye,(.0,-.60,.075),43,(.035,-.33,R),3.2,1280,800,.75,side=-.36,low=-.17)
def online():
    # the rack from right above, a diamond on its corner
    hall("emerald"); real_table("wedge",GREEN); dim(.5); eye=(.0,-.02,.74); up=V(0,0,3)
    rack("nine",up,1.0,-.10); ball(0,-.13,-.17,to=up)
    area((-.9,.7,.8),(-.1,0,0),42,(1,.86,.62),.3); area((1.3,-.6,.7),(0,0,0),10,(.4,1,.8),.5)
    snap("online",eye,(.0,-.019,0),33,(0,.0,R),8,1280,640,.8,roll=-1.05,side=.44,low=-.10)
def versus():
    # the tip, a hand's breadth from the cue ball
    hall("studio"); real_table("prism",VIOLET); dim(.9); eye=(.155,-.80,.060)
    ball(0,.0,-.60,to=V(*eye)); d=math.pi+.52; cue((-.052,-.628,R+.003),d,.07,"amethyst")
    for n,x,y in ((9,-.10,-.10),(1,.26,.10),(3,-.33,.22),(6,.02,.40)): ball(n,x,y,to=V(*eye),tilt=.2)
    area((-1.0,-.2,.7),(0,-.6,0),16,(1,.45,.75),.4); area((1.0,-.1,.8),(0,-.6,0),16,(.40,.55,1),.4); area((.1,-1.1,.7),(0,-.6,0),3,(1,.95,.9),.5)
    snap("versus",eye,(-.045,-.58,.040),30,(-.01,-.625,R),5,1280,640,.75,side=.38,low=-.06)
def cupshot():
    hall("theatre"); real_table("column",WINE); dim(.9); cup(4,V(.0,-.3,0),.60)
    lights(3.0,1,40,(1,.50,.14),(1,.72,.34))
    area((-1.0,-1.2,1.2),(0,-.3,.3),26,(1,.84,.62)); area((1.0,.6,1.0),(0,-.3,.35),44,(1,.55,.22),.35)
    snap("cup",(.20,-1.75,.30),(0,-.3,.30),23,(0,-.36,.35),1.6,1100,700,.8,side=.47,low=-.13)
def practice():
    # the last ball, in the jaws of the corner
    hall("street"); real_table("oak",LEAF); dim(.8); eye=(.16,.62,.135)
    ball(8,.545,1.170,to=V(*eye),tilt=.1); ball(0,.38,.98,to=V(*eye)); ball(3,.10,1.10,to=V(*eye),tilt=.2)
    area((-.6,1.5,.9),(.5,1.1,0),15,(1,.72,.35),.4); area((1.2,.4,.9),(.5,1.1,0),12,(.45,.85,1),.4)
    snap("practice",eye,(.47,1.08,.02),27,(.44,1.05,R),8,1280,640,.7,side=.46,low=-.15)
def shop():
    # no table: cues on dark wood, near enough to see the inlay
    clear(); world(.25,(.5,.55,.65)); block((0,0,-.02),(9,9,.04),surface("plank",(.060,.018,.007),.34,coat=.25,grain=(3,42,3,.6),bump=(6,300,6,.5)))
    for i,s in enumerate(("lava","lagoon","gold","amethyst","dragon","jade","brocade")): cue((-.20+i*.062,.92+.05*math.sin(i*2.2),.0138),-math.pi/2,.0008,s)
    area((-.7,.3,.5),(0,-.05,0),9,(1,.74,.42),shape="RECTANGLE",size=.10,size_y=1.4); area((.8,.1,.5),(0,-.05,0),7,(.5,.72,1),shape="RECTANGLE",size=.10,size_y=1.4); area((0,-.9,.5),(0,0,0),4,(1,.95,.9),.3)
    snap("shop",(.12,-.30,.27),(-.01,.03,0),40,(.0,.03,.012),5,1280,640,1.35,roll=.62)
def two():
    # two cues across one another, from above
    hall("hanoi"); real_table("taper",RED); dim(.5); eye=(0,-.06,.66); up=V(0,0,3)
    cue((-.60,.476,.034),-math.pi/2+.90,.012,"dragon"); cue((.60,.476,.0068),-math.pi/2-.90,.0045,"abalone"); ball(9,-.085,-.005,to=up,tilt=math.pi); ball(0,.085,-.005,to=up)
    area((-.8,.5,.6),(0,0,0),30,(1,.80,.55),.3); area((1.2,.3,.8),(0,0,0),12,(1,.5,.45),.4)
    snap("two",eye,(0,-.059,0),44,(0,0,.02),8,1280,640,.75,side=.50,low=-.06)
def solo():
    # the money ball, close
    hall("club"); real_table("prism",BLUE); dim(.8); eye=(.10,-.36,.095); lights(2.7,1,40,(1,.66,.30),(.35,.65,1))
    ball(9,0,0,to=V(*eye)+V(0,0,.02),tilt=-.2); ball(0,-.20,.20,to=V(*eye))
    area((-.8,.5,.7),(0,0,0),12,(1,.72,.38),.4); area((.9,-.1,.7),(0,0,0),10,(.45,.70,1),.4)
    snap("solo",eye,(0,.0,.028),30,(0,-.02,R),5,1280,800,.75,side=.28,low=-.14)
def solo_ten():
    hall("theatre"); real_table("column",AMBER); dim(.9); eye=(.10,-.36,.105); lights(3.0,1,40,(1,.50,.14),(1,.72,.34))
    ball(10,0,0,to=V(*eye)+V(0,0,.02),tilt=.2); ball(0,-.17,.24,to=V(*eye))
    area((-.8,.5,.7),(0,0,0),12,(1,.80,.55),.4); area((.9,-.1,.7),(0,0,0),10,(1,.62,.35),.4)
    snap("solo_ten",eye,(0,.0,.028),30,(0,-.02,R),5,1280,800,.75,side=.28,low=-.14)
def game(name,h,m,felt,wide,warm,cool):
    """A game as it is racked, from in front; where the balls are is for BALLS in game_menu.gd."""
    hall(h); real_table(m,felt); dim(.6); eye=(.25,.27,.225); to=V(*eye)
    if name=="den":
        eye=(.05,-.42,.20); at=(0,.03,.022); p=[(-.068,0),(.068,0),(0,.05)]
        for n,(x,y) in zip((3,6,9),p): ball(n,x,y,to=V(*eye),tilt=-x*2)
        p=[V(x,y,R) for x,y in p]; c=0
    else: p=rack(name,to); c=FOOT; at=(.0,FOOT+{"nine":.08,"ten":.065,"eight":.09}[name],.012)
    area((-.8,c+.5,.7),(0,c,0),12,warm,.4); area((.9,c-.3,.7),(0,c,0),11,cool,.4); lights(3.0,1 if name=="den" else -1,40,warm,cool)
    snap(name,eye,at,wide,(.02,c+.02,.03),8,1280,800,.75); told(name,p)
def nine(): game("nine","club","prism",BLUE,31,(1,.72,.38),(.45,.70,1))
def ten(): game("ten","theatre","column",AMBER,31,(1,.80,.55),(1,.62,.35))
def eight(): game("eight","emerald","wedge",GREEN,35,(1,.86,.62),(.45,1,.8))
def den(): game("den","studio","prism",VIOLET,32,(1,.55,.75),(.45,.60,1))
def drills():
    """The patterns as the game lays them: read out of practice.gd."""
    import re
    s=open(GAME+"/scripts/practice.gd",encoding="utf8").read(); pair=lambda t:[tuple(map(float,p)) for p in re.findall(r"Vector2\(([-\d.]+), ([-\d.]+)\)",t)]
    return {i:(pair(c),pair(b)) for i,c,b in re.findall(r'"id": "(\w+)"(.*?)"balls": \[(.*?)\]\}',s,re.S)}
def pattern(name,h,m,felt,mid,wide,cue_at=None,k=1.9,side=0):
    # from a little above, the balls larger than they are: the pattern is what must be seen
    hall(h); real_table(m,felt); dim(.55); eye=(1.35,mid-1.15,1.45); c,b=drills()[name]
    for i,(x,y) in enumerate(b): ball(i+1,x,y,k,V(*eye),(i*37%50-25)/70)
    ball(0,*(c[0] if c else cue_at),k,V(*eye))
    area((-1.2,mid+.9,1.3),(0,mid,0),46,(1,.86,.66),.4); area((1.4,mid-.5,1.2),(0,mid,0),22,(.65,.80,1),.5)
    snap(name,eye,(0,mid,0),wide,(0,mid,0),11,1280,900,.75,side=side,low=-.12)
def row(): pattern("row","emerald","wedge",GREEN,.48,40,(.30,.06))
def ell(): pattern("ell","emerald","column",BLUE,.24,42,(.06,.18),2.2,.09)
def zigzag(): pattern("zigzag","studio","prism",VIOLET,.13,49,(.06,-.34),2.3)
def ring(): pattern("ring","hanoi","taper",RED,0,29)
def club():
    hall("club"); real_table("prism",GREY); eye=(-2.35,-2.75,.42); rack("nine",V(*eye)); ball(0,.1,-.66,to=V(*eye))
    light("AREA",(-3.6,-1.0,1.4),(0,0,-.2),38,(1,.86,.70),size=1.2); light("AREA",(3.0,1.6,1.3),(0,0,-.1),40,(.6,.78,1),size=1)
    snap("hall_club",eye,(0,-.1,-.16),40,(-.7,-.9,0),5.6,1200,750,.6)
for s in SH:
    try: globals()[s]()
    except Exception as e:
        import traceback; traceback.print_exc()
