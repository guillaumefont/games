import sys; sys.path.insert(0, "/home/user/tools/people")
import bpy, math
import cast, export as X
from mathutils import Quaternion
from rigutil import *
bpy.ops.wm.read_factory_settings(use_empty=True)
WHO = sys.argv[sys.argv.index("--who") + 1]
ob, arm, info = cast.make(WHO)
for o in list(bpy.data.objects):
    if o.name.startswith("collartrim"): bpy.data.objects.remove(o)
# seated at the desk: upper arms down and a little forward, forearms forward onto the desk
reset(arm)
for sd, sg in (("L", 1), ("R", -1)):
    rot_world(arm, "upperarm01." + sd, (0, 1, 0), sg * 55)
    pb = arm.pose.bones["upperarm01." + sd]
bpy.context.view_layer.update()
for sd, sg in (("L", 1), ("R", -1)):
    # swing the upper arm forward and bend the elbow, in armature space, after the first rotation
    from mathutils import Quaternion, Vector
    for bn, axis, ang in (("upperarm01." + sd, (1, 0, 0), -18), ("lowerarm01." + sd, (1, 0, 0), -50)):
        pb = arm.pose.bones[bn]; M = pb.matrix.to_3x3().normalized()
        R = Quaternion(Vector(axis), math.radians(ang)).to_matrix()
        pb.rotation_quaternion = pb.rotation_quaternion @ (M.inverted() @ R @ M).to_quaternion()
        bpy.context.view_layer.update()
import look
for sd, sg in (("L", 1), ("R", -1)):
    for bn, ang in (("lowerarm02." + sd, 75), ("wrist." + sd, 0)):
        pb = arm.pose.bones[bn]; pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion((0, 1, 0), math.radians(sg * ang))
    bpy.context.view_layer.update()
if "--look" in sys.argv:
    look.render("/tmp/claude-0/-home-user/e284e236-ffe9-59cc-b96c-c80d850cee2e/scratchpad/cast/" + WHO + "_a.png", tuple(arm.data.bones["head"].head_local), .9, 20, -.05)
    look.render("/tmp/claude-0/-home-user/e284e236-ffe9-59cc-b96c-c80d850cee2e/scratchpad/cast/" + WHO + "_b.png", tuple(arm.data.bones["spine01"].head_local), 1.5, 35, .1)
    sys.exit()
X.thin_body(ob)
X.apply_pose_as_rest(arm)
X.face_shapes(ob, arm)
X.cut_bones(arm, X.KEEP_BRIEF)
body = X.join_all(arm, ob, WHO)
X.cut_below(body, arm.data.bones["spine03"].head_local.z - .14)
print("TRIS", sum(len(p.vertices) - 2 for p in body.data.polygons), "VERTS", len(body.data.vertices), "BONES", len(arm.data.bones))
print("WAIST", arm.data.bones["spine03"].head_local, "HEAD", arm.data.bones["head"].head_local)
X.export(sys.argv[-1], arm, body)
