"""The ward eye's textures, painted for the exact mesh they go on. Plain Python, no libraries.

Roblox's classic sphere mesh (rbxassetid://1185246, a copy in assets/textures/WardEye/sphere_1185246.mesh)
doesn't lay its picture out by latitude and longitude: the front (-Z) is the picture's middle and the
back is folded into the corners, some of it overlapping. So each texture here is made by finding,
for every pixel, the point of the ball it lands on (through the mesh's own triangles) and colouring
that point. Directions are the part's own: front -Z, up +Y, right +X.

  eye_narrow.png, eye_mid.png, eye_wide.png - 1024 x 1024, the eyeball: an iris of flame all over,
        white-hot round the front, dark red to black round the back, with a tall diamond slit of a
        pupil down the front, narrow / middling / wide (the game swaps them).
  lid_open.png, lid_half.png, lid_shut.png  - 1024 x 1024, the lids: one ball a little bigger than
        the eye, black leathery skin with folds, see-through where the lids part (an almond across
        the front, open / half shut), and whole when shut. An ember glow along the edge.
  uvcheck.png - 1024 x 1024, for checking which way the pictures land: red at the front, green at
        the top, blue at the right, a white cross at the front.

usage: python3 ward_eye_mesh.py <out dir> [name ...]
"""
import math, os, random, re, struct, sys, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
MESH = os.path.join(HERE, "..", "..", "assets", "textures", "WardEye", "sphere_1185246.mesh")
OUT = sys.argv[1]
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)
S = 1024


def write_png(path, w, h, pixels, alpha):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            raw += bytes(max(0, min(255, int(c + 0.5))) for c in pixels[y * w + x])

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if alpha else 2, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(os.path.join(OUT, path), "wb") as f:
        f.write(png)
    print("made", path)


def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else (hi if x > hi else x)


def lerp(a, b, t):
    return a + (b - a) * t


def mix(c1, c2, t):
    return tuple(lerp(a, b, t) for a, b in zip(c1, c2))


def ramp(stops, t):
    t = clamp(t)
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return mix(c0, c1, (t - t0) / (t1 - t0) if t1 > t0 else 0)
    return stops[-1][1]


class Noise3:
    """Smooth value noise in 3D (taken from the point on the ball, so nothing streaks or seams)."""
    def __init__(self, seed):
        self.seed = seed
        self.cache = {}

    def at(self, i, j, k):
        key = (i, j, k)
        v = self.cache.get(key)
        if v is None:
            v = random.Random(hash((self.seed, i, j, k))).random()
            self.cache[key] = v
        return v

    def __call__(self, x, y, z):
        i, j, k = math.floor(x), math.floor(y), math.floor(z)
        sx, sy, sz = ((f * f * (3 - 2 * f)) for f in (x - i, y - j, z - k))
        def plane(kk):
            return lerp(lerp(self.at(i, j, kk), self.at(i + 1, j, kk), sx),
                        lerp(self.at(i, j + 1, kk), self.at(i + 1, j + 1, kk), sx), sy)
        return lerp(plane(k), plane(k + 1), sz)


# ---------------------------------------------------------------- where each pixel lands on the ball
def load_mesh():
    txt = open(MESH).read()
    vecs = re.findall(r"\[([^\]]*)\]", txt.split("\n")[2])
    tris = []
    for i in range(0, len(vecs), 9):
        tri = []
        for j in range(3):
            p = tuple(map(float, vecs[i + j * 3].split(",")))
            uv = tuple(map(float, vecs[i + j * 3 + 2].split(",")))
            tri.append((p, uv))
        tris.append(tri)
    return tris


def surface_map():
    """[pixel] = unit direction (x, y, z) on the ball, or None where no triangle lands."""
    where = [None] * (S * S)
    tris = load_mesh()
    tris.sort(key=lambda t: -sum(v[0][2] for v in t))    # back first, so the front wins where they overlap
    for tri in tris:
        (p0, a), (p1, b), (p2, c) = tri
        # pixel space: u across, v down the picture (Roblox reads V from the top: row = (1 - v))
        A = (a[0] * S, (1 - a[1]) * S)
        B = (b[0] * S, (1 - b[1]) * S)
        C = (c[0] * S, (1 - c[1]) * S)
        den = (B[1] - C[1]) * (A[0] - C[0]) + (C[0] - B[0]) * (A[1] - C[1])
        if abs(den) < 1e-12:
            continue
        x0, x1 = int(max(0, math.floor(min(A[0], B[0], C[0])) - 1)), int(min(S - 1, math.ceil(max(A[0], B[0], C[0])) + 1))
        y0, y1 = int(max(0, math.floor(min(A[1], B[1], C[1])) - 1)), int(min(S - 1, math.ceil(max(A[1], B[1], C[1])) + 1))
        for y in range(y0, y1 + 1):
            py = y + 0.5
            for x in range(x0, x1 + 1):
                px = x + 0.5
                w0 = ((B[1] - C[1]) * (px - C[0]) + (C[0] - B[0]) * (py - C[1])) / den
                w1 = ((C[1] - A[1]) * (px - C[0]) + (A[0] - C[0]) * (py - C[1])) / den
                w2 = 1 - w0 - w1
                if w0 < -0.02 or w1 < -0.02 or w2 < -0.02:      # (a hair over the edge: no gaps)
                    continue
                d = tuple(w0 * p0[k] + w1 * p1[k] + w2 * p2[k] for k in range(3))
                l = math.sqrt(sum(v * v for v in d)) or 1
                where[y * S + x] = (d[0] / l, d[1] / l, d[2] / l)
    return where


