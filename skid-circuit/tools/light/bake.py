#!/usr/bin/env python3
"""Bakes the light round each circuit (scripts/bake.gd reads it) with Blender's path tracer.

    pip install bpy embreex numpy pillow
    xvfb-run godot --path . --rendering-method gl_compatibility --script tools/light/export.gd -- --unbaked --day DIR [ids]
    python3 tools/light/bake.py DIR [ids]          the circuits (about a minute and a half each on four cores)
    python3 tools/light/bake.py DIR --kinds        the scenery's own shading, per theme

Run it again after changing a circuit's shape, its scenery or its colours (tests/light_test.gd says when).
The raw light is kept in DIR/<id>.npz: with --compose only the pictures are made again from it.
"""
import json, os, sys, time
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "light")
SUN_PX = 4.0  # pixels a metre: the sun's shadows
KEEP = 0.75  # of that, what the game gets: 3 pixels a metre is as sharp as the shadows are, at half the download
SKY_PX = 1.0  # and the light from everywhere else, which is soft
SUN_SIZE = 2.6  # degrees across: wider than the real one, so tall trees' shadows go soft
SKY_TOP = 1.6  # Bake.SKY_TOP
SUN_TOP = 1.25  # the sun picture's white, times flat sunlit ground
BOUNCE = 1.7  # the light off sunlit things, times the real amount
SUN_POWER = 2.4  # the sun's light on flat ground, times the open sky's
DEEPER = 1.5


def meshes(folder, name, listed):
    raw = np.fromfile(os.path.join(folder, name), np.uint8)
    for m in listed:
        n = m["n"]
        v = raw[m["at"]:m["at"] + n * 12].view(np.float32).reshape(-1, 3)
        c = raw[m["at"] + n * 12:m["at"] + n * 28].view(np.float32).reshape(-1, 4)[:, :3] if m["colours"] else np.full((n, 3), 0.6)
        yield v, c


def lin(c):
    return np.where(c < 0.04045, c / 12.92, ((np.maximum(c, 0) + 0.055) / 1.055) ** 2.4)


def dist_to_road(d, px):
    """Each pixel's distance to the centreline."""
    from scipy.spatial import cKDTree
    x, y, w, h = d["rect"]
    nx, ny = round(w * px), round(h * px)
    gx = x + (np.arange(nx) + 0.5) * w / nx
    gy = y + (np.arange(ny) + 0.5) * h / ny
    line = np.array(d["line"])[:, :2]
    return cKDTree(line).query(np.stack(np.meshgrid(gx, gy), -1).reshape(-1, 2))[0].reshape(ny, nx)


# ---------------------------------------------------------------------------------------
# The circuits

