"""The ward eye's textures. Plain Python, no libraries.

  sclera.png   - 1024 x 512, wrapped round the eyeball (a sphere SpecialMesh's TextureId: longitude
                 across, latitude down). Wet off-white, pinker toward the back, with red veins that
                 start at the back and branch forward, thinning, stopping short of the front (where
                 the iris sits). The front is the picture's middle (u = 0.5, v = 0.5).
  iris.png     - 256 x 256, a disc of radial fibres, a darker rim (the limbal ring) and a bright
                 collarette, grey-scale on transparency so the game tints it (purple, dull when EMP'd).
  pupil.png    - 128 x 128, a black disc with a soft edge.
  uvtest.png   - 512 x 256, a test pattern for finding which way the sphere's picture faces:
                 a red dot at u = 0.5 (the middle), green at 0.25, blue at 0.75, yellow at u = 0;
                 white lines along the top and bottom (the poles).

usage: python3 ward_eye.py <out dir>
"""
import math, os, random, struct, sys, zlib

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)


def write_png(path, w, h, pixels, alpha):
    """pixels: list of (r, g, b) 0..255 floats; alpha: True for RGBA (pixels then have a 4th value)."""
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            p = pixels[y * w + x]
            raw += bytes(max(0, min(255, int(c + 0.5))) for c in p)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)

    color_type = 6 if alpha else 2
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0)) \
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


# ---------------------------------------------------------------- the sclera
W, H = 1024, 512
rnd = random.Random(7)

# where a point of the picture is on the sphere: longitude (0 at the front, the picture's middle)
# and latitude (0 at the equator)
def lonlat(x, y):
    return (x / W - 0.5) * 2 * math.pi, (0.5 - y / H) * math.pi


def to_px(lon, lat):
    return (lon / (2 * math.pi) + 0.5) * W, (0.5 - lat / math.pi) * H


def front_angle(lon, lat):
    """Angle (radians) from the front of the eye."""
    return math.acos(clamp(math.cos(lat) * math.cos(lon), -1, 1))


base = [None] * (W * H)
WHITE = (238, 230, 218)
PINK = (222, 178, 168)
for y in range(H):
    for x in range(W):
        lon, lat = lonlat(x, y)
        back = clamp((front_angle(lon, lat) - 0.9) / 1.6)      # 0 at the front, 1 at the back
        n = (math.sin(lon * 3 + math.sin(lat * 5) * 1.5) + math.sin(lat * 4 - lon * 2)) * 2.5
        c = mix(WHITE, PINK, back ** 1.4 * 0.85)
        base[y * W + x] = [c[0] + n, c[1] + n, c[2] + n]

# veins: walks over the sphere's surface (3D unit vectors) from round the back toward the front,
# wandering and branching, thinning as they go; drawn by stamping soft discs along them (in picture
# space, widened near the poles where the picture is stretched)
VEIN_DARK = (120, 10, 20)
VEIN_BRIGHT = (200, 45, 45)
STOP = 0.66          # radians from the front where veins give out (the iris covers about 0.55)
FRONT = (1.0, 0.0, 0.0)   # (x toward the front, y up, z round: lon = atan2(z, x), lat = asin(y))


def stamp(px, py, radius, color, strength):
    r = radius + 1.5
    for yy in range(int(py - r), int(py + r) + 1):
        if yy < 0 or yy >= H:
            continue
        lat = (0.5 - yy / H) * math.pi
        stretch = 1 / max(0.2, math.cos(lat))
        rx = r * stretch
        for xx in range(int(px - rx), int(px + rx) + 1):
            dx = (xx - px) / stretch
            d = math.hypot(dx, yy - py)
            a = clamp(radius + 0.5 - d) * strength
            if a <= 0:
                continue
            i = yy * W + (xx % W)
            b = base[i]
            base[i] = [lerp(b[0], color[0], a), lerp(b[1], color[1], a), lerp(b[2], color[2], a)]


