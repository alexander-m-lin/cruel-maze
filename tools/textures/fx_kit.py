"""The effect kit's textures: white shapes on transparency, tinted in the game (FxKit). Plain Python,
no libraries (slow but simple: a few seconds a picture).

Each picture is drawn by a function of (u, v), both -1..1 across the picture (v up), giving how
opaque that point is (0..1). Edges are anti-aliased with the pixel's width (`aa`).

Most are drawn on flat Beams in the game, whose pictures run ALONG the beam left to right, so a
picture's +u (right) is the way the effect points (the fan's opening, the arrow's tip).

usage: python3 fx_kit.py <out dir> [name ...]      (default: every picture)
"""
import math, os, random, struct, sys, zlib

OUT = sys.argv[1]
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)


def write_png(path, w, h, alpha):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        row = y * w
        for x in range(w):
            a = alpha[row + x]
            a = 0 if a <= 0 else (255 if a >= 1 else int(a * 255 + 0.5))
            raw += bytes((255, 255, 255, a))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def render(name, w, h, fn):
    if ONLY and name not in ONLY:
        return
    alpha = [0.0] * (w * h)
    aa = 2.0 / min(w, h)
    for y in range(h):
        v = 1 - (y + 0.5) / h * 2
        for x in range(w):
            u = (x + 0.5) / w * 2 - 1
            alpha[y * w + x] = fn(u, v, aa)
    write_png(os.path.join(OUT, name + ".png"), w, h, alpha)
    print("made", name)


# ---------------------------------------------------------------- helpers
def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else (hi if x > hi else x)


def band(d, half, aa):
    """1 inside |d| < half, anti-aliased edge."""
    return clamp((half - abs(d)) / aa + 0.5)


def glow(d, spread):
    return math.exp(-(d / spread) ** 2)


def seg_dist(px, py, ax, ay, bx, by):
    """Distance from p to the segment a-b, and how far along it (0..1)."""
    dx, dy = bx - ax, by - ay
    L = dx * dx + dy * dy
    t = clamp(((px - ax) * dx + (py - ay) * dy) / L) if L > 0 else 0
    cx, cy = ax + dx * t, ay + dy * t
    return math.hypot(px - cx, py - cy), t


def poly_dist(px, py, pts):
    best, best_t = 1e9, 0
    total = len(pts) - 1
    for i in range(total):
        d, t = seg_dist(px, py, *pts[i], *pts[i + 1])
        if d < best:
            best, best_t = d, (i + t) / total
    return best, best_t


def hash1(i, seed):
    n = (i * 374761393 + seed * 668265263) & 0xffffffff
    n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
    return (n & 0xffff) / 0xffff


def noise1(x, seed, period=None):
    """Smooth 1-D value noise (0..1), optionally repeating every `period`."""
    i = math.floor(x)
    f = x - i
    a, b = i, i + 1
    if period:
        a, b = a % period, b % period
    f = f * f * (3 - 2 * f)
    return hash1(a, seed) * (1 - f) + hash1(b, seed) * f


def polar(u, v):
    return math.hypot(u, v), math.atan2(v, u)


EDGE_R = 0.9   # where a ring's line sits (room outside it for its glow)


# ---------------------------------------------------------------- rings
def ring_edge(u, v, aa):
    """A crisp line round the edge, with a soft glow either side."""
    r, _ = polar(u, v)
    d = r - EDGE_R
    return max(band(d, 0.022, aa), 0.5 * glow(d, 0.05))


def ring_dashed(u, v, aa):
    """The edge line in dashes (48 round it), for ranges: a faint glow joins them."""
    r, a = polar(u, v)
    d = r - EDGE_R
    k = (a / (2 * math.pi) * 48) % 1
    dash = clamp((0.32 - abs(k - 0.5)) * 48 * EDGE_R * 2 * math.pi / 48 / aa * 0.5 + 0.5)
    return max(band(d, 0.02, aa) * dash, 0.25 * glow(d, 0.04))


def pulse_ring(u, v, aa):
    """A shockwave: a bright leading edge, and a wake fading in behind it."""
    r, _ = polar(u, v)
    d = r - EDGE_R
    edge = max(band(d, 0.025, aa), 0.6 * glow(d, 0.035))
    wake = clamp((r - 0.45) / (EDGE_R - 0.45)) ** 2.2 * 0.55 if r < EDGE_R else 0
    return max(edge, wake)


def warn_fill(u, v, aa):
    """An area warning's fill: faint in the middle, stronger to the edge, with faint diagonal hatching."""
    r, _ = polar(u, v)
    if r > EDGE_R + aa:
        return 0
    inside = clamp((EDGE_R - r) / aa + 0.5)
    hatch = 0.5 + 0.5 * math.cos((u + v) * 34)
    return inside * (0.12 + 0.6 * r ** 3) * (0.85 + 0.15 * hatch)


