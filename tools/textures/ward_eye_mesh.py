"""The ward eye's textures, for the ward's own UV sphere (tools/textures/ward_sphere_glb.py, uploaded
as Model 134105579835549, its MeshPart kept as ServerStorage.WardSphereMesh). Plain Python, no libraries.

Its picture is a plain latitude-longitude one: u round the sphere (0.5 at the front), v from the top.
Every pixel is coloured for the point of the ball it lands on. Directions here are the .glb's: front
-Z, up +Y, right +X. (Roblox's importer turned the mesh half round, so the game turns the parts half
round again: see WardEyes.)

  eye_narrow.png, eye_mid.png, eye_wide.png - 1024 x 512, the eyeball: an iris of flame all over,
        white-hot round the front, dark red to black round the back, with a tall diamond slit of a
        pupil down the front, narrow / middling / wide (the game swaps them).
  eye_dead.png - the wide one burnt down to embers (a disabled ward's).
  lid_open.png, lid_half.png, lid_shut.png  - 1024 x 512, the lids: one ball a little bigger than
        the eye, black leathery skin with folds, see-through where they part (an almond across
        the front, open / half shut), and whole when shut. An ember glow along the edge.
  uvcheck.png - for checking which way the pictures land: red at the front, green at the top,
        blue at the right, a white cross at the front.

(The first version of this script painted for Roblox's classic sphere mesh, rbxassetid://1185246,
whose layout reuses half its picture front and back: the copy of it in assets/textures/WardEye/
sphere_1185246.mesh is kept for reference.)

usage: python3 ward_eye_mesh.py <out dir> [name ...]
"""
import math, os, random, struct, sys, zlib

OUT = sys.argv[1]
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)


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
W, H = 1024, 512


def surface_map():
    """[pixel] = unit direction (x, y, z) on the ball (latitude-longitude, as the .glb lays it out)."""
    where = []
    for y in range(H):
        lat = math.pi / 2 - (y + 0.5) / H * math.pi
        for x in range(W):
            lon = ((x + 0.5) / W - 0.5) * 2 * math.pi
            where.append((math.cos(lat) * math.sin(lon), math.sin(lat), -math.cos(lat) * math.cos(lon)))
    return where


WHERE = surface_map()


def paint(name, colour, alpha=False):
    if ONLY and name not in ONLY:
        return
    pixels = []
    for d in WHERE:
        if d is None:
            pixels.append((0, 0, 0, 0) if alpha else (0, 0, 0))
        else:
            pixels.append(colour(*d))
    write_png(name + ".png", W, H, pixels, alpha)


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
# a disabled (EMP'd) ward's: the wide one, burnt down to embers
_wide = eye(SLITS["wide"])
paint("eye_dead", lambda x, y, z: tuple(ch * 0.28 for ch in _wide(x, y, z)))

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
        if k <= 0:
            return (c[0], c[1], c[2], 255)            # past the corners: all lid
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
