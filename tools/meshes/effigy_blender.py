"""The Weeping Effigy: a stone zombie in worn grey marble, as 15 rigid pieces (R15's names) that meet
at the joints, built in Blender from a skeleton whose proportions are set here.

  blender -b --factory-startup -P tools/meshes/effigy_blender.py -- <out_dir> [--preview]

writes <out_dir>/effigy.glb (one mesh per piece, named as in PIECES), <out_dir>/effigy_joints.json
(each joint's point, in glTF's axes: x, y up, z), and with --preview <out_dir>/preview_*.png.

How each piece is made:
  - its own chain of skeleton points, each with a thickness (x, y radius), grown into a body by
    Blender's Skin modifier and smoothed by Subdivision; the chain starts at the joint it hangs from,
    so neighbouring pieces overlap there in rounded ends and a bent joint shows no gap
  - worn: low, broad lumps (noise), so nothing is perfectly smooth
  - cracked: thin grooves where two Voronoi cells meet (F2 - F1 small), only in patches (a second
    noise picks where), cut along the surface's normal
  - reduced to about TRIS triangles, smooth-shaded, and given UVs (Smart UV Project) so a Roblox
    material lies on it

The figure faces -Y in Blender (glTF -Z after export, Roblox's front), up is +Z; the character's
right is -X. Units are about a sixth of its height (Studio scales it).
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/effigy"
PREVIEW = "--preview" in argv
os.makedirs(OUT, exist_ok=True)

SUBDIV = 2            # smoothing levels on the skin
TRIS = 2400            # triangles per piece, about (the torso pieces get double)
WEAR = 0.02            # lumps' height
WEAR_SCALE = 2.2       # lumps per unit
CRACK_SCALE = 2.0      # Voronoi cells per unit
CRACK_WIDTH = 0.07     # (in F2 - F1 terms)
CRACK_DEPTH = 0.05
CRACK_PATCHES = 0.0    # higher = fewer cracked patches (-1..1 noise threshold)
BALL = 0.72            # a joint ball's radius, x the thinner piece's thickness there
SEED = 3

# THE SKELETON. Points (x, y, z) in Blender's axes; R = character's right (-X). The disproportion
# lives here: long arms hanging forward (hands below the knee), big flat hands, narrow sloping
# shoulders (the right lower), a long neck thrust forward and down, a small head, a hunched upper
# back, soft knees, the right leg a little shorter.
J = {
    "Root":       (0.00,  0.04, 2.92),
    "Waist":      (0.00,  0.06, 3.28),
    "Chest":      (0.00, -0.02, 3.92),
    "UpperChest": (0.00, -0.26, 4.40),
    "Neck":       (0.00, -0.40, 4.58),
    "NeckTop":    (0.05, -0.90, 4.94),
    "HeadMid":    (0.08, -1.08, 5.18),
    "HeadTop":    (0.10, -1.18, 5.52),
    "LShoulder":  (0.52, -0.24, 4.36),
    "RShoulder":  (-0.50, -0.28, 4.18),
    "LElbow":     (0.66, -0.42, 3.12),
    "RElbow":     (-0.66, -0.36, 2.94),
    "LWrist":     (0.70, -0.52, 1.90),
    "RWrist":     (-0.70, -0.48, 1.68),
    "LFingers":   (0.70, -0.62, 1.06),
    "RFingers":   (-0.70, -0.58, 0.84),
    "LHip":       (0.30,  0.04, 2.86),
    "RHip":       (-0.30, 0.04, 2.78),
    "LKnee":      (0.40, -0.22, 1.50),
    "RKnee":      (-0.38, -0.24, 1.44),
    "LAnkle":     (0.44,  0.04, 0.24),
    "RAnkle":     (-0.40, 0.02, 0.24),
    "LToe":       (0.46, -0.50, 0.08),
    "RToe":       (-0.42, -0.48, 0.08),
}
# THE BODY: the skeleton's bones, each (from, to), with each point's thickness (x, y radius). The
# whole body is grown over these at once, so the torso, shoulders and hips blend into the limbs.
BONES = [
    ("Root", "Waist"), ("Waist", "Chest"), ("Chest", "UpperChest"), ("UpperChest", "Neck"),
    ("Neck", "NeckTop"), ("NeckTop", "HeadMid"), ("HeadMid", "HeadTop"),
    ("UpperChest", "LShoulder"), ("LShoulder", "LElbow"), ("LElbow", "LWrist"), ("LWrist", "LFingers"),
    ("UpperChest", "RShoulder"), ("RShoulder", "RElbow"), ("RElbow", "RWrist"), ("RWrist", "RFingers"),
    ("Root", "LHip"), ("LHip", "LKnee"), ("LKnee", "LAnkle"), ("LAnkle", "LToe"),
    ("Root", "RHip"), ("RHip", "RKnee"), ("RKnee", "RAnkle"), ("RAnkle", "RToe"),
]
R = {
    "Root": (0.36, 0.27), "Waist": (0.30, 0.23), "Chest": (0.42, 0.31), "UpperChest": (0.40, 0.27),
    "Neck": (0.14, 0.14), "NeckTop": (0.12, 0.12), "HeadMid": (0.24, 0.27), "HeadTop": (0.15, 0.17),
    "LShoulder": (0.16, 0.16), "RShoulder": (0.16, 0.16), "LElbow": (0.11, 0.11), "RElbow": (0.11, 0.11),
    "LWrist": (0.08, 0.075), "RWrist": (0.08, 0.075), "LFingers": (0.12, 0.05), "RFingers": (0.12, 0.05),
    "LHip": (0.23, 0.23), "RHip": (0.23, 0.23), "LKnee": (0.16, 0.16), "RKnee": (0.16, 0.16),
    "LAnkle": (0.10, 0.10), "RAnkle": (0.10, 0.10), "LToe": (0.12, 0.055), "RToe": (0.12, 0.055),
}
# MUSCLE: extra points along a bone (fraction along it, x radius, y radius, then an offset), so limbs
# swell and taper (shoulder, forearm, thigh, calf) instead of being plain tubes. Both sides alike.
SHAPE = {
    ("UpperChest", "Neck"): [(0.45, 0.24, 0.17, (0, 0.04, 0))],              # the trapezius
    ("Shoulder", "Elbow"): [(0.28, 0.155, 0.165, (0, 0, 0)), (0.68, 0.12, 0.12, (0, 0, 0))],
    ("Elbow", "Wrist"): [(0.22, 0.125, 0.115, (0, 0, 0)), (0.65, 0.095, 0.085, (0, 0, 0))],
    ("Wrist", "Fingers"): [(0.4, 0.125, 0.055, (0, 0, 0))],                   # the palm
    ("Hip", "Knee"): [(0.3, 0.25, 0.25, (0, -0.02, 0)), (0.72, 0.19, 0.19, (0, 0, 0))],
    ("Knee", "Ankle"): [(0.28, 0.165, 0.175, (0, 0.05, 0)), (0.72, 0.115, 0.11, (0, 0, 0))],  # the calf
}

# THE PIECES: name, parent, the joint it hangs from, and the bones it's made of. The body is cut at
# each piece's joint by a plane across its first bone.
PIECES = [
    ("LowerTorso", None, "Root", [("Root", "Waist"), ("Root", "LHip"), ("Root", "RHip")]),
    ("UpperTorso", "LowerTorso", "Waist", [("Waist", "Chest"), ("Chest", "UpperChest"), ("UpperChest", "Neck"),
                                          ("UpperChest", "LShoulder"), ("UpperChest", "RShoulder")]),
    ("Head", "UpperTorso", "Neck", [("Neck", "NeckTop"), ("NeckTop", "HeadMid"), ("HeadMid", "HeadTop")]),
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

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def V(key): return Vector(J[key])


def shape_of(a, b):
    if (a, b) in SHAPE:
        return SHAPE[(a, b)]
    return SHAPE.get((a[1:], b[1:]), []) if a[:1] in "LR" and b[:1] in "LR" else []


def grow_body():
    """The whole skeleton (with the muscle points) grown into one body by Skin + Subdivision."""
    pts, rad, edges, index = [], [], [], {}
    def point(key, co, r):
        if key not in index:
            index[key] = len(pts)
            pts.append(tuple(co))
            rad.append(r)
        return index[key]
    for k in J:
        point(k, J[k], R[k])
    for a, b in BONES:
        prev = index[a]
        for n, (t, rx, ry, off) in enumerate(shape_of(a, b)):
            co = V(a).lerp(V(b), t) + Vector(off)
            i = point("%s-%s-%d" % (a, b, n), co, (rx, ry))
            edges.append((prev, i))
            prev = i
        edges.append((prev, index[b]))
    mesh = bpy.data.meshes.new("skel")
    mesh.from_pydata(pts, edges, [])
    obj = bpy.data.objects.new("skel", mesh)
    scene.collection.objects.link(obj)
    skin = obj.modifiers.new("Skin", "SKIN")
    skin.use_smooth_shade = True
    skin.branch_smoothing = 0.6
    for i, r in enumerate(rad):
        mesh.skin_vertices[0].data[i].radius = r
    mesh.skin_vertices[0].data[index["Root"]].use_root = True
    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = SUBDIV
    depsgraph = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_mesh(bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph)))
    bpy.data.objects.remove(obj)
    return bm


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def owner(p):
    """Which piece a point of the body belongs to: the nearest bone's, unless it's on the near side
    of that piece's own joint plane (then it's the parent's, e.g. the top of the shoulder)."""
    best, who = 1e9, None
    for name, parent, joint, bones in PIECES:
        for a, b in bones:
            d = seg_dist(p, V(a), V(b))
            if d < best:
                best, who = d, name
    return who