def cracks_list(seed, count, reach, branches=True):
    """Jagged lines out from the middle (and some branches), in u, v."""
    rnd = random.Random(seed)
    lines = []
    for i in range(count):
        a = (i + rnd.uniform(-0.3, 0.3)) / count * 2 * math.pi
        x, y, w = 0.0, 0.0, 1.0
        pts = [(0.0, 0.0)]
        r = 0
        target = reach * rnd.uniform(0.7, 1.0)
        while r < target:
            step = rnd.uniform(0.05, 0.11)
            a += rnd.uniform(-0.45, 0.45)
            x, y = x + math.cos(a) * step, y + math.sin(a) * step
            r = math.hypot(x, y)
            pts.append((x, y))
            if branches and rnd.random() < 0.18 and r > 0.2:
                b = a + rnd.choice((-1, 1)) * rnd.uniform(0.5, 1.0)
                bx, by = x, y
                bpts = [(bx, by)]
                for _ in range(rnd.randint(2, 4)):
                    b += rnd.uniform(-0.4, 0.4)
                    bx, by = bx + math.cos(b) * 0.07, by + math.sin(b) * 0.07
                    bpts.append((bx, by))
                lines.append((bpts, 0.6))
        lines.append((pts, 1.0))
    return lines


def crack_alpha(u, v, aa, lines, width):
    best = 0
    for pts, weight in lines:
        d, t = poly_dist(u, v, pts)
        w = width * weight * (1 - 0.7 * t)        # tapering out along it
        best = max(best, band(d, w, aa))
    return best


CRUSH_CRACKS = cracks_list(7, 9, 0.8)


def crush_glyph(u, v, aa):
    """Crush's landing: a heavy edge, an inner ring of ticks, and cracks out from the middle."""
    r, a = polar(u, v)
    if r > 1:
        return 0
    edge = max(band(r - EDGE_R, 0.035, aa), 0.55 * glow(r - EDGE_R, 0.06))
    k = (a / (2 * math.pi) * 24) % 1
    ticks = band(r - 0.78, 0.035, aa) * clamp((0.18 - abs(k - 0.5)) / (aa * 4) + 0.5)
    cracks = crack_alpha(u, v, aa, CRUSH_CRACKS, 0.022) * 0.85 if r < 0.82 else 0
    return max(edge, ticks, cracks)


FLOOR_CRACKS = cracks_list(11, 11, 0.95)


def floor_cracks(u, v, aa):
    """The cracks left on the floor after Crush lands (a Decal, tinted dark)."""
    r, _ = polar(u, v)
    if r > 1:
        return 0
    c = crack_alpha(u, v, aa, FLOOR_CRACKS, 0.03)
    dent = 0.35 * clamp(1 - r / 0.35) ** 1.5      # a dark crater in the middle
    return max(c, dent) * clamp((1 - r) / 0.15)


def reticle(u, v, aa):
    """A target: four bracket arcs round the edge, with ticks pointing in at the gaps."""
    r, a = polar(u, v)
    k = (a / (math.pi / 2) + 0.5) % 1      # 0..1 across each quarter, gaps at 0 / 1 (the four ticks)
    arcs = band(r - 0.86, 0.045, aa) * clamp((abs(k - 0.5) < 0.36) * 1.0)
    arc_glow = 0.35 * glow(r - 0.86, 0.06) * (abs(k - 0.5) < 0.38)
    best = max(arcs, arc_glow)
    for q in range(4):
        ang = q * math.pi / 2
        ca, sa = math.cos(ang), math.sin(ang)
        x, y = u * ca + v * sa, -u * sa + v * ca     # in the tick's frame (tick along +x)
        if 0.62 < x < 0.95:
            half = (x - 0.62) / 0.33 * 0.07          # a triangle pointing in
            best = max(best, clamp((half - abs(y)) / aa + 0.5))
    return best


def claws(u, v, aa):
    """Three claw slashes across the middle, tapering at both ends (Fear Eater's mark)."""
    best = 0
    for i in (-1, 0, 1):
        off = i * 0.26
        pts = []
        for s in range(13):
            t = s / 12
            x = -0.62 + 1.24 * t
            y = off + 0.55 * (t - 0.5) - 0.18 * math.sin(t * math.pi)
            pts.append((x + off * 0.3, y))
        d, t = poly_dist(u, v, pts)
        w = 0.06 * math.sin(clamp(t) * math.pi) ** 0.7 + 0.004
        best = max(best, band(d, w, aa))
    return best