def norm(v):
    l = math.sqrt(sum(c * c for c in v))
    return tuple(c / l for c in v)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def tangent(p, v):
    d = dot(p, v)
    return norm(tuple(vi - d * pi for vi, pi in zip(v, p)))


STEP = 0.008         # radians a step
PX_PER_RAD = W / (2 * math.pi)


def vein(p, d, width, depth):
    steps = 0
    while width > 0.55 and steps < 600:
        steps += 1
        fa = math.acos(clamp(dot(p, FRONT), -1, 1))
        if fa < STOP:
            break
        # steer gently toward the front, and wander (turn about the surface normal)
        d = tangent(p, tuple(di + 0.05 * fi for di, fi in zip(d, tangent(p, FRONT))))
        side = cross(p, d)
        turn = rnd.gauss(0, 0.2)
        d = tangent(p, tuple(di + turn * si for di, si in zip(d, side)))
        p = norm(tuple(pi + STEP * di for pi, di in zip(p, d)))
        lon, lat = math.atan2(p[2], p[0]), math.asin(clamp(p[1], -1, 1))
        fade = clamp((fa - STOP) / 0.3)
        px, py = to_px(lon, lat)
        stamp(px, py, width, mix(VEIN_BRIGHT, VEIN_DARK, clamp(width / 3)), 0.9 * fade)
        width *= 0.996
        if depth < 3 and rnd.random() < 0.02:
            side = cross(p, d)
            k = rnd.choice((-1, 1)) * rnd.uniform(0.6, 1.2)
            vein(p, tangent(p, tuple(di + k * si for di, si in zip(d, side))), width * 0.65, depth + 1)


for i in range(13):
    a = i / 13 * 2 * math.pi + rnd.uniform(-0.15, 0.15)
    back = math.radians(rnd.uniform(135, 165))
    p = (math.cos(back), math.sin(back) * math.cos(a), math.sin(back) * math.sin(a))
    vein(p, tangent(p, FRONT), rnd.uniform(1.8, 2.5), 0)

write_png("sclera.png", W, H, base, False)

# ---------------------------------------------------------------- the iris
S = 256
iris = []
for y in range(S):
    for x in range(S):
        u, v = (x + 0.5) / S * 2 - 1, 1 - (y + 0.5) / S * 2
        r, a = math.hypot(u, v), math.atan2(v, u)
        edge = clamp((0.97 - r) / 0.02 + 0.5)
        fibres = 0.6 + 0.25 * math.sin(a * 61 + math.sin(a * 7) * 2) + 0.15 * math.sin(a * 23 + r * 9)
        ring = 1 - 0.75 * clamp((r - 0.78) / 0.18) ** 1.5          # the dark rim
        collar = 0.25 * math.exp(-((r - 0.42) / 0.05) ** 2)          # a bright ring round the pupil
        inner = 1 - 0.35 * clamp((0.42 - r) / 0.2)                   # darker toward the middle
        g = clamp(fibres * ring * inner + collar) * 255
        iris.append((g, g, g, edge * 255))
write_png("iris.png", S, S, iris, True)

# ---------------------------------------------------------------- the pupil
S = 128
pupil = []
for y in range(S):
    for x in range(S):
        u, v = (x + 0.5) / S * 2 - 1, 1 - (y + 0.5) / S * 2
        r = math.hypot(u, v)
        a = clamp((0.92 - r) / 0.1)
        pupil.append((4, 2, 6, a * 255))
write_png("pupil.png", S, S, pupil, True)

# ---------------------------------------------------------------- the test pattern
TW, TH = 512, 256
test = []
for y in range(TH):
    for x in range(TW):
        c = (90, 90, 90)
        u, v = x / TW, y / TH
        for (du, col) in ((0.5, (255, 0, 0)), (0.25, (0, 200, 0)), (0.75, (0, 80, 255)), (0.0, (255, 230, 0)), (1.0, (255, 230, 0))):
            if math.hypot((u - du) * 2, v - 0.5) < 0.09:
                c = col
        if v < 0.04 or v > 0.96:
            c = (255, 255, 255)
        test.append(c)
write_png("uvtest.png", TW, TH, test, False)
