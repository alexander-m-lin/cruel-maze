"""The Weeping Effigy from a sculpted mesh (Meshy's image-to-3D, assets/meshes/Effigy1.fbx): the one body
cut into 15 rigid pieces (R15's names) at its joints, each capped, with a stone ball in every joint so a
bent joint shows a seam, not a hole. The procedural version (effigy_blender.py) grows its own body; this
one takes the sculpt and only adds the skeleton, the cuts and the lean.

  blender -b --factory-startup -P tools/meshes/effigy_meshy_blender.py -- <src.fbx> <out_dir> [--preview]

writes <out_dir>/effigy.glb (one mesh per piece, named as in PIECES), <out_dir>/effigy_joints.json
(each joint's point and each piece's centre, in glTF's axes: x, y up, z) and with --preview
<out_dir>/preview_*.png.

Steps:
  - import, scale to HEIGHT units tall with the feet at 0 (the sculpt faces -Y, the character's right
    is -X), reduce to about PRE_TRIS triangles so the rest runs quickly
  - LEAN: the right side sinks by LEAN from the hips up (a shear, graded across the pelvis), and the
    right shin is that much shorter so the foot stays on the floor: the right leg is shorter, the
    hips and shoulders tilt. The sculpt's right shoulder is already lower; this adds to it.
  - each face goes to the piece whose bone is nearest *relative to the bone's thickness* (the arms hang
    close to a much thicker torso), pushed back to the parent if it's on the parent's side of the
    piece's joint plane; stray islands join the neighbour they share most edges with
  - per piece: cut at the joint planes, cap, add the joint balls, reduce to its triangle budget, UVs
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = argv[0]
OUT = argv[1] if len(argv) > 1 else "/tmp/effigy_meshy"
PREVIEW = "--preview" in argv
os.makedirs(OUT, exist_ok=True)

HEIGHT = 6.0          # units (Studio scales it)
PRE_TRIS = 60000      # the whole sculpt, before cutting
TRIS = 1100           # per limb piece; the torso pieces and head get TORSO_TRIS
TORSO_TRIS = 2200
LEAN = 0.07           # how far the right side sinks (and the right shin shortens)
BALL = 0.8            # a joint ball's radius, x the joint's thickness

# THE SKELETON, measured off the sculpt (front and side views against a grid). Blender axes, -Y is
# the front, R = the character's right (-X). Each point has a thickness (its limb's half-width there).
J = {
    "Root":      ((0.00, 0.18, 3.30), 0.30),
    "Waist":     ((0.00, 0.17, 3.85), 0.26),
    "Chest":     ((0.00, 0.20, 4.55), 0.36),
    "Neck":      ((0.00, 0.14, 5.00), 0.13),
    "NeckTop":   ((0.00, -0.25, 5.58), 0.11),
    "HeadLow":   ((0.00, -0.50, 5.36), 0.15),
    "HeadTop":   ((0.00, -0.48, 5.88), 0.15),
    "LShoulder": ((0.62, 0.22, 4.90), 0.13),
    "RShoulder": ((-0.62, 0.20, 4.58), 0.13),
    "LElbow":    ((0.70, 0.22, 3.88), 0.13),
    "RElbow":    ((-0.76, 0.17, 3.65), 0.13),
    "LWrist":    ((0.90, 0.03, 2.05), 0.15),
    "RWrist":    ((-0.85, 0.10, 2.70), 0.15),
    "LFingers":  ((0.88, 0.03, 1.15), 0.19),
    "RFingers":  ((-0.86, -0.04, 1.25), 0.19),
    "LHip":      ((0.26, 0.17, 3.15), 0.17),
    "RHip":      ((-0.24, 0.17, 3.15), 0.17),
    "LKnee":     ((0.30, 0.18, 2.10), 0.14),
    "RKnee":     ((-0.27, 0.14, 2.10), 0.14),
    "LAnkle":    ((0.41, 0.19, 0.40), 0.15),
    "RAnkle":    ((-0.37, 0.20, 0.40), 0.15),
    "LToe":      ((0.46, -0.40, 0.08), 0.14),
    "RToe":      ((-0.46, -0.40, 0.08), 0.14),
}

# THE PIECES: name, parent, the joint it hangs from, its bones. The first bone sets the joint plane's
# direction (the plane is across it, through the joint).
PIECES = [
    ("LowerTorso", None, "Root", [("Root", "Waist"), ("Root", "LHip"), ("Root", "RHip")]),
    ("UpperTorso", "LowerTorso", "Waist", [("Waist", "Chest"), ("Chest", "Neck"),
                                          ("Chest", "LShoulder"), ("Chest", "RShoulder")]),
    ("Head", "UpperTorso", "Neck", [("Neck", "NeckTop"), ("NeckTop", "HeadLow"), ("NeckTop", "HeadTop"),
                                   ("HeadLow", "HeadTop")]),
    ("LeftUpperArm", "UpperTorso", "LShoulder", [("LShoulder", "LElbow")]),
    ("LeftLowerArm", "LeftUpperArm", "LElbow", [("LElbow", "LWrist")]),
    ("LeftHand", "LeftLowerArm", "LWrist", [("LWrist", "LFingers")]),
    ("RightUpperArm", "UpperTorso", "RShoulder", [("RShoulder", "RElbow")]),
    ("RightLowerArm", "RightUpperArm", "RElbow", [("RElbow", "RWrist")]),
    ("RightHand", "RightLowerArm", "RWrist", [("RWrist", "RFingers")]),
    ("LeftUpperLeg", "LowerTorso", "LHip", [("LHip", "LKnee")]),
    ("LeftLowerLeg", "LeftUpperLeg", "LKnee", [("LKnee", "LAnkle")]),
    ("LeftFoot", "LeftLowerLeg", "LAnkle", [("LAnkle", "LToe")]),
    ("RightUpperLeg", "LowerTorso", "RHip", [("RHip", "RKnee")]),
    ("RightLowerLeg", "RightUpperLeg", "RKnee", [("RKnee", "RAnkle")]),
    ("RightFoot", "RightLowerLeg", "RAnkle", [("RAnkle", "RToe")]),
]
parents = {p[0]: p[1] for p in PIECES}


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def lean(p):
    """The right side sinks: graded across the pelvis (left hip 0, right hip 1), the right arm all of
    it; on the right leg it fades out from the knee down to the ankle, so the foot stays put."""
    x, y, z = p
    wx = smooth((0.26 - x) / 0.50)
    wz = 1.0 if x < -0.55 else smooth((z - 0.45) / 1.6)
    return Vector((x, y, z - LEAN * wx * wz))


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# --- the sculpt, scaled, reduced, leaned ---
bpy.ops.import_scene.fbx(filepath=SRC)
src = next(o for o in bpy.data.objects if o.type == "MESH")
mw = src.matrix_world.copy()
bm = bmesh.new()
bm.from_mesh(src.data)
bm.transform(mw)
zmin = min(v.co.z for v in bm.verts)
k = HEIGHT / (max(v.co.z for v in bm.verts) - zmin)
xmid = (min(v.co.x for v in bm.verts) + max(v.co.x for v in bm.verts)) / 2
for v in bm.verts:
    v.co = Vector(((v.co.x - xmid) * k, v.co.y * k, (v.co.z - zmin) * k))
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
mesh = bpy.data.meshes.new("sculpt")
bm.to_mesh(mesh)
bm.free()
obj = bpy.data.objects.new("sculpt", mesh)
scene.collection.objects.link(obj)
dec = obj.modifiers.new("Dec", "DECIMATE")
dec.ratio = PRE_TRIS / len(mesh.polygons)
body = bmesh.new()
body.from_mesh(bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get())))
bpy.data.objects.remove(obj)
bmesh.ops.triangulate(body, faces=body.faces[:])

for v in body.verts:
    v.co = lean(v.co)
P = {k_: lean(v[0]) for k_, v in J.items()}
T = {k_: v[1] for k_, v in J.items()}


def plane_of(name):
    _, _, joint, bones = next(x for x in PIECES if x[0] == name)
    a, b = bones[0]
    return P[joint], (P[b] - P[a]).normalized()


# --- cut along every joint plane, near its joint only ---
for name, parent, joint, bones in PIECES:
    if parent is None:
        continue
    co, no = plane_of(name)
    reach = T[joint] * 3.0
    geom = [f for f in body.faces if (f.calc_center_median() - co).length < reach]
    if not geom:
        continue
    edges = list({e for f in geom for e in f.edges})
    verts = list({v for f in geom for v in f.verts})
    bmesh.ops.bisect_plane(body, geom=verts + edges + geom, plane_co=co, plane_no=no)


# --- each face to a piece ---
def seg(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length, t


def nearest(p):
    best, who = 1e9, None
    for name, parent, joint, bones in PIECES:
        for a, b in bones:
            d, t = seg(p, P[a], P[b])
            d /= T[a] + (T[b] - T[a]) * t
            if d < best:
                best, who = d, name
    return who


def piece_of(p):
    who = nearest(p)
    while parents[who] is not None:
        co, no = plane_of(who)
        if (p - co).dot(no) >= -1e-5:
            break
        who = parents[who]
    return who


body.faces.ensure_lookup_table()
owner = {f.index: piece_of(f.calc_center_median()) for f in body.faces}

# stray islands: a piece keeps its biggest connected patch; any other patch goes to the neighbouring
# piece it shares the most edges with
for _ in range(3):
    changed = 0
    for name, *_ in PIECES:
        mine = {i for i, o in owner.items() if o == name}
        islands, seen = [], set()
        for start in mine:
            if start in seen:
                continue
            isle, stack = [], [start]
            seen.add(start)
            while stack:
                f = body.faces[stack.pop()]
                isle.append(f.index)
                for e in f.edges:
                    for g in e.link_faces:
                        if g.index in mine and g.index not in seen:
                            seen.add(g.index)
                            stack.append(g.index)
            islands.append(isle)
        islands.sort(key=len, reverse=True)
        for isle in islands[1:]:
            votes = {}
            for i in isle:
                for e in body.faces[i].edges:
                    for g in e.link_faces:
                        o = owner[g.index]
                        if o != name:
                            votes[o] = votes.get(o, 0) + 1
            if votes:
                to = max(votes, key=votes.get)
                for i in isle:
                    owner[i] = to
                changed += 1
    if not changed:
        break

# --- the pieces ---
def finish(name, bm, tris):
    mesh = bpy.data.meshes.new(name + "_raw")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    now = len(mesh.polygons)
    if now > tris:
        d = obj.modifiers.new("Dec", "DECIMATE")
        d.ratio = tris / now
        obj.data = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        obj.modifiers.remove(d)
        bpy.data.meshes.remove(mesh)
    obj.data.name = name
    obj.data.validate()
    obj.data.shade_flat()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


pieces = []
for name, parent, joint, bones in PIECES:
    bm = body.copy()
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if owner[f.index] != name], context="FACES")
    edges = [e for e in bm.edges if e.is_boundary]
    if edges:
        res = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
        bmesh.ops.triangulate(bm, faces=res["faces"])
    for child, cparent, cjoint, _ in PIECES:
        if cparent == name:
            ball = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=T[cjoint] * BALL)
            bmesh.ops.translate(bm, verts=ball["verts"], vec=P[cjoint])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    big = "Torso" in name or name == "Head"
    pieces.append(finish(name, bm, TORSO_TRIS if big else TRIS))
body.free()


def gltf(p): return [p[0], p[2], -p[1]]


joints = {name: {"parent": parent, "at": gltf(P[joint])} for name, parent, joint, _ in PIECES}
centres = {}
for o in pieces:
    vs = [v.co for v in o.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    centres[o.name] = {"centre": gltf((lo + hi) / 2), "size": [hi.x - lo.x, hi.z - lo.z, hi.y - lo.y]}
json.dump({"joints": joints, "pieces": centres, "height": HEIGHT},
          open(os.path.join(OUT, "effigy_joints.json"), "w"), indent=1)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "effigy.glb"), export_format="GLB",
                          use_selection=False, export_yup=True, export_materials="NONE")
print("pieces", len(pieces), "triangles", sum(len(o.data.polygons) for o in pieces))
for o in pieces:
    print("  %-14s %5d tris" % (o.name, len(o.data.polygons)))

if PREVIEW:
    # each piece its own colour, so the cuts show
    cols = [(0.8, 0.3, 0.3), (0.3, 0.7, 0.3), (0.3, 0.4, 0.85), (0.85, 0.75, 0.3), (0.7, 0.35, 0.8),
            (0.3, 0.75, 0.8), (0.85, 0.55, 0.3)]
    for i, o in enumerate(pieces):
        m = bpy.data.materials.new(o.name)
        m.diffuse_color = cols[i % len(cols)] + (1,)
        o.data.materials.append(m)
    floor = bpy.data.meshes.new("floor")
    floor.from_pydata([(-4, -4, 0), (4, -4, 0), (4, 4, 0), (-4, 4, 0)], [], [(0, 1, 2, 3)])
    scene.collection.objects.link(bpy.data.objects.new("floor", floor))
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.display.shading.show_shadows = True
    scene.render.resolution_x, scene.render.resolution_y = 700, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0, 3.1))

    def shoot(label, eye):
        cam.location = Vector(eye)
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, "preview_%s.png" % label)
        bpy.ops.render.render(write_still=True)

    shoot("front", (0, -12, 3.4))
    shoot("back", (0, 12, 3.4))
    shoot("three_quarter", (7, -9, 5.0))
    by = {o.name: o for o in pieces}
    for name, parent, joint, _ in PIECES:
        o = by[name]
        scene.cursor.location = P[joint]
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    for name, parent, joint, _ in PIECES:
        if parent:
            by[name].parent = by[parent]
            by[name].matrix_parent_inverse = by[parent].matrix_world.inverted()
    # a frozen pose (degrees about x = pitch, y = lean sideways, z = twist), to check the joints hold
    POSE = {
        "UpperTorso": (14, -10, 22), "Head": (30, 35, -20),
        "RightUpperArm": (-80, 10, 0), "RightLowerArm": (-40, 0, 0), "RightHand": (-25, 0, 30),
        "LeftUpperArm": (25, -20, 0), "LeftLowerArm": (-65, 0, 0), "LeftHand": (40, 0, 0),
        "LeftUpperLeg": (-25, 0, 0), "LeftLowerLeg": (45, 0, 0), "RightUpperLeg": (10, 0, 0),
    }
    for name, (x, y, z) in POSE.items():
        by[name].rotation_euler = (math.radians(x), math.radians(y), math.radians(z))
    bpy.context.view_layer.update()
    shoot("posed_front", (2, -12, 3.8))
    shoot("posed_three_quarter", (7, -9, 5.0))
