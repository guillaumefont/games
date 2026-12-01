# Map infantry on the MakeHuman CC0 base: low poly, big readable heads, team paint marked by vertex alpha 0,
# glow marked by alpha 0.5, a cut-down skeleton and walk / idle / fire actions keyed by script.
import sys; sys.path.insert(0, "/home/user/tools/people")
import bpy, bmesh, math
from mathutils import Vector, Matrix, Quaternion
import mh
from chars import *
from rigutil import *
import export as X

TEAM = [1, 0, 1, 0.0]          # team paint (shader swaps in the team colour)
def glow(h): return hexc(h)[:3] + [0.5]

KEEP_UNIT = ["root", "spine01", "spine03", "spine05", "neck01", "head", "clavicle.L", "clavicle.R", "upperarm01.L", "upperarm01.R",
             "lowerarm01.L", "lowerarm01.R", "wrist.L", "wrist.R", "pelvis.L", "pelvis.R", "upperleg01.L", "upperleg01.R",
             "lowerleg01.L", "lowerleg01.R", "foot.L", "foot.R"]

def big_head(ob, arm, k=.32):
    pv = arm.data.bones["neck03"].head_local.copy()
    for v in ob.data.vertices:
        w = min(1.0, wsum(ob, v, HEADB))
        if w > 0: v.co = pv + (v.co - pv) * (1 + k * w)

def base(**mac):
    ob, arm, info = mh.build("body", **mac)
    big_head(ob, arm, .45)
    # bones follow the bigger head
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    pv = arm.data.edit_bones["neck03"].head.copy()
    for eb in arm.data.edit_bones:
        if any(eb.name.startswith(p) for p in HEADB) and eb.name not in ("neck02",):
            eb.head = pv + (eb.head - pv) * 1.45; eb.tail = pv + (eb.tail - pv) * 1.45
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob, arm, info

def skin_paint(ob, skin):
    paint(ob.data, [hexc(skin)] * len(ob.data.vertices))

def boxm(name, c, size, col, rot=None, bevel=.004, ob=None, kd=None, bone=None, arm=None):
    bm = bmesh.new()
    m = Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix()) @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(bm, size=1, matrix=m)
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, affect="EDGES")
    o = mesh_obj(name, bm, col)
    if bone: rigid_to(o, arm, bone)
    elif ob: skin_to_body(o, ob, kd)
    return o

def cylm(name, c, r1, r2, depth, col, rot=None, segs=10, ob=None, kd=None, bone=None, arm=None):
    bm = bmesh.new()
    m = Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix())
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=m)
    o = mesh_obj(name, bm, col)
    if bone: rigid_to(o, arm, bone)
    elif ob: skin_to_body(o, ob, kd)
    return o

def sphm(name, c, r, col, scale=(1, 1, 1), ob=None, kd=None, bone=None, arm=None, segs=10):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=max(4, segs // 2 + 1), radius=r, matrix=Matrix.Translation(c) @ Matrix.Diagonal((*scale, 1)))
    o = mesh_obj(name, bm, col)
    if bone: rigid_to(o, arm, bone)
    elif ob: skin_to_body(o, ob, kd)
    return o

def rigid_to(o, arm, bone):
    o.vertex_groups.clear(); vg = o.vertex_groups.new(name=bone); vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
    o.parent = arm; m = o.modifiers.new("rig", "ARMATURE"); m.object = arm

def helmet(ob, arm, kd, col, ec, grow=.012, low=.0, brim=0.0, name="helmet"):
    me = ob.data; B = arm.data.bones
    top = max(v.co.z for v in me.vertices if wsum(ob, v, HEADB) > .6)
    zb = ec.z + .02 - low
    ring = [v.co for v in me.vertices if abs(v.co.z - zb) < .006 and wsum(ob, v, HEADB) > .6]
    cx = (min(p.x for p in ring) + max(p.x for p in ring)) / 2; cy = (min(p.y for p in ring) + max(p.y for p in ring)) / 2
    rx = (max(p.x for p in ring) - min(p.x for p in ring)) / 2 + grow; ry = (max(p.y for p in ring) - min(p.y for p in ring)) / 2 + grow
    hz = top - zb + grow
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=9, radius=1, matrix=Matrix.Translation((cx, cy, zb)) @ Matrix.Diagonal((rx, ry, hz, 1)))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < zb - .001], context="VERTS")
    o = mesh_obj(name, bm, col)
    s = o.modifiers.new("thick", "SOLIDIFY"); s.thickness = .006; s.offset = 1
    rigid_to(o, arm, "head")
    if brim:
        cylm(name + "_rim", Vector((cx, cy, zb + .004)), rx + brim, rx + brim * .6, .012, col, segs=16, bone="head", arm=arm).scale = (1, 1, 1)
    return (cx, cy, zb, rx, ry, hz)

