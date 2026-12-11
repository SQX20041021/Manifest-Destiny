#!/usr/bin/env python3
"""
Procedural high-detail 19th-century 3D military unit GLB generator for Manifest Destiny.

Generates 10 standards-compliant glTF 2.0 binary (.glb) models in assets/models/units/:
  1. infantry_line.glb        - 3-soldier Napoleonic/Victorian Line Infantry regiment & regimental flag
  2. infantry_trench.glb      - Late-era Trench/Rifle/Maxim Machine-Gun squad behind sandbag parapet
  3. cavalry_hussar.glb       - Mounted Cuirassier/Hussar sabre & Lancer squadron on sculpted warhorses
  4. artillery_battery.glb    - 19th-c. Field Cannon on 8-spoke wooden wheels, ammo pyramid & 2 crewmen
  5. warship_frigate.glb      - 3-masted Sail/Screw Naval Frigate with 3-tier billowing sails, lifeboats & ensign
  6. warship_ironclad.glb     - Armored Ironclad Battleship with twin turrets, casemates & raked funnels
  7. warship_dreadnought.glb  - Late-era Super-Dreadnought Battleship with 4 superfiring turrets & 3 funnels
  8. ship_clipper.glb         - 19th-c. 3-masted Tea Clipper merchantman with tall sails & cargo hatches
  9. ship_steamer.glb         - Late-19th-c. Twin-Funnel Steam Freighter / Ocean Liner with cranes & lifeboats
 10. ship_transport.glb       - Amphibious Troop Transport Convoy Steamer with deck boats, tents & convoy flag

Coordinate convention: Right-handed glTF/Godot (+Y up, +Z forward, base resting at Y = 0).
Vertex channels:
  POSITION   (VEC3 float32)
  NORMAL     (VEC3 float32)
  COLOR_0    (VEC4 float32, linear RGBA for spec-accurate glTF & Godot import)
  TEXCOORD_0 (VEC2 float32):
      u = faction uniform/flag tint weight [0.0 = fixed material, 0.85 = uniform coat, 1.0 = flag]
      v = material & motion class:
          0.05 = matte cloth / wool / earth / skin
          0.30 = wood / leather / horse coat
          0.55 = painted hull / dark iron
          0.80 = polished brass / steel / bayonet / cuirass
          0.95 = wind-animated cloth (flag / pennant / sail)
"""

import json
import math
import os
import struct
from typing import List, Tuple

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "units")


def srgb_to_lin(c: float) -> float:
    c = max(0.0, min(1.0, c))
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_lin(h: str) -> Tuple[float, float, float, float]:
    h = h.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0)