def plane_of(name):
    _, _, joint, bones = next(x for x in PIECES if x[0] == name)
    a, b = bones[0]
    return V(joint), (V(b) - V(a)).normalized()


def weather(bm, salt):
    """Lumps and patchy cracks, pushed along each point's normal."""
    bm.normal_update()
    off = Vector((SEED * 17.3 + salt, SEED * 5.1, SEED * 9.7))
    for v in bm.verts:
        p = v.co + off
        lump = noise.noise(p * WEAR_SCALE) * WEAR
        d, _ = noise.voronoi(p * CRACK_SCALE, distance_metric="DISTANCE", exponent=2.5)
        edge = math.sqrt(d[1]) - math.sqrt(d[0])
        patch = noise.noise(p * 0.9 + Vector((40, 0, 0)))
        cut = 0.0
        if edge < CRACK_WIDTH and patch > CRACK_PATCHES:
            cut = CRACK_DEPTH * (1 - edge / CRACK_WIDTH) * min(1, (patch - CRACK_PATCHES) * 4)
        v.co += v.normal * (lump - cut)


def finish(name, bm, tris):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    now = sum(len(p.vertices) - 2 for p in mesh.polygons)
    if now > tris:
        dec = obj.modifiers.new("Dec", "DECIMATE")
        dec.ratio = tris / now
        depsgraph = bpy.context.evaluated_depsgraph_get()
        obj.data = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
        obj.modifiers.remove(dec)
        obj.data.name = name
    obj.data.shade_smooth()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