# ---------------- poses and actions ----------------
def turn(arm, bn, axis, deg):
    """Rotates a bone by deg about an armature-space axis, on top of its current pose (parents first)."""
    bpy.context.view_layer.update()
    pb = arm.pose.bones[bn]; M = pb.matrix.to_3x3().normalized()
    R = Quaternion(Vector(axis), math.radians(deg)).to_matrix()
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = pb.rotation_quaternion @ (M.inverted() @ R @ M).to_quaternion()

def key_all(arm, f):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=f); pb.keyframe_insert("location", frame=f)

def capture(arm, frames, fn, step):
    """Poses every frame with no action assigned (an assigned action would overwrite the pose on each update)."""
    arm.animation_data_create(); arm.animation_data.action = None
    mute = [(t, t.mute) for t in arm.animation_data.nla_tracks]
    for t, m in mute: t.mute = True
    out = []
    for f in range(0, frames + 1, step):
        reset(arm); fn(f / frames)
        out.append((f, {pb.name: (pb.rotation_quaternion.copy(), pb.location.copy()) for pb in arm.pose.bones}))
    for t, m in mute: t.mute = m
    return out

def write_keys(arm, act, poses):
    arm.animation_data.action = act
    for f, P in poses:
        for pb in arm.pose.bones:
            q, l = P[pb.name]; pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = q; pb.location = l
        key_all(arm, f)

def action(arm, name, frames, pose_at, step=2):
    poses = capture(arm, frames, pose_at, step)
    act = bpy.data.actions.new(name); write_keys(arm, act, poses)
    act.use_fake_user = True
    tr = arm.animation_data.nla_tracks.new(); tr.name = name; tr.strips.new(name, 0, act)
    arm.animation_data.action = None
    return act

X_ = (1, 0, 0); Y_ = (0, 1, 0); Z_ = (0, 0, 1)

def arms_down(arm, out=58):
    for sd, sg in (("L", 1), ("R", -1)): turn(arm, "upperarm01." + sd, Y_, sg * out)

def hold_rifle(arm, aim=0.0, kick=0.0):
    """Rifle across the chest (aim 0) or raised to the shoulder (aim 1). Right hand on the grip, left under the barrel."""
    arms_down(arm)
    turn(arm, "upperarm01.R", X_, -(25 + 35 * aim)); turn(arm, "upperarm01.R", Z_, 25 + 10 * aim)
    turn(arm, "lowerarm01.R", X_, -(70 - 25 * aim) + kick * 15)
    turn(arm, "upperarm01.L", X_, -(45 + 30 * aim)); turn(arm, "upperarm01.L", Z_, -(35 - 5 * aim))
    turn(arm, "lowerarm01.L", X_, -(55 - 15 * aim)); turn(arm, "lowerarm01.L", Z_, 30)
    if aim: turn(arm, "head", X_, -6 * aim); turn(arm, "spine05", Z_, 10 * aim)
    if kick: turn(arm, "spine05", X_, -4 * kick); turn(arm, "clavicle.R", X_, 6 * kick)

def walk(arm, t, stride=28, bob=.012, hunch=0.0, sway=4):
    a = math.sin(t * 2 * math.pi)
    turn(arm, "root", Z_, sway * a * .5)
    arm.pose.bones["root"].location = arm.pose.bones["root"].location  # keep
    for sd, sg in (("L", 1), ("R", -1)):
        ph = a * sg
        turn(arm, "upperleg01." + sd, X_, -stride * ph + (-hunch * .3))
        knee = max(0.0, math.sin(t * 2 * math.pi + (0 if sg > 0 else math.pi) + 1.4)) * 45 + 6 + hunch * .5
        turn(arm, "lowerleg01." + sd, X_, knee)
        turn(arm, "foot." + sd, X_, -max(0, ph) * 10)
    if hunch: turn(arm, "spine05", X_, hunch * .5); turn(arm, "spine03", X_, hunch); turn(arm, "head", X_, -hunch * 1.1)
    turn(arm, "spine03", Z_, -sway * a)
    pb = arm.pose.bones["root"]; M = pb.bone.matrix_local.to_3x3()
    pb.location = M.inverted() @ Vector((0, 0, -bob * abs(math.cos(t * 2 * math.pi))))

def idle(arm, t, hunch=0.0):
    b = math.sin(t * 2 * math.pi)
    turn(arm, "upperleg01.L", X_, -4 - hunch * .3); turn(arm, "upperleg01.R", X_, 3 - hunch * .3)
    turn(arm, "lowerleg01.L", X_, 6 + hunch * .5); turn(arm, "lowerleg01.R", X_, 4 + hunch * .5)
    if hunch: turn(arm, "spine05", X_, hunch * .5); turn(arm, "spine03", X_, hunch); turn(arm, "head", X_, -hunch * 1.1)
    turn(arm, "spine01", X_, 1.5 * b); turn(arm, "head", Z_, 6 * math.sin(t * 2 * math.pi + 1))