def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_scale(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_norm(a):
    l = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
    if l < 1e-9:
        return (0.0, 1.0, 0.0)
    return (a[0] / l, a[1] / l, a[2] / l)


def rot_euler(v, rx: float, ry: float, rz: float):
    x, y, z = v
    if rx != 0.0:
        cx, sx = math.cos(rx), math.sin(rx)
        y, z = y * cx - z * sx, y * sx + z * cx
    if ry != 0.0:
        cy, sy = math.cos(ry), math.sin(ry)
        x, z = x * cy + z * sy, -x * sy + z * cy
    if rz != 0.0:
        cz, sz = math.cos(rz), math.sin(rz)
        x, y = x * cz - y * sz, x * sz + y * cz
    return (x, y, z)


class MeshBuilder:
    def __init__(self):
        self.positions: List[Tuple[float, float, float]] = []
        self.normals: List[Tuple[float, float, float]] = []
        self.colors: List[Tuple[float, float, float, float]] = []
        self.uvs: List[Tuple[float, float]] = []
        self.indices: List[int] = []

    def _push_v(self, p, n, c, uv) -> int:
        idx = len(self.positions)
        self.positions.append((float(p[0]), float(p[1]), float(p[2])))
        self.normals.append((float(n[0]), float(n[1]), float(n[2])))
        self.colors.append(c)
        self.uvs.append((float(uv[0]), float(uv[1])))
        return idx

    def add_tri(self, p0, p1, p2, c, uv=(0.0, 0.05), n0=None, n1=None, n2=None, double_sided=False):
        if n0 is None:
            fn = v_norm(v_cross(v_sub(p1, p0), v_sub(p2, p0)))
            n0 = n1 = n2 = fn
        i0 = self._push_v(p0, n0, c, uv)
        i1 = self._push_v(p1, n1, c, uv)
        i2 = self._push_v(p2, n2, c, uv)
        self.indices.extend((i0, i1, i2))
        if double_sided:
            j0 = self._push_v(p0, v_scale(n0, -1.0), c, uv)
            j1 = self._push_v(p2, v_scale(n2, -1.0), c, uv)
            j2 = self._push_v(p1, v_scale(n1, -1.0), c, uv)
            self.indices.extend((j0, j1, j2))

    def add_quad(self, p0, p1, p2, p3, c, uv=(0.0, 0.05), double_sided=False):
        # p0->p1->p2->p3 CCW looking at front face
        fn = v_norm(v_cross(v_sub(p1, p0), v_sub(p2, p0)))
        i0 = self._push_v(p0, fn, c, uv)
        i1 = self._push_v(p1, fn, c, uv)
        i2 = self._push_v(p2, fn, c, uv)
        i3 = self._push_v(p3, fn, c, uv)
        self.indices.extend((i0, i1, i2, i0, i2, i3))
        if double_sided:
            bn = v_scale(fn, -1.0)
            j0 = self._push_v(p0, bn, c, uv)
            j1 = self._push_v(p3, bn, c, uv)
            j2 = self._push_v(p2, bn, c, uv)
            j3 = self._push_v(p1, bn, c, uv)
            self.indices.extend((j0, j1, j2, j0, j2, j3))

    def add_quad_outward(self, p0, p1, p2, p3, outward_hint, c, uv=(0.0, 0.05)):
        """Guarantees quad winding faces along outward_hint (never back-face culled from outside)."""
        fn = v_cross(v_sub(p1, p0), v_sub(p2, p0))
        if v_dot(fn, outward_hint) >= 0.0:
            self.add_quad(p0, p1, p2, p3, c, uv, False)
        else:
            self.add_quad(p0, p3, p2, p1, c, uv, False)

    def add_box(self, center, size, col, uv=(0.0, 0.05), rot=(0.0, 0.0, 0.0)):
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        corners = [
            (-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
            (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz),
        ]
        pts = [v_add(center, rot_euler(p, rot[0], rot[1], rot[2])) for p in corners]
        faces = [
            (4, 5, 6, 7),  # +Z
            (1, 0, 3, 2),  # -Z
            (5, 1, 2, 6),  # +X
            (0, 4, 7, 3),  # -X
            (3, 7, 6, 2),  # +Y
            (0, 1, 5, 4),  # -Y
        ]
        for a, b, c_i, d in faces:
            self.add_quad(pts[a], pts[b], pts[c_i], pts[d], col, uv)

    def add_cyl(self, p0, p1, r0: float, r1: float, segs: int, col, uv=(0.0, 0.05), cap0=True, cap1=True):
        axis = v_sub(p1, p0)
        length = math.sqrt(v_dot(axis, axis))
        if length < 1e-7:
            return
        d = v_scale(axis, 1.0 / length)
        ref = (1.0, 0.0, 0.0) if abs(d[1]) > 0.92 else (0.0, 1.0, 0.0)
        u_ax = v_norm(v_cross(ref, d))
        v_ax = v_norm(v_cross(d, u_ax))
        ring0 = []
        ring1 = []
        norms = []
        slope = (r0 - r1) / max(length, 1e-6)
        for i in range(segs):
            ang = (2.0 * math.pi * i) / segs
            ca, sa = math.cos(ang), math.sin(ang)
            rad_dir = v_add(v_scale(u_ax, ca), v_scale(v_ax, sa))
            ring0.append(v_add(p0, v_scale(rad_dir, r0)))
            ring1.append(v_add(p1, v_scale(rad_dir, r1)))
            norms.append(v_norm(v_add(rad_dir, v_scale(d, slope))))
        for i in range(segs):
            j = (i + 1) % segs
            i0 = self._push_v(ring0[i], norms[i], col, uv)
            i1 = self._push_v(ring0[j], norms[j], col, uv)
            i2 = self._push_v(ring1[j], norms[j], col, uv)
            i3 = self._push_v(ring1[i], norms[i], col, uv)
            # Check winding so normal matches outward rad_dir
            tri_n = v_cross(v_sub(ring0[j], ring0[i]), v_sub(ring1[j], ring0[i]))
            if v_dot(tri_n, norms[i]) >= 0.0:
                self.indices.extend((i0, i1, i2, i0, i2, i3))
            else:
                self.indices.extend((i0, i2, i1, i0, i3, i2))
        if cap0 and r0 > 1e-6:
            dn = v_scale(d, -1.0)
            ci = self._push_v(p0, dn, col, uv)
            cring = [self._push_v(ring0[i], dn, col, uv) for i in range(segs)]
            tri_n = v_cross(v_sub(ring0[1], p0), v_sub(ring0[0], p0))
            flip = v_dot(tri_n, dn) < 0.0
            for i in range(segs):
                j = (i + 1) % segs
                if flip:
                    self.indices.extend((ci, cring[i], cring[j]))
                else:
                    self.indices.extend((ci, cring[j], cring[i]))
        if cap1 and r1 > 1e-6:
            ci = self._push_v(p1, d, col, uv)
            cring = [self._push_v(ring1[i], d, col, uv) for i in range(segs)]
            tri_n = v_cross(v_sub(ring1[0], p1), v_sub(ring1[1], p1))
            flip = v_dot(tri_n, d) < 0.0
            for i in range(segs):
                j = (i + 1) % segs
                if flip:
                    self.indices.extend((ci, cring[j], cring[i]))
                else:
                    self.indices.extend((ci, cring[i], cring[j]))

    def add_ellipsoid(self, center, radii, stacks: int, slices: int, col, uv=(0.0, 0.05), rot=(0.0, 0.0, 0.0)):
        rx, ry, rz = radii
        grid = []
        for st in range(stacks + 1):
            phi = -0.5 * math.pi + (math.pi * st) / stacks
            cp, sp = math.cos(phi), math.sin(phi)
            row = []
            for sl in range(slices):
                th = (2.0 * math.pi * sl) / slices
                ct, st_h = math.cos(th), math.sin(th)
                lp = (rx * cp * ct, ry * sp, rz * cp * st_h)
                ln = v_norm((cp * ct / max(rx, 1e-5), sp / max(ry, 1e-5), cp * st_h / max(rz, 1e-5)))
                wp = v_add(center, rot_euler(lp, rot[0], rot[1], rot[2]))
                wn = v_norm(rot_euler(ln, rot[0], rot[1], rot[2]))
                row.append(self._push_v(wp, wn, col, uv))
            grid.append(row)
        for st in range(stacks):
            for sl in range(slices):
                sl2 = (sl + 1) % slices
                a = grid[st][sl]
                b = grid[st][sl2]
                c = grid[st + 1][sl2]
                d = grid[st + 1][sl]
                pa, pb, pc = self.positions[a], self.positions[b], self.positions[c]
                tn = v_cross(v_sub(pb, pa), v_sub(pc, pa))
                if v_dot(tn, self.normals[a]) >= 0.0:
                    self.indices.extend((a, b, c, a, c, d))
                else:
                    self.indices.extend((a, c, b, a, d, c))

    def add_lathe_y(self, base_center, profile: List[Tuple[float, float]], segs: int, col, uv=(0.0, 0.05), cap_bot=True, cap_top=True):
        """profile = list of (radius, y_offset) from bottom to top."""
        bx, by, bz = base_center
        rings = []
        for idx_p, (r, y) in enumerate(profile):
            # Tangent slope for smooth radial normals
            r_prev, y_prev = profile[max(0, idx_p - 1)]
            r_next, y_next = profile[min(len(profile) - 1, idx_p + 1)]
            dr = r_next - r_prev
            dy = y_next - y_prev
            ring = []
            for s in range(segs):
                ang = (2.0 * math.pi * s) / segs
                ca, sa = math.cos(ang), math.sin(ang)
                p = (bx + r * ca, by + y, bz + r * sa)
                n = v_norm((dy * ca, -dr, dy * sa))
                ring.append(self._push_v(p, n, col, uv))
            rings.append(ring)
        for ri in range(len(rings) - 1):
            r0 = rings[ri]
            r1 = rings[ri + 1]
            for s in range(segs):
                s2 = (s + 1) % segs
                a, b, c, d = r0[s], r0[s2], r1[s2], r1[s]
                tn = v_cross(v_sub(self.positions[b], self.positions[a]), v_sub(self.positions[c], self.positions[a]))
                if v_dot(tn, self.normals[a]) >= 0.0:
                    self.indices.extend((a, b, c, a, c, d))
                else:
                    self.indices.extend((a, c, b, a, d, c))
        if cap_bot and profile[0][0] > 1e-5:
            r0, y0 = profile[0]
            ci = self._push_v((bx, by + y0, bz), (0.0, -1.0, 0.0), col, uv)
            pts = [self._push_v((bx + r0 * math.cos(2 * math.pi * s / segs), by + y0, bz + r0 * math.sin(2 * math.pi * s / segs)), (0.0, -1.0, 0.0), col, uv) for s in range(segs)]
            for s in range(segs):
                self.indices.extend((ci, pts[s], pts[(s + 1) % segs]))
        if cap_top and profile[-1][0] > 1e-5:
            rt, yt = profile[-1]
            ci = self._push_v((bx, by + yt, bz), (0.0, 1.0, 0.0), col, uv)
            pts = [self._push_v((bx + rt * math.cos(2 * math.pi * s / segs), by + yt, bz + rt * math.sin(2 * math.pi * s / segs)), (0.0, 1.0, 0.0), col, uv) for s in range(segs)]
            for s in range(segs):
                self.indices.extend((ci, pts[(s + 1) % segs], pts[s]))

    def add_wheel(self, center, radius: float, rim_t: float, width: float, spokes: int, wood_col, iron_col, brass_col, axis="x"):
        cx, cy, cz = center
        hw = width * 0.5
        segs = 14
        # Outer rim segments (faceted wooden felloe + outer iron tire)
        for i in range(segs):
            a0 = (2.0 * math.pi * i) / segs
            a1 = (2.0 * math.pi * (i + 1)) / segs
            r_in = radius - rim_t
            r_mid = radius - rim_t * 0.25
            r_out = radius
            def pt_wheel(r, a, w):
                if axis == "x":
                    return (cx + w, cy + r * math.sin(a), cz + r * math.cos(a))
                return (cx + r * math.cos(a), cy + r * math.sin(a), cz + w)
            # Outer iron tire band
            self.add_quad(pt_wheel(r_out, a0, -hw), pt_wheel(r_out, a1, -hw), pt_wheel(r_out, a1, hw), pt_wheel(r_out, a0, hw), iron_col, (0.0, 0.55))
            # Inner rim band
            self.add_quad(pt_wheel(r_in, a0, hw), pt_wheel(r_in, a1, hw), pt_wheel(r_in, a1, -hw), pt_wheel(r_in, a0, -hw), wood_col, (0.0, 0.30))
            # Side wooden faces
            self.add_quad(pt_wheel(r_in, a0, hw), pt_wheel(r_mid, a0, hw), pt_wheel(r_mid, a1, hw), pt_wheel(r_in, a1, hw), wood_col, (0.0, 0.30), double_sided=True)
            self.add_quad(pt_wheel(r_in, a0, -hw), pt_wheel(r_in, a1, -hw), pt_wheel(r_mid, a1, -hw), pt_wheel(r_mid, a0, -hw), wood_col, (0.0, 0.30), double_sided=True)
        # Hub & brass hubcap
        if axis == "x":
            self.add_cyl((cx - hw * 1.4, cy, cz), (cx + hw * 1.4, cy, cz), radius * 0.22, radius * 0.22, 8, wood_col, (0.0, 0.30))
            self.add_cyl((cx - hw * 1.75, cy, cz), (cx + hw * 1.75, cy, cz), radius * 0.13, radius * 0.13, 8, brass_col, (0.0, 0.80))
        else:
            self.add_cyl((cx, cy, cz - hw * 1.4), (cx, cy, cz + hw * 1.4), radius * 0.22, radius * 0.22, 8, wood_col, (0.0, 0.30))
        # Spokes
        for sp in range(spokes):
            ang = (2.0 * math.pi * sp) / spokes
            if axis == "x":
                p_end = (cx, cy + (radius - rim_t * 0.8) * math.sin(ang), cz + (radius - rim_t * 0.8) * math.cos(ang))
            else:
                p_end = (cx + (radius - rim_t * 0.8) * math.cos(ang), cy + (radius - rim_t * 0.8) * math.sin(ang), cz)
            self.add_cyl(center, p_end, radius * 0.055, radius * 0.045, 5, wood_col, (0.0, 0.30), False, False)

    def add_wavy_banner(self, pole_top, width: float, height: float, dir_vec, col_main, col_trim, tint_u=1.0, swallowtail=True):
        """Subdivided fluttering regimental banner / naval ensign trailing along dir_vec."""
        sx, sy = 6, 3
        dx, dy, dz = v_norm(dir_vec)
        side_n = v_norm(v_cross((0.0, 1.0, 0.0), (dx, dy, dz)))
        pts = []
        for ix in range(sx + 1):
            fx = ix / sx
            row = []
            for iy in range(sy + 1):
                fy = iy / sy
                # Gentle natural cloth wave + optional swallowtail notch on trailing edge
                tail_cut = 0.0
                if swallowtail and ix == sx and 0 < iy < sy:
                    tail_cut = -width * 0.24
                dist = fx * width + tail_cut
                wave = math.sin(fx * 5.2 + fy * 0.7) * (0.032 * fx)
                droop = -0.028 * fx * fx
                px = pole_top[0] + dx * dist + side_n[0] * wave
                py = pole_top[1] - fy * height + droop
                pz = pole_top[2] + dz * dist + side_n[2] * wave
                row.append((px, py, pz))
            pts.append(row)
        for ix in range(sx):
            for iy in range(sy):
                is_trim = (iy == 0 or iy == sy - 1) and (ix == 0 or ix == sx - 1)
                c = col_trim if is_trim else col_main
                u_val = 0.0 if is_trim else tint_u
                self.add_quad(pts[ix][iy], pts[ix + 1][iy], pts[ix + 1][iy + 1], pts[ix][iy + 1], c, (u_val, 0.95), double_sided=True)

    def add_curved_sail(self, center, width: float, height: float, belly: float, col, uv=(0.0, 0.95)):
        """Billowing square ship sail facing +Z."""
        sx, sy = 5, 4
        cx, cy, cz = center
        pts = []
        for ix in range(sx + 1):
            fx = (ix / sx) - 0.5
            row = []
            for iy in range(sy + 1):
                fy = (iy / sy) - 0.5
                bulge = math.cos(fx * math.pi) * math.cos(fy * math.pi) * belly
                taper = 1.0 - 0.12 * fy  # slightly wider at foot
                row.append((cx + fx * width * taper, cy + fy * height, cz + bulge))
            pts.append(row)
        for ix in range(sx):
            for iy in range(sy):
                self.add_quad(pts[ix][iy], pts[ix + 1][iy], pts[ix + 1][iy + 1], pts[ix][iy + 1], col, uv, double_sided=True)

    def export_glb(self, filepath: str, name: str):
        os.makedirs(os.path.dirname(filepath), exist_ok=True)
        n_v = len(self.positions)
        n_i = len(self.indices)
        assert n_v > 0 and n_i > 0, f"Empty mesh {name}"

        pos_min = [min(p[k] for p in self.positions) for k in range(3)]
        pos_max = [max(p[k] for p in self.positions) for k in range(3)]

        pos_bytes = b"".join(struct.pack("<fff", *p) for p in self.positions)
        nrm_bytes = b"".join(struct.pack("<fff", *n) for n in self.normals)
        col_bytes = b"".join(struct.pack("<ffff", *c) for c in self.colors)
        uv_bytes = b"".join(struct.pack("<ff", *u) for u in self.uvs)

        if n_v < 65535:
            idx_comp = 5123  # UNSIGNED_SHORT
            idx_bytes = b"".join(struct.pack("<H", i) for i in self.indices)
        else:
            idx_comp = 5125  # UNSIGNED_INT
            idx_bytes = b"".join(struct.pack("<I", i) for i in self.indices)

        def pad4(b: bytes) -> bytes:
            rem = len(b) % 4
            return b if rem == 0 else b + b"\x00" * (4 - rem)

        chunks = [pad4(pos_bytes), pad4(nrm_bytes), pad4(col_bytes), pad4(uv_bytes), pad4(idx_bytes)]
        raw_lens = [len(pos_bytes), len(nrm_bytes), len(col_bytes), len(uv_bytes), len(idx_bytes)]
        offsets = []
        off = 0
        for ch in chunks:
            offsets.append(off)
            off += len(ch)
        bin_blob = b"".join(chunks)

        gltf = {
            "asset": {"version": "2.0", "generator": "ManifestDestiny-UnitBuilder-1.0"},
            "scene": 0,
            "scenes": [{"name": name, "nodes": [0]}],
            "nodes": [{"name": name, "mesh": 0}],
            "materials": [{
                "name": f"{name}_mat",
                "pbrMetallicRoughness": {
                    "baseColorFactor": [1.0, 1.0, 1.0, 1.0],
                    "metallicFactor": 0.12,
                    "roughnessFactor": 0.68,
                },
                "doubleSided": False,
            }],
            "meshes": [{
                "name": name,
                "primitives": [{
                    "attributes": {
                        "POSITION": 0,
                        "NORMAL": 1,
                        "COLOR_0": 2,
                        "TEXCOORD_0": 3,
                    },
                    "indices": 4,
                    "material": 0,
                }],
            }],
            "bufferViews": [
                {"buffer": 0, "byteOffset": offsets[0], "byteLength": raw_lens[0], "target": 34962},
                {"buffer": 0, "byteOffset": offsets[1], "byteLength": raw_lens[1], "target": 34962},
                {"buffer": 0, "byteOffset": offsets[2], "byteLength": raw_lens[2], "target": 34962},
                {"buffer": 0, "byteOffset": offsets[3], "byteLength": raw_lens[3], "target": 34962},
                {"buffer": 0, "byteOffset": offsets[4], "byteLength": raw_lens[4], "target": 34963},
            ],
            "accessors": [
                {"bufferView": 0, "componentType": 5126, "count": n_v, "type": "VEC3", "min": pos_min, "max": pos_max},
                {"bufferView": 1, "componentType": 5126, "count": n_v, "type": "VEC3"},
                {"bufferView": 2, "componentType": 5126, "count": n_v, "type": "VEC4"},
                {"bufferView": 3, "componentType": 5126, "count": n_v, "type": "VEC2"},
                {"bufferView": 4, "componentType": idx_comp, "count": n_i, "type": "SCALAR"},
            ],
            "buffers": [{"byteLength": len(bin_blob)}],
        }

        json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(json_bytes) % 4 != 0:
            json_bytes += b" "

        total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_blob)
        header = struct.pack("<III", 0x46546C67, 2, total_len)
        json_hdr = struct.pack("<II", len(json_bytes), 0x4E4F534A)
        bin_hdr = struct.pack("<II", len(bin_blob), 0x004E4942)
        with open(filepath, "wb") as f:
            f.write(header)
            f.write(json_hdr)
            f.write(json_bytes)
            f.write(bin_hdr)
            f.write(bin_blob)
        print(f"  [OK] {os.path.basename(filepath):24s} verts={n_v:5d} tris={n_i // 3:5d} bytes={total_len:7d}")


# ─── Shared Palette (Linear RGBA) ──────────────────────────────────────────────
COL_UNIFORM_BASE = hex_lin("#d8dce2")   # Neutral bright cloth base -> cleanly tinted by faction uniform color
COL_UNIFORM_DARK = hex_lin("#9aa2ae")   # Shaded coat/cape folds (also faction tinted)
COL_FLAG_BASE    = hex_lin("#f2f2ee")   # Bright white cloth -> full vibrant faction color on banner
COL_SKIN         = hex_lin("#e2b898")
COL_TROUSER      = hex_lin("#e4dfd3")   # Cream/white 19th-c. breeches / trousers
COL_TROUSER_DARK = hex_lin("#3a3f46")   # Dark wool field trousers
COL_BOOT         = hex_lin("#221e1b")
COL_LEATHER      = hex_lin("#4a3322")
COL_BELT_WHITE   = hex_lin("#f3efe4")
COL_WOOD         = hex_lin("#6e4729")
COL_WOOD_DARK    = hex_lin("#4c301c")
COL_WOOD_LIGHT   = hex_lin("#8a613c")
COL_STEEL        = hex_lin("#cfd6de")
COL_IRON_DARK    = hex_lin("#2c3238")
COL_IRON_MID     = hex_lin("#4c555e")
COL_BRASS        = hex_lin("#e0b248")
COL_GOLD         = hex_lin("#f2c856")
COL_SHAKO        = hex_lin("#23252a")
COL_HELMET       = hex_lin("#5b6358")   # Steel trench helmet
COL_SANDBAG      = hex_lin("#baa987")
COL_PLINTH_TOP   = hex_lin("#6b6351")
COL_PLINTH_EDGE  = hex_lin("#968052")   # Subtle gilded bronze wargame plinth rim
COL_HORSE_BAY    = hex_lin("#6b3c24")
COL_HORSE_CHEST  = hex_lin("#8a4e2c")
COL_HORSE_MANE   = hex_lin("#231914")
COL_HULL_COPPER  = hex_lin("#883328")
COL_HULL_DARK    = hex_lin("#232a30")
COL_HULL_OCHRE   = hex_lin("#d4aa60")
COL_DECK_TEAK    = hex_lin("#9e7950")
COL_SAIL_CANVAS  = hex_lin("#f4eee0")
COL_IRONCLAD     = hex_lin("#4d565e")
COL_IRONCLAD_DK  = hex_lin("#2d343b")
COL_DREAD_GREY   = hex_lin("#6c7680")
COL_DREAD_DARK   = hex_lin("#3d454d")
COL_CREAM_CABIN  = hex_lin("#f2ead8")
COL_FUNNEL_RED   = hex_lin("#b63a2c")
COL_CRATE_WOOD   = hex_lin("#a87b48")
COL_WINDOW_GLOW  = hex_lin("#f6c968")
COL_LIFEBOAT     = hex_lin("#ece6d8")


def add_wargame_plinth(mb: MeshBuilder, rx: float, rz: float, h: float = 0.036):
    """Low grounded earth-and-bronze miniature base so units sit solidly on sloped relief terrain."""
    segs = 14
    # Deep anchor skirt (-0.08 -> 0) prevents floating on mountain slopes
    ring_bot = []
    ring_mid = []
    ring_top = []
    for i in range(segs):
        a = (2.0 * math.pi * i) / segs
        ca, sa = math.cos(a), math.sin(a)
        ring_bot.append((rx * 1.05 * ca, -0.075, rz * 1.05 * sa))
        ring_mid.append((rx * 1.02 * ca, h * 0.45, rz * 1.02 * sa))
        ring_top.append((rx * 0.90 * ca, h, rz * 0.90 * sa))
    for i in range(segs):
        j = (i + 1) % segs
        a_mid = (2.0 * math.pi * (i + 0.5)) / segs
        out_dir = (math.cos(a_mid), 0.2, math.sin(a_mid))
        mb.add_quad_outward(ring_bot[i], ring_bot[j], ring_mid[j], ring_mid[i], out_dir, COL_PLINTH_EDGE, (0.0, 0.55))
        mb.add_quad_outward(ring_mid[i], ring_mid[j], ring_top[j], ring_top[i], out_dir, COL_PLINTH_EDGE, (0.0, 0.80))
    # Top earth surface (+Y outward)
    ct = (0.0, h, 0.0)
    for i in range(segs):
        j = (i + 1) % segs
        fn = v_cross(v_sub(ring_top[j], ct), v_sub(ring_top[i], ct))
        if fn[1] >= 0.0:
            mb.add_tri(ct, ring_top[j], ring_top[i], COL_PLINTH_TOP, (0.0, 0.05))
        else:
            mb.add_tri(ct, ring_top[i], ring_top[j], COL_PLINTH_TOP, (0.0, 0.05))


def add_line_soldier(mb: MeshBuilder, ox: float, oy: float, oz: float, scale: float = 1.0,
                     pose: str = "rifle", helmet: str = "shako", yaw: float = 0.0):
    """High-detail sculpted 19th-century soldier (~0.66u tall at scale=1.0, facing +Z, boots resting directly on terrain)."""
    def xform(p):
        rp = rot_euler((p[0] * scale, p[1] * scale, p[2] * scale), 0.0, yaw, 0.0)
        return (ox + rp[0], oy + rp[1], oz + rp[2])

    s = scale
    # Grounded boots with slight -0.015 anchor sole so soldiers stand solidly on sloped terrain WITHOUT any base disc!
    z_l = 0.048 if pose == "rifle" else (0.025 if pose == "flag" else 0.015)
    z_r = -0.042 if pose == "rifle" else (-0.020 if pose == "flag" else -0.015)
    l_sole = (-0.052, -0.014, z_l)
    r_sole = (0.052, -0.014, z_r)
    l_ankle = (-0.052, 0.036, z_l)
    r_ankle = (0.052, 0.036, z_r)
    l_knee = (-0.048, 0.155, z_l * 0.55)
    r_knee = (0.048, 0.155, z_r * 0.55)
    l_hip = (-0.042, 0.280, 0.0)
    r_hip = (0.042, 0.280, 0.0)

    t_col = COL_TROUSER if helmet == "shako" else COL_TROUSER_DARK
    gaiter_col = COL_BELT_WHITE if helmet == "shako" else COL_LEATHER
    # Leather boots, buttoned gaiters/spats & tailored wool trousers
    mb.add_cyl(xform(l_sole), xform(l_ankle), 0.025 * s, 0.024 * s, 8, COL_BOOT, (0.0, 0.30))
    mb.add_cyl(xform(r_sole), xform(r_ankle), 0.025 * s, 0.024 * s, 8, COL_BOOT, (0.0, 0.30))
    mb.add_ellipsoid(xform((l_sole[0], 0.014, z_l + 0.028)), (0.024 * s, 0.016 * s, 0.044 * s), 5, 8, COL_BOOT, (0.0, 0.30), (0.0, yaw, 0.0))
    mb.add_ellipsoid(xform((r_sole[0], 0.014, z_r + 0.028)), (0.024 * s, 0.016 * s, 0.044 * s), 5, 8, COL_BOOT, (0.0, 0.30), (0.0, yaw, 0.0))
    mb.add_cyl(xform(l_ankle), xform(l_knee), 0.026 * s, 0.028 * s, 8, gaiter_col, (0.0, 0.05))
    mb.add_cyl(xform(r_ankle), xform(r_knee), 0.026 * s, 0.028 * s, 8, gaiter_col, (0.0, 0.05))
    mb.add_cyl(xform(l_knee), xform(l_hip), 0.030 * s, 0.035 * s, 9, t_col, (0.0, 0.05))
    mb.add_cyl(xform(r_knee), xform(r_hip), 0.030 * s, 0.035 * s, 9, t_col, (0.0, 0.05))

    # Tailored Victorian/Napoleonic flared frock-coat skirt & sculpted torso (faction-tinted u=0.88)
    mb.add_lathe_y(xform((0.0, 0.20, -0.008)), [
        (0.088 * s, 0.000),
        (0.080 * s, 0.045 * s),
        (0.068 * s, 0.095 * s),
        (0.072 * s, 0.145 * s),
        (0.086 * s, 0.215 * s),
        (0.078 * s, 0.255 * s),
        (0.042 * s, 0.270 * s),
    ], 12, COL_UNIFORM_BASE, (0.90, 0.05))
    # Rear dark coattail split & contrasting high standing military collar
    mb.add_box(xform((0.0, 0.225, -0.068)), (0.095 * s, 0.115 * s, 0.026 * s), COL_UNIFORM_DARK, (0.85, 0.05), (-0.12, yaw, 0.0))
    mb.add_cyl(xform((0.0, 0.455, 0.0)), xform((0.0, 0.486, 0.0)), 0.041 * s, 0.038 * s, 10, COL_UNIFORM_DARK, (0.85, 0.05))
    # Twin rows of gleaming brass tunic buttons down the breast
    for bi in range(4):
        by_b = 0.335 + bi * 0.030
        mb.add_ellipsoid(xform((-0.024, by_b, 0.078)), (0.007 * s, 0.007 * s, 0.005 * s), 3, 5, COL_GOLD, (0.0, 0.80), (0.0, yaw, 0.0))
        mb.add_ellipsoid(xform((0.024, by_b, 0.078)), (0.007 * s, 0.007 * s, 0.005 * s), 3, 5, COL_GOLD, (0.0, 0.80), (0.0, yaw, 0.0))

    # Contoured shoulders & fringed brass/gold epaulettes
    ep_col = COL_GOLD if pose == "flag" else (COL_BRASS if helmet == "shako" else COL_UNIFORM_DARK)
    ep_uv = (0.0, 0.80) if (pose == "flag" or helmet == "shako") else (0.85, 0.05)
    mb.add_ellipsoid(xform((-0.092, 0.440, 0.0)), (0.036 * s, 0.024 * s, 0.042 * s), 5, 8, ep_col, ep_uv, (0.0, yaw, 0.18))
    mb.add_ellipsoid(xform((0.092, 0.440, 0.0)), (0.036 * s, 0.024 * s, 0.042 * s), 5, 8, ep_col, ep_uv, (0.0, yaw, -0.18))

    # Waist belt, brass buckle, leather cartridge box & white cross-bandoliers
    mb.add_cyl(xform((0.0, 0.292, 0.0)), xform((0.0, 0.318, 0.0)), 0.074 * s, 0.074 * s, 10, COL_BELT_WHITE if helmet == "shako" else COL_LEATHER, (0.0, 0.30))
    mb.add_box(xform((0.0, 0.305, 0.074)), (0.030 * s, 0.026 * s, 0.012 * s), COL_BRASS, (0.0, 0.80), (0.0, yaw, 0.0))
    mb.add_box(xform((0.062, 0.285, -0.048)), (0.044 * s, 0.048 * s, 0.032 * s), COL_BOOT, (0.0, 0.30), (0.0, yaw, 0.0))  # cartridge pouch
    mb.add_cyl(xform((-0.074, 0.275, -0.020)), xform((-0.074, 0.235, -0.020)), 0.022 * s, 0.022 * s, 7, COL_IRON_MID, (0.0, 0.55))  # canteen
    if helmet == "shako":
        mb.add_cyl(xform((-0.064, 0.445, 0.068)), xform((0.058, 0.298, 0.070)), 0.011 * s, 0.011 * s, 6, COL_BELT_WHITE, (0.0, 0.05))
        mb.add_cyl(xform((0.064, 0.445, 0.068)), xform((-0.058, 0.298, 0.070)), 0.011 * s, 0.011 * s, 6, COL_BELT_WHITE, (0.0, 0.05))
    # Field cowhide knapsack with rolled wool greatcoat bedroll & tin mess kit
    mb.add_box(xform((0.0, 0.382, -0.092)), (0.105 * s, 0.125 * s, 0.056 * s), COL_LEATHER, (0.0, 0.30), (0.0, yaw, 0.0))
    mb.add_cyl(xform((-0.058, 0.456, -0.092)), xform((0.058, 0.456, -0.092)), 0.022 * s, 0.022 * s, 8, COL_BELT_WHITE if helmet == "shako" else COL_SANDBAG, (0.0, 0.05))
    mb.add_cyl(xform((0.0, 0.382, -0.124)), xform((0.0, 0.382, -0.132)), 0.028 * s, 0.028 * s, 8, COL_IRON_MID, (0.0, 0.55))

    # Sculpted neck, head, nose ridge & Victorian mustache
    mb.add_cyl(xform((0.0, 0.475, 0.0)), xform((0.0, 0.512, 0.0)), 0.028 * s, 0.025 * s, 8, COL_SKIN, (0.0, 0.05))
    mb.add_ellipsoid(xform((0.0, 0.548, 0.008)), (0.046 * s, 0.054 * s, 0.052 * s), 7, 10, COL_SKIN, (0.0, 0.05), (0.0, yaw, 0.0))
    mb.add_ellipsoid(xform((0.0, 0.534, 0.056)), (0.022 * s, 0.008 * s, 0.012 * s), 4, 6, COL_HORSE_MANE, (0.0, 0.05), (0.0, yaw, 0.0))  # mustache

    # Detailed Historical Headgear
    if helmet == "shako":
        # Sculpted tall flared 19th-century bell-top shako with curved visor, gold chin-scales, embossed brass plate & tall plume
        mb.add_lathe_y(xform((0.0, 0.572, -0.002)), [
            (0.050 * s, 0.000),
            (0.052 * s, 0.035 * s),
            (0.058 * s, 0.075 * s),
            (0.064 * s, 0.105 * s),
        ], 14, COL_SHAKO, (0.0, 0.30))
        mb.add_cyl(xform((0.0, 0.578, 0.0)), xform((0.0, 0.590, 0.0)), 0.053 * s, 0.053 * s, 12, COL_GOLD, (0.0, 0.80))
        mb.add_box(xform((0.0, 0.576, 0.052)), (0.084 * s, 0.012 * s, 0.042 * s), COL_BOOT, (0.0, 0.30), (0.20, yaw, 0.0))
        mb.add_box(xform((0.0, 0.625, 0.058)), (0.036 * s, 0.046 * s, 0.012 * s), COL_GOLD, (0.0, 0.80), (0.0, yaw, 0.0))
        mb.add_cyl(xform((0.0, 0.678, 0.008)), xform((0.0, 0.745, 0.014)), 0.014 * s, 0.022 * s, 8, COL_FLAG_BASE, (0.95, 0.05))
        mb.add_ellipsoid(xform((0.0, 0.750, 0.016)), (0.022 * s, 0.026 * s, 0.022 * s), 5, 7, COL_FLAG_BASE, (0.95, 0.05), (0.0, yaw, 0.0))
    elif helmet == "trench":
        # Sculpted late-era Adrian/Brodie steel combat helmet with top comb ridge & chinstrap
        mb.add_lathe_y(xform((0.0, 0.568, 0.0)), [
            (0.082 * s, 0.000),
            (0.074 * s, 0.014 * s),
            (0.058 * s, 0.026 * s),
            (0.052 * s, 0.054 * s),
            (0.030 * s, 0.072 * s),
            (0.004 * s, 0.078 * s),
        ], 14, COL_HELMET, (0.0, 0.55))
        mb.add_box(xform((0.0, 0.635, 0.0)), (0.014 * s, 0.022 * s, 0.082 * s), COL_HELMET, (0.0, 0.55), (0.0, yaw, 0.0))
    elif helmet == "kepi":
        mb.add_cyl(xform((0.0, 0.576, -0.005)), xform((0.0, 0.636, 0.008)), 0.051 * s, 0.044 * s, 12, COL_UNIFORM_DARK, (0.85, 0.05))
        mb.add_cyl(xform((0.0, 0.580, -0.003)), xform((0.0, 0.592, -0.001)), 0.052 * s, 0.052 * s, 12, COL_GOLD, (0.0, 0.80))
        mb.add_box(xform((0.0, 0.578, 0.050)), (0.076 * s, 0.012 * s, 0.042 * s), COL_BOOT, (0.0, 0.30), (0.22, yaw, 0.0))

    # Articulated bent-elbow arms, cuffs, gloved hands & detailed weaponry
    l_sh = (-0.092, 0.432, 0.0)
    r_sh = (0.092, 0.432, 0.0)
    if pose == "rifle":
        l_elb = (-0.095, 0.355, 0.068)
        r_elb = (0.105, 0.345, 0.045)
        l_hand = (-0.012, 0.378, 0.145)
        r_hand = (0.058, 0.345, 0.100)
        for p_a, p_b in [(l_sh, l_elb), (l_elb, l_hand), (r_sh, r_elb), (r_elb, r_hand)]:
            mb.add_cyl(xform(p_a), xform(p_b), 0.023 * s, 0.020 * s, 7, COL_UNIFORM_BASE, (0.90, 0.05))
        mb.add_ellipsoid(xform(l_hand), (0.019 * s, 0.018 * s, 0.022 * s), 4, 6, COL_SKIN, (0.0, 0.05), (0.0, yaw, 0.0))
        mb.add_ellipsoid(xform(r_hand), (0.019 * s, 0.018 * s, 0.022 * s), 4, 6, COL_SKIN, (0.0, 0.05), (0.0, yaw, 0.0))
        # Detailed percussion rifled musket: walnut stock, brass bands, steel barrel & long gleaming socket bayonet
        m_butt = (0.078, 0.295, 0.038)
        m_grip = (0.052, 0.345, 0.095)
        m_mid = (-0.012, 0.418, 0.188)
        m_tip = (-0.072, 0.568, 0.325)
        b_tip = (-0.115, 0.678, 0.420)
        mb.add_cyl(xform(m_butt), xform(m_grip), 0.022 * s, 0.016 * s, 7, COL_WOOD, (0.0, 0.30))
        mb.add_cyl(xform(m_grip), xform(m_mid), 0.016 * s, 0.013 * s, 7, COL_WOOD, (0.0, 0.30))
        mb.add_cyl(xform(m_mid), xform(m_tip), 0.010 * s, 0.008 * s, 7, COL_IRON_DARK, (0.0, 0.55))
        mb.add_cyl(xform((-0.022, 0.440, 0.208)), xform((-0.032, 0.464, 0.230)), 0.014 * s, 0.014 * s, 6, COL_BRASS, (0.0, 0.80))
        mb.add_cyl(xform(m_tip), xform(b_tip), 0.007 * s, 0.002 * s, 6, COL_STEEL, (0.0, 0.80))
    elif pose == "flag":
        r_elb = (0.115, 0.375, 0.045)
        r_hand = (0.105, 0.468, 0.092)
        l_elb = (-0.115, 0.365, 0.035)
        l_hand = (-0.120, 0.380, 0.105)
        for p_a, p_b in [(r_sh, r_elb), (r_elb, r_hand), (l_sh, l_elb), (l_elb, l_hand)]:
            mb.add_cyl(xform(p_a), xform(p_b), 0.023 * s, 0.020 * s, 7, COL_UNIFORM_BASE, (0.90, 0.05))
        mb.add_ellipsoid(xform(r_hand), (0.019 * s, 0.018 * s, 0.020 * s), 4, 6, COL_BELT_WHITE, (0.0, 0.05), (0.0, yaw, 0.0))
        mb.add_ellipsoid(xform(l_hand), (0.019 * s, 0.018 * s, 0.020 * s), 4, 6, COL_BELT_WHITE, (0.0, 0.05), (0.0, yaw, 0.0))
        # Tall gilded-finial regimental standard + flowing gold-bordered banner
        p_bot = (0.105, 0.00, 0.092)
        p_top = (0.105, 1.12, 0.092)
        mb.add_cyl(xform(p_bot), xform(p_top), 0.012 * s, 0.010 * s, 7, COL_WOOD_LIGHT, (0.0, 0.30))
        mb.add_ellipsoid(xform((0.105, 1.155, 0.092)), (0.020 * s, 0.042 * s, 0.020 * s), 5, 7, COL_GOLD, (0.0, 0.80))
        mb.add_wavy_banner(xform((0.105, 1.105, 0.092)), 0.42 * s, 0.26 * s, rot_euler((0.0, 0.0, -1.0), 0.0, yaw, 0.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)
        # Officer's curved steel sabre with gilded basket hilt
        mb.add_ellipsoid(xform(l_hand), (0.024 * s, 0.024 * s, 0.024 * s), 5, 6, COL_GOLD, (0.0, 0.80))
        mb.add_cyl(xform(l_hand), xform((-0.145, 0.50, 0.195)), 0.009 * s, 0.007 * s, 6, COL_STEEL, (0.0, 0.80))
        mb.add_cyl(xform((-0.145, 0.50, 0.195)), xform((-0.165, 0.63, 0.265)), 0.007 * s, 0.002 * s, 6, COL_STEEL, (0.0, 0.80))
    elif pose == "crew_ram":
        l_elb = (-0.085, 0.365, 0.075)
        r_elb = (0.105, 0.385, 0.055)
        l_hand = (-0.038, 0.390, 0.138)
        r_hand = (0.088, 0.448, 0.105)
        for p_a, p_b in [(l_sh, l_elb), (l_elb, l_hand), (r_sh, r_elb), (r_elb, r_hand)]:
            mb.add_cyl(xform(p_a), xform(p_b), 0.022 * s, 0.019 * s, 7, COL_UNIFORM_BASE, (0.90, 0.05))
        mb.add_cyl(xform((-0.14, 0.08, 0.165)), xform((0.175, 0.66, 0.095)), 0.010 * s, 0.010 * s, 6, COL_WOOD_LIGHT, (0.0, 0.30))
        mb.add_cyl(xform((0.158, 0.625, 0.100)), xform((0.198, 0.700, 0.088)), 0.025 * s, 0.023 * s, 7, COL_BELT_WHITE, (0.0, 0.05))
    else:
        l_elb = (-0.090, 0.355, 0.060)
        r_elb = (0.092, 0.360, 0.062)
        l_hand = (-0.048, 0.355, 0.128)
        r_hand = (0.058, 0.365, 0.128)
        for p_a, p_b in [(l_sh, l_elb), (l_elb, l_hand), (r_sh, r_elb), (r_elb, r_hand)]:
            mb.add_cyl(xform(p_a), xform(p_b), 0.022 * s, 0.019 * s, 7, COL_UNIFORM_BASE, (0.90, 0.05))


# ─── Model 1: 19th-Century Line Infantry Regiment (NO BASE — boots directly on terrain!) ───
def build_infantry_line():
    mb = MeshBuilder()
    # Crisp 4-man Victorian line regiment in organic two-rank echelon (officer/standard bearer + 3 bayoneted riflemen, ZERO plinth!)
    add_line_soldier(mb, 0.02, 0.0, -0.09, scale=0.95, pose="flag", helmet="shako", yaw=0.0)
    add_line_soldier(mb, -0.23, 0.0, 0.08, scale=0.89, pose="rifle", helmet="shako", yaw=-0.06)
    add_line_soldier(mb, 0.01, 0.0, 0.14, scale=0.88, pose="rifle", helmet="shako", yaw=0.02)
    add_line_soldier(mb, 0.24, 0.0, 0.07, scale=0.89, pose="rifle", helmet="shako", yaw=0.07)
    mb.export_glb(os.path.join(OUT_DIR, "infantry_line.glb"), "infantry_line")


# ─── Model 2: Late-Era Trench & Heavy Machine-Gun Squad (NO BASE — grounded directly!) ───
def build_infantry_trench():
    mb = MeshBuilder()
    # Curved 2-tier stacked burlap sandbag emplacement resting directly on the earth (y = -0.015 anchor)
    for row in range(2):
        n_bags = 7 if row == 0 else 6
        for bi in range(n_bags):
            t = (bi / max(1, n_bags - 1)) - 0.5
            ang = t * 1.25
            bx = math.sin(ang) * 0.36
            bz = 0.05 + math.cos(ang) * 0.22
            by = 0.025 + row * 0.054
            mb.add_ellipsoid((bx, by, bz), (0.074, 0.034, 0.046), 5, 8, COL_SANDBAG, (0.0, 0.05), (0.0, -ang, 0.0))
    # Heavy tripod water-cooled Maxim Machine Gun with brass jacket, ammo box & steel shield
    mb.add_cyl((0.0, 0.22, 0.14), (-0.10, -0.012, 0.03), 0.010, 0.008, 6, COL_IRON_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.22, 0.14), (0.10, -0.012, 0.03), 0.010, 0.008, 6, COL_IRON_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.22, 0.14), (0.0, -0.012, 0.26), 0.010, 0.008, 6, COL_IRON_DARK, (0.0, 0.55))
    mb.add_box((0.0, 0.245, 0.11), (0.068, 0.070, 0.145), COL_IRON_MID, (0.0, 0.55))
    mb.add_cyl((0.0, 0.254, 0.175), (0.0, 0.254, 0.405), 0.027, 0.022, 10, COL_BRASS, (0.0, 0.80))
    mb.add_box((0.0, 0.285, 0.215), (0.15, 0.115, 0.012), COL_IRON_DARK, (0.0, 0.55))
    mb.add_box((0.11, 0.045, 0.12), (0.075, 0.090, 0.052), COL_WOOD_DARK, (0.0, 0.30))
    # 3 steel-helmeted trench soldiers (commander/standard behind MG + 2 riflemen flanking)
    add_line_soldier(mb, 0.0, 0.0, -0.10, scale=0.90, pose="flag", helmet="trench", yaw=0.0)
    add_line_soldier(mb, -0.24, 0.0, -0.02, scale=0.87, pose="rifle", helmet="trench", yaw=-0.10)
    add_line_soldier(mb, 0.24, 0.0, -0.02, scale=0.87, pose="rifle", helmet="trench", yaw=0.10)
    mb.export_glb(os.path.join(OUT_DIR, "infantry_trench.glb"), "infantry_trench")


