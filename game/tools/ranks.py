# Copyright (c) 2027 Bida Sim fork authors.
#
# ranks.py — the badges of the ten tiers of ranked play (scripts/rank.gd): the ball with the number of the tier
# in a six-sided frame of the tier's metal, drawn flat in facets; wings, a jewel and a crown come with the climb.
#   python tools/ranks.py <work folder>     → assets/ranks/0.webp … 9.webp (drawn by headless Chrome; needs PIL)
import math, os, subprocess, sys
from PIL import Image

OUT = os.path.abspath(sys.argv[1]).replace("\\", "/")
GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
CHROME = os.environ.get("CHROME_BIN", "C:/Program Files/Google/Chrome/Application/chrome.exe")


def hx(c): return tuple(int(c[i:i+2],16) for i in (1,3,5))


def mix(a,b,t): a,b=hx(a),hx(b); return "#%02x%02x%02x"%tuple(round(x+(y-x)*t) for x,y in zip(a,b))

BALL = {1:"#ffa812",2:"#1158c0",3:"#dc1626",4:"#f4586c",5:"#6f3cb0",6:"#00966a",7:"#bd5322",8:"#1d1c22",9:"#ffa812",10:"#1158c0"}
# light, middle, dark, deep (the field behind the ball), jewel
M = [("#c3c7cb","#7f858b","#4a4f55","#22262b","#9aa0a6"),("#ffc08a","#c9743a","#7c3d1b","#341a10","#ffb070"),("#ffffff","#b9c3cf","#6d7987","#26303d","#dfe9f5"),
("#fff0a0","#f7b62c","#a8620c","#43240a","#ffe27a"),("#e2fffb","#63d3d0","#1f7f8a","#0b3440","#a8fff6"),("#c6ffd2","#35c777","#0e7443","#062f22","#8dffb4"),
("#e6f3ff","#6aa9ff","#2457c4","#0c2050","#bfe0ff"),("#f3dcff","#b070f2","#5e2bb0","#260f52","#e3b8ff"),("#ffd9b8","#f4513f","#9a1426","#3d0815","#ffb37a"),("#fffbd0","#ffcb3d","#c06f0a","#14204e","#7fe0ff")]
INK="#080b10"


def P(pts,f): return ("M"+" L".join("%.1f %.1f"%p for p in pts)+"Z",f)


def put(shapes,w=15):
    return "".join(f'<path d="{d}" fill="{INK}" stroke="{INK}" stroke-width="{w}" stroke-linejoin="round"/>' for d,_ in shapes)+"".join(f'<path d="{d}" fill="{f}" stroke="{f}" stroke-width=".7" stroke-linejoin="round"/>' for d,f in shapes)


def tone(m,nx,ny):
    l=(-.5*nx-.866*ny)                       # lit from above, a little from the left
    return mix(m[1],m[0],min(1,l*1.05)) if l>0 else mix(m[1],m[2],min(1,-l*1.1))


def bevel(out,inn,m,flip=1):
    s=[];n=len(out)
    for i in range(n):
        a,b,c,d=out[i],out[(i+1)%n],inn[(i+1)%n],inn[i]; ex,ey=b[0]-a[0],b[1]-a[1]; L=math.hypot(ex,ey)
        s.append(P([a,b,c,d],tone(m,flip*ey/L,-flip*ex/L)))
    return s


def poly(r,n,rot=0,c=(256,256),sy=1): return [(c[0]+r*math.sin(2*math.pi*i/n+rot),c[1]-r*sy*math.cos(2*math.pi*i/n+rot)) for i in range(n)]


def mir(s):
    out=[]
    for d,f in s:
        q=[];t=d[1:-1].split(" L")
        for p in t: x,y=map(float,p.split()); q.append((512-x,y))
        out.append(P(q,f))
    return out