def bake(folder, name):
    import bpy
    d = json.load(open(f"{folder}/{name}.json"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    cy = sc.cycles
    cy.device = "CPU"
    cy.use_adaptive_sampling = False
    cy.sample_clamp_indirect = 4.0

    def material(label, colour=None, through=0.0, picture=None):
        m = bpy.data.materials.new(label)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
        if picture is not None:
            src = nt.nodes.new("ShaderNodeTexImage")
            src.image = picture
        elif colour is None:
            src = nt.nodes.new("ShaderNodeVertexColor")
            src.layer_name = "Col"
        else:
            src = nt.nodes.new("ShaderNodeRGB")
            src.outputs[0].default_value = (*colour, 1)
        nt.links.new(src.outputs[0], dif.inputs[0])
        last = dif
        if through:
            tr = nt.nodes.new("ShaderNodeBsdfTranslucent")
            nt.links.new(src.outputs[0], tr.inputs[0])
            last = nt.nodes.new("ShaderNodeMixShader")
            last.inputs[0].default_value = through
            nt.links.new(dif.outputs[0], last.inputs[1])
            nt.links.new(tr.outputs[0], last.inputs[2])
        nt.links.new(last.outputs[0], out.inputs[0])
        return m

    painted = material("painted")
    leaf = material("leaf", (0.16, 0.34, 0.07), 0.5)
    built = []
    for k, (v, c) in enumerate(meshes(folder, name + ".bin", d["meshes"])):
        me = bpy.data.meshes.new(f"m{k}")
        n = len(v)
        co = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)
        me.vertices.add(n)
        me.vertices.foreach_set("co", co.ravel())
        me.loops.add(n)
        me.loops.foreach_set("vertex_index", np.arange(n))
        me.polygons.add(n // 3)
        me.polygons.foreach_set("loop_start", np.arange(0, n, 3))
        me.update(calc_edges=True)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        col.data.foreach_set("color", np.concatenate([lin(np.clip(c, 0, 0.92)), np.ones((n, 1))], 1).astype(np.float32).ravel())
        built.append(me)
    flip = np.array([[1, 0, 0, 0], [0, 0, -1, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])  # the game's axes to Blender's
    back = np.linalg.inv(flip)
    from mathutils import Matrix
    for t in d["things"]:
        me = built[t["mesh"]]
        if not me.materials:
            me.materials.append(leaf if t["kind"] == "leaves" else painted)
        for x in t["xf"]:
            ob = bpy.data.objects.new("o", me)
            sc.collection.objects.link(ob)
            ob.matrix_world = Matrix((flip @ np.array(x + [0, 0, 0, 1.0]).reshape(4, 4) @ back).tolist())

    tall = []
    for mesh, at, size, turn in canopy(d, sorted({t["mesh"] for t in d["things"] if t["kind"] == d["casts"]})):
        ob = bpy.data.objects.new("o", built[mesh])
        sc.collection.objects.link(ob)
        ob.matrix_world = Matrix.Translation((at[0], -at[1], 0)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(size, 4)
        tall.append(ob)

    # the ground: one sheet, its colours for the light it throws back
    x, y, w, h = d["rect"]
    far = dist_to_road(d, 1.0)
    pic = np.empty(far.shape + (4,), np.float32)
    pic[...] = (*d["grass"], 1)
    pic[far < d["half"] + 3.5, :3] = d["sand"]
    pic[far < d["half"], :3] = d["road"]
    img = bpy.data.images.new("ground", far.shape[1], far.shape[0], float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(pic[::-1].ravel())
    bpy.ops.mesh.primitive_plane_add(size=1, location=(x + w / 2, -(y + h / 2), 0))
    plane = bpy.context.object
    plane.scale = (w, h, 1)
    ground = material("ground", picture=img)
    plane.data.materials.append(ground)

    sun = bpy.data.lights.new("sun", "SUN")
    sun.angle = np.radians(SUN_SIZE)
    so = bpy.data.objects.new("sun", sun)
    sc.collection.objects.link(so)
    from mathutils import Vector
    way = Vector((d["sun"][0], -d["sun"][1], -1.0))
    so.rotation_euler = way.to_track_quat("-Z", "Y").to_euler()
    world = bpy.data.worlds.new("sky")
    sc.world = world
    world.use_nodes = True
    sky = world.node_tree.nodes["Background"]
    sky.inputs[0].default_value = (1, 1, 1, 1)

    def shoot(px, samples, sun_on, sky_on, passes, bounces):
        nx, ny = round(w * px), round(h * px)
        im = bpy.data.images.new("bake", nx, ny, float_buffer=True)
        im.colorspace_settings.name = "Non-Color"
        node = ground.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = im
        ground.node_tree.nodes.active = node
        sun.energy = np.pi * way.length if sun_on else 0.0  # flat sunlit ground = 1
        sky.inputs[1].default_value = 1.0 if sky_on else 0.0
        cy.samples = samples
        cy.max_bounces = cy.diffuse_bounces = cy.transmission_bounces = bounces
        for o in sc.objects:
            o.select_set(o == plane)
        bpy.context.view_layer.objects.active = plane
        bpy.ops.object.bake(type="DIFFUSE", pass_filter=passes, margin=0, use_clear=True)
        a = np.empty(nx * ny * 4, np.float32)
        im.pixels.foreach_get(a)
        ground.node_tree.nodes.remove(node)
        bpy.data.images.remove(im)
        return a.reshape(ny, nx, 4)[::-1, :, :3]

    t0 = time.time()
    raw = {}
    raw["sun"] = shoot(SUN_PX, 24, True, False, {"DIRECT"}, 0)[..., 0]
    t1 = time.time()
    for ob in tall:
        ob.hide_render = True  # they take the sun, not the sky: their shade stays open and easy to read
    raw["sky"] = shoot(SKY_PX, 160, False, True, {"DIRECT", "INDIRECT"}, 3)
    t2 = time.time()
    for ob in tall:
        ob.hide_render = False
    raw["bounce"] = shoot(SKY_PX, 160, True, False, {"INDIRECT"}, 3)
    np.savez(f"{folder}/{name}.npz", **{k: v.astype(np.float16) for k, v in raw.items()})
    print(f"{name}: sun {t1 - t0:.0f} s, sky {t2 - t1:.0f} s, bounce {time.time() - t2:.0f} s, sun mean {raw['sun'].mean():.2f}, sky {raw['sky'].mean((0, 1))}, bounce {raw['bounce'].mean((0, 1))}", flush=True)


def canopy(d, crowns):
    """Tall trees nobody sees, whose shadows lie on the road, in groves a few dozen metres long with open sun between
    them. d["canopy"]: the share of the lap they line. Crowns of leaves ("leaves") hang so that their shadow falls on
    the road; anything with a foot (d["casts"]) stands beside it, on the sun's side, or its shadow would start at
    nothing in mid road. Gives (mesh, where it stands, its scale, its turn)."""
    share = d.get("canopy", 0.0)
    if not share or not crowns:
        return []
    rng = np.random.default_rng(sum(map(ord, d["id"])))
    line = np.array(d["line"])
    sun = np.array(d["sun"])
    step = np.linalg.norm(np.roll(line[:, :2], -1, 0) - line[:, :2], axis=1)
    out = []
    i, left, shady = 0, 18.0, False
    while i < len(line):
        left -= step[i]
        if left < 0:
            shady = not shady
            left = rng.uniform(26, 48) * (1.0 if shady else (1 - share) / share)
        # a bridge is lit live, so nothing may fall on it or start at its foot
        near = line[np.arange(i - 4, i + 5) % len(line), 3]
        if shady and not near.any():
            along = np.roll(line[:, :2], -1, 0)[i] - line[i, :2]
            along /= max(np.linalg.norm(along), 1e-6)
            side = np.array([-along[1], along[0]])
            if d["casts"] != "leaves":
                if side @ sun > 0:
                    side = -side
                for k in range(rng.poisson(step[i] / 5.0)):
                    at = line[i, :2] + along * rng.uniform(0, step[i]) + side * (d["wall"] + rng.uniform(5, 17))
                    if np.linalg.norm(line[:, :2] - at, axis=1).min() > d["wall"] + 3:
                        out.append((crowns[rng.integers(len(crowns))], at, rng.uniform(1.4, 2.1), rng.uniform(0, 2 * np.pi)))
                i += 1
                continue
            for k in range(rng.poisson(step[i] / 4.0)):
                off = rng.uniform(-1, 1) * (d["half"] + 5.0)
                size = rng.uniform(1.0, 1.7)
                at = line[i, :2] + along * rng.uniform(0, step[i]) + side * off
                out.append((crowns[rng.integers(len(crowns))], at - sun * 6.9 * size, size, rng.uniform(0, 2 * np.pi)))
        i += 1
    return out


def relief(d, px):
    """How much more or less sun the lie of the land catches beside the road: soft swells and hollows."""
    from scipy.ndimage import gaussian_filter
    far = dist_to_road(d, px)
    rng = np.random.default_rng(sum(map(ord, d["id"].split("-")[0])))
    hgt = np.zeros(far.shape)
    for size, tall in ((8.0, 1.1), (3.0, 0.3)):  # m: how broad, how high
        n = gaussian_filter(rng.standard_normal(far.shape), size * px)
        hgt += n / n.std() * tall
    beside = np.clip((far - d["wall"] + 1.0) / 6.0, 0, 1)
    hgt *= beside * beside * (3 - 2 * beside)
    # the road lies on a low bank: its edge falls away into a shallow ditch, the grass climbs to the barrier
    out = far - d["half"]
    hgt += np.interp(out, [0.6, 2.6, d["wall"] - d["half"] + 1.5, d["wall"] - d["half"] + 9], [0, -0.32, 0.25, 0])
    hgt = gaussian_filter(hgt, 0.5 * px)
    gy, gx = np.gradient(hgt, 1.0 / px)
    s = d["sun"]
    # flat ground catches cos; the normal is (-gx, 1, -gy), the way to the sun (-sx, 1, -sy)
    return np.clip((1 + gx * s[0] + gy * s[1]) / np.sqrt(1 + gx ** 2 + gy ** 2), 0.25, 1.7)


def compose(folder, name):
    from scipy.ndimage import gaussian_filter
    d = json.load(open(f"{folder}/{name}.json"))
    raw = np.load(f"{folder}/{name}.npz")
    sun = np.clip(raw["sun"].astype(np.float32), 0, 1)
    sun = gaussian_filter(sun, 0.6) * relief(d, SUN_PX)
    sky = raw["sky"].astype(np.float32)
    # a share of the light off sunlit things, in the open sky's terms (the sky's own part keeps `shade`'s colour)
    bounce = raw["bounce"].astype(np.float32) * SUN_POWER * BOUNCE
    # deep shade a little deeper than it is, but never black: the road under a bridge has to read
    sky = np.maximum(np.clip(sky, 0, 1) ** DEEPER, 0.3)
    both = np.stack([gaussian_filter(np.clip(sky[..., k] + bounce[..., k], 0, 4), 0.7) for k in range(3)], -1)
    os.makedirs(OUT, exist_ok=True)
    to8 = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    small = to8(sun / SUN_TOP).resize((round(sun.shape[1] * KEEP), round(sun.shape[0] * KEEP)), Image.LANCZOS).convert("RGB")
    small.save(f"{OUT}/{name}_sun.webp", quality=82, method=6)
    to8(np.sqrt(both / SKY_TOP)).save(f"{OUT}/{name}_sky.webp", quality=92, method=6)
    note = os.path.join(HERE, "scenes.json")
    scenes = json.load(open(note)) if os.path.exists(note) else {}
    scenes[name] = d["print"]
    json.dump(scenes, open(note, "w"), indent=0, sort_keys=True)
    print(name, *[os.path.getsize(f"{OUT}/{name}_{k}.webp") // 1024 for k in ("sun", "sky")], "KB", flush=True)


# ---------------------------------------------------------------------------------------
# The scenery's shapes on their own: how open each corner is

def shade_kinds(folder, theme):
    from embreex import rtcore_scene as rtcs
    from embreex.mesh_construction import TriangleMesh
    out = bytearray()
    rng = np.random.default_rng(3)
    for k in json.load(open(f"{folder}/{theme}.kinds.json")):
        vals = []
        for v, _ in meshes(folder, theme + ".kinds.bin", k["meshes"]):
            tri = v.reshape(-1, 3, 3)
            scene = rtcs.EmbreeScene()
            TriangleMesh(scene, tri.astype(np.float32))
            n = np.cross(tri[:, 2] - tri[:, 0], tri[:, 1] - tri[:, 0])
            n = np.repeat(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9), 3, 0)
            p = v * 0.97 + np.repeat(tri.mean(1), 3, 0) * 0.03 + n * 0.02
            reach = 0.45 * np.ptp(v, axis=0).max()
            N = 192
            r = rng.standard_normal((len(p), N, 3))
            r = r / np.linalg.norm(r, axis=2, keepdims=True) + n[:, None] * 1.001
            r /= np.linalg.norm(r, axis=2, keepdims=True)
            o = np.repeat(p, N, 0).astype(np.float32)
            t = scene.run(o, r.reshape(-1, 3).astype(np.float32), query="DISTANCE").reshape(len(p), N)
            near = np.clip(1 - t / reach, 0, 1)
            low = np.where(r[..., 1] < 0, 0.35, 0.0)  # the ground's light is dimmer than the sky's
            vals.append(np.clip(1 - np.maximum(near, low).mean(1), 0, 1))
        a = np.concatenate(vals)
        a = np.clip((a - np.percentile(a, 1)) / (np.percentile(a, 97) - np.percentile(a, 1) + 1e-6), 0, 1)
        a = 0.3 + 0.7 * a
        b = (a * 255).astype(np.uint8).tobytes()
        out += k["kind"].encode().ljust(12, b"\0") + len(b).to_bytes(4, "little") + b
        print(theme, k["kind"], len(b), "mean", round(float(a.mean()), 2), flush=True)
    out += bytes(-len(out) % 512 + 512)
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(np.frombuffer(bytes(out), np.uint8).reshape(-1, 512)).save(f"{OUT}/{theme}_kinds.png")


if __name__ == "__main__":
    folder = sys.argv[1]
    flags = [a for a in sys.argv[2:] if a.startswith("--")]
    ids = [a for a in sys.argv[2:] if not a.startswith("--")]
    every = sorted(f[:-5] for f in os.listdir(folder) if f.endswith(".json"))
    if "--kinds" in flags:
        for t in ids or [k[:-6] for k in every if k.endswith(".kinds")]:
            shade_kinds(folder, t)
    else:
        for k in ids or [k for k in every if not k.endswith(".kinds")]:
            if "--compose" not in flags and not ("--missing" in flags and os.path.exists(f"{folder}/{k}.npz")):
                bake(folder, k)
            compose(folder, k)