WHERE = surface_map()
print("pixels on the ball:", sum(1 for w in WHERE if w), "of", S * S)


def paint(name, colour, alpha=False):
    if ONLY and name not in ONLY:
        return
    pixels = []
    for d in WHERE:
        if d is None:
            pixels.append((0, 0, 0, 0) if alpha else (0, 0, 0))
        else:
            pixels.append(colour(*d))
    write_png(name + ".png", S, S, pixels, alpha)


def angles(x, y, z):
    """Across (right +) and up (+) from the front, radians, and the angle from the front."""
    return math.atan2(x, -z), math.asin(clamp(y, -1, 1)), math.acos(clamp(-z, -1, 1))


# ---------------------------------------------------------------- the check pattern
def check(x, y, z):
    c = (70, 70, 70)
    if -z > 0.97: c = (255, 40, 40)
    if y > 0.97: c = (40, 230, 40)
    if x > 0.97: c = (40, 80, 255)
    h, v, _ = angles(x, y, z)
    if -z > 0 and (abs(h) < 0.02 or abs(v) < 0.02): c = (255, 255, 255)
    return c


paint("uvcheck", check)

# ---------------------------------------------------------------- the eyeball
rays = Noise3(11)
flicker = Noise3(12)
churn = Noise3(13)
FIRE = [(0.0, (255, 245, 200)), (0.1, (255, 215, 90)), (0.28, (255, 140, 30)), (0.5, (230, 60, 12)),
        (0.72, (140, 18, 6)), (0.9, (50, 4, 2)), (1.0, (20, 2, 2))]
SLIT_HEIGHT = math.radians(52)          # from the middle to each tip
SLITS = {"narrow": math.radians(5), "mid": math.radians(8.5), "wide": math.radians(13)}   # half-width at the middle


def fire(x, y, z):
    theta = math.acos(clamp(-z, -1, 1))            # 0 at the front, pi at the back
    phi = math.atan2(y, x)                         # round the front-back axis
    bend = (churn(x * 2.5, y * 2.5, z * 2.5) - 0.5) * 1.2
    a = phi + bend * theta
    n = rays(math.cos(a) * 14, math.sin(a) * 14, theta * 1.6) * 0.65 + flicker(x * 7, y * 7, z * 7) * 0.35
    c = ramp(FIRE, theta / math.pi * 1.25 + (n - 0.5) * 0.45)
    return tuple(ch * (0.8 + 0.4 * n) for ch in c)


def eye(half_w):
    def colour(x, y, z):
        c = fire(x, y, z)
        h, v, theta = angles(x, y, z)
        if -z > 0 and abs(v) < SLIT_HEIGHT + 0.05:
            half = half_w * clamp(1 - abs(v) / SLIT_HEIGHT) ** 1.1     # widest across the middle, pointed tips
            d = half - abs(h)                                            # radians inside the edge
            rim = clamp(1 - abs(d) / 0.04) * 0.5 * clamp(1 - abs(v) / SLIT_HEIGHT)
            c = mix(c, (90, 8, 2), rim)
            c = mix(c, (6, 0, 0), clamp(d / 0.008 + 0.5))
        return c
    return colour


for name, half_w in SLITS.items():
    paint("eye_" + name, eye(half_w))

# ---------------------------------------------------------------- the lids
grain = Noise3(5)
lumps = Noise3(6)
wander = Noise3(7)
OPEN_ACROSS = math.radians(62)          # from the middle to each corner of the almond
OPENINGS = {"open": math.radians(30), "half": math.radians(14)}   # how far up and down it's open, at the middle
OPEN_TILT = math.radians(-4)            # the almond's middle sits a little below the front


def skin(x, y, z):
    p = grain(x * 40, y * 40, z * 40) * 0.55 + lumps(x * 9, y * 9, z * 9) * 0.45
    _, v, _ = angles(x, y, z)
    wob = (wander(x * 3, y * 3, z * 3) - 0.5) * 0.5
    front = clamp(-z)
    phase = ((y + wob) * (3.5 + 2.5 * front)) % 1
    depth = 0.5 + 0.5 * front
    crease = clamp(1 - phase / 0.1) + clamp(1 - (1 - phase) / 0.05)
    ridge = math.exp(-((phase - 0.28) / 0.14) ** 2)
    val = 9 + p * 16 - crease * 8 * depth + ridge * 12 * depth
    return (val, val * 0.94, val * 0.96)


def lid(open_half):
    def colour(x, y, z):
        c = skin(x, y, z)
        if open_half <= 0 or -z <= 0:
            return (c[0], c[1], c[2], 255)
        h, v, _ = angles(x, y, z)
        # the almond: open up to `edge` above and below its middle line, narrowing to the corners
        k = clamp(1 - (h / OPEN_ACROSS) ** 2)
        edge = open_half * k ** 0.8
        d = edge - abs(v - OPEN_TILT)                 # radians inside the opening (+) or on the lid (-)
        a = clamp(0.5 - d / 0.01)                     # crisp, a pixel or two soft
        glow = clamp(1 - abs(d) / 0.07) * clamp(k * 3)      # embers along the edge
        c = mix(c, (150, 35, 8), glow * 0.7)
        return (c[0], c[1], c[2], a * 255)
    return colour


paint("lid_open", lid(OPENINGS["open"]), True)
paint("lid_half", lid(OPENINGS["half"]), True)
paint("lid_shut", lid(0), True)
