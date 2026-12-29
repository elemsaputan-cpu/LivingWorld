#!/usr/bin/env python3
"""Builds assets/characters/person.glb: a skinned low-poly human with swappable
hair and idle, walk, run and sit animations. Faces -Z, feet at the origin."""
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SIDES = 12

JOINTS = [  # name, parent, world position
    ("hips", -1, (0, 0.94, 0)), ("spine", 0, (0, 1.08, 0)), ("neck", 1, (0, 1.47, 0)), ("head", 2, (0, 1.55, 0)),
    ("arm_l", 1, (-0.215, 1.41, 0)), ("fore_l", 4, (-0.255, 1.13, 0)),
    ("arm_r", 1, (0.215, 1.41, 0)), ("fore_r", 6, (0.255, 1.13, 0)),
    ("thigh_l", 0, (-0.10, 0.92, 0)), ("shin_l", 8, (-0.10, 0.50, 0)),
    ("thigh_r", 0, (0.10, 0.92, 0)), ("shin_r", 10, (0.10, 0.50, 0)),
]
J = {name: i for i, (name, _, _) in enumerate(JOINTS)}
PARTS = {}


def part(name):
    return PARTS.setdefault(name, {"v": [], "j": [], "w": [], "i": []})


def weights(spec):
    """{'hips': 1} -> four joint indices and weights."""
    items = list(spec.items())[:4]
    return [J[k] for k, _ in items] + [0] * (4 - len(items)), [w for _, w in items] + [0.0] * (4 - len(items))


def loft(name, rings, sides=SIDES):
    """Smooth tube through rings of (x, y, z, radius_x, radius_z, weights), bottom to top."""
    p = part(name)
    base = len(p["v"])
    for x, y, z, rx, rz, w in rings:
        j, ww = weights(w)
        for s in range(sides):
            a = 2 * math.pi * s / sides
            p["v"].append((x + rx * math.cos(a), y, z + rz * math.sin(a)))
            p["j"].append(j)
            p["w"].append(ww)
    for r in range(len(rings) - 1):
        for s in range(sides):
            a, b = base + r * sides + s, base + r * sides + (s + 1) % sides
            c, d = a + sides, b + sides
            p["i"] += [a, c, b, b, c, d]
    for ring, flip in ((0, False), (len(rings) - 1, True)):
        x, y, z, _, _, w = rings[ring]
        j, ww = weights(w)
        centre = len(p["v"])
        p["v"].append((x, y, z))
        p["j"].append(j)
        p["w"].append(ww)
        for s in range(sides):
            a, b = base + ring * sides + s, base + ring * sides + (s + 1) % sides
            p["i"] += [centre, b, a] if flip else [centre, a, b]


def ball(name, centre, radii, bone, rows=9, sides=14, keep=lambda x, y, z: True):
    """Ellipsoid, optionally cut so only some of the surface remains."""
    p = part(name)
    base = len(p["v"])
    j, w = weights({bone: 1.0})
    alive = []
    for r in range(rows + 1):
        phi = -math.pi / 2 + math.pi * r / rows
        for s in range(sides):
            a = 2 * math.pi * s / sides
            u = (math.cos(phi) * math.cos(a), math.sin(phi), math.cos(phi) * math.sin(a))
            p["v"].append(tuple(centre[k] + radii[k] * u[k] for k in range(3)))
            p["j"].append(j)
            p["w"].append(w)
            alive.append(keep(*u))
    for r in range(rows):
        for s in range(sides):
            a, b = base + r * sides + s, base + r * sides + (s + 1) % sides
            c, d = a + sides, b + sides
            for tri in ((a, c, b), (b, c, d)):
                if all(alive[t - base] for t in tri):
                    p["i"] += list(tri)