def finish_unit(arm, body, name, out, target_tris):
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.parent == arm:
            for m in list(o.modifiers):
                if m.type == "SOLIDIFY": X.apply_one(o, m.name)
    X.cut_bones(arm, KEEP_UNIT)
    body = X.join_all(arm, body, name)
    n = sum(len(p.vertices) - 2 for p in body.data.polygons)
    if n > target_tris:
        d = body.modifiers.new("dec", "DECIMATE"); d.ratio = target_tris / n
        bpy.context.view_layer.objects.active = body
        rig = body.modifiers["rig"]; body.modifiers.move(len(body.modifiers) - 1, 0)
        X.apply_one(body, "dec")
    import os
    if os.environ.get("LOOK"):
        import look
        ad = arm.animation_data; ad.use_nla = False
        paths = []
        for an, fr in (("idle-loop", 0), ("walk-loop", 6), ("aim-loop", 0)):
            ad.action = bpy.data.actions[an]; bpy.context.scene.frame_set(fr)
            print("LOOKDBG", an, [round(x, 3) for x in arm.pose.bones["gun"].matrix.translation] if "gun" in arm.pose.bones else "-", len(ad.action.fcurves) if hasattr(ad.action, "fcurves") else "layered")
            pth = os.environ["LOOK"] + "_%s.png" % an; paths.append(pth)
            look.render(pth, (0, 0, .0), 4.2, 35, dz=2.6, res=(420, 520), lens=50)
        ad.action = None; ad.use_nla = True
    print("UNIT", name, "TRIS", sum(len(p.vertices) - 2 for p in body.data.polygons), "BONES", len(arm.data.bones))
    bpy.ops.object.select_all(action="DESELECT"); arm.select_set(True); body.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_skins=True, export_morph=False,
        export_animations=True, export_animation_mode="NLA_TRACKS", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_texcoords=False, export_apply=False, export_yup=True, export_frame_step=1)
    return body

# ---------------- two-handed weapons with IK ----------------
def add_gun_bone(arm, at, fwd=Vector((0, -1, 0)), parent="spine05", name="gun"):
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones.new(name); eb.head = at; eb.tail = at + fwd * .2; eb.roll = 0
    eb.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    KEEP_UNIT.append(name) if name not in KEEP_UNIT else None

def hand_ik(arm, grips, poles):
    """grips: {"R": local offset in the gun bone, "L": ...}; poles: armature-space points the elbows point at."""
    made = []
    for sd, off in grips.items():
        t = bpy.data.objects.new("ik" + sd, None); bpy.context.scene.collection.objects.link(t)
        t.parent = arm; t.parent_type = "BONE"; t.parent_bone = "gun"
        t.location = off   # in the bone's tail space (Blender BONE parenting)
        p = bpy.data.objects.new("pole" + sd, None); bpy.context.scene.collection.objects.link(p)
        p.parent = arm; p.location = poles[sd]
        c = arm.pose.bones["lowerarm02." + sd].constraints.new("IK")
        c.target = t; c.pole_target = p; c.pole_angle = math.radians(-90); c.chain_count = 4
        made += [t, p]
    return made

def bake_actions(arm, specs):
    """specs: [(name, frames, fn(t), step)]: fn poses the free bones (legs, spine, gun) and IK places the arms; baked to keys."""
    sc = bpy.context.scene
    for name, frames, fn, step in specs:
        poses = capture(arm, frames, fn, step)
        src = bpy.data.actions.new(name + "_src"); write_keys(arm, src, poses)
        sc.frame_start = 0; sc.frame_end = frames
        bpy.context.view_layer.objects.active = arm; arm.select_set(True)
        bpy.ops.object.mode_set(mode="POSE"); bpy.ops.pose.select_all(action="SELECT")
        bpy.ops.nla.bake(frame_start=0, frame_end=frames, step=1, only_selected=False, visual_keying=True, clear_constraints=False,
                         use_current_action=False, bake_types={"POSE"})
        bpy.ops.object.mode_set(mode="OBJECT")
        act = arm.animation_data.action; act.name = name; act.use_fake_user = True
        tr = arm.animation_data.nla_tracks.new(); tr.name = name; tr.strips.new(name, 0, act)
        arm.animation_data.action = None
        bpy.data.actions.remove(src)
    for pb in arm.pose.bones:
        for c in list(pb.constraints): pb.constraints.remove(c)
    for o in list(bpy.data.objects):
        if o.type == "EMPTY": bpy.data.objects.remove(o)
