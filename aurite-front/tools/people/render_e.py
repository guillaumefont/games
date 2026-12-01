# Option E look: Marshal Dace at the briefing desk rendered offline (Cycles), same model as B
import sys; sys.path.insert(0, "/home/user/tools/people")
import bpy, math, bmesh
from mathutils import Vector, Quaternion, Matrix
import dace
from rigutil import *
bpy.ops.wm.read_factory_settings(use_empty=True)
ob, arm, info = dace.make(gender=1, age=.8, muscle=.62, weight=.6)
for o in list(bpy.data.objects):
    if o.name.startswith("collartrim"): bpy.data.objects.remove(o)
reset(arm)
for sd, sg in (("L", 1), ("R", -1)): rot_world(arm, "upperarm01." + sd, (0, 1, 0), sg * 55)
bpy.context.view_layer.update()
for sd, sg in (("L", 1), ("R", -1)):
    for bn, axis, ang in (("upperarm01." + sd, (1, 0, 0), -18), ("lowerarm01." + sd, (1, 0, 0), -50)):
        pb = arm.pose.bones[bn]; M = pb.matrix.to_3x3().normalized()
        R = Quaternion(Vector(axis), math.radians(ang)).to_matrix()
        pb.rotation_quaternion = pb.rotation_quaternion @ (M.inverted() @ R @ M).to_quaternion(); bpy.context.view_layer.update()
for sd, sg in (("L", 1), ("R", -1)):
    pb = arm.pose.bones["lowerarm02." + sd]; pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion((0, 1, 0), math.radians(sg * 75)); bpy.context.view_layer.update()
rot_world(arm, "head", (0, 0, 1), -8); rot_world(arm, "jaw", (1, 0, 0), 6)
bpy.context.view_layer.update()
B = arm.data.bones
wrist = arm.pose.bones["wrist.L"].head.copy()
sc = bpy.context.scene
def mat(name, col=None, emit=None, rough=.5, attr=False, sss=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    if attr:
        a = nt.nodes.new("ShaderNodeAttribute"); a.attribute_name = "Col"; nt.links.new(a.outputs[0], b.inputs["Base Color"])
    elif col: b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    if sss: b.inputs["Subsurface Weight"].default_value = sss; b.inputs["Subsurface Radius"].default_value = (.01, .004, .002)
    if emit: b.inputs["Emission Color"].default_value = emit; b.inputs["Emission Strength"].default_value = 1.5
    return m
vc = mat("vc", attr=True, rough=.55); skin = mat("skin", attr=True, rough=.45, sss=.25)
for o in sc.objects:
    if o.type == "MESH":
        o.data.materials.clear(); o.data.materials.append(skin if o == ob else vc)
# desk with a glowing map, wall, emblem
dz = wrist.z - .055
bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation((0, wrist.y - .05, dz - .45)) @ Matrix.Diagonal((1.8, .9, .9, 1)))
me = bpy.data.meshes.new("desk"); bm.to_mesh(me); desk = bpy.data.objects.new("desk", me); sc.collection.objects.link(desk); desk.data.materials.append(mat("deskm", (.04, .045, .05, 1), rough=.35))
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, wrist.y - .05, dz + .002)); top = bpy.context.object; top.scale = (1.6, .75, 1)
tm = bpy.data.materials.new("grid"); tm.use_nodes = True; nt = tm.node_tree; b = nt.nodes["Principled BSDF"]
tc = nt.nodes.new("ShaderNodeTexCoord"); mp = nt.nodes.new("ShaderNodeVectorMath"); mp.operation = "MULTIPLY"; mp.inputs[1].default_value = (14, 7, 1)
fr = nt.nodes.new("ShaderNodeVectorMath"); fr.operation = "FRACTION"; sp_ = nt.nodes.new("ShaderNodeSeparateXYZ")
nt.links.new(tc.outputs["UV"], mp.inputs[0]); nt.links.new(mp.outputs[0], fr.inputs[0]); nt.links.new(fr.outputs[0], sp_.inputs[0])
lx = nt.nodes.new("ShaderNodeMath"); lx.operation = "LESS_THAN"; lx.inputs[1].default_value = .05; nt.links.new(sp_.outputs[0], lx.inputs[0])
ly = nt.nodes.new("ShaderNodeMath"); ly.operation = "LESS_THAN"; ly.inputs[1].default_value = .05; nt.links.new(sp_.outputs[1], ly.inputs[0])
mx = nt.nodes.new("ShaderNodeMath"); mx.operation = "MAXIMUM"; nt.links.new(lx.outputs[0], mx.inputs[0]); nt.links.new(ly.outputs[0], mx.inputs[1])
mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.inputs["A"].default_value = (.03, .035, .25, 1); mix.inputs["B"].default_value = (.5, .85, 1, 1)
nt.links.new(mx.outputs[0], mix.inputs["Factor"]); nt.links.new(mix.outputs["Result"], b.inputs["Base Color"]); nt.links.new(mix.outputs["Result"], b.inputs["Emission Color"])
b.inputs["Emission Strength"].default_value = 1.2
top.data.materials.append(tm)
bpy.ops.mesh.primitive_plane_add(size=6, location=(0, .9, .5), rotation=(math.pi / 2, 0, 0)); wall = bpy.context.object; wall.data.materials.append(mat("wall", (.06, .05, .04, 1), rough=.8))
bpy.ops.mesh.primitive_torus_add(major_radius=.32, minor_radius=.025, location=(0, .85, B["head"].head_local.z + .25), rotation=(math.pi / 2, 0, 0))
bpy.context.object.data.materials.append(mat("emb", (1, .6, .2, 1), emit=(1, .55, .15, 1)))
# lights: warm key, blue rim, soft fill
def area(name, loc, rot, size, e, c):
    l = bpy.data.lights.new(name, "AREA"); l.size = size; l.energy = e; l.color = c
    o = bpy.data.objects.new(name, l); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = [math.radians(a) for a in rot]
area("key", (-1.2, -1.4, 1.4), (55, 0, -40), 1.0, 70, (1, .85, .65))
area("rim", (1.0, .8, 1.3), (-50, 0, 140), .6, 90, (.45, .65, 1))
area("fill", (.8, -1.8, .6), (75, 0, 25), 2, 12, (.8, .85, 1))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
h = B["head"].head_local.copy()
cam.location = (h.x - .45, h.y - 1.45, h.z + .02); cam.data.lens = 50
cam.rotation_euler = ((h + Vector((0, 0, -.16))) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.dof.use_dof = True; cam.data.dof.focus_distance = (h - cam.location).length; cam.data.dof.aperture_fstop = 2.8
w = bpy.data.worlds.new("w"); sc.world = w; w.color = (.01, .01, .015)
sc.render.engine = "CYCLES"; sc.cycles.samples = 64; sc.cycles.use_denoising = True
sc.render.resolution_x = 1280; sc.render.resolution_y = 720; sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - Punchy"
sc.render.filepath = sys.argv[-1]
bpy.ops.render.render(write_still=True)