# ─── Model 3: Mounted Cavalry Squadron (Cuirassier Sabre + Lancer, NO BASE!) ───
def add_mounted_trooper(mb: MeshBuilder, ox: float, oy: float, oz: float, scale: float,
                        horse_col, weapon: str = "sabre", stride_sign: float = 1.0):
    s = scale
    def pt(x, y, z):
        return (ox + x * s, oy + y * s, oz + z * s)

    # Sculpted warhorse musculature (barrel, chest, withers, croup, arched neck, tapered muzzle, ears, bridle & flowing tail)
    mb.add_ellipsoid(pt(0.0, 0.325, 0.0), (0.100 * s, 0.112 * s, 0.250 * s), 8, 10, horse_col, (0.0, 0.30))
    mb.add_ellipsoid(pt(0.0, 0.358, 0.175), (0.092 * s, 0.104 * s, 0.106 * s), 6, 9, horse_col, (0.0, 0.30))
    mb.add_ellipsoid(pt(0.0, 0.348, -0.175), (0.096 * s, 0.108 * s, 0.112 * s), 6, 9, horse_col, (0.0, 0.30))
    # Arched neck, sculpted equine head, ears, leather bridle & brass bit
    mb.add_cyl(pt(0.0, 0.385, 0.185), pt(0.0, 0.568, 0.295), 0.066 * s, 0.042 * s, 9, horse_col, (0.0, 0.30))
    mb.add_ellipsoid(pt(0.0, 0.568, 0.335), (0.042 * s, 0.046 * s, 0.072 * s), 6, 8, horse_col, (0.0, 0.30), (0.28, 0.0, 0.0))
    mb.add_cyl(pt(0.0, 0.558, 0.355), pt(0.0, 0.505, 0.435), 0.036 * s, 0.024 * s, 8, horse_col, (0.0, 0.30))
    for ex_s in (-0.026, 0.026):
        mb.add_cyl(pt(ex_s, 0.605, 0.308), pt(ex_s * 1.15, 0.648, 0.316), 0.011 * s, 0.003 * s, 5, horse_col, (0.0, 0.30))
    mb.add_cyl(pt(-0.028, 0.515, 0.405), pt(0.028, 0.515, 0.405), 0.008 * s, 0.008 * s, 6, COL_BRASS, (0.0, 0.80))
    mb.add_cyl(pt(-0.026, 0.515, 0.405), pt(-0.040, 0.505, 0.165), 0.005 * s, 0.005 * s, 5, COL_LEATHER, (0.0, 0.30))
    mb.add_cyl(pt(0.026, 0.515, 0.405), pt(0.040, 0.505, 0.165), 0.005 * s, 0.005 * s, 5, COL_LEATHER, (0.0, 0.30))
    # Flowing crest mane & long swept tail
    mb.add_cyl(pt(0.0, 0.445, 0.155), pt(0.0, 0.610, 0.268), 0.022 * s, 0.016 * s, 6, COL_HORSE_MANE, (0.0, 0.05))
    mb.add_cyl(pt(0.0, 0.360, -0.265), pt(0.0, 0.245, -0.345), 0.028 * s, 0.020 * s, 7, COL_HORSE_MANE, (0.0, 0.05))
    mb.add_cyl(pt(0.0, 0.245, -0.345), pt(0.0, 0.115, -0.375), 0.020 * s, 0.008 * s, 6, COL_HORSE_MANE, (0.0, 0.05))

    # 4 articulated galloping equine legs with fetlocks & grounded iron-shod hooves (anchor -0.012)
    leg_specs = [
        ((-0.060, 0.27, 0.175), (-0.062, 0.135, 0.235 + 0.055 * stride_sign), (-0.062, -0.012, 0.29 + 0.065 * stride_sign)),
        ((0.060, 0.27, 0.175), (0.062, 0.135, 0.160 - 0.045 * stride_sign), (0.062, -0.012, 0.14 - 0.050 * stride_sign)),
        ((-0.062, 0.27, -0.175), (-0.064, 0.135, -0.225 - 0.045 * stride_sign), (-0.064, -0.012, -0.255 - 0.050 * stride_sign)),
        ((0.062, 0.27, -0.175), (0.064, 0.135, -0.150 + 0.045 * stride_sign), (0.064, -0.012, -0.120 + 0.050 * stride_sign)),
    ]
    for hip, knee, hoof in leg_specs:
        mb.add_cyl(pt(*hip), pt(*knee), 0.029 * s, 0.019 * s, 7, horse_col, (0.0, 0.30))
        mb.add_cyl(pt(*knee), pt(*hoof), 0.018 * s, 0.014 * s, 7, horse_col, (0.0, 0.30))
        mb.add_cyl(pt(hoof[0], -0.012, hoof[2]), pt(hoof[0], 0.024, hoof[2]), 0.020 * s, 0.018 * s, 7, COL_BOOT, (0.0, 0.30))

    # Gold-trimmed faction shabraque saddlecloth, leather saddle & rolled cavalry cloak
    mb.add_box(pt(0.0, 0.365, -0.02), (0.226 * s, 0.145 * s, 0.255 * s), COL_UNIFORM_BASE, (0.92, 0.05))
    mb.add_box(pt(0.0, 0.305, -0.02), (0.232 * s, 0.018 * s, 0.260 * s), COL_GOLD, (0.0, 0.80))
    mb.add_box(pt(0.0, 0.448, -0.01), (0.145 * s, 0.036 * s, 0.165 * s), COL_LEATHER, (0.0, 0.30))
    mb.add_cyl(pt(-0.072, 0.468, -0.115), pt(0.072, 0.468, -0.115), 0.026 * s, 0.026 * s, 7, COL_BELT_WHITE, (0.0, 0.05))

    # Mounted Cuirassier / Hussar Trooper
    mb.add_cyl(pt(-0.102, 0.42, 0.0), pt(-0.112, 0.245, 0.03), 0.029 * s, 0.025 * s, 7, COL_BOOT, (0.0, 0.30))
    mb.add_cyl(pt(0.102, 0.42, 0.0), pt(0.112, 0.245, 0.03), 0.029 * s, 0.025 * s, 7, COL_BOOT, (0.0, 0.30))
    torso_col = COL_STEEL if weapon == "sabre" else COL_UNIFORM_BASE
    torso_uv = (0.18, 0.80) if weapon == "sabre" else (0.92, 0.05)
    mb.add_lathe_y(pt(0.0, 0.445, -0.005), [
        (0.068 * s, 0.0),
        (0.074 * s, 0.065 * s),
        (0.086 * s, 0.145 * s),
        (0.076 * s, 0.185 * s),
    ], 10, torso_col, torso_uv)
    mb.add_ellipsoid(pt(-0.088, 0.605, 0.005), (0.032 * s, 0.022 * s, 0.036 * s), 4, 6, COL_GOLD, (0.0, 0.80))
    mb.add_ellipsoid(pt(0.088, 0.605, 0.005), (0.032 * s, 0.022 * s, 0.036 * s), 4, 6, COL_GOLD, (0.0, 0.80))
    # Head & crested dragoon / czapka cavalry helmet with sweeping horsehair crest
    mb.add_ellipsoid(pt(0.0, 0.688, 0.018), (0.046 * s, 0.052 * s, 0.048 * s), 6, 8, COL_SKIN, (0.0, 0.05))
    mb.add_ellipsoid(pt(0.0, 0.728, 0.014), (0.054 * s, 0.048 * s, 0.062 * s), 6, 10, COL_BRASS if weapon == "sabre" else COL_SHAKO, (0.0, 0.80 if weapon == "sabre" else 0.30))
    mb.add_box(pt(0.0, 0.768, 0.005), (0.018 * s, 0.032 * s, 0.075 * s), COL_GOLD, (0.0, 0.80))
    mb.add_cyl(pt(0.0, 0.780, -0.010), pt(0.0, 0.685, -0.095), 0.020 * s, 0.010 * s, 7, COL_FLAG_BASE, (0.95, 0.05))
    # Left rein arm
    mb.add_cyl(pt(-0.085, 0.595, 0.01), pt(-0.082, 0.535, 0.09), 0.022 * s, 0.019 * s, 6, COL_UNIFORM_BASE, (0.90, 0.05))
    mb.add_cyl(pt(-0.082, 0.535, 0.09), pt(-0.040, 0.505, 0.165), 0.019 * s, 0.017 * s, 6, COL_UNIFORM_BASE, (0.90, 0.05))
    if weapon == "sabre":
        mb.add_cyl(pt(0.085, 0.595, 0.01), pt(0.125, 0.635, 0.065), 0.022 * s, 0.019 * s, 6, COL_UNIFORM_BASE, (0.90, 0.05))
        mb.add_cyl(pt(0.125, 0.635, 0.065), pt(0.145, 0.705, 0.110), 0.019 * s, 0.017 * s, 6, COL_UNIFORM_BASE, (0.90, 0.05))
        mb.add_ellipsoid(pt(0.145, 0.708, 0.115), (0.024 * s, 0.024 * s, 0.024 * s), 5, 6, COL_GOLD, (0.0, 0.80))
        mb.add_cyl(pt(0.145, 0.715, 0.120), pt(0.158, 0.825, 0.235), 0.011 * s, 0.008 * s, 6, COL_STEEL, (0.0, 0.80))
        mb.add_cyl(pt(0.158, 0.825, 0.235), pt(0.168, 0.945, 0.320), 0.008 * s, 0.002 * s, 6, COL_STEEL, (0.0, 0.80))
    else:
        mb.add_cyl(pt(0.085, 0.595, 0.01), pt(0.125, 0.545, 0.120), 0.022 * s, 0.019 * s, 6, COL_UNIFORM_BASE, (0.90, 0.05))
        mb.add_cyl(pt(0.125, 0.28, 0.04), pt(0.135, 1.15, 0.24), 0.011 * s, 0.008 * s, 7, COL_WOOD_LIGHT, (0.0, 0.30))
        mb.add_cyl(pt(0.135, 1.15, 0.24), pt(0.138, 1.26, 0.268), 0.012 * s, 0.002 * s, 6, COL_STEEL, (0.0, 0.80))
        mb.add_wavy_banner(pt(0.134, 1.13, 0.235), 0.30 * s, 0.14 * s, (0.0, -0.1, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)


def build_cavalry_hussar():
    mb = MeshBuilder()
    # Twin charging cavalry troopers directly on the terrain (ZERO base disc!)
    add_mounted_trooper(mb, -0.16, 0.0, 0.07, scale=0.86, horse_col=COL_HORSE_BAY, weapon="sabre", stride_sign=1.0)
    add_mounted_trooper(mb, 0.17, 0.0, -0.07, scale=0.82, horse_col=COL_HORSE_CHEST, weapon="lance", stride_sign=-1.0)
    mb.export_glb(os.path.join(OUT_DIR, "cavalry_hussar.glb"), "cavalry_hussar")


# ─── Model 4: 19th-Century Field Artillery Battery (NO BASE — wheels & boots directly on terrain!) ───
def build_artillery_battery():
    mb = MeshBuilder()
    y0 = -0.008
    # Twin 12-spoke hardwood carriage wheels with banded iron tires & brass hubcaps
    wheel_r = 0.172
    wheel_y = y0 + wheel_r
    mb.add_wheel((-0.162, wheel_y, 0.07), wheel_r, 0.026, 0.036, 12, COL_WOOD, COL_IRON_DARK, COL_BRASS, axis="x")
    mb.add_wheel((0.162, wheel_y, 0.07), wheel_r, 0.026, 0.036, 12, COL_WOOD, COL_IRON_DARK, COL_BRASS, axis="x")
    # Heavy reinforced axle & twin-cheek split-trail gun carriage sweeping back to iron earth spade + aiming handspike
    mb.add_cyl((-0.20, wheel_y, 0.07), (0.20, wheel_y, 0.07), 0.027, 0.027, 8, COL_WOOD_DARK, (0.0, 0.30))
    mb.add_cyl((-0.058, wheel_y + 0.02, 0.11), (-0.042, y0 + 0.024, -0.34), 0.035, 0.026, 7, COL_WOOD, (0.0, 0.30))
    mb.add_cyl((0.058, wheel_y + 0.02, 0.11), (0.042, y0 + 0.024, -0.34), 0.035, 0.026, 7, COL_WOOD, (0.0, 0.30))
    mb.add_box((0.0, y0 + 0.030, -0.33), (0.15, 0.048, 0.060), COL_IRON_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, y0 + 0.045, -0.32), (0.0, y0 + 0.13, -0.49), 0.014, 0.011, 6, COL_WOOD_LIGHT, (0.0, 0.30))
    # Ornate flared 12-pounder bronze field cannon barrel with reinforcing rings & muzzle astragal
    b_segs = [
        ((0.0, wheel_y + 0.086, -0.115), (0.0, wheel_y + 0.098, 0.02), 0.064, 0.058),
        ((0.0, wheel_y + 0.098, 0.02), (0.0, wheel_y + 0.118, 0.25), 0.055, 0.042),
        ((0.0, wheel_y + 0.118, 0.25), (0.0, wheel_y + 0.132, 0.385), 0.041, 0.036),
        ((0.0, wheel_y + 0.132, 0.385), (0.0, wheel_y + 0.137, 0.435), 0.050, 0.043),
    ]
    for p0, p1, r0, r1 in b_segs:
        mb.add_cyl(p0, p1, r0, r1, 14, COL_BRASS, (0.0, 0.80))
    # Reinforcing brass rings along barrel
    for rz_ring, rr_ring in [(-0.08, 0.067), (0.03, 0.060), (0.24, 0.046)]:
        ry_ring = wheel_y + 0.090 + (rz_ring + 0.115) * 0.095
        mb.add_cyl((0.0, ry_ring, rz_ring - 0.012), (0.0, ry_ring + 0.002, rz_ring + 0.012), rr_ring, rr_ring, 14, COL_GOLD, (0.0, 0.80))
    # Cascabel breech knob & dark rifled bore interior
    mb.add_ellipsoid((0.0, wheel_y + 0.082, -0.145), (0.032, 0.032, 0.034), 6, 8, COL_BRASS, (0.0, 0.80))
    mb.add_cyl((0.0, wheel_y + 0.136, 0.432), (0.0, wheel_y + 0.138, 0.442), 0.024, 0.024, 10, COL_IRON_DARK, (0.0, 0.55))
    # Trunnions, iron cap-squares & brass elevation screw
    mb.add_cyl((-0.095, wheel_y + 0.098, 0.06), (0.095, wheel_y + 0.098, 0.06), 0.019, 0.019, 7, COL_BRASS, (0.0, 0.80))
    mb.add_cyl((0.0, wheel_y + 0.02, -0.055), (0.0, wheel_y + 0.088, -0.055), 0.014, 0.014, 7, COL_IRON_MID, (0.0, 0.80))

    # Stacked iron cannonball pyramid & brass-clasped timber limber ammo chest resting directly on terrain
    cb_r = 0.030
    for bx, bz in [(-0.30, -0.12), (-0.24, -0.12), (-0.27, -0.172)]:
        mb.add_ellipsoid((bx, cb_r - 0.006, bz), (cb_r, cb_r, cb_r), 5, 7, COL_IRON_DARK, (0.0, 0.55))
    mb.add_ellipsoid((-0.27, cb_r * 2.55 - 0.006, -0.137), (cb_r, cb_r, cb_r), 5, 7, COL_IRON_DARK, (0.0, 0.55))
    mb.add_box((0.27, 0.056, -0.20), (0.145, 0.125, 0.125), COL_WOOD_DARK, (0.0, 0.30), (0.0, -0.25, 0.0))
    mb.add_box((0.27, 0.124, -0.20), (0.152, 0.022, 0.132), COL_IRON_MID, (0.0, 0.55), (0.0, -0.25, 0.0))
    mb.add_box((0.25, 0.095, -0.135), (0.036, 0.028, 0.014), COL_BRASS, (0.0, 0.80), (0.0, -0.25, 0.0))

    # 2 articulated uniformed artillery crewmen directly on ground
    add_line_soldier(mb, -0.30, 0.0, 0.08, scale=0.80, pose="crew_gun", helmet="kepi", yaw=0.32)
    add_line_soldier(mb, 0.30, 0.0, 0.06, scale=0.80, pose="crew_ram", helmet="kepi", yaw=-0.35)
    mb.export_glb(os.path.join(OUT_DIR, "artillery_battery.glb"), "artillery_battery")


