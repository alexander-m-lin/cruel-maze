"""A block with rounded edges and corners, as a .glb (one mesh, no material): the Weeping Effigy's
pieces are this mesh, each stretched to its own size, in place of sharp-edged Parts.

  a unit cube (-0.5..0.5 on each axis) whose edges and corners are rounded off with radius RADIUS
  each face is a GRID x GRID sheet of points pushed onto the rounded shape:
      inner = the point clamped to the cube shrunk by RADIUS;  point = inner + RADIUS * unit(point - inner)
  normals point straight out from `inner` (flat on the faces, curving round the edges)
  UVs are each face's own 0..1 square, so a material's texture lies flat on every side

Stretched unevenly (a long thin limb), the rounding stretches with it: still round edges, longer
along the long side. Symmetric every way, so it doesn't matter which way the importer turns it.

usage: python3 rounded_block_glb.py <out.glb>
"""
import json, math, struct, sys

RADIUS = 0.15      # of a side of 1
GRID = 12          # points along each face edge (fine enough for the curve)

# each face: its normal axis and sign, and the two in-face axes (u, v), wound to face outward
FACES = [
    ((1, 0, 0), (0, 0, -1), (0, 1, 0)),
    ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
    ((0, 1, 0), (1, 0, 0), (0, 0, -1)),
    ((0, -1, 0), (1, 0, 0), (0, 0, 1)),
    ((0, 0, 1), (1, 0, 0), (0, 1, 0)),
    ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),
]

pos, nrm, uv, idx = [], [], [], []
lim = 0.5 - RADIUS
for n, a, b in FACES:
    base = len(pos) // 3
    for j in range(GRID + 1):
        for i in range(GRID + 1):
            s, t = i / GRID - 0.5, j / GRID - 0.5
            p = [0.5 * n[k] + s * a[k] + t * b[k] for k in range(3)]
            inner = [max(-lim, min(lim, c)) for c in p]
            d = [p[k] - inner[k] for k in range(3)]
            length = math.sqrt(sum(c * c for c in d)) or 1
            d = [c / length for c in d]
            pos += [inner[k] + RADIUS * d[k] for k in range(3)]
            nrm += d
            uv += [i / GRID, 1 - j / GRID]
    for j in range(GRID):
        for i in range(GRID):
            q = base + j * (GRID + 1) + i
            r = q + GRID + 1
            idx += [q, q + 1, r + 1, q, r + 1, r]   # counter-clockwise seen from outside

count = len(pos) // 3
pos_b = struct.pack("<%df" % len(pos), *pos)
nrm_b = struct.pack("<%df" % len(nrm), *nrm)
uv_b = struct.pack("<%df" % len(uv), *uv)
idx_b = struct.pack("<%dI" % len(idx), *idx)
blob = pos_b + nrm_b + uv_b + idx_b
while len(blob) % 4:
    blob += b"\0"
o1 = len(pos_b)
o2 = o1 + len(nrm_b)
o3 = o2 + len(uv_b)
gltf = {
    "asset": {"version": "2.0", "generator": "rounded_block_glb.py"},
    "scene": 0,
    "scenes": [{"nodes": [0]}],
    "nodes": [{"name": "RoundedBlock", "mesh": 0}],
    "meshes": [{"name": "RoundedBlock", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
    "buffers": [{"byteLength": len(blob)}],
    "bufferViews": [
        {"buffer": 0, "byteOffset": 0, "byteLength": len(pos_b), "target": 34962},
        {"buffer": 0, "byteOffset": o1, "byteLength": len(nrm_b), "target": 34962},
        {"buffer": 0, "byteOffset": o2, "byteLength": len(uv_b), "target": 34962},
        {"buffer": 0, "byteOffset": o3, "byteLength": len(idx_b), "target": 34963},
    ],
    "accessors": [
        {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3", "min": [-0.5, -0.5, -0.5], "max": [0.5, 0.5, 0.5]},
        {"bufferView": 1, "componentType": 5126, "count": count, "type": "VEC3"},
        {"bufferView": 2, "componentType": 5126, "count": count, "type": "VEC2"},
        {"bufferView": 3, "componentType": 5125, "count": len(idx), "type": "SCALAR"},
    ],
}
js = json.dumps(gltf).encode()
while len(js) % 4:
    js += b" "
out = b"glTF" + struct.pack("<II", 2, 12 + 8 + len(js) + 8 + len(blob))
out += struct.pack("<I", len(js)) + b"JSON" + js
out += struct.pack("<I", len(blob)) + b"BIN\0" + blob
open(sys.argv[1], "wb").write(out)
print("wrote", sys.argv[1], len(out), "bytes,", len(idx) // 3, "triangles")
