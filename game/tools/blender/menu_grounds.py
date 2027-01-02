# Copyright (c) 2027 Bida Sim fork authors.
#
# menu_grounds.py — what is behind the pages of the menu: Nine Ball Club, the hall and the table of
# the game with a light grey cloth and one cue ball, lit blue from the left and amber from the
# right. On the first page the ball lies sharp under the tiles; behind the other pages all is soft.
# play_wide is the first page on a phone, which is low. Two steps: Blender takes the photographs,
# then the light spills in the lens and they are packed.
#   blender -b --python tools/blender/menu_grounds.py -- <game dir> <work, as for menu_photos.py> <shots> play play_wide versus online cups shop stats settings
#   python tools/blender/menu_grounds.py <shots> assets/menu
# SK=0.4 in the environment: a quick look.
import sys,os,math
R_=.028575
# size of the picture, where the camera stands and looks, its height of view, focus, aperture (smaller: softer)
SHOTS={
 "versus":((1200,900),(-.30,-1.05,.13),(-.62,0,.24),36,.55,.60),
 "online":((1200,900),(.30,-1.00,.13),(.55,0,.24),36,.55,.60),
 "cups":((1200,900),(.25,-.55,.14),(1.25,.45,.30),38,.50,.60),
 "shop":((1200,900),(-.10,-.90,.13),(.28,0,.27),34,.50,.60),
 "stats":((1200,900),(-.25,-.40,.14),(-0.95,.60,.28),38,.50,.60),
 "settings":((1200,900),(.10,-.75,.13),(-.22,0,.25),36,.50,.60),
}
def photographs():
    import bpy
    at=sys.argv.index("--"); GAME,WK,OUTD,*want=sys.argv[at+1:]
    path=GAME+"/tools/blender/menu_photos.py"; src=open(path,encoding="utf8").read()
    sys.argv=["b","--",GAME,WK,"none",OUTD]; n={"__name__":"photos"}
    exec(compile(src[:src.index("for s in SH:")],path,"exec"),n)
    V,light=n["V"],n["light"]
    def room():
        n["hall"]("club"); n["real_table"]("prism",n["GREY"]); n["dim"](1.9); bpy.context.view_layer.update()
        for o in n["scene"].objects:          # the lamp gives its light, but would stand behind the words at the top
            if o.type=="MESH" and o.name.startswith("lamp"): o.visible_camera=False
    for name in want:
        room()
        if name.startswith("play"):
            # the edge of the table stands at `line` of the height, so that the ball is whole below the tiles
            (w,h),line,half,far=((1600,1200),.819,23,1.14) if name=="play" else ((1560,720),.731,26,1.065)
            tw=math.tan(math.radians(half)); th=tw*h/w; eye=(0,-1.20,.11); ball=((.79-.5)*2*tw*far,eye[1]+far)
            to,fov,focus,stop=(0,eye[1]+1,eye[2]+(line-.5)*2*th),2*math.degrees(math.atan(th)),(ball[0],ball[1]-.02,R_),1.0
            n["ball"](0,*ball,to=V(*eye))
        else:
            (w,h),eye,to,fov,d,stop=SHOTS[name]; way=(V(*to)-V(*eye)).normalized(); focus=tuple(V(*eye)+way*d)
        light("AREA",(-1.3,-.1,.45),(0,-.2,0),30,(.22,.46,1),size=.5); light("AREA",(1.3,.0,.45),(0,-.2,0),26,(1,.55,.22),size=.5); light("AREA",(.1,1.1,.9),(0,-.3,0),5,(1,.92,.84),size=.35)
        n["snap"](name,eye,to,fov,focus,stop,w,h,.25)
def develop(shots,to):
    import numpy as np
    from PIL import Image
    from scipy.ndimage import gaussian_filter as soft
    for f in sorted(os.listdir(shots)):
        name=f[:-4]
        if name not in SHOTS and name not in ("play","play_wide"): continue
        a=(np.asarray(Image.open(shots+"/"+f).convert("RGB"))/255.0)**2.2; h=a.shape[0]; y=np.linspace(0,1,h)[:,None,None]
        a=a*(1+2.0*np.clip((.70-y)/.12,0,1))*(1 if name.startswith("play") else 1.25)+np.array([.010,.012,.018])*np.clip((.8-y)/.3,0,1)      # the hall behind, lighter
        b=np.clip(a-.45,0,None)*.75
        a=a+sum(k*np.stack([soft(b[...,c],h*s) for c in range(3)],-1) for k,s in ((.5,.012),(.7,.05),(.9,.14)))
        m=a.mean(-1,keepdims=True); a=np.clip(m+(a-m)*1.15,0,None); a=a/(1+.18*a)
        out=np.clip(a,0,1)**(1/2.2)*255+np.random.default_rng(1).random(a.shape)
        Image.fromarray(np.uint8(np.clip(out,0,255))).save(to+"/back_%s.webp"%name,quality=92,method=6)
if "--" in sys.argv: photographs()
else: develop(*sys.argv[1:3])