def build():
    one = lambda b: {b: 1.0}
    mix = lambda a, b, t: {a: 1 - t, b: t}
    # torso and hips
    loft("pants", [(0, 0.84, 0, 0.13, 0.095, one("hips")), (0, 0.93, 0, 0.165, 0.11, one("hips")), (0, 1.02, 0, 0.145, 0.10, mix("hips", "spine", 0.5))])
    loft("shirt", [(0, 1.00, 0, 0.148, 0.102, mix("hips", "spine", 0.5)), (0, 1.10, 0, 0.135, 0.095, one("spine")),
                   (0, 1.24, 0, 0.165, 0.11, one("spine")), (0, 1.36, 0, 0.195, 0.115, one("spine")),
                   (0, 1.44, 0, 0.17, 0.09, one("spine")), (0, 1.48, 0, 0.07, 0.06, mix("spine", "neck", 0.5))])
    loft("head", [(0, 1.46, 0, 0.055, 0.055, one("neck")), (0, 1.56, 0, 0.05, 0.052, mix("neck", "head", 0.5))])
    for side, sx in (("l", -1), ("r", 1)):
        arm, fore, thigh, shin = "arm_" + side, "fore_" + side, "thigh_" + side, "shin_" + side
        loft("shirt", [(sx * 0.243, 1.22, 0, 0.042, 0.044, one(arm)), (sx * 0.228, 1.34, 0, 0.052, 0.056, one(arm)),
                       (sx * 0.20, 1.43, 0, 0.062, 0.065, mix("spine", arm, 0.6))])
        loft("skin", [(sx * 0.272, 0.87, 0, 0.022, 0.026, one(fore)), (sx * 0.266, 0.98, 0, 0.030, 0.032, one(fore)),
                      (sx * 0.256, 1.10, 0, 0.036, 0.038, one(fore)), (sx * 0.253, 1.14, 0, 0.038, 0.040, mix(arm, fore, 0.5)),
                      (sx * 0.243, 1.23, 0, 0.040, 0.042, one(arm))])
        loft("skin", [(sx * 0.277, 0.775, -0.005, 0.014, 0.024, one(fore)), (sx * 0.276, 0.82, -0.005, 0.022, 0.040, one(fore)),
                      (sx * 0.272, 0.875, 0, 0.022, 0.028, one(fore))])
        loft("pants", [(sx * 0.10, 0.10, 0, 0.046, 0.050, one(shin)), (sx * 0.10, 0.32, 0.005, 0.058, 0.064, one(shin)),
                       (sx * 0.10, 0.48, 0, 0.058, 0.062, mix(thigh, shin, 0.6)), (sx * 0.10, 0.54, 0, 0.064, 0.068, mix(thigh, shin, 0.3)),
                       (sx * 0.10, 0.72, 0, 0.078, 0.082, one(thigh)), (sx * 0.095, 0.93, 0, 0.090, 0.098, mix("hips", thigh, 0.6))])
        loft("shoes", [(sx * 0.10, 0.0, -0.045, 0.062, 0.135, one(shin)), (sx * 0.10, 0.055, -0.040, 0.063, 0.128, one(shin)),
                       (sx * 0.10, 0.095, -0.012, 0.052, 0.078, one(shin)), (sx * 0.10, 0.13, 0.0, 0.050, 0.056, one(shin))])
        ball("head", (sx * 0.112, 1.665, 0.005), (0.018, 0.032, 0.022), "head", 6, 8)
        ball("eyes", (sx * 0.040, 1.685, -0.103), (0.015, 0.010, 0.008), "head", 5, 8)
        ball("hair_base", (sx * 0.040, 1.712, -0.101), (0.028, 0.006, 0.008), "head", 4, 8)
    ball("head", (0, 1.665, 0), (0.112, 0.135, 0.115), "head", 14, 18)
    ball("head", (0, 1.655, -0.112), (0.016, 0.028, 0.020), "head", 6, 8)
    ball("lips", (0, 1.605, -0.100), (0.032, 0.008, 0.010), "head", 4, 10)
    # hairstyles: each covers crown and back, leaving the face open
    cap = lambda x, y, z: y > 0.45 or (y > -0.15 and z > -0.25) or (y > -0.55 and z > 0.35)
    ball("hair_short", (0, 1.672, 0.004), (0.121, 0.143, 0.125), "head", 16, 20, cap)
    ball("hair_long", (0, 1.672, 0.004), (0.126, 0.148, 0.130), "head", 16, 20, cap)
    loft("hair_long", [(0, 1.36, 0.095, 0.095, 0.030, {"spine": 0.6, "neck": 0.4}), (0, 1.50, 0.092, 0.120, 0.045, {"neck": 0.5, "head": 0.5}),
                       (0, 1.66, 0.060, 0.122, 0.072, {"head": 1.0}), (0, 1.75, 0.030, 0.100, 0.085, {"head": 1.0})])
    ball("hair_bun", (0, 1.672, 0.004), (0.119, 0.141, 0.123), "head", 16, 20, cap)
    ball("hair_bun", (0, 1.775, 0.095), (0.060, 0.056, 0.058), "head", 9, 12)
    ball("hair_curly", (0, 1.685, 0.008), (0.138, 0.152, 0.140), "head", 16, 20, cap)
    curls = part("hair_curly")
    for n, (x, y, z) in enumerate(curls["v"]):
        k = 1.0 + 0.09 * math.sin(n * 2.4) * math.cos(n * 1.3)
        curls["v"][n] = (x * k, 1.685 + (y - 1.685) * k, 0.008 + (z - 0.008) * k)


