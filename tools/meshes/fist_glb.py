"""The Stonecarver's fists as .glb files, from the bent hand meshes Studio sent.

tools/meshes/stonecarver_fists.luau bends each hand (an EditableMesh) in Studio; a script there
posts the result as JSON (POST to tools/textures/receive.py's kind of server, see
assets/meshes/README.md):

  {"P": [[x, y, z], ...], "U": [[u, v], ...], "N": [[x, y, z], ...],
   "F": [[[p, u, n], [p, u, n], [p, u, n]], ...]}       (0-based indices; -1 = none)

Each face corner names its own position, UV and normal, so a glTF vertex is made for each distinct
(position, UV, normal). UVs are copied as they are (EditableMesh's, like glTF's, start top left).
Roblox's importer turns a .glb half round about Y (as with the ward sphere), so positions and normals
are turned half round here first (x, z -> -x, -z) and the upload comes out as Studio sent it.

usage: python3 fist_glb.py <in.json> <out.glb>
"""
import json, struct, sys

data = json.load(open(sys.argv[1]))
P, U, N, F = data["P"], data["U"], data["N"], data["F"]

verts, index_of, idx = [], {}, []
for face in F:
    for p, u, n in face:
        key = (p, u, n)
        if key not in index_of:
            index_of[key] = len(verts)
            pp = P[p]
            nn = N[n] if n >= 0 else [0, 1, 0]
            verts.append(([-pp[0], pp[1], -pp[2]], U[u] if u >= 0 else [0, 0], [-nn[0], nn[1], -nn[2]]))
        idx.append(index_of[key])

pos = [c for v in verts for c in v[0]]
nrm = [c for v in verts for c in v[2]]
uv = [c for v in verts for c in v[1]]
count = len(verts)
mins = [min(pos[i::3]) for i in range(3)]
maxs = [max(pos[i::3]) for i in range(3)]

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
name = sys.argv[2].rsplit("/", 1)[-1].rsplit(".", 1)[0]
gltf = {
    "asset": {"version": "2.0", "generator": "fist_glb.py"},
    "scene": 0,
    "scenes": [{"nodes": [0]}],
    "nodes": [{"name": name, "mesh": 0}],
    "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
    "buffers": [{"byteLength": len(blob)}],
    "bufferViews": [
        {"buffer": 0, "byteOffset": 0, "byteLength": len(pos_b), "target": 34962},
        {"buffer": 0, "byteOffset": o1, "byteLength": len(nrm_b), "target": 34962},
        {"buffer": 0, "byteOffset": o2, "byteLength": len(uv_b), "target": 34962},
        {"buffer": 0, "byteOffset": o3, "byteLength": len(idx_b), "target": 34963},
    ],
    "accessors": [
        {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3", "min": mins, "max": maxs},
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
open(sys.argv[2], "wb").write(out)
print("wrote", sys.argv[2], len(out), "bytes,", count, "vertices,", len(idx) // 3, "triangles, box", mins, maxs)
