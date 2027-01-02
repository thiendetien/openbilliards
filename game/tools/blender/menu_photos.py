# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_photos.py — photographs for the tiles and the grounds of the menu, taken in the halls of
# the game at their own tables, all with a light grey cloth. Needs what stills.py needs, and the
# cups as a library (trophy_library.py):
#   blender -b --python tools/blender/menu_photos.py -- <game dir> <work> <cups.blend> <out> versus cupshot practice shop online rank two club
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
def snap(name,at,to,fov,focus,stop,w=1280,h=800,expo=0.8,n=220):
    camera(V(*at),V(*to),fov,V(*focus),stop); scene.camera.data.dof.aperture_blades=0
    hall_kit.develop(); scene.view_settings.exposure=expo; scene.view_settings.gamma=1
    r=scene.render; r.film_transparent=False; r.resolution_x,r.resolution_y=int(w*SK),int(h*SK); scene.cycles.samples=int(n*SK); scene.cycles.use_denoising=True; scene.cycles.sample_clamp_indirect=4
    r.image_settings.file_format="PNG"; r.image_settings.color_mode="RGB"; r.image_settings.color_depth="8"; r.filepath=OUTD+"/%s.png"%name; bpy.ops.render.render(write_still=True); print("SHOT",name,flush=True)
GREY=(.180,.186,.198)
def dim(k):
    for l in bpy.data.lights: l.energy*=k
def versus():
    hall("club"); real_table("prism",GREY); dim(.8); eye=(.135,-1.03,.098)
    for n,x,y in ((9,-.155,-.30),(1,.02,.42),(3,-.36,.30),(5,.30,.16),(7,.16,.62)): ball(n,x,y,to=V(*eye),tilt=.2)
    ball(0,.02,-.66,to=V(*eye)); d=-math.pi/2+.62; cue((.02+math.cos(d)*(R+.018),-.66+math.sin(d)*(R+.018),R+.004),d,.06,"brocade")
    light("AREA",(-1.2,.5,.9),(0,-.5,0),15,(1,.66,.36),size=.5); light("AREA",(1.3,1.2,.8),(0,-.4,0),14,(.40,.65,1),size=.5)
    snap("versus",eye,(-.055,-.40,.046),38,(.02,-.685,R),3.2,expo=.55)
def cupshot():
    hall("theatre"); real_table("column",GREY); dim(.7); cup(4,V(.0,-.3,0),.60)
    light("AREA",(-1.0,-1.2,1.2),(0,-.3,.3),20,(1,.84,.62),size=.5); light("AREA",(1.0,.6,1.0),(0,-.3,.35),34,(1,.60,.32),size=.35)
    snap("cup",(.30,-1.85,.20),(-.21,-.3,.275),22,(0,-.36,.3),2.2,1000,800,.45)
def practice():
    hall("street"); real_table("oak",(.157,.184,.220)); dim(.75); eye=(-.42,-1.02,.20)
    for n,x,y in ((1,-.05,-.16),(2,.20,.14),(3,-.20,.20),(4,.42,-.10),(6,.05,.62),(5,-.42,.62)): ball(n,x,y,to=V(*eye),tilt=.15)
    ball(0,-.19,-.55,to=V(*eye)); d=-math.pi/2-.55
    light("AREA",(1.2,1.4,1.0),(0,0,0),14,(.5,.75,1),size=.5); light("AREA",(-1.2,-.2,.8),(0,-.3,0),9,(1,.7,.4),size=.4)
    snap("practice",eye,(.03,0,.035),38,(-.10,-.35,R),4,1000,800,.55)
def shop():
    hall("club"); real_table("prism",GREY); dim(.5); eye=(.34,-.95,.20)
    for i,s in enumerate(("lotus","brocade","royal","dragon","abalone")): cue((-.30+i*.085,.55+i*.02,.0068),-math.pi/2+.16-i*.02,.0045,s)
    light("AREA",(-.8,-.2,.45),(0,-.4,0),10,(1,.72,.42),shape="RECTANGLE",size=.12,size_y=1.3); light("AREA",(.8,.3,.45),(0,-.3,0),9,(.45,.70,1),shape="RECTANGLE",size=.10,size_y=1.3)
    snap("shop",eye,(-.03,-.40,0),30,(.03,-.48,.01),3.5,1000,800,.7)
def online():
    hall("emerald"); real_table("wedge",GREY); dim(.8); eye=(1.75,-2.75,.42)
    rack("nine",V(*eye)); ball(0,0,-.635,to=V(*eye))
    light("AREA",(-3,2,1.6),(0,0,-.1),90,(.35,.85,.80),size=1.2); light("AREA",(3.2,-1.2,.9),(0,0,-.2),26,(1,.8,.6),size=1)
    snap("online",eye,(-.02,-.1,-.10),31,(.3,-.7,0),4,1000,800,.6)
def rank():
    # (the right half stays empty: the badge of the player's tier goes there)
    hall("emerald"); real_table("wedge",GREY); dim(.55); eye=(.10,-1.30,.115)
    ball(9,-.085,-.74,to=V(*eye),tilt=.18); ball(0,.0,-.22,to=V(*eye))
    light("AREA",(-1.2,-.2,.9),(-.1,-.6,0),13,(1,.80,.56),size=.5); light("AREA",(1.3,.9,.8),(-.1,-.5,0),15,(.35,.90,.75),size=.5)
    snap("rank",eye,(.045,-.50,.020),27,(-.085,-.775,R),3.2,1280,800,.5)
def two():
    hall("hanoi"); real_table("taper",GREY); dim(.7); eye=(.12,-1.25,.26)
    cue((-.42,.55,.034),-math.pi/2+.46,.012,"dragon"); cue((.42,.55,.0068),-math.pi/2-.46,.0045,"abalone"); ball(9,0,.02,to=V(*eye)); ball(0,-.13,.14,to=V(*eye))
    light("AREA",(-1.2,.6,.8),(0,-.2,0),15,(1,.42,.30),size=.5); light("AREA",(1.2,.9,.8),(0,-.2,0),14,(.9,.9,1),size=.5)
    snap("two",eye,(0,-.20,.02),33,(0,-.25,.02),4,1000,800,.6)
def club():
    hall("club"); real_table("prism",GREY); eye=(-2.35,-2.75,.42); rack("nine",V(*eye)); ball(0,.1,-.66,to=V(*eye))
    light("AREA",(-3.6,-1.0,1.4),(0,0,-.2),38,(1,.86,.70),size=1.2); light("AREA",(3.0,1.6,1.3),(0,0,-.1),40,(.6,.78,1),size=1)
    snap("hall_club",eye,(0,-.1,-.16),40,(-.7,-.9,0),5.6,1200,750,.6)
for s in SH:
    try: globals()[s]()
    except Exception as e:
        import traceback; traceback.print_exc()
