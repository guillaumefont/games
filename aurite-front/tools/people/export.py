# Bakes a character for Godot: optional rest pose, face shape keys, bones cut to a game set, one joined mesh, .glb
import bpy, math
from mathutils import Vector
from rigutil import *

KEEP_BRIEF = ["root", "spine05", "spine04", "spine03", "spine02", "spine01", "neck01", "neck02", "neck03", "head", "eye.L", "eye.R",
              "clavicle.L", "clavicle.R", "shoulder01.L", "shoulder01.R", "upperarm01.L", "upperarm01.R", "upperarm02.L", "upperarm02.R",
              "lowerarm01.L", "lowerarm01.R", "lowerarm02.L", "lowerarm02.R", "wrist.L", "wrist.R",
              "pelvis.L", "pelvis.R", "upperleg01.L", "upperleg01.R", "upperleg02.L", "upperleg02.R", "lowerleg01.L", "lowerleg01.R",
              "lowerleg02.L", "lowerleg02.R", "foot.L", "foot.R"]

def meshes(arm): return [o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm]

def apply_pose_as_rest(arm):
    for o in meshes(arm):
        for m in list(o.modifiers):
            if m.type == "SOLIDIFY": apply_one(o, m.name)
        apply_one(o, "rig")
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE"); bpy.ops.pose.select_all(action="SELECT"); bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in meshes(arm):
        m = o.modifiers.new("rig", "ARMATURE"); m.object = arm

def apply_one(o, name):
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_apply(modifier=name)

def bake_shape(body, arm, name, pose_fn):
    reset(arm); pose_fn(); bpy.context.view_layer.update()
    with bpy.context.temp_override(object=body, active_object=body):
        bpy.ops.object.modifier_apply_as_shapekey(keep_modifier=True, modifier="rig")
    body.data.shape_keys.key_blocks[-1].name = name
    reset(arm)

def face_shapes(body, arm):
    if body.data.shape_keys is None: body.shape_key_add(name="Basis")
    bake_shape(body, arm, "open", lambda: rot_world(arm, "jaw", (1, 0, 0), 16))
    bake_shape(body, arm, "wide", lambda: (move_world(arm, "oris04.L", (.008, .002, .003)), move_world(arm, "oris04.R", (-.008, .002, .003))))
    bake_shape(body, arm, "round", lambda: [move_world(arm, b, v) for b, v in [("oris04.L", (-.007, -.004, 0)), ("oris04.R", (.007, -.004, 0)), ("oris06.L", (-.004, -.006, 0)), ("oris06.R", (.004, -.006, 0)), ("oris02", (0, -.006, 0)), ("oris06", (0, -.006, 0))]])
    bake_shape(body, arm, "blink", lambda: [move_world(arm, b, v) for b, v in [("orbicularis03.L", (0, 0, -.0075)), ("orbicularis03.R", (0, 0, -.0075)), ("orbicularis04.L", (0, 0, .0015)), ("orbicularis04.R", (0, 0, .0015))]])

def cut_bones(arm, keep):
    keep = set(keep); bones = arm.data.bones
    def target(bn):
        b = bones[bn]
        while b and b.name not in keep: b = b.parent
        return b.name if b else "root"
    for o in meshes(arm):
        for vg in list(o.vertex_groups):
            if vg.name in keep or vg.name not in bones: continue
            t = target(vg.name); tg = o.vertex_groups.get(t) or o.vertex_groups.new(name=t)
            for v in o.data.vertices:
                for g in v.groups:
                    if g.group == vg.index: tg.add([v.index], g.weight, "ADD")
            o.vertex_groups.remove(vg)
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    for eb in list(arm.data.edit_bones):
        if eb.name not in keep: arm.data.edit_bones.remove(eb)
    bpy.ops.object.mode_set(mode="OBJECT")

def join_all(arm, body, name):
    for o in meshes(arm):
        for m in list(o.modifiers):
            if m.type in ("SOLIDIFY",): apply_one(o, m.name)
    objs = meshes(arm)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = name
    mat = bpy.data.materials.new(name + "_vc"); mat.use_nodes = True
    nt = mat.node_tree; bsdf = nt.nodes["Principled BSDF"]; ca = nt.nodes.new("ShaderNodeVertexColor"); ca.layer_name = "Col"
    nt.links.new(ca.outputs[0], bsdf.inputs["Base Color"])
    body.data.materials.clear(); body.data.materials.append(mat)
    for p in body.data.polygons: p.material_index = 0
    # one colour layer only: objects without one join as black, so every part was painted
    body.data.color_attributes.active_color = body.data.color_attributes["Col"]
    return body

def export(path, arm, body):
    bpy.ops.object.select_all(action="DESELECT"); arm.select_set(True); body.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_skins=True, export_morph=True,
        export_morph_normal=False, export_animations=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_texcoords=False, export_apply=False, export_yup=True)

def cut_below(body, z):
    """Drops what the desk always hides (legs): every face whose vertices all sit below z."""
    import bmesh
    bm = bmesh.new(); bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < z for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(body.data); bm.free()

def thin_body(body, ratio=.3):
    """Fewer vertices below the head (the face keeps its detail for the mouth and eye shapes)."""
    from chars import wsum, HEADB
    vg = body.vertex_groups.new(name="_thin")
    for v in body.data.vertices:
        vg.add([v.index], 0.0 if wsum(body, v, HEADB) > .3 else 1.0, "REPLACE")
    d = body.modifiers.new("thin", "DECIMATE"); d.ratio = ratio; d.vertex_group = "_thin"; d.vertex_group_factor = 1.0
    body.modifiers.move(len(body.modifiers) - 1, 0)
    apply_one(body, "thin")
    body.vertex_groups.remove(body.vertex_groups["_thin"])
