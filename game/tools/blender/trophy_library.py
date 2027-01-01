# Copyright (c) 2026 Bida Sim fork authors.
#
# trophy_library.py — the five cups of trophy.py as collections cup0..cup4 in one .blend.
#   blender -b --python tools/blender/trophy_library.py -- tools/blender/trophy.py <marks> <cups.blend>
# <marks>: what trophy_marks.py wrote.
import sys,os
T,M,OUT=sys.argv[sys.argv.index("--")+1:]
sys.argv=["b","--",M,OUT]
src=open(T,encoding="utf8").read(); src=src[:src.index("for which in WHICH or")]
exec(compile(src,T,"exec"))
for i in range(5):
    for ob in list(scene.collection.objects): scene.collection.objects.unlink(ob)
    MAKE[i](); bpy.context.view_layer.update()
    c=bpy.data.collections.new("cup%d"%i)
    for ob in list(scene.collection.objects):
        ob.matrix_world=Matrix.Scale(SCALE[i],4)@ob.matrix_basis.copy()
        scene.collection.objects.unlink(ob); c.objects.link(ob)
    c.use_fake_user=True; bpy.context.scene.collection.children.link(c); bpy.context.view_layer.update(); scene.collection.children.unlink(c)
for im in bpy.data.images:
    if im.filepath: im.pack()
bpy.data.libraries.write(OUT,set(bpy.data.collections),fake_user=True)
print("DONE cups")
