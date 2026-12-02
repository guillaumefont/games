"""Adds expression shapes to a built speaker (godot/art/people/<who>.glb) without Blender: brow_up, frown and smile,
as morph targets written straight into the GLB (pygltflib + numpy). Run after build_cast.py / build_dace.py:

  python face_extra.py ../../godot/art/people/roe.glb [more.glb ...]

The face is found from the skeleton (head and eye joints) and the skin by its vertex colour, so a cap brim, glasses
or hair near the brows stay where they are. Re-running replaces the three shapes."""
import sys, numpy as np
from pygltflib import GLTF2, Accessor, BufferView

NEW = ["brow_up", "frown", "smile"]


def read(g, blob, i):
    a = g.accessors[i]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a.type]
    dt = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}[a.componentType]
    out = np.zeros((a.count, n), dt)
    if a.bufferView is not None:
        bv = g.bufferViews[a.bufferView]; isz = np.dtype(dt).itemsize * n
        stride = bv.byteStride or isz; off = (bv.byteOffset or 0) + (a.byteOffset or 0)
        raw = np.frombuffer(blob, np.uint8, stride * (a.count - 1) + isz, off)
        idx = np.arange(a.count)[:, None] * stride + np.arange(isz)[None, :]
        out = raw[idx].copy().view(dt).reshape(a.count, n)
    if a.sparse:
        s = a.sparse; ibv = g.bufferViews[s.indices.bufferView]; vbv = g.bufferViews[s.values.bufferView]
        idt = {5123: np.uint16, 5121: np.uint8, 5125: np.uint32}[s.indices.componentType]
        ii = np.frombuffer(blob, idt, s.count, (ibv.byteOffset or 0) + (s.indices.byteOffset or 0))
        vv = np.frombuffer(blob, dt, s.count * n, (vbv.byteOffset or 0) + (s.values.byteOffset or 0)).reshape(s.count, n)
        out[ii] = vv
    if a.normalized and dt != np.float32: out = out.astype(np.float32) / np.iinfo(dt).max
    return out


def joint_pos(g, blob, name):
    sk = g.skins[0]; names = [g.nodes[j].name for j in sk.joints]
    IB = read(g, blob, sk.inverseBindMatrices).reshape(-1, 4, 4)
    return np.linalg.inv(IB[names.index(name)].T)[:3, 3], names


def build(path):
    g = GLTF2().load(path); blob = bytearray(g.binary_blob())
    mesh = g.meshes[0]; p = mesh.primitives[0]
    names_t = list((mesh.extras or {}).get("targetNames", []))
    P = read(g, blob, p.attributes.POSITION)
    J = read(g, blob, p.attributes.JOINTS_0); W = read(g, blob, p.attributes.WEIGHTS_0)
    C = read(g, blob, p.attributes.COLOR_0)[:, :3] if p.attributes.COLOR_0 is not None else np.ones((len(P), 3))
    head, jn = joint_pos(g, blob, "head"); eL, _ = joint_pos(g, blob, "eye.L"); eR, _ = joint_pos(g, blob, "eye.R")
    hw = ((J == jn.index("head")) * W).sum(1)
    ey, ez = eL[1], eL[2]; ex = abs(eL[0])
    # the skin: the colour of the cheeks under the eyes
    cheek = (hw > .5) & (np.abs(P[:, 1] - (ey - .03)) < .01) & (P[:, 2] > ez) & (np.abs(np.abs(P[:, 0]) - ex) < .015)
    skin = np.median(C[cheek], 0) if cheek.any() else np.array([.8, .6, .5])
    is_skin = np.linalg.norm(C - skin, axis=1) < .12
    face = (hw > .5) & is_skin & (P[:, 2] > ez - .02)
    D = {}
    # brows up: a band above the eyes, most at the brow line, fading up the forehead
    h = P[:, 1] - ey
    band = np.exp(-((h - .024) / .012) ** 2) * (np.abs(P[:, 0]) < ex + .035)
    D["brow_up"] = np.zeros_like(P); D["brow_up"][:, 1] = .011 * band * face
    D["brow_up"][:, 2] = .0015 * band * face
    # frown: the inner brows down and together, a little forward
    inner = band * np.clip(1 - np.abs(P[:, 0]) / (ex + .01), 0, 1) * face
    D["frown"] = np.zeros_like(P)
    D["frown"][:, 1] = -.008 * inner; D["frown"][:, 0] = -np.sign(P[:, 0]) * .005 * inner; D["frown"][:, 2] = .002 * inner
    # smile: the mouth corners (where "wide" moves them) out and up, the cheeks lifted
    if "wide" in names_t:
        Dw = read(g, blob, p.targets[names_t.index("wide")]["POSITION"])
        k = np.linalg.norm(Dw, axis=1); k = k / max(k.max(), 1e-9)
        cheeks = np.exp(-((P[:, 1] - (ey - .035)) / .015) ** 2) * np.exp(-((np.abs(P[:, 0]) - ex) / .02) ** 2) * face
        D["smile"] = Dw * 1.3; D["smile"][:, 1] += .013 * k + .005 * cheeks
    else:
        D["smile"] = np.zeros_like(P)
    # drop old copies of these shapes, then append ours
    keep = [i for i, n in enumerate(names_t) if n not in NEW]
    p.targets = [p.targets[i] for i in keep]; names_t = [names_t[i] for i in keep]
    for nm in NEW:
        d = D[nm].astype(np.float32)
        while len(blob) % 4: blob.append(0)
        off = len(blob); blob += d.tobytes()
        g.bufferViews.append(BufferView(buffer=0, byteOffset=off, byteLength=d.nbytes))
        g.accessors.append(Accessor(bufferView=len(g.bufferViews) - 1, componentType=5126, count=len(d), type="VEC3",
                                    min=d.min(0).tolist(), max=d.max(0).tolist()))
        p.targets.append({"POSITION": len(g.accessors) - 1})
        names_t.append(nm)
        print(path, nm, int((np.linalg.norm(d, axis=1) > 1e-5).sum()), "verts")
    for pr in mesh.primitives[1:]: pr.targets = p.targets
    mesh.extras = dict(mesh.extras or {}); mesh.extras["targetNames"] = names_t
    mesh.weights = [0.0] * len(names_t)
    g.buffers[0].byteLength = len(blob); g.set_binary_blob(bytes(blob)); g.save(path)


if __name__ == "__main__":
    for f in sys.argv[1:]: build(f)