def feather(x,y,a,L,w,m,k=0):
    """from (x,y) towards angle a: a ridge down the middle, light above it and dark below"""
    c,s=math.cos(a),math.sin(a); T=lambda u,v:(x+c*u+s*v,y-s*u+c*v)
    tip=T(L,-w*.55); hi=mix(m[0],m[1],.25+k*.12); lo=mix(m[1],m[2],.45+k*.10)
    return [P([T(0,-w*.5),T(L*.62,-w*.62),tip,T(0,0)],hi),P([T(0,0),tip,T(L*.72,w*.30),T(0,w*.5)],lo)]


def gem(x,y,r,c,sy=1.25):
    t,b,l,q=(x,y-r*sy),(x,y+r*sy),(x-r,y),(x+r,y); o=(x,y)
    return [P([t,o,l],mix(c,"#ffffff",.75)),P([t,q,o],mix(c,"#ffffff",.25)),P([l,o,b],c),P([o,q,b],mix(c,"#000000",.38))]


def crown(m,y,w,h,jewel,five=True):
    xs=[-1,-.5,0,.5,1] if five else [-1,0,1]; s=[]
    hs=[.72,.80,1.06,.80,.72] if five else [.8,1.06,.8]
    for i,(x,k) in enumerate(zip(xs,hs)):
        b=w/(len(xs)-.2); X=256+x*w*1.10; B=256+x*w*.84; top=(X,y-h*k)
        s+=[P([top,(B-b*.95,y),(B,y)],mix(m[0],m[1],.15)),P([top,(B,y),(B+b*.95,y)],mix(m[1],m[2],.5))]
    s+=[P([(256-w*1.0,y-4),(256+w*1.0,y-4),(256+w*.92,y+20),(256-w*.92,y+20)],m[1]),P([(256-w*.97,y+9),(256+w*.97,y+9),(256+w*.92,y+20),(256-w*.92,y+20)],m[2])]
    g=[]
    for x,k in zip(xs,hs): g+=gem(256+x*w*1.10,y-h*k,7.5,jewel,1.2)
    return s,g+gem(256,y+6,10,jewel,1)


def ball(n,r,cy=256):
    c=BALL[n]; base="#1b1a20" if n>8 else c; i=f"b{n}{int(r)}{cy}"; s=f'<clipPath id="{i}"><circle cx="256" cy="{cy}" r="{r}"/></clipPath><circle cx="256" cy="{cy}" r="{r+7}" fill="{INK}"/><g clip-path="url(#{i})"><rect width="512" height="512" fill="{base}"/>'
    if n>8: s+=f'<path d="M0 {cy-r*.56} Q256 {cy-r*.70} 512 {cy-r*.56} V{cy+r*.56} Q256 {cy+r*.70} 0 {cy+r*.56}Z" fill="{c}"/>'
    # shade in two steps, the light coming back from below, a bright edge above
    s+=f'<path fill-rule="evenodd" d="M0 0H512V512H0Z M{256-r*1.12-r*.10} {cy-r*.16} a{r*1.12} {r*1.12} 0 1 0 {r*2.24} 0 a{r*1.12} {r*1.12} 0 1 0 {-r*2.24} 0Z" fill="#000" opacity=".24"/>'
    s+=f'<path fill-rule="evenodd" d="M0 0H512V512H0Z M{256-r*1.13-r*.20} {cy-r*.30} a{r*1.13} {r*1.13} 0 1 0 {r*2.26} 0 a{r*1.13} {r*1.13} 0 1 0 {-r*2.26} 0Z" fill="#000" opacity=".22"/>'
    s+=f'<circle cx="256" cy="{cy}" r="{r-3}" fill="none" stroke="#fff" stroke-width="5" opacity=".28"/>'
    def arc(R,a,b,w): 
        A,B=math.radians(a),math.radians(b); p=lambda R,t:"%.1f %.1f"%(256+R*math.cos(t),cy-R*math.sin(t))
        return f'M{p(R,A)} A{R} {R} 0 0 1 {p(R,B)} L{p(R-w,B)} A{R-w} {R-w} 0 0 0 {p(R-w,A)}Z'
    s+=f'<path d="{arc(r*.90,158,112,r*.13)}" fill="#fff" opacity=".92"/><path d="{arc(r*.90,105,97,r*.13)}" fill="#fff" opacity=".92"/></g>'
    d=r*.62; s+=f'<circle cx="256" cy="{cy}" r="{d+5}" fill="#000" opacity=".30"/><circle cx="256" cy="{cy}" r="{d}" fill="#fff6dc"/><path d="M{256+d*.707} {cy-d*.707} A{d} {d} 0 0 1 {256-d*.707} {cy+d*.707} A{d*1.25} {d*1.25} 0 0 0 {256+d*.707} {cy-d*.707}Z" fill="#d9c793"/>'
    f=d*(1.62 if n<10 else 1.45); return s+f'<text x="{256-f*.035}" y="{cy+f*.345}" font-family="BC" font-size="{f:.0f}" font-style="italic" text-anchor="middle" fill="#15120f">{n}</text>'