body = grow_body()
# cut the body along every joint plane (only where it matters is cleaned up by the ownership below)
for name, parent, joint, bones in PIECES:
    if parent is None:
        continue
    co, no = plane_of(name)
    geom = body.verts[:] + body.edges[:] + body.faces[:]
    bmesh.ops.bisect_plane(body, geom=geom, plane_co=co, plane_no=no)
weather(body, 0)

# each face to a piece: the nearest bone's piece, but pushed back to the parent if it's on the parent
# side of the piece's joint plane (repeated up the chain)
parents = {p[0]: p[1] for p in PIECES}
def piece_of(p):
    who = owner(p)
    while parents[who] is not None:
        co, no = plane_of(who)
        if (p - co).dot(no) >= 0:
            break
        who = parents[who]
    return who

faces_of = {p[0]: [] for p in PIECES}
for f in body.faces:
    faces_of[piece_of(f.calc_center_median())].append(f.index)

pieces = []
for name, parent, joint, bones in PIECES:
    bm = body.copy()
    keep = set(faces_of[name])
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
    # cap the cut ends
    edges = [e for e in bm.edges if e.is_boundary]
    if edges:
        res = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
        bmesh.ops.triangulate(bm, faces=res["faces"])
    # a stone ball in each joint where a child hangs, so a bent joint shows a seam, not a hole
    for child, cparent, cjoint, cbones in PIECES:
        if cparent == name:
            r = min(R[cjoint]) * BALL
            ball = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=r)
            bmesh.ops.translate(bm, verts=ball["verts"], vec=V(cjoint))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    pieces.append(finish(name, bm, TRIS * (2 if "Torso" in name else 1)))