# ─── Model 5: 19th-Century 3-Masted Naval Frigate / Ship of the Line ───────────
def build_warship_frigate():
    mb = MeshBuilder()
    # Sculpted tapered wooden warship hull (+Z bow, -Z stern) with guaranteed outward normals
    stations = [
        # (z, half_w_bot, half_w_mid, half_w_top, y_bot, y_mid, y_top)
        (-0.48, 0.105, 0.145, 0.132, 0.015, 0.11, 0.220),  # stern gallery
        (-0.28, 0.148, 0.195, 0.178, -0.02, 0.09, 0.180),
        (0.00,  0.165, 0.212, 0.192, -0.025, 0.085, 0.174), # midships
        (0.28,  0.130, 0.176, 0.162, -0.02, 0.09, 0.184),
        (0.47,  0.038, 0.064, 0.060, 0.00, 0.10, 0.200),
        (0.58,  0.005, 0.010, 0.010, 0.03, 0.11, 0.215),    # sharp cutwater bow
    ]
    for i in range(len(stations) - 1):
        s0, s1 = stations[i], stations[i + 1]
        for side in (-1.0, 1.0):
            out_h = (side, 0.05, 0.15 if i >= 3 else 0.0)
            p00 = (side * s0[1], s0[4], s0[0])
            p01 = (side * s0[2], s0[5], s0[0])
            p10 = (side * s1[1], s1[4], s1[0])
            p11 = (side * s1[2], s1[5], s1[0])
            mb.add_quad_outward(p00, p10, p11, p01, out_h, COL_HULL_COPPER, (0.0, 0.55))
            ym0 = s0[5] + (s0[6] - s0[5]) * 0.45
            ym1 = s1[5] + (s1[6] - s1[5]) * 0.45
            q00 = (side * s0[2], s0[5], s0[0])
            q01 = (side * ((s0[2] + s0[3]) * 0.5), ym0, s0[0])
            q10 = (side * s1[2], s1[5], s1[0])
            q11 = (side * ((s1[2] + s1[3]) * 0.5), ym1, s1[0])
            r01 = (side * s0[3], s0[6], s0[0])
            r11 = (side * s1[3], s1[6], s1[0])
            mb.add_quad_outward(q00, q10, q11, q01, out_h, COL_HULL_OCHRE, (0.0, 0.30))
            mb.add_quad_outward(q01, q11, r11, r01, out_h, COL_HULL_DARK, (0.0, 0.30))
        # Teak main deck (+Y outward)
        mb.add_quad_outward((-s0[3], s0[6] - 0.015, s0[0]), (s0[3], s0[6] - 0.015, s0[0]), (s1[3], s1[6] - 0.015, s1[0]), (-s1[3], s1[6] - 0.015, s1[0]), (0.0, 1.0, 0.0), COL_DECK_TEAK, (0.0, 0.30))
    # Broadside naval cannon barrels peeking out along both gunport rows + waist lifeboats
    for gz in (-0.24, -0.11, 0.02, 0.15, 0.27):
        for side in (-1.0, 1.0):
            mb.add_cyl((side * 0.155, 0.118, gz), (side * 0.228, 0.120, gz), 0.011, 0.008, 6, COL_IRON_DARK, (0.0, 0.55))
    # Slung clinker ship's boats in davits on port & starboard quarters
    for side in (-1.0, 1.0):
        mb.add_ellipsoid((side * 0.185, 0.185, -0.18), (0.028, 0.022, 0.072), 4, 6, COL_LIFEBOAT, (0.0, 0.30))
    # Gilded figurehead under bowsprit & cathead anchor timbers
    mb.add_ellipsoid((0.0, 0.195, 0.595), (0.016, 0.028, 0.026), 4, 6, COL_GOLD, (0.0, 0.80))
    for side in (-1.0, 1.0):
        mb.add_box((side * 0.085, 0.192, 0.44), (0.045, 0.016, 0.016), COL_WOOD_DARK, (0.0, 0.30))
    # Transom stern gallery with gilded windows (-Z outward)
    s0 = stations[0]
    mb.add_quad_outward((-s0[1], s0[4], s0[0]), (s0[1], s0[4], s0[0]), (s0[2], s0[5], s0[0]), (-s0[2], s0[5], s0[0]), (0.0, 0.0, -1.0), COL_HULL_COPPER, (0.0, 0.55))
    mb.add_quad_outward((-s0[2], s0[5], s0[0]), (s0[2], s0[5], s0[0]), (s0[3], s0[6], s0[0]), (-s0[3], s0[6], s0[0]), (0.0, 0.0, -1.0), COL_HULL_DARK, (0.0, 0.30))
    mb.add_box((0.0, 0.175, -0.486), (0.20, 0.045, 0.018), COL_GOLD, (0.0, 0.80))
    mb.add_box((0.0, 0.175, -0.494), (0.16, 0.028, 0.008), COL_WINDOW_GLOW, (0.0, 0.80))
    # Bowsprit spar & twin jib sails
    mb.add_cyl((0.0, 0.185, 0.45), (0.0, 0.34, 0.82), 0.018, 0.009, 6, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_tri((0.0, 0.32, 0.78), (0.0, 0.66, 0.24), (0.0, 0.22, 0.46), COL_SAIL_CANVAS, (0.0, 0.95), double_sided=True)
    mb.add_tri((0.0, 0.27, 0.64), (0.0, 0.52, 0.24), (0.0, 0.21, 0.38), COL_SAIL_CANVAS, (0.0, 0.95), double_sided=True)

    # 3 tall wooden masts (fore, main, mizzen) with yards, crow's nests, shrouds & 3-tier billowing sails
    mast_specs = [
        (0.24, 0.82, 0.39, 0.28, 0.18),   # foremast
        (-0.02, 0.94, 0.45, 0.33, 0.22),  # mainmast
        (-0.27, 0.74, 0.33, 0.24, 0.16),  # mizzenmast
    ]
    for mz, mh, w1, w2, w3 in mast_specs:
        mb.add_cyl((0.0, 0.15, mz), (0.0, mh, mz), 0.018, 0.009, 7, COL_WOOD, (0.0, 0.30))
        mb.add_box((0.0, mh * 0.54, mz), (0.092, 0.018, 0.082), COL_WOOD_DARK, (0.0, 0.30))
        # Port & starboard standing shroud ropes to hull channels
        for side in (-1.0, 1.0):
            mb.add_cyl((side * 0.155, 0.175, mz - 0.02), (side * 0.018, mh * 0.54, mz), 0.004, 0.003, 4, COL_WOOD_DARK, (0.0, 0.30))
        # Course, topsail & topgallant sails
        y_lo = mh * 0.40
        mb.add_cyl((-w1 * 0.54, y_lo + 0.085, mz + 0.015), (w1 * 0.54, y_lo + 0.085, mz + 0.015), 0.010, 0.010, 5, COL_WOOD_LIGHT, (0.0, 0.30))
        mb.add_curved_sail((0.0, y_lo, mz + 0.025), w1, mh * 0.22, 0.072, COL_SAIL_CANVAS)
        y_mid = mh * 0.65
        mb.add_cyl((-w2 * 0.54, y_mid + 0.070, mz + 0.015), (w2 * 0.54, y_mid + 0.070, mz + 0.015), 0.008, 0.008, 5, COL_WOOD_LIGHT, (0.0, 0.30))
        mb.add_curved_sail((0.0, y_mid, mz + 0.022), w2, mh * 0.19, 0.056, COL_SAIL_CANVAS)
        y_hi = mh * 0.85
        mb.add_cyl((-w3 * 0.54, y_hi + 0.048, mz + 0.014), (w3 * 0.54, y_hi + 0.048, mz + 0.014), 0.006, 0.006, 5, COL_WOOD_LIGHT, (0.0, 0.30))
        mb.add_curved_sail((0.0, y_hi, mz + 0.020), w3, mh * 0.13, 0.036, COL_SAIL_CANVAS)
    # Stern gaff spanker sail behind mizzenmast
    mb.add_quad((0.0, 0.24, -0.28), (0.0, 0.26, -0.49), (0.0, 0.52, -0.45), (0.0, 0.50, -0.28), COL_SAIL_CANVAS, (0.0, 0.95), double_sided=True)
    # Auxiliary steam funnel between fore & main masts (19th-c. screw frigate!)
    mb.add_cyl((0.0, 0.16, 0.11), (0.0, 0.37, 0.11), 0.030, 0.028, 8, COL_IRON_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.31, 0.11), (0.0, 0.345, 0.11), 0.032, 0.032, 8, COL_HULL_OCHRE, (0.0, 0.30))
    # Stern naval ensign staff + fluttering faction ensign + mainmast pennant
    mb.add_cyl((0.0, 0.20, -0.46), (0.0, 0.49, -0.54), 0.010, 0.006, 5, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_wavy_banner((0.0, 0.48, -0.54), 0.30, 0.17, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=False)
    mb.add_wavy_banner((0.0, 0.935, -0.02), 0.24, 0.065, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)

    mb.export_glb(os.path.join(OUT_DIR, "warship_frigate.glb"), "warship_frigate")


# ─── Model 6: Ironclad / Dreadnought Battleship ────────────────────────────────
def build_warship_ironclad():
    mb = MeshBuilder()
    # Heavy armored tumblehome steel hull with pronounced ram bow (+Z forward) & guaranteed outward normals
    stations = [
        (-0.56, 0.125, 0.160, 0.138, 0.00, 0.08, 0.160),
        (-0.32, 0.180, 0.228, 0.200, -0.025, 0.08, 0.166),
        (0.04,  0.192, 0.240, 0.212, -0.025, 0.08, 0.172),
        (0.36,  0.136, 0.172, 0.155, -0.02, 0.085, 0.184),
        (0.56,  0.042, 0.052, 0.046, -0.01, 0.095, 0.200),
        (0.68,  0.012, 0.008, 0.006, 0.01, 0.065, 0.185),  # ram bow
    ]
    for i in range(len(stations) - 1):
        s0, s1 = stations[i], stations[i + 1]
        for side in (-1.0, 1.0):
            out_h = (side, 0.05, 0.15 if i >= 3 else 0.0)
            p00 = (side * s0[1], s0[4], s0[0])
            p01 = (side * s0[2], s0[5], s0[0])
            p10 = (side * s1[1], s1[4], s1[0])
            p11 = (side * s1[2], s1[5], s1[0])
            r01 = (side * s0[3], s0[6], s0[0])
            r11 = (side * s1[3], s1[6], s1[0])
            mb.add_quad_outward(p00, p10, p11, p01, out_h, COL_HULL_COPPER, (0.0, 0.55))
            mb.add_quad_outward(p01, p11, r11, r01, out_h, COL_IRONCLAD, (0.0, 0.55))
        mb.add_quad_outward((-s0[3], s0[6], s0[0]), (s0[3], s0[6], s0[0]), (s1[3], s1[6], s1[0]), (-s1[3], s1[6], s1[0]), (0.0, 1.0, 0.0), COL_DECK_TEAK, (0.0, 0.30))
    # Stern plates (-Z outward)
    s0 = stations[0]
    mb.add_quad_outward((-s0[1], s0[4], s0[0]), (s0[1], s0[4], s0[0]), (s0[2], s0[5], s0[0]), (-s0[2], s0[5], s0[0]), (0.0, 0.0, -1.0), COL_HULL_COPPER, (0.0, 0.55))
    mb.add_quad_outward((-s0[2], s0[5], s0[0]), (s0[2], s0[5], s0[0]), (s0[3], s0[6], s0[0]), (-s0[3], s0[6], s0[0]), (0.0, 0.0, -1.0), COL_IRONCLAD_DK, (0.0, 0.55))

    # Central Armored Citadel Superstructure & Conning Bridge
    mb.add_box((0.0, 0.215, 0.0), (0.24, 0.11, 0.44), COL_IRONCLAD, (0.0, 0.55))
    mb.add_box((0.0, 0.295, 0.14), (0.16, 0.085, 0.13), COL_IRONCLAD_DK, (0.0, 0.55))
    mb.add_box((0.0, 0.355, 0.14), (0.22, 0.032, 0.075), COL_STEEL, (0.0, 0.80))  # bridge wings
    # Twin raked armored smokestacks (ochre/faction collar band + black cowl)
    for fz in (0.02, -0.14):
        mb.add_cyl((0.0, 0.26, fz), (0.0, 0.52, fz - 0.03), 0.046, 0.042, 10, COL_HULL_OCHRE, (0.0, 0.55))
        mb.add_cyl((0.0, 0.46, fz - 0.022), (0.0, 0.535, fz - 0.032), 0.045, 0.045, 10, COL_IRON_DARK, (0.0, 0.55))
        mb.add_cyl((0.0, 0.36, fz - 0.011), (0.0, 0.41, fz - 0.017), 0.047, 0.047, 10, COL_UNIFORM_BASE, (0.90, 0.55))

    # Fore & Aft Heavy Armored Twin-Gun Turrets with gleaming steel naval rifles
    def add_turret(tz: float, ty: float, aim_dir: float):
        mb.add_cyl((0.0, ty, tz), (0.0, ty + 0.068, tz), 0.088, 0.076, 10, COL_IRONCLAD_DK, (0.0, 0.80))
        mb.add_ellipsoid((0.0, ty + 0.068, tz), (0.076, 0.026, 0.076), 4, 8, COL_IRONCLAD, (0.0, 0.80))
        for gx in (-0.026, 0.026):
            mb.add_cyl((gx, ty + 0.044, tz + aim_dir * 0.05), (gx, ty + 0.058, tz + aim_dir * 0.25), 0.014, 0.010, 7, COL_STEEL, (0.0, 0.80))

    add_turret(0.32, 0.172, 1.0)
    add_turret(-0.34, 0.160, -1.0)
    # Tripod Dreadnought fighting mast + crow's nest + rangefinder yard
    mb.add_cyl((0.0, 0.33, 0.11), (0.0, 0.72, 0.11), 0.018, 0.011, 7, COL_IRONCLAD_DK, (0.0, 0.55))
    mb.add_cyl((-0.07, 0.27, 0.05), (0.0, 0.62, 0.11), 0.011, 0.008, 5, COL_IRONCLAD_DK, (0.0, 0.55))
    mb.add_cyl((0.07, 0.27, 0.05), (0.0, 0.62, 0.11), 0.011, 0.008, 5, COL_IRONCLAD_DK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.60, 0.11), (0.0, 0.64, 0.11), 0.052, 0.048, 8, COL_IRONCLAD, (0.0, 0.55))
    mb.add_cyl((-0.14, 0.55, 0.11), (0.14, 0.55, 0.11), 0.007, 0.007, 5, COL_STEEL, (0.0, 0.80))
    # Secondary casemate guns & ship's boats on ironclad superstructure
    for cz in (-0.12, 0.04, 0.16):
        for side in (-1.0, 1.0):
            mb.add_cyl((side * 0.12, 0.215, cz), (side * 0.185, 0.218, cz), 0.009, 0.007, 6, COL_STEEL, (0.0, 0.80))
    for side in (-1.0, 1.0):
        mb.add_ellipsoid((side * 0.135, 0.285, -0.08), (0.026, 0.020, 0.068), 4, 6, COL_LIFEBOAT, (0.0, 0.30))
    # Stern naval ensign + mast battle flag
    mb.add_cyl((0.0, 0.16, -0.51), (0.0, 0.42, -0.56), 0.009, 0.006, 5, COL_STEEL, (0.0, 0.80))
    mb.add_wavy_banner((0.0, 0.41, -0.56), 0.26, 0.15, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=False)
    mb.add_wavy_banner((0.0, 0.715, 0.11), 0.20, 0.07, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)

    mb.export_glb(os.path.join(OUT_DIR, "warship_ironclad.glb"), "warship_ironclad")


