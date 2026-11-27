"""A UV sphere for the ward eye, as a .glb (one mesh, no material), with a plain latitude-longitude
picture layout and nothing overlapping, unlike Roblox's classic sphere mesh (whose layout reuses half
of its picture front and back).

  u: 0..1 round the sphere, 0.5 at the front (-Z), increasing toward +X (the right, seen from the front)
  v: 0 at the top (+Y) .. 1 at the bottom, so a picture's row y lands at latitude 90 - 180 * y / height
  radius 1, 64 segments round x 40 rings (5,000 triangles)

usage: python3 ward_sphere_glb.py <out.glb>
"""
import json, math, struct, sys

SEG, RINGS = 64, 40
pos, nrm, uv, idx = [], [], [], []
for r in range(RINGS + 1):
    v = r / RINGS
    lat = math.pi / 2 - v * math.pi
    for s in range(SEG + 1):
        u = s / SEG
        lon = (u - 0.5) * 2 * math.pi             # 0 at the front
        x, y, z = math.cos(lat) * math.sin(lon), math.sin(lat), -math.cos(lat) * math.cos(lon)
        pos += [x, y, z]
        nrm += [x, y, z]
        uv += [u, v]
for r in range(RINGS):
    for s in range(SEG):
        a = r * (SEG + 1) + s
        b = a + SEG + 1
        # counter-clockwise seen from outside
        if r != 0:
            idx += [a, a + 1, b]
        if r != RINGS - 1:
            idx += [a + 1, b + 1, b]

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
    "asset": {"version": "2.0", "generator": "ward_sphere_glb.py"},
    "scene": 0,
    "scenes": [{"nodes": [0]}],
    "nodes": [{"name": "WardSphere", "mesh": 0}],
    "meshes": [{"name": "WardSphere", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
    "buffers": [{"byteLength": len(blob)}],
    "bufferViews": [
        {"buffer": 0, "byteOffset": 0, "byteLength": len(pos_b), "target": 34962},
        {"buffer": 0, "byteOffset": o1, "byteLength": len(nrm_b), "target": 34962},
        {"buffer": 0, "byteOffset": o2, "byteLength": len(uv_b), "target": 34962},
        {"buffer": 0, "byteOffset": o3, "byteLength": len(idx_b), "target": 34963},
    ],
    "accessors": [
        {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3", "min": [-1, -1, -1], "max": [1, 1, 1]},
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