def normals(p):
    total = [[0.0, 0.0, 0.0] for _ in p["v"]]
    for t in range(0, len(p["i"]), 3):
        a, b, c = (p["v"][p["i"][t + k]] for k in range(3))
        u = [b[k] - a[k] for k in range(3)]
        v = [c[k] - a[k] for k in range(3)]
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        for k in range(3):
            total[p["i"][t + k]] = [total[p["i"][t + k]][m] + n[m] for m in range(3)]
    out = []
    for n in total:
        length = math.sqrt(sum(x * x for x in n)) or 1.0
        out.append(tuple(x / length for x in n))
    return out


def quat_x(angle):
    return (math.sin(angle / 2), 0.0, 0.0, math.cos(angle / 2))


def clips():
    """name -> (times, {joint: angles about X}, hip heights). Positive swings a limb forward."""
    out = {}
    for name, length, leg, knee, arm, elbow, lean, bob in (
            ("idle", 3.0, 0.0, 0.0, 0.03, 0.06, 0.0, 0.006),
            ("walk", 1.0, 0.50, 0.70, 0.35, 0.35, -0.04, 0.025),
            ("run", 0.66, 0.85, 1.50, 0.80, 1.30, -0.20, 0.055)):
        times = [length * i / 16 for i in range(17)]
        phase = [2 * math.pi * i / 16 for i in range(17)]
        angles = {j: [] for j in J}
        heights = []
        for t in phase:
            s, c = math.sin(t), math.cos(t)
            angles["thigh_l"].append(leg * s)
            angles["thigh_r"].append(-leg * s)
            angles["shin_l"].append(-knee * max(0.0, c))
            angles["shin_r"].append(-knee * max(0.0, -c))
            angles["arm_l"].append(-arm * s)
            angles["arm_r"].append(arm * s)
            angles["fore_l"].append(elbow)
            angles["fore_r"].append(elbow)
            angles["spine"].append(lean + (0.015 * s if name == "idle" else 0.0))
            angles["head"].append(-lean * 0.6)
            heights.append(0.94 + bob * (abs(c) - 0.5 if leg else s))
            angles["hips"].append(0.0)
            angles["neck"].append(0.0)
        out[name] = (times, angles, heights)
    seated = {j: [0.0, 0.0] for j in J}
    for j, a in (("thigh_l", 1.45), ("thigh_r", 1.45), ("shin_l", -1.45), ("shin_r", -1.45), ("arm_l", 0.75), ("arm_r", 0.75), ("fore_l", 0.65), ("fore_r", 0.65)):
        seated[j] = [a, a]
    out["sit"] = ([0.0, 1.0], seated, [0.62, 0.62])
    return out