# ─── Helper: Sculpted Multi-Station Ship Hull ──────────────────────────────────
def _add_lofted_hull(mb: MeshBuilder, stations, col_bot, col_mid, col_top, col_deck, uv_bot=(0.0, 0.55), uv_mid=(0.0, 0.55), uv_top=(0.0, 0.55), stern_col=None):
    """Builds a watertight sculpted ship hull from cross-section stations (z, hw_b, hw_m, hw_t, y_b, y_m, y_t)."""
    for i in range(len(stations) - 1):
        s0, s1 = stations[i], stations[i + 1]
        for side in (-1.0, 1.0):
            out_h = (side, 0.06, 0.18 if i >= len(stations) - 3 else 0.0)
            p00 = (side * s0[1], s0[4], s0[0])
            p01 = (side * s0[2], s0[5], s0[0])
            p10 = (side * s1[1], s1[4], s1[0])
            p11 = (side * s1[2], s1[5], s1[0])
            mb.add_quad_outward(p00, p10, p11, p01, out_h, col_bot, uv_bot)
            ym0 = s0[5] + (s0[6] - s0[5]) * 0.48
            ym1 = s1[5] + (s1[6] - s1[5]) * 0.48
            q01 = (side * ((s0[2] + s0[3]) * 0.5), ym0, s0[0])
            q11 = (side * ((s1[2] + s1[3]) * 0.5), ym1, s1[0])
            r01 = (side * s0[3], s0[6], s0[0])
            r11 = (side * s1[3], s1[6], s1[0])
            mb.add_quad_outward(p01, p11, q11, q01, out_h, col_mid, uv_mid)
            mb.add_quad_outward(q01, q11, r11, r01, out_h, col_top, uv_top)
        mb.add_quad_outward(
            (-s0[3], s0[6] - 0.008, s0[0]), (s0[3], s0[6] - 0.008, s0[0]),
            (s1[3], s1[6] - 0.008, s1[0]), (-s1[3], s1[6] - 0.008, s1[0]),
            (0.0, 1.0, 0.0), col_deck, (0.0, 0.30)
        )
    s0 = stations[0]
    sc = stern_col if stern_col is not None else col_top
    mb.add_quad_outward((-s0[1], s0[4], s0[0]), (s0[1], s0[4], s0[0]), (s0[2], s0[5], s0[0]), (-s0[2], s0[5], s0[0]), (0.0, 0.0, -1.0), col_bot, uv_bot)
    mb.add_quad_outward((-s0[2], s0[5], s0[0]), (s0[2], s0[5], s0[0]), (s0[3], s0[6], s0[0]), (-s0[3], s0[6], s0[0]), (0.0, 0.0, -1.0), sc, uv_top)