def field(pts,m):
    l=[p for p in pts]; return put([P(l,m[3])],6)


def wings(n,m,x,y,spread,L,w,base=18):
    s=[]
    for i in reversed(range(n)):
        a=math.radians(base+spread*(n-1-i)); s+=feather(x-5*i,y+i*w*.80-(n-1)*w*.40,a,L*(1-.15*i),w,m,i)
    return s


def badge(n):     # a six-sided plate, its shoulders growing
    m=M[n-1]; s=""; k=[0,0,0,1,2,2,3,3,4,4][n-1]
    if k:
        w=wings(k,m,372,262,12,[0,104,122,140,152][k],[0,42,40,38,36][k],20); s+=put(mir(w))+put(w)
    if 3<=n<4:
        r=[P([(388,176),(428,196),(428,256),(388,256)],mix(m[0],m[1],.5)),P([(388,256),(428,256),(428,310),(388,336)],mix(m[1],m[2],.7))]; s+=put(mir(r))+put(r)
    R=168; out,inn=poly(R,6),poly(R-20,6); in2=poly(R-34,6)
    s+=put(bevel(out,inn,m))+put(bevel(inn,in2,(m[1],mix(m[1],m[2],.6),m[2]),-1),0)+field(in2,m)
    if n>=5:
        t=[P([(256,464),(256,412),(206,384),(206,412)],mix(m[1],m[0],.2)),P([(256,464),(306,412),(306,384),(256,412)],m[2])]; s+=put(t)
    if n>=8: c,g=crown(m,104,52+6*(n-8),50+7*(n-8),m[4],n>8); s+=put(c)+put(g,7)
    elif n>=4: s+=put(gem(256,94,18,m[4]),12)
    s+=ball(n,106)
    if n>=6: s+=put(gem(256,416,16,m[4]),11)
    return s


S = 768                                # drawn larger than it is kept
html = "<style>@font-face{font-family:BC;src:url(file:///%s/assets/fonts/BarlowCondensed-Bold.ttf)}body{margin:0;width:%dpx;font-size:0}</style>" % (GAME, S * 5)
html += "".join('<svg width="%d" height="%d" viewBox="0 0 512 512">%s</svg>' % (S, S, badge(n)) for n in range(1, 11))
os.makedirs(OUT, exist_ok=True)
open(OUT + "/ranks.html", "w", encoding="utf8").write(html)
subprocess.run([CHROME, "--headless=new", "--default-background-color=00000000", "--hide-scrollbars", "--window-size=%d,%d" % (S * 5, S * 2), "--allow-file-access-from-files",
                "--screenshot=%s/ranks.png" % OUT, "file:///%s/ranks.html" % OUT], capture_output=True, check=True)
im = Image.open(OUT + "/ranks.png").convert("RGBA")
for i in range(10):
    x, y = i % 5 * S, i // 5 * S
    im.crop((x, y, x + S, y + S)).resize((512, 512), Image.LANCZOS).save("%s/assets/ranks/%d.webp" % (GAME, i), quality=94, method=6)
