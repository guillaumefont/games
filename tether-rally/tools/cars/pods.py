# shared track pods for the snow vehicles: a lugged rubber band round a sprocket and idlers, open outside
import math
from kit import *
from mathutils import Matrix

def pods(PX, PY, PW):
    wl = []
    def band(px, s):
        # outline of the pod (a rounded triangle, flat on the ground) as a closed loop, extruded across
        top, r_top, r_low, half = 23.0, 5.5, 6.0, 22.0
        pts = []
        centres = [(px + half - r_low, r_low), (px, top - r_top), (px - half + r_low, r_low)]
        import math as m_
        # walk round the three rounded corners
        def arc(cx, cz, r, a0, a1, n):
            return [(cx + r * m_.cos(m_.radians(a0 + (a1 - a0) * i / n)), cz + r * m_.sin(m_.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
        ang = m_.degrees(m_.atan2(top - r_top - r_low, half - r_low))
        pts += arc(centres[0][0], centres[0][1], r_low, -90, 90 - (90 - ang), 5)
        pts += arc(centres[1][0], centres[1][1], r_top, ang, 180 - ang, 6)
        pts += arc(centres[2][0], centres[2][1], r_low, 180 - ang, 270, 5)
        y0, y1 = (PY - PW / 2) * s, (PY + PW / 2) * s
        outer = prism("band", pts, "xz", min(y0, y1), max(y0, y1))
        # hollow it: the band is 3 thick, the inside shows the sprocket and idlers
        inner_pts = []
        for (x, z) in pts:
            # shrink toward the triangle's centroid
            cx, cz = px, 9.5
            dx, dz = x - cx, z - cz
            l = math.hypot(dx, dz)
            inner_pts.append((x - dx / l * 3.2, z - dz / l * 3.2))
        yin, yout = sorted(((PY - PW / 2 + 1.5) * s, (PY + PW / 2 - 1.5) * s))
        hy = sorted(((PY - PW / 2 + 1.5) * s, (PY + PW / 2 + 6) * s))
        hole = prism("hole", inner_pts, "xz", hy[0], hy[1])
        boolean(outer, hole)
        set_mat(outer, "tyre")
        out = [outer]
        # rubber lugs across the band's outer face
        n = len(pts)
        for i in range(0, n - 1, 2):
            (xa, za), (xb, zb) = pts[i], pts[i + 1]
            mx, mz = (xa + xb) / 2, (za + zb) / 2
            tx, tz = xb - xa, zb - za
            l = math.hypot(tx, tz) or 1
            nx, nz = tz / l, -tx / l
            # outward normal points away from the centroid
            if (mx - px) * nx + (mz - 9.5) * nz < 0: nx, nz = -nx, -nz
            lug = box("lug", -1.1, 1.1, min(y0, y1), max(y0, y1), 0, 1.4)
            ang_ = math.atan2(nx, nz)
            lug.data.transform(Matrix.Translation((mx, 0, mz)) @ Matrix.Rotation(ang_, 4, "Y"))
            out.append(set_mat(lug, "tyre"))
        # wheels inside: a sprocket at the top, two idlers at the bottom corners (pale metal with dark hubs)
        for (cx, cz, r) in ((px, top - r_top, r_top - 0.8), (px + half - r_low, r_low, r_low - 0.8), (px - half + r_low, r_low, r_low - 0.8), (px, r_low - 0.5, 4.2)):
            w_ = cyl("idler", cx, cz, r, min(yin, yout) + 0.5, max(yin, yout) - 0.5, 12); out.append(set_mat(w_, "rim"))
            hb = cyl("hub", cx, cz, r * 0.4, min(yin, yout) - 0.2, max(yin, yout) + 0.2, 8); out.append(set_mat(hb, "trim"))
        return out
    for px in PX:
        for s in (1, -1):
            wl += band(px, s)
    return wl