def chevron_ring(u, v, aa):
    """A hazard ring: the edge line, and chevrons outside it pointing out (16 round it)."""
    r, a = polar(u, v)
    line = max(band(r - 0.74, 0.025, aa), 0.45 * glow(r - 0.74, 0.05))
    n = 14
    k = ((a / (2 * math.pi) * n) % 1 - 0.5) * 2 * math.pi / n * r     # sideways from the chevron's middle
    x = r - 0.8                                                      # out from its base
    if -0.02 < x < 0.2 and abs(k) < 0.13:
        # a chevron: two arms meeting at the outer point (distance measured square to the arm)
        slope = 1.0
        d = (x - (0.15 - abs(k) * slope)) / math.sqrt(1 + slope * slope)
        line = max(line, band(d, 0.03, aa) * clamp((0.13 - abs(k)) / aa + 0.5))
    return line


def coil_ring(u, v, aa):
    """A coiled whip round the edge: two strands twisting round each other (Flourish)."""
    r, a = polar(u, v)
    d = r - EDGE_R
    twists = 18
    best = 0.3 * glow(d, 0.06)
    for phase in (0, math.pi):
        s = math.sin(a * twists + phase)
        center = 0.035 * s
        front = 0.65 + 0.35 * math.cos(a * twists + phase)          # the strand on top is brighter
        best = max(best, band(d - center, 0.016 + 0.008 * front, aa) * (0.55 + 0.45 * front))
    return best


def circuit_ring(u, v, aa):
    """A circuit trace round the edge: the line, with stubs going in and out ending in round pads (EMP)."""
    r, a = polar(u, v)
    best = max(band(r - 0.86, 0.016, aa), 0.4 * glow(r - 0.86, 0.04))
    n = 40
    i = int((a / (2 * math.pi)) % 1 * n)
    for j in (i - 1, i, i + 1):
        jj = j % n
        if hash1(jj, 3) < 0.12:
            continue
        ang = (jj + 0.5) / n * 2 * math.pi
        out = hash1(jj, 5) < 0.4
        length = 0.08 + 0.14 * hash1(jj, 9)
        r0 = 0.86
        r1 = r0 + length * 0.6 if out else r0 - length
        r1 = min(r1, 0.97)
        ax, ay = math.cos(ang) * r0, math.sin(ang) * r0
        bx, by = math.cos(ang) * r1, math.sin(ang) * r1
        d, _ = seg_dist(u, v, ax, ay, bx, by)
        best = max(best, band(d, 0.011, aa))
        pad = math.hypot(u - bx, v - by)
        best = max(best, band(pad, 0.022, aa) - band(pad, 0.009, aa) * 0.8)
    return best


def thorn_ring(u, v, aa):
    """A ring of thorns pointing out, hooked (dread): the band, and 20 curved spikes."""
    r, a = polar(u, v)
    line = max(band(r - 0.74, 0.04, aa), 0.4 * glow(r - 0.74, 0.05))
    n = 20
    k = (a / (2 * math.pi) * n) % 1
    x = (r - 0.74) / 0.24                         # 0 at the band, 1 at a thorn's tip
    if 0 < x < 1:
        hook = 0.18 * x * x                        # the tips lean round the ring (clockwise)
        half = 0.22 * (1 - x) ** 1.3
        line = max(line, clamp((half - abs(k - 0.5 + hook)) / (aa * n / (2 * math.pi * r)) + 0.5))
    return line


def ink_ring(u, v, aa):
    """Instill Fear's wave: a ragged, smoky leading edge with wisps trailing in behind it."""
    r, a = polar(u, v)
    t = (a / (2 * math.pi)) % 1
    edge_r = EDGE_R - 0.05 * noise1(t * 24, 1, 24) - 0.03 * noise1(t * 61, 2, 61)
    d = r - edge_r
    edge = max(band(d, 0.03, aa) * 0.9, 0.55 * glow(d, 0.05))
    if r < edge_r:
        wisp = noise1(t * 90, 4, 90) * noise1(t * 37 + r * 3, 6, 37 + 3)
        wake = clamp((r - 0.3) / (edge_r - 0.3)) ** 1.8 * (0.25 + 0.6 * wisp)
        edge = max(edge, wake)
    return edge * clamp((1 - r) / 0.05)