body.free()

def gltf(p): return [p[0], p[2], -p[1]]
joints = {name: {"parent": parent, "at": gltf(J[joint])} for name, parent, joint, _ in PIECES}
centres = {}
for obj in pieces:
    vs = [v.co for v in obj.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    centres[obj.name] = gltf((lo + hi) / 2)
json.dump({"joints": joints, "centres": centres, "height": max(v[2] for v in J.values())},
          open(os.path.join(OUT, "effigy_joints.json"), "w"), indent=1)

bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "effigy.glb"), export_format="GLB",
                          use_selection=False, export_yup=True, export_materials="NONE")
print("pieces", len(pieces), "triangles", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in pieces))

if PREVIEW:
    mat = bpy.data.materials.new("Marble")
    mat.diffuse_color = (0.42, 0.42, 0.44, 1)
    for obj in pieces:
        obj.data.materials.append(mat)
    floor = bpy.data.meshes.new("floor")
    floor.from_pydata([(-4, -4, 0), (4, -4, 0), (4, 4, 0), (-4, 4, 0)], [], [(0, 1, 2, 3)])
    scene.collection.objects.link(bpy.data.objects.new("floor", floor))
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.display.shading.cavity_type = "BOTH"
    scene.display.shading.show_shadows = True
    scene.render.resolution_x, scene.render.resolution_y = 700, 900
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 50
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    target = Vector((0, -0.4, 2.9))
    def shoot(label, eye):
        cam.location = Vector(eye)
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, "preview_%s.png" % label)
        bpy.ops.render.render(write_still=True)
    for label, eye in {"front": (0, -11, 3.4), "side": (11, -1, 3.4), "three_quarter": (7, -8, 5.5)}.items():
        shoot(label, eye)
    # A FROZEN POSE: each piece turned about its joint (degrees about x = pitch forward/back,
    # y = lean sideways, z = twist), children carried along, to check the joints hold together
    by_name = {o.name: o for o in pieces}
    for name, parent, joint, _ in PIECES:
        o = by_name[name]
        bpy.context.scene.cursor.location = V(joint)
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    for name, parent, joint, _ in PIECES:
        if parent:
            by_name[name].parent = by_name[parent]
            by_name[name].matrix_parent_inverse = by_name[parent].matrix_world.inverted()
    POSE = {
        "UpperTorso": (10, -12, 24), "Head": (25, 38, -15),
        "RightUpperArm": (-75, 10, 0), "RightLowerArm": (-35, 0, 0), "RightHand": (-20, 0, 30),
        "LeftUpperArm": (25, -15, 0), "LeftLowerArm": (-60, 0, 0), "LeftHand": (40, 0, 0),
        "LeftUpperLeg": (-25, 0, 0), "LeftLowerLeg": (45, 0, 0), "RightUpperLeg": (10, 0, 0),
    }
    for name, (x, y, z) in POSE.items():
        by_name[name].rotation_euler = (math.radians(x), math.radians(y), math.radians(z))
    bpy.context.view_layer.update()
    shoot("posed_front", (2, -11, 3.6))
    shoot("posed_three_quarter", (7, -8, 5.5))