def write(path):
    blob = bytearray()
    views, accessors = [], []

    def add(data, fmt, ctype, kind, count, target=None, bounds=None):
        while len(blob) % 4:
            blob.append(0)
        offset = len(blob)
        blob.extend(struct.pack("<%d%s" % (len(data), fmt), *data))
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(blob) - offset}
        if target:
            view["target"] = target
        views.append(view)
        acc = {"bufferView": len(views) - 1, "componentType": ctype, "count": count, "type": kind}
        if bounds:
            acc["min"], acc["max"] = bounds
        accessors.append(acc)
        return len(accessors) - 1

    flat = lambda rows: [x for row in rows for x in row]
    nodes = []
    for i, (name, parent, pos) in enumerate(JOINTS):
        base = JOINTS[parent][2] if parent >= 0 else (0, 0, 0)
        nodes.append({"name": name, "translation": [pos[k] - base[k] for k in range(3)]})
        if parent >= 0:
            nodes[parent].setdefault("children", []).append(i)
    inverse = flat([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -p[0], -p[1], -p[2], 1] for _, _, p in JOINTS)
    skin = {"name": "rig", "joints": list(range(len(JOINTS))), "inverseBindMatrices": add(inverse, "f", 5126, "MAT4", len(JOINTS)), "skeleton": 0}
    colours = {"skin": (0.72, 0.50, 0.36), "head": (0.72, 0.50, 0.36), "shirt": (0.20, 0.38, 0.62), "pants": (0.16, 0.18, 0.24), "shoes": (0.08, 0.06, 0.05),
               "eyes": (0.03, 0.02, 0.02), "lips": (0.45, 0.20, 0.18)}
    meshes, materials, mesh_nodes = [], [], []
    for name, p in PARTS.items():
        n = len(p["v"])
        lo = [min(v[k] for v in p["v"]) for k in range(3)]
        hi = [max(v[k] for v in p["v"]) for k in range(3)]
        attrs = {
            "POSITION": add(flat(p["v"]), "f", 5126, "VEC3", n, 34962, (lo, hi)),
            "NORMAL": add(flat(normals(p)), "f", 5126, "VEC3", n, 34962),
            "JOINTS_0": add(flat(p["j"]), "B", 5121, "VEC4", n, 34962),
            "WEIGHTS_0": add(flat(p["w"]), "f", 5126, "VEC4", n, 34962),
        }
        indices = add(p["i"], "H", 5123, "SCALAR", len(p["i"]), 34963)
        rgb = colours.get(name, (0.10, 0.06, 0.04))
        materials.append({"name": name, "doubleSided": name.startswith("hair"),
                          "pbrMetallicRoughness": {"baseColorFactor": [*rgb, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.45 if name in ("eyes", "shoes") else 0.85}})
        meshes.append({"name": name, "primitives": [{"attributes": attrs, "indices": indices, "material": len(materials) - 1}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1, "skin": 0})
        mesh_nodes.append(len(nodes) - 1)
    animations = []
    for name, (times, angles, heights) in clips().items():
        count = len(times)
        stamp = add(times, "f", 5126, "SCALAR", count, bounds=([times[0]], [times[-1]]))
        samplers, channels = [], []
        for joint, values in angles.items():
            out = add(flat(quat_x(a) for a in values), "f", 5126, "VEC4", count)
            samplers.append({"input": stamp, "output": out, "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": J[joint], "path": "rotation"}})
        out = add(flat((0.0, h, 0.0) for h in heights), "f", 5126, "VEC3", count)
        samplers.append({"input": stamp, "output": out, "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": J["hips"], "path": "translation"}})
        animations.append({"name": name, "samplers": samplers, "channels": channels})
    nodes.append({"name": "Person", "children": [0] + mesh_nodes})
    doc = {"asset": {"version": "2.0", "generator": "Living World make_character.py"}, "scene": 0,
           "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes, "meshes": meshes, "materials": materials,
           "skins": [skin], "animations": animations, "accessors": accessors, "bufferViews": views,
           "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(blob)))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


build()
if __name__ == "__main__":
    write(ROOT / "assets/characters/person.glb")
    print("triangles", sum(len(p["i"]) // 3 for p in PARTS.values()), "vertices", sum(len(p["v"]) for p in PARTS.values()))