def fan_scan(u, v, aa):
    """Kai's Scanner: a 90-degree fan from the left middle opening right, out to the right edge, its
    two sides and arc bright, faint scanlines across it. (Drawn on a Beam as long as the range and
    twice as wide: the picture is 1:2.)"""
    # here u, v are -1..1 over a 1:2 picture: x along (0..1) = (u + 1) / 2, y across (-1..1) = v
    x, y = (u + 1) / 2, v
    r, a = math.hypot(x, y), math.atan2(y, x)
    if r > 1.02:
        return 0
    edge_a = math.pi / 4 - abs(a)                       # radians inside the sides
    inside = clamp(edge_a * r / aa + 0.5) * clamp((0.985 - r) / aa + 0.5)
    sides = band(edge_a * r, 0.012, aa) * (r < 0.99)
    arc = band(r - 0.975, 0.012, aa) * (edge_a > -0.01)
    scan = 0.5 + 0.5 * math.cos(r * 2 * math.pi * 14)
    fill = inside * (0.15 + 0.2 * scan ** 6 + 0.25 * r ** 2)
    return max(fill, sides, arc)


def star(u, v, aa):
    """A five-pointed star with a soft halo (stunned)."""
    r, a = polar(u, v)
    k = (a / (2 * math.pi / 5) + 0.25) % 1               # one point straight up
    tri = abs(k - 0.5) * 2                               # 0 at a point, 1 between
    outer, inner = 0.72, 0.32
    edge = outer + (inner - outer) * tri ** 0.85
    body = clamp((edge - r) / aa + 0.5)
    return max(body, 0.4 * glow(r, 0.42))


def light_shaft(u, v, aa):
    """A shaft of light for a Beam, tiling left to right: soft at the sides, with motes in it."""
    across = glow(v, 0.55) * 0.75
    core = glow(v, 0.18) * 0.25
    best = across + core
    for i in range(14):
        mx = hash1(i, 21) * 2 - 1
        my = (hash1(i, 22) * 2 - 1) * 0.6
        size = 0.02 + 0.03 * hash1(i, 23)
        for wrap in (-2, 0, 2):
            d = math.hypot(u - (mx + wrap), (v - my) * 2)
            best = max(best, glow(d, size) * 0.9)
    return clamp(best)


LIGHTNING = None


def lightning(u, v, aa):
    """A jagged bolt across, tiling left to right, bright core and glow (EMP arcs)."""
    global LIGHTNING
    if LIGHTNING is None:
        rnd = random.Random(5)
        n = 16
        ys = [rnd.uniform(-0.55, 0.55) for _ in range(n)]
        ys.append(ys[0])
        LIGHTNING = [(-1 + 2 * i / n, ys[i]) for i in range(n + 1)]
    d, _ = poly_dist(u, v, LIGHTNING)
    return max(band(d, 0.06, aa), 0.6 * glow(d, 0.16))


def claw_arrow(u, v, aa):
    """Living Nightmare's pointer: three claw slashes sweeping to a point at the right, over a faint
    arrowhead. (A 3:2 picture: the tip at the right middle.)"""
    x, y = (u + 1) / 2, v                     # x 0 (the base) .. 1 (the tip)
    best = 0
    half = (1 - x) * 0.95                     # the arrowhead's half width here
    best = max(best, clamp((half - abs(y)) / aa + 0.5) * 0.22)
    for side in (-1, 0, 1):
        pts = []
        for s in range(11):
            t = s / 10
            px = 0.08 + 0.9 * t
            py = side * (0.82 * (1 - t) ** 1.25) + side * 0.06 * math.sin(t * math.pi)
            pts.append((px, py))
        d, t = poly_dist(x, y, pts)
        w = 0.085 * (1 - t) ** 0.8 + 0.006
        best = max(best, band(d, w, aa))
    return best


PICTURES = [
    ("ring_edge", 512, 512, ring_edge),
    ("ring_dashed", 512, 512, ring_dashed),
    ("pulse_ring", 512, 512, pulse_ring),
    ("warn_fill", 512, 512, warn_fill),
    ("crush_glyph", 512, 512, crush_glyph),
    ("floor_cracks", 512, 512, floor_cracks),
    ("reticle", 256, 256, reticle),
    ("claws", 256, 256, claws),
    ("chevron_ring", 512, 512, chevron_ring),
    ("coil_ring", 512, 512, coil_ring),
    ("circuit_ring", 512, 512, circuit_ring),
    ("thorn_ring", 256, 256, thorn_ring),
    ("ink_ring", 512, 512, ink_ring),
    ("fan_scan", 512, 1024, fan_scan),
    ("star", 128, 128, star),
    ("light_shaft", 256, 256, light_shaft),
    ("lightning", 512, 128, lightning),
    ("claw_arrow", 384, 256, claw_arrow),
]

for name, w, h, fn in PICTURES:
    render(name, w, h, fn)
