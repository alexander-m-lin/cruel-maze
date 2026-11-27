"""The ward eye's fiery look (the eyeball keeps sclera.png from ward_eye.py). Plain Python, no libraries.

  iris_fire.png   - 256 x 256, a disc of flame: yellow-white round the pupil, through orange, to deep
                    red and a dark rim, with flickering radial streaks. Coloured (not tinted in game).
  pupil_slit.png  - 128 x 256, a black diamond filling the picture (tall, pointed top and bottom);
                    the game squashes it thin and widens/narrows it.
  lid.png         - 1024 x 512, wrapped round each lid ball (a sphere SpecialMesh: the picture's middle
                    faces the front, like the sclera): near-black leathery skin, pebbled, with creases
                    running across (round the slit), a faint ember-red tinge toward the front.

usage: python3 ward_eye_fire.py <out dir>
"""
import math, os, random, struct, sys, zlib

OUT = sys.argv[1]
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
    """stops: [(t, colour)] in order."""
    t = clamp(t)
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return mix(c0, c1, (t - t0) / (t1 - t0) if t1 > t0 else 0)
    return stops[-1][1]


# value noise: a random grid, smoothly blended; wraps every `period` cells across (for the sphere)
class Noise:
    def __init__(self, seed, period):
        self.r = random.Random(seed)
        self.period = period
        self.grid = {}

    def at(self, i, j):
        k = (i % self.period, j)
        v = self.grid.get(k)
        if v is None:
            v = self.r.random()
            self.grid[k] = v
        return v

    def __call__(self, x, y):
        i, j = math.floor(x), math.floor(y)
        fx, fy = x - i, y - j
        sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a = lerp(self.at(i, j), self.at(i + 1, j), sx)
        b = lerp(self.at(i, j + 1), self.at(i + 1, j + 1), sx)
        return lerp(a, b, sy)


# ---------------------------------------------------------------- the iris
S = 256
streak = Noise(3, 90)
flick = Noise(4, 40)
FIRE = [(0.0, (255, 250, 210)), (0.2, (255, 215, 90)), (0.45, (255, 130, 25)), (0.72, (215, 45, 10)),
        (0.9, (120, 10, 4)), (1.0, (40, 2, 2))]
iris = []
for y in range(S):
    for x in range(S):
        u, v = (x + 0.5) / S * 2 - 1, 1 - (y + 0.5) / S * 2
        r, a = math.hypot(u, v), math.atan2(v, u)
        k = (a / (2 * math.pi)) % 1
        # streaks of flame running outward: noise round the circle, bent as they go
        s = streak(k * 90 + r * 6, r * 3) * 0.65 + flick(k * 40 - r * 4, r * 8) * 0.35
        t = r / 0.97 + (s - 0.5) * 0.35
        c = ramp(FIRE, t)
        glow = 0.85 + 0.3 * s
        c = tuple(ch * glow for ch in c)
        edge = clamp((0.97 - r) / 0.03 + 0.5)
        iris.append((c[0], c[1], c[2], edge * 255))
write_png("iris_fire.png", S, S, iris, True)

# ---------------------------------------------------------------- the slit pupil
PW, PH = 128, 256
pupil = []
for y in range(PH):
    for x in range(PW):
        u, v = (x + 0.5) / PW * 2 - 1, 1 - (y + 0.5) / PH * 2
        half = 0.96 * (1 - abs(v) ** 1.15)          # widest across the middle, pointed at each end
        d = (half - abs(u)) * PW / 2               # pixels inside the edge
        a = clamp(d / 2.5 + 0.5) * clamp((0.995 - abs(v)) * PH / 3)
        pupil.append((3, 0, 0, a * 255))
write_png("pupil_slit.png", PW, PH, pupil, True)

# ---------------------------------------------------------------- the lids
# noise taken from the point on the sphere itself (not the flat picture), so it doesn't streak
# where the picture is pinched together at the top and bottom
class Noise3:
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
        fx, fy, fz = x - i, y - j, z - k
        sx, sy, sz = (f * f * (3 - 2 * f) for f in (fx, fy, fz))
        def plane(kk):
            a = lerp(self.at(i, j, kk), self.at(i + 1, j, kk), sx)
            b = lerp(self.at(i, j + 1, kk), self.at(i + 1, j + 1, kk), sx)
            return lerp(a, b, sy)
        return lerp(plane(k), plane(k + 1), sz)