# ─── Model 7: Super-Dreadnought Battleship (Late-Era Capital Ship) ─────────────
def build_warship_dreadnought():
    mb = MeshBuilder()
    # Long flared battleship-grey hull with clipper bow & raised forecastle (+Z bow)
    stations = [
        (-0.70, 0.115, 0.148, 0.132, 0.00, 0.075, 0.145),
        (-0.46, 0.175, 0.220, 0.205, -0.025, 0.080, 0.155),
        (-0.12, 0.202, 0.252, 0.236, -0.028, 0.085, 0.165),
        (0.24,  0.190, 0.238, 0.226, -0.025, 0.090, 0.188),  # raised forecastle break
        (0.52,  0.118, 0.152, 0.150, -0.015, 0.100, 0.205),
        (0.72,  0.036, 0.052, 0.055, 0.00, 0.110, 0.220),
        (0.84,  0.006, 0.008, 0.010, 0.02, 0.115, 0.230),   # sharp flared dreadnought bow
    ]
    _add_lofted_hull(mb, stations, COL_HULL_COPPER, COL_DREAD_DARK, COL_DREAD_GREY, COL_DECK_TEAK, (0.0, 0.55), (0.0, 0.55), (0.0, 0.55), COL_DREAD_DARK)

    # Central superstructure citadel, armored conning tower & tiered admiral's bridge
    mb.add_box((0.0, 0.220, -0.02), (0.23, 0.105, 0.54), COL_DREAD_GREY, (0.0, 0.55))
    mb.add_box((0.0, 0.295, 0.17), (0.17, 0.095, 0.15), COL_DREAD_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.340, 0.21), (0.0, 0.395, 0.21), 0.052, 0.048, 10, COL_DREAD_GREY, (0.0, 0.80))
    mb.add_box((0.0, 0.375, 0.18), (0.25, 0.028, 0.072), COL_STEEL, (0.0, 0.80))  # broad bridge wings
    # Aft control house & spotting shelter
    mb.add_box((0.0, 0.290, -0.22), (0.14, 0.068, 0.11), COL_DREAD_DARK, (0.0, 0.55))

    # 3 Raked Armored Smokestacks with faction recognition band & steam exhaust pipes
    for idx_f, fz in enumerate((0.06, -0.06, -0.18)):
        fh = 0.53 if idx_f < 2 else 0.49
        mb.add_cyl((0.0, 0.26, fz), (0.0, fh, fz - 0.032), 0.040, 0.036, 10, COL_DREAD_GREY, (0.0, 0.55))
        mb.add_cyl((0.0, fh - 0.055, fz - 0.026), (0.0, fh + 0.015, fz - 0.034), 0.039, 0.039, 10, COL_IRON_DARK, (0.0, 0.55))
        mb.add_cyl((0.0, 0.37, fz - 0.013), (0.0, 0.415, fz - 0.018), 0.041, 0.041, 10, COL_UNIFORM_BASE, (0.90, 0.55))
        mb.add_cyl((0.0, 0.27, fz + 0.042), (0.0, fh - 0.04, fz + 0.016), 0.008, 0.007, 5, COL_STEEL, (0.0, 0.80))

    # 4 Superfiring Heavy Twin-Gun Main Turrets (A, B forward; X, Y aft)
    def add_heavy_turret(tz: float, ty: float, aim_dir: float, barbette_h: float = 0.02):
        mb.add_cyl((0.0, ty - barbette_h, tz), (0.0, ty + 0.01, tz), 0.088, 0.086, 10, COL_DREAD_DARK, (0.0, 0.55))
        mb.add_cyl((0.0, ty, tz), (0.0, ty + 0.062, tz), 0.092, 0.082, 10, COL_DREAD_GREY, (0.0, 0.80))
        mb.add_ellipsoid((0.0, ty + 0.062, tz), (0.082, 0.022, 0.088), 4, 8, COL_DREAD_GREY, (0.0, 0.80))
        for gx in (-0.028, 0.028):
            mb.add_cyl((gx, ty + 0.040, tz + aim_dir * 0.06), (gx, ty + 0.056, tz + aim_dir * 0.29), 0.014, 0.009, 7, COL_STEEL, (0.0, 0.80))

    add_heavy_turret(0.50, 0.205, 1.0, 0.015)   # Turret A
    add_heavy_turret(0.32, 0.260, 1.0, 0.070)   # Superfiring Turret B
    add_heavy_turret(-0.36, 0.225, -1.0, 0.065) # Superfiring Turret X
    add_heavy_turret(-0.54, 0.155, -1.0, 0.015) # Turret Y

    # Secondary casemate battery along midships + ship's boats in davits
    for cz in (-0.18, -0.05, 0.08, 0.20):
        for side in (-1.0, 1.0):
            mb.add_cyl((side * 0.16, 0.195, cz), (side * 0.245, 0.198, cz), 0.009, 0.006, 5, COL_STEEL, (0.0, 0.80))
    for side in (-1.0, 1.0):
        mb.add_ellipsoid((side * 0.145, 0.285, -0.10), (0.028, 0.022, 0.078), 4, 6, COL_LIFEBOAT, (0.0, 0.30))
        mb.add_ellipsoid((side * 0.145, 0.285, 0.04), (0.026, 0.020, 0.068), 4, 6, COL_LIFEBOAT, (0.0, 0.30))

    # Tall Tripod Foremast with fire-control director top & Aft Spotting Mast
    mb.add_cyl((0.0, 0.37, 0.16), (0.0, 0.82, 0.16), 0.018, 0.010, 7, COL_DREAD_DARK, (0.0, 0.55))
    mb.add_cyl((-0.075, 0.30, 0.10), (0.0, 0.68, 0.16), 0.012, 0.008, 5, COL_DREAD_DARK, (0.0, 0.55))
    mb.add_cyl((0.075, 0.30, 0.10), (0.0, 0.68, 0.16), 0.012, 0.008, 5, COL_DREAD_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.66, 0.16), (0.0, 0.705, 0.16), 0.056, 0.050, 8, COL_DREAD_GREY, (0.0, 0.55))
    mb.add_cyl((-0.17, 0.61, 0.16), (0.17, 0.61, 0.16), 0.007, 0.007, 5, COL_STEEL, (0.0, 0.80))
    mb.add_cyl((0.0, 0.31, -0.24), (0.0, 0.66, -0.24), 0.014, 0.008, 6, COL_DREAD_DARK, (0.0, 0.55))
    mb.add_cyl((-0.11, 0.54, -0.24), (0.11, 0.54, -0.24), 0.006, 0.006, 5, COL_STEEL, (0.0, 0.80))

    # Stern battle ensign + foremast admiral flag
    mb.add_cyl((0.0, 0.145, -0.66), (0.0, 0.42, -0.71), 0.009, 0.006, 5, COL_STEEL, (0.0, 0.80))
    mb.add_wavy_banner((0.0, 0.41, -0.71), 0.28, 0.16, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=False)
    mb.add_wavy_banner((0.0, 0.815, 0.16), 0.22, 0.08, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)

    mb.export_glb(os.path.join(OUT_DIR, "warship_dreadnought.glb"), "warship_dreadnought")


