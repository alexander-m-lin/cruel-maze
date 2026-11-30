"""The UI kit's textures (ReplicatedStorage/UIKit.luau). Plain Python, no libraries.

Grey-scale pictures tinted in the game (ImageColor3), most of them 9-slice (128 x 128, the middle
64 x 64 stretched: SliceCenter 32, 32, 96, 96):

  panel.png    - a rounded slab of carved stone: a raised bevel, lit along its top edge, shaded along
                 its bottom, the middle flat (stretched without showing it)
  button.png   - a smaller-radius bevelled plate, rounder in the light (a button's face)
  frame.png    - a bronze frame to lay over a panel: a thin outer line, a fine inner line, and a small
                 diamond stud at each corner (transparent inside)
  shadow.png   - a soft blurred shadow under a panel (black, alpha only)
  grain.png    - 256 x 256, tileable stone grain (laid over panels very faintly)
  divider.png  - 512 x 32, a fine rule fading out at both ends with a diamond in the middle
  ring.png     - 256 x 256, a soft ring (the ability bar's ready glow)
  vignette.png - 512 x 512, dark round the edges, clear in the middle (behind the lobby)

usage: python3 ui_kit.py <out dir> [name ...]
"""
import math, os, random, struct, sys, zlib

OUT = sys.argv[1]
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)


def write_png(name, w, h, pixels):
    """pixels: (r, g, b, a) 0..255"""
    if ONLY and name not in ONLY:
        return
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            raw += bytes(max(0, min(255, int(c + 0.5))) for c in pixels[y * w + x])

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(os.path.join(OUT, name + ".png"), "wb") as f:
        f.write(png)
    print("made", name + ".png")


def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else (hi if x > hi else x)


def rounded_dist(x, y, w, h, r):
    """Signed distance (pixels) from the edge of a rounded rectangle [0,w]x[0,h], negative inside."""
    cx, cy = clamp(x, r, w - r), clamp(y, r, h - r)
    qx, qy = x - cx, y - cy
    if r <= 0:
        return max(-min(x, w - x), -min(y, h - y))
    d = math.hypot(qx, qy) - r
    if cx == x and cy == y:             # in the straight middle: distance to the nearest side
        d = -min(x, w - x, y, h - y)
    return d


S = 128


def slab(name, radius, bevel, top_light, bottom_dark, base=170, inset=1.5):
    px = []
    for y in range(S):
        for x in range(S):
            d = rounded_dist(x + 0.5, y + 0.5, S, S, radius) + inset
            a = clamp(0.5 - d)                       # antialiased edge
            inside = -d                              # pixels in from the edge
            v = base
            # the bevel: lit along the top edge, shaded along the bottom, both within `bevel` px
            k = clamp(1 - inside / bevel)
            fy = (y + 0.5) / S
            if fy < 0.5:
                v += top_light * k * (1 - fy * 1.6)
            else:
                v -= bottom_dark * k * (fy - 0.4) * 1.6
            # a crisp highlight line just inside the top edge, a dark line along the outline
            if 1.0 < inside < 2.4 and fy < 0.5:
                v += top_light * 0.6
            if inside < 1.0:
                v -= 60
            px.append((v, v, v, a * 255))
    write_png(name, S, S, px)


slab("panel", radius=14, bevel=10, top_light=50, bottom_dark=60, base=150)
slab("button", radius=10, bevel=9, top_light=70, bottom_dark=70, base=185)

# the bronze frame: outer line, inner line, corner studs
px = []
for y in range(S):
    for x in range(S):
        d = rounded_dist(x + 0.5, y + 0.5, S, S, 14) + 1.5
        a = 0.0
        a = max(a, clamp(1.2 - abs(d + 1.0)))                     # outer line (2 px)
        a = max(a, 0.55 * clamp(0.9 - abs(d + 6.0)))              # inner hairline
        # a diamond stud near each corner, on the inner line
        for cx, cy in ((10, 10), (S - 10, 10), (10, S - 10), (S - 10, S - 10)):
            k = abs(x + 0.5 - cx) + abs(y + 0.5 - cy)
            a = max(a, clamp(4.5 - k))
        light = 255 if y < S / 2 else 200
        px.append((light, light, light, a * 255))
write_png("frame", S, S, px)

# the soft shadow
px = []
for y in range(S):
    for x in range(S):
        d = rounded_dist(x + 0.5, y + 0.5, S, S, 30) + 18
        a = clamp(0.5 - d / 16) ** 1.6
        px.append((0, 0, 0, a * 255))
write_png("shadow", S, S, px)

# tileable stone grain
G = 256
rnd = random.Random(3)
cells = 32
grid = [[rnd.random() for _ in range(cells)] for _ in range(cells)]


def vnoise(x, y, n):
    i, j = int(x) % n, int(y) % n
    fx, fy = x - int(x), y - int(y)
    sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    g = grid
    a = g[i][j] + (g[(i + 1) % n][j] - g[i][j]) * sx
    b = g[i][(j + 1) % n] + (g[(i + 1) % n][(j + 1) % n] - g[i][(j + 1) % n]) * sx
    return a + (b - a) * sy


px = []
for y in range(G):
    for x in range(G):
        v = 0.0
        for octave, weight in ((4, 0.5), (8, 0.3), (32, 0.2)):
            v += vnoise(x / G * octave, y / G * octave, cells) * weight
        v = v * 255
        speck = 40 if rnd.random() < 0.02 else 0
        px.append((v + speck, v + speck, v + speck, 255))
write_png("grain", G, G, px)

# the divider
W, H = 512, 32
px = []
for y in range(H):
    for x in range(W):
        u = (x + 0.5) / W * 2 - 1                    # -1..1
        line = clamp(1 - abs(y + 0.5 - H / 2) / 0.9) * (1 - abs(u) ** 2)
        k = abs(x + 0.5 - W / 2) / 1.0 + abs(y + 0.5 - H / 2) * 1.6
        diamond = clamp(9 - k)
        ring = clamp(1.2 - abs(k - 14)) * 0.8
        a = max(line, diamond, ring)
        px.append((255, 255, 255, a * 255))
write_png("divider", W, H, px)

# the soft ring
R = 256
px = []
for y in range(R):
    for x in range(R):
        r = math.hypot(x + 0.5 - R / 2, y + 0.5 - R / 2) / (R / 2)
        a = math.exp(-((r - 0.78) / 0.08) ** 2)
        px.append((255, 255, 255, a * 255))
write_png("ring", R, R, px)

# the vignette
V = 512
px = []
for y in range(V):
    for x in range(V):
        r = math.hypot((x + 0.5) / V * 2 - 1, (y + 0.5) / V * 2 - 1) / math.sqrt(2)
        a = clamp((r - 0.25) / 0.75) ** 1.5
        px.append((0, 0, 0, a * 255))
write_png("vignette", V, V, px)