W, H = 1024, 512
grain = Noise3(5)
lumps = Noise3(6)
wander = Noise3(7)
lid = []
for y in range(H):
    for x in range(W):
        lon, lat = (x / W - 0.5) * 2 * math.pi, (0.5 - y / H) * math.pi
        px, py, pz = math.cos(lat) * math.cos(lon), math.sin(lat), math.cos(lat) * math.sin(lon)
        front = clamp(px)                                   # 1 at the front, 0 round the sides and back
        # pebbled leather: fine grain over broader lumps
        p = grain(px * 40, py * 40, pz * 40) * 0.55 + lumps(px * 9, py * 9, pz * 9) * 0.45
        # broad creases running across (by height), wandering, deeper toward the front
        wob = (wander(px * 3, py * 3, pz * 3) - 0.5) * 0.5
        phase = ((py + wob) * (3.5 + 2.5 * front)) % 1
        depth = 0.5 + 0.5 * front
        crease = clamp(1 - phase / 0.1) + clamp(1 - (1 - phase) / 0.05)
        ridge = math.exp(-((phase - 0.28) / 0.14) ** 2)
        v = 9 + p * 16 - crease * 8 * depth + ridge * 12 * depth
        c = (v, v * 0.94, v * 0.96)
        c = mix(c, (60, 12, 4), front ** 8 * 0.45)          # an ember tinge toward the slit
        lid.append(c)
write_png("lid.png", W, H, lid, False)

# ---------------------------------------------------------------- the fiery eyeball
# The whole ball as an iris of flame: white-hot at the front (where the pupil looks out), through
# yellow and orange, to deep red and near black round the back, in streaks radiating from the front
# that flicker and bend. Wrapped like the sclera (the picture's middle faces the front).
W, H = 1024, 512
rays = Noise3(11)
flicker = Noise3(12)
churn = Noise3(13)
BALL = [(0.0, (255, 245, 200)), (0.1, (255, 215, 90)), (0.28, (255, 140, 30)), (0.5, (230, 60, 12)),
        (0.72, (140, 18, 6)), (0.9, (50, 4, 2)), (1.0, (20, 2, 2))]
ball = []
for y in range(H):
    for x in range(W):
        lon, lat = (x / W - 0.5) * 2 * math.pi, (0.5 - y / H) * math.pi
        px, py, pz = math.cos(lat) * math.cos(lon), math.sin(lat), math.cos(lat) * math.sin(lon)
        theta = math.acos(clamp(px, -1, 1))            # 0 at the front, pi at the back
        phi = math.atan2(pz, py)                       # round the front-back axis
        bend = (churn(px * 2.5, py * 2.5, pz * 2.5) - 0.5) * 1.2
        a = phi + bend * theta                         # the rays twist a little as they go out
        ray = rays(math.cos(a) * 14, math.sin(a) * 14, theta * 1.6)
        fl = flicker(px * 7, py * 7, pz * 7)
        n = ray * 0.65 + fl * 0.35
        t = theta / math.pi * 1.25 + (n - 0.5) * 0.45
        c = ramp(BALL, t)
        glow = 0.8 + 0.4 * n
        ball.append(tuple(ch * glow for ch in c))
write_png("fire_ball.png", W, H, ball, False)

# ---------------------------------------------------------------- the fiery eyeball with its pupil
# The slit pupil painted onto the ball (so it curves with it), one picture per width: the game swaps
# between them to widen and narrow it. The slit runs along the picture's across (longitude): on the
# classic sphere mesh that comes out near upright (WardEyes rolls the ball the rest of the way).
SLIT_LENGTH = 2.1                      # picture-radians from the front to each tip (the mesh squeezes
                                       # the picture's across about 2.5 times, so this is ~45 degrees on the ball)
SLITS = {"narrow": 0.09, "mid": 0.15, "wide": 0.23}   # radians: half its width at the middle (up and down isn't squeezed)
EDGE = 0.012
for name, half_w in SLITS.items():
    out = list(ball)
    for y in range(H):
        lat = (0.5 - y / H) * math.pi
        if abs(lat) > half_w + 0.1:
            continue
        for x in range(W):
            lon = (x / W - 0.5) * 2 * math.pi
            if abs(lon) > SLIT_LENGTH + 0.05:
                continue
            half = half_w * clamp(1 - abs(lon) / SLIT_LENGTH) ** 1.1
            d = half - abs(lat)                       # radians inside the edge
            rim = clamp(1 - abs(d) / 0.04) * 0.55 * clamp(1 - abs(lon) / SLIT_LENGTH) # dark-red rim
            c = out[y * W + x]
            c = mix(c, (90, 8, 2), rim)
            c = mix(c, (6, 0, 0), clamp(d / EDGE + 0.5))
            out[y * W + x] = c
    write_png("fire_ball_" + name + ".png", W, H, out, False)