# ─── Model 8: 19th-Century Tea Clipper / Tall-Masted Merchant Ship ─────────────
def build_ship_clipper():
    mb = MeshBuilder()
    # Sleek, fast clipper hull with graceful sheer & razor-sharp cutwater bow (+Z forward)
    stations = [
        (-0.48, 0.082, 0.118, 0.112, 0.012, 0.095, 0.195),  # elliptical clipper stern
        (-0.26, 0.128, 0.168, 0.158, -0.020, 0.082, 0.162),
        (0.02,  0.142, 0.184, 0.172, -0.024, 0.078, 0.154), # graceful waist
        (0.28,  0.105, 0.142, 0.136, -0.018, 0.085, 0.172),
        (0.48,  0.032, 0.052, 0.054, 0.002, 0.098, 0.195),
        (0.62,  0.004, 0.008, 0.010, 0.032, 0.112, 0.215),  # raked clipper bow
    ]
    _add_lofted_hull(mb, stations, COL_HULL_COPPER, COL_CREAM_CABIN, COL_HULL_DARK, COL_DECK_TEAK, (0.0, 0.55), (0.0, 0.30), (0.0, 0.30), COL_HULL_DARK)

    # White merchant quarterdeck cabin, timber cargo hatches & stowed deck crates
    mb.add_box((0.0, 0.195, -0.34), (0.175, 0.062, 0.16), COL_CREAM_CABIN, (0.0, 0.30))
    mb.add_box((0.0, 0.230, -0.34), (0.185, 0.014, 0.168), COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_box((0.0, 0.172, 0.08), (0.13, 0.032, 0.12), COL_WOOD, (0.0, 0.30))   # main cargo hatch
    mb.add_box((-0.03, 0.196, 0.09), (0.055, 0.036, 0.055), COL_CRATE_WOOD, (0.0, 0.30))
    mb.add_box((0.032, 0.194, 0.06), (0.048, 0.032, 0.050), COL_SANDBAG, (0.0, 0.05))
    # Ship's boat lashed atop waist skids
    mb.add_ellipsoid((0.0, 0.195, -0.14), (0.036, 0.026, 0.095), 4, 6, COL_LIFEBOAT, (0.0, 0.30))
    # Long raked bowsprit + twin headsail jibs
    mb.add_cyl((0.0, 0.188, 0.48), (0.0, 0.35, 0.88), 0.015, 0.007, 6, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_tri((0.0, 0.34, 0.85), (0.0, 0.72, 0.23), (0.0, 0.22, 0.52), COL_SAIL_CANVAS, (0.0, 0.95), double_sided=True)
    mb.add_tri((0.0, 0.28, 0.69), (0.0, 0.56, 0.23), (0.0, 0.20, 0.42), COL_SAIL_CANVAS, (0.0, 0.95), double_sided=True)

    # 3 Tall Raked Clipper Masts with 3-tier towering billowing square sails + shrouds
    mast_specs = [
        (0.24, 0.84, 0.38, 0.29, 0.20),
        (-0.02, 0.96, 0.44, 0.34, 0.23),
        (-0.27, 0.76, 0.32, 0.24, 0.16),
    ]
    for mz, mh, w1, w2, w3 in mast_specs:
        rake = -0.035
        mb.add_cyl((0.0, 0.15, mz), (0.0, mh, mz + rake), 0.015, 0.008, 7, COL_WOOD_LIGHT, (0.0, 0.30))
        for side in (-1.0, 1.0):
            mb.add_cyl((side * 0.135, 0.162, mz - 0.015), (side * 0.015, mh * 0.56, mz + rake * 0.5), 0.0035, 0.0025, 4, COL_WOOD_DARK, (0.0, 0.30))
        y1, y2, y3 = mh * 0.39, mh * 0.64, mh * 0.84
        mb.add_cyl((-w1 * 0.53, y1 + 0.08, mz + 0.012), (w1 * 0.53, y1 + 0.08, mz + 0.012), 0.008, 0.008, 5, COL_WOOD, (0.0, 0.30))
        mb.add_curved_sail((0.0, y1, mz + 0.022), w1, mh * 0.22, 0.075, COL_SAIL_CANVAS)
        mb.add_cyl((-w2 * 0.53, y2 + 0.068, mz + 0.006), (w2 * 0.53, y2 + 0.068, mz + 0.006), 0.007, 0.007, 5, COL_WOOD, (0.0, 0.30))
        mb.add_curved_sail((0.0, y2, mz + 0.016), w2, mh * 0.19, 0.058, COL_SAIL_CANVAS)
        mb.add_cyl((-w3 * 0.53, y3 + 0.046, mz), (w3 * 0.53, y3 + 0.046, mz), 0.0055, 0.0055, 5, COL_WOOD, (0.0, 0.30))
        mb.add_curved_sail((0.0, y3, mz + 0.010), w3, mh * 0.14, 0.040, COL_SAIL_CANVAS)

    # Stern spanker sail + fluttering shipping-company burgee & stern ensign
    mb.add_quad((0.0, 0.23, -0.28), (0.0, 0.25, -0.50), (0.0, 0.52, -0.47), (0.0, 0.49, -0.28), COL_SAIL_CANVAS, (0.0, 0.95), double_sided=True)
    mb.add_cyl((0.0, 0.195, -0.46), (0.0, 0.44, -0.54), 0.008, 0.005, 5, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_wavy_banner((0.0, 0.43, -0.54), 0.24, 0.14, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=False)
    mb.add_wavy_banner((0.0, 0.955, -0.055), 0.22, 0.06, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)

    mb.export_glb(os.path.join(OUT_DIR, "ship_clipper.glb"), "ship_clipper")


# ─── Model 9: Late-19th-Century Twin-Funnel Steam Freighter / Ocean Liner ──────
def build_ship_steamer():
    mb = MeshBuilder()
    # Sleek iron ocean liner / merchant steamer hull with crimson waterline & cream sheer line
    stations = [
        (-0.58, 0.100, 0.135, 0.128, 0.005, 0.085, 0.165),  # cruiser stern
        (-0.34, 0.150, 0.192, 0.186, -0.022, 0.085, 0.168),
        (0.02,  0.162, 0.205, 0.198, -0.024, 0.085, 0.172),
        (0.34,  0.124, 0.162, 0.160, -0.018, 0.092, 0.188),
        (0.54,  0.042, 0.058, 0.062, 0.00, 0.102, 0.206),
        (0.66,  0.006, 0.008, 0.010, 0.025, 0.110, 0.218),  # straight plumb steamship bow
    ]
    _add_lofted_hull(mb, stations, COL_HULL_COPPER, COL_HULL_DARK, COL_HULL_DARK, COL_DECK_TEAK, (0.0, 0.55), (0.0, 0.55), (0.0, 0.55), COL_HULL_DARK)

    # Tiered cream promenade deckhouse + navigation bridge + glowing brass porthole/saloon windows
    mb.add_box((0.0, 0.215, -0.02), (0.24, 0.092, 0.44), COL_CREAM_CABIN, (0.0, 0.30))
    mb.add_box((0.0, 0.265, -0.02), (0.252, 0.016, 0.452), COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_box((0.0, 0.305, 0.11), (0.20, 0.066, 0.14), COL_CREAM_CABIN, (0.0, 0.30))
    mb.add_box((0.0, 0.342, 0.11), (0.25, 0.018, 0.075), COL_WOOD_LIGHT, (0.0, 0.30))   # bridge wings
    for side in (-1.0, 1.0):
        for wz in (-0.16, -0.08, 0.00, 0.08, 0.16):
            mb.add_box((side * 0.122, 0.222, wz), (0.008, 0.026, 0.036), COL_WINDOW_GLOW, (0.0, 0.80))
    # 4 slung white lifeboats along boat deck
    for side in (-1.0, 1.0):
        for bz in (-0.14, 0.00):
            mb.add_ellipsoid((side * 0.132, 0.285, bz), (0.024, 0.020, 0.060), 4, 6, COL_LIFEBOAT, (0.0, 0.30))

    # Twin iconic raked crimson-and-black ocean liner smokestacks with shipping-line collar band
    for fz in (0.03, -0.13):
        mb.add_cyl((0.0, 0.265, fz), (0.0, 0.505, fz - 0.034), 0.044, 0.040, 10, COL_FUNNEL_RED, (0.0, 0.55))
        mb.add_cyl((0.0, 0.445, fz - 0.026), (0.0, 0.520, fz - 0.036), 0.042, 0.042, 10, COL_IRON_DARK, (0.0, 0.55))
        mb.add_cyl((0.0, 0.365, fz - 0.015), (0.0, 0.405, fz - 0.020), 0.045, 0.045, 10, COL_UNIFORM_BASE, (0.85, 0.55))

    # Fore & aft cargo hatches with wooden shipping crates & loading derrick booms
    mb.add_box((0.0, 0.195, 0.33), (0.14, 0.042, 0.13), COL_WOOD, (0.0, 0.30))
    mb.add_box((-0.025, 0.225, 0.34), (0.055, 0.036, 0.052), COL_CRATE_WOOD, (0.0, 0.30))
    mb.add_box((0.030, 0.222, 0.31), (0.048, 0.030, 0.048), COL_SANDBAG, (0.0, 0.05))
    mb.add_box((0.0, 0.180, -0.36), (0.14, 0.036, 0.12), COL_WOOD, (0.0, 0.30))
    mb.add_box((0.0, 0.212, -0.36), (0.075, 0.034, 0.065), COL_CRATE_WOOD, (0.0, 0.30))

    # Fore & aft raked rigging masts + cargo derrick booms + fluttering house flag & stern ensign
    mb.add_cyl((0.0, 0.19, 0.42), (0.0, 0.66, 0.39), 0.014, 0.008, 7, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_cyl((0.0, 0.24, 0.41), (0.0, 0.44, 0.27), 0.008, 0.006, 5, COL_WOOD_DARK, (0.0, 0.30))  # derrick boom
    mb.add_cyl((-0.11, 0.50, 0.40), (0.11, 0.50, 0.40), 0.006, 0.006, 5, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_cyl((0.0, 0.17, -0.44), (0.0, 0.60, -0.47), 0.013, 0.007, 7, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_cyl((0.0, 0.23, -0.44), (0.0, 0.40, -0.32), 0.008, 0.006, 5, COL_WOOD_DARK, (0.0, 0.30))
    mb.add_cyl((0.0, 0.165, -0.56), (0.0, 0.39, -0.61), 0.008, 0.005, 5, COL_STEEL, (0.0, 0.80))
    mb.add_wavy_banner((0.0, 0.38, -0.61), 0.24, 0.14, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=False)
    mb.add_wavy_banner((0.0, 0.655, 0.39), 0.20, 0.065, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)

    mb.export_glb(os.path.join(OUT_DIR, "ship_steamer.glb"), "ship_steamer")


# ─── Model 10: Amphibious Military Troop Transport Steamer ─────────────────────
def build_ship_transport():
    mb = MeshBuilder()
    # Wide-beam troopship hull painted dark naval grey-black with crimson waterline & ochre band
    stations = [
        (-0.54, 0.115, 0.154, 0.148, 0.006, 0.088, 0.168),
        (-0.30, 0.168, 0.215, 0.208, -0.022, 0.088, 0.172),
        (0.04,  0.178, 0.228, 0.220, -0.024, 0.088, 0.176),
        (0.34,  0.132, 0.172, 0.168, -0.018, 0.094, 0.192),
        (0.52,  0.044, 0.062, 0.066, 0.00, 0.104, 0.208),
        (0.63,  0.006, 0.009, 0.011, 0.025, 0.112, 0.220),
    ]
    _add_lofted_hull(mb, stations, COL_HULL_COPPER, COL_HULL_OCHRE, COL_IRONCLAD_DK, COL_DECK_TEAK, (0.0, 0.55), (0.0, 0.30), (0.0, 0.55), COL_IRONCLAD_DK)

    # Central bridge house + tall convoy smokestack with faction band
    mb.add_box((0.0, 0.220, 0.05), (0.25, 0.088, 0.26), COL_CREAM_CABIN, (0.0, 0.30))
    mb.add_box((0.0, 0.285, 0.11), (0.22, 0.056, 0.11), COL_IRONCLAD, (0.0, 0.55))
    mb.add_box((0.0, 0.318, 0.11), (0.27, 0.018, 0.065), COL_STEEL, (0.0, 0.80))
    mb.add_cyl((0.0, 0.26, -0.02), (0.0, 0.52, -0.048), 0.048, 0.044, 10, COL_HULL_OCHRE, (0.0, 0.55))
    mb.add_cyl((0.0, 0.455, -0.040), (0.0, 0.535, -0.050), 0.046, 0.046, 10, COL_IRON_DARK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.365, -0.031), (0.0, 0.415, -0.037), 0.049, 0.049, 10, COL_UNIFORM_BASE, (0.92, 0.55))

    # 6 Amphibious landing boats slung along both sides (signature troopship silhouette!)
    for side in (-1.0, 1.0):
        for bz in (-0.28, -0.10, 0.10):
            mb.add_ellipsoid((side * 0.192, 0.210, bz), (0.030, 0.024, 0.072), 4, 6, COL_LIFEBOAT, (0.0, 0.30))

    # Aft troop deck canvas marquee + supply crates + fore escort deck gun
    mb.add_box((0.0, 0.205, -0.27), (0.22, 0.062, 0.18), COL_SANDBAG, (0.0, 0.05))
    mb.add_box((-0.05, 0.202, 0.28), (0.070, 0.045, 0.072), COL_CRATE_WOOD, (0.0, 0.30))
    mb.add_box((0.045, 0.200, 0.26), (0.062, 0.040, 0.065), COL_WOOD, (0.0, 0.30))
    # Light bow escort gun
    mb.add_cyl((0.0, 0.202, 0.44), (0.0, 0.225, 0.44), 0.032, 0.028, 7, COL_IRONCLAD_DK, (0.0, 0.55))
    mb.add_cyl((0.0, 0.225, 0.44), (0.0, 0.236, 0.55), 0.011, 0.008, 6, COL_STEEL, (0.0, 0.80))

    # Fore & aft masts + fluttering faction convoy battle flag & stern ensign
    mb.add_cyl((0.0, 0.19, 0.36), (0.0, 0.68, 0.34), 0.015, 0.008, 7, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_cyl((-0.14, 0.48, 0.35), (0.14, 0.48, 0.35), 0.007, 0.007, 5, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_curved_sail((0.0, 0.42, 0.365), 0.26, 0.15, 0.042, COL_SAIL_CANVAS)  # auxiliary staysail
    mb.add_cyl((0.0, 0.17, -0.40), (0.0, 0.58, -0.42), 0.013, 0.008, 6, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_cyl((0.0, 0.168, -0.52), (0.0, 0.42, -0.57), 0.009, 0.006, 5, COL_WOOD_LIGHT, (0.0, 0.30))
    mb.add_wavy_banner((0.0, 0.41, -0.57), 0.28, 0.16, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=False)
    mb.add_wavy_banner((0.0, 0.675, 0.34), 0.26, 0.10, (0.0, 0.0, -1.0), COL_FLAG_BASE, COL_GOLD, tint_u=1.0, swallowtail=True)

    mb.export_glb(os.path.join(OUT_DIR, "ship_transport.glb"), "ship_transport")


def main():
    print(f"Building 19th-century 3D military & naval GLB assets into: {OUT_DIR}")
    build_infantry_line()
    build_infantry_trench()
    build_cavalry_hussar()
    build_artillery_battery()
    build_warship_frigate()
    build_warship_ironclad()
    build_warship_dreadnought()
    build_ship_clipper()
    build_ship_steamer()
    build_ship_transport()
    print("All 10 3D military & naval GLB models built successfully.")


if __name__ == "__main__":
    main()
