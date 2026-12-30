"""Sculpts the player and the brute from their reference drawings, as scenes/ape.glb and
scenes/brute.glb.

The bodies are smooth blends of simple shapes. The faces are outlines traced from the
drawings, in pixels, and pressed onto the front of the head like stickers. Everything is
in metres, with the eyes 0.75 m up, and looks along +Z. The left side is +X.

Usage: python3 build.py   (needs numpy, scipy, scikit-image, shapely, fast-simplification)
"""

import json
import struct
from pathlib import Path

import fast_simplification
import numpy as np
from scipy.spatial import Delaunay
from shapely import LineString, Point, Polygon, affinity, contains_xy
from skimage.measure import marching_cubes

SCENES = Path(__file__).parent.parent.parent / "scenes"
# Slots in the palette that monkey_model.gd paints.
FUR, FACE, WHITE, BLACK, GLOW, SCAR, BLOOD, FLESH = range(8)
SLOTS = 8
EYE_HEIGHT = 0.75
SHOULDER = np.array([0.155, 0.5, -0.01])
UPPER, LOWER = 0.42, 0.44
# Arms rest pointing down and a little out. Hands rest pointing straight down.
ARM_WAY = np.array([0.2, -1.0, 0.0]) / np.linalg.norm([0.2, -1.0, 0.0])
ELBOW = SHOULDER + ARM_WAY * UPPER
WRIST = ELBOW + ARM_WAY * LOWER
LAYER = 0.0028


# --- shapes, as distances ---------------------------------------------------------------
def egg(p, middle, radii):
    radii = np.array(radii)
    scaled = (p - np.array(middle)) / radii
    length = np.linalg.norm(scaled, axis=-1)
    slope = np.linalg.norm(scaled / radii, axis=-1)
    return length * (length - 1) / np.maximum(slope, 1e-9)


def rod(p, start, end, start_radius, end_radius):
    start, end = np.array(start, float), np.array(end, float)
    along = end - start
    t = np.clip(((p - start) @ along) / (along @ along), 0, 1)
    gap = np.linalg.norm(p - start - t[..., None] * along, axis=-1)
    return gap - (start_radius + t * (end_radius - start_radius))


def blend(softness, *shapes):
    result = shapes[0]
    for shape in shapes[1:]:
        h = np.clip(0.5 + 0.5 * (shape - result) / softness, 0, 1)
        result = shape + (result - shape) * h - softness * h * (1 - h)
    return result


def sculpt(shape, low, high, step, triangles):
    axes = [np.arange(a, b + step, step) for a, b in zip(low, high)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    points, faces, _, _ = marching_cubes(shape(grid), 0.0, spacing=(step,) * 3)
    points = (points + np.array(low)).astype(np.float32)
    faces = faces.astype(np.int32)
    # Make every face point outwards.
    corners = points[faces]
    volume = np.einsum("ij,ij->", corners[:, 0], np.cross(corners[:, 1], corners[:, 2]))
    if volume < 0:
        faces = faces[:, ::-1]
    # Simplifying can fold a face over. Try more gently until none are.
    for haste in (3, 2, 1, 0):
        few, faces_left = fast_simplification.simplify(
            points, faces, target_count=min(triangles, len(faces)), agg=haste
        )
        few, faces_left = few.astype(float), faces_left.astype(int)
        if not is_backwards(few, faces_left, get_normals(shape, few)).any():
            break
    return few, faces_left


def is_backwards(points, faces, normals):
    a, b, c = (points[faces[:, i]] for i in range(3))
    return np.einsum("ij,ij->i", np.cross(b - a, c - a), normals[faces].mean(1)) < 0


def get_normals(shape, points):
    step = 1e-3
    slope = np.stack([
        shape(points + step * axis) - shape(points - step * axis) for axis in np.eye(3)
    ], -1)
    return slope / np.maximum(np.linalg.norm(slope, axis=-1, keepdims=True), 1e-9)


# --- one part of a model ----------------------------------------------------------------
class Part:
    def __init__(self):
        self.points, self.normals, self.slots, self.weights, self.faces = [], [], [], [], []
        self.count = 0

    def add(self, points, normals, slot, weights, faces):
        self.points.append(points)
        self.normals.append(normals)
        self.slots.append(np.full(len(points), slot))
        self.weights.append(weights)
        self.faces.append(faces + self.count)
        self.count += len(points)


def press(points, faces, normals, flat):
    """Finds where flat (x, y) points meet the front of a mesh. Misses are NaN."""
    front = faces[normals[faces].mean(1)[:, 2] > 0.02]
    a, b, c = (points[front[:, i]] for i in range(3))
    area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1])
    area = np.where(np.abs(area) < 1e-12, 1e-12, area)
    places = np.full((len(flat), 3), np.nan)
    ways = np.zeros((len(flat), 3))
    for i, (x, y) in enumerate(flat):
        v = ((x - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (y - a[:, 1])) / area
        w = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (x - a[:, 0]) * (b[:, 1] - a[:, 1])) / area
        u = 1 - v - w
        inside = (u > -1e-6) & (v > -1e-6) & (w > -1e-6)
        if not inside.any():
            continue
        z = np.where(inside, u * a[:, 2] + v * b[:, 2] + w * c[:, 2], -9)
        best = z.argmax()
        places[i] = x, y, z[best]
        way = u[best] * normals[front[best, 0]] + v[best] * normals[front[best, 1]]
        way = way + w[best] * normals[front[best, 2]]
        ways[i] = way / np.linalg.norm(way)
    return places, ways


AROUND = np.array([-1.0, 1.0, -1.0])


def stick(part, base, outline, slot, layer, weigh, spacing=0.02, is_behind=False):
    """Presses a flat shape onto the front of `base`, which is (points, faces, normals). Or
    onto the back, as seen by someone looking at it from there."""
    if is_behind:
        base = (base[0] * AROUND, base[1], base[2] * AROUND)
    for shape in getattr(outline, "geoms", [outline]):
        if shape.is_empty:
            continue
        shape = shape.simplify(0.0006)
        rings = [shape.exterior, *shape.interiors]
        edge = np.concatenate([
            [ring.interpolate(d).coords[0] for d in np.arange(0, ring.length, spacing * 0.6)]
            for ring in rings
        ])
        corners = np.concatenate([np.array(ring.coords)[:-1] for ring in rings])
        x0, y0, x1, y1 = shape.bounds
        grid = np.stack(np.meshgrid(
            np.arange(x0, x1, spacing), np.arange(y0, y1, spacing)
        ), -1).reshape(-1, 2)
        core = shape.buffer(-spacing * 0.45)
        grid = grid[contains_xy(core, grid[:, 0], grid[:, 1])] if len(grid) else grid
        flat = np.unique(np.round(np.concatenate([edge, corners, grid]), 5), axis=0)
        faces = Delaunay(flat).simplices
        middles = flat[faces].mean(1)
        faces = faces[contains_xy(shape.buffer(1e-5), middles[:, 0], middles[:, 1])]
        places, ways = press(*base, flat)
        faces = faces[~np.isnan(places[faces]).any((1, 2))]
        used, faces = np.unique(faces, return_inverse=True)
        faces = faces.reshape(-1, 3)
        places, ways = places[used] + ways[used] * LAYER * layer, ways[used]
        turned = is_backwards(places, faces, ways)
        faces[turned] = faces[turned][:, ::-1]
        # Slivers can end up edge-on, where the outline would show through them.
        a, b, c = (places[faces[:, i]] for i in range(3))
        way = np.cross(b - a, c - a)
        size = np.linalg.norm(way, axis=1)
        towards = np.einsum("ij,ij->i", way, ways[faces].mean(1)) / np.maximum(size, 1e-15)
        faces = faces[(size > 2e-8) & (towards > 0.3)]
        if is_behind:
            places, ways = places * AROUND, ways * AROUND
        part.add(places, ways, slot, weigh(places), faces)


# --- bones ------------------------------------------------------------------------------
BONES = [
    # name, parent, place, whether it points down
    ("Hips", None, (0, 0.15, 0), None), ("Chest", "Hips", (0, 0.35, 0), None),
    ("Head", None, (0, 0.6, 0), None),
    ("LeftUpperArm", None, SHOULDER, ARM_WAY), ("LeftLowerArm", None, ELBOW, ARM_WAY),
    ("LeftHand", None, WRIST, (0, -1, 0)),
]
# Each finger's knuckle, middle joint and tip, from the left wrist. build_hand() has the same
# shapes.
FINGERS = {
    "First": ((0.002, -0.088, 0), (0.011, -0.122, 0), (0.018, -0.15, 0)),
    "Second": ((-0.038, -0.082, 0), (-0.056, -0.108, 0), (-0.07, -0.13, 0)),
    "Thumb": ((0.05, -0.056, 0), (0.077, -0.072, 0), (0.1, -0.085, 0)),
}
for finger, joints in FINGERS.items():
    knuckle, middle, tip = (np.array(joint) for joint in joints)
    BONES += [
        (f"Left{finger}1", "LeftHand", WRIST + knuckle, middle - knuckle),
        (f"Left{finger}2", f"Left{finger}1", WRIST + middle, tip - middle),
    ]
FLIP = np.array([-1.0, 1.0, 1.0])
BONES += [
    (name.replace("Left", "Right"), parent and parent.replace("Left", "Right"), np.array(place) * FLIP, np.array(way) * FLIP)
    for name, parent, place, way in BONES if name.startswith("Left")
]
NAMES = [bone[0] for bone in BONES]


def on(*names_and_amounts):
    """Weights that are the same for every point."""
    def weigh(points):
        weights = np.zeros((len(points), len(BONES)))
        for name in names_and_amounts:
            weights[:, NAMES.index(name)] = 1
        return weights
    return weigh


def on_arm(side):
    """Bends smoothly at the elbow. The rounded end stays inside the hand."""
    def weigh(points):
        flip = FLIP if side == "Right" else np.ones(3)
        along = (points * flip - SHOULDER) @ ARM_WAY
        fore = np.clip((along - UPPER + 0.06) / 0.12, 0, 1)
        fore = fore * fore * (3 - 2 * fore)
        weights = np.zeros((len(points), len(BONES)))
        weights[:, NAMES.index(side + "UpperArm")] = 1 - fore
        weights[:, NAMES.index(side + "LowerArm")] = fore
        return weights
    return weigh


def on_hand(side):
    """Each point follows the finger that it is nearest to, past that finger's knuckle."""
    def weigh(points):
        flip = FLIP if side == "Right" else np.ones(3)
        local = points * flip - WRIST
        names = list(FINGERS)
        joints = [np.array(FINGERS[name]) for name in names]
        gaps = np.stack([rod(local, j[0], j[2], 0, 0) for j in joints])
        nearest = gaps.argmin(0)
        weights = np.zeros((len(points), len(BONES)))
        for i, name in enumerate(names):
            mine = nearest == i
            knuckle, middle, tip = joints[i]
            way = (tip - knuckle) / np.linalg.norm(tip - knuckle)
            along = (local[mine] - knuckle) @ way
            first = np.clip((along + 0.008) / 0.02, 0, 1)
            second = np.clip((along - (middle - knuckle) @ way + 0.008) / 0.018, 0, 1)
            weights[mine, NAMES.index(f"{side}{name}1")] = first * (1 - second)
            weights[mine, NAMES.index(f"{side}{name}2")] = first * second
            weights[mine, NAMES.index(side + "Hand")] = 1 - first
        return weights
    return weigh


# --- drawings ---------------------------------------------------------------------------
class Drawing:
    """Turns pixels in a reference picture into metres on the model."""

    def __init__(self, middle, eyes, scale):
        self.middle, self.eyes, self.scale = middle, eyes, scale

    def place(self, points):
        points = np.array(points, float)
        return np.stack([
            (points[:, 0] - self.middle) * self.scale,
            EYE_HEIGHT - (points[:, 1] - self.eyes) * self.scale
        ], -1)

    def area(self, points):
        """Smooths the corners of a traced outline a little."""
        return Polygon(self.place(points)).buffer(0.006).buffer(-0.012).buffer(0.006)

    def whole(self, half):
        """An outline from its left half, which starts and ends on the middle line."""
        other = [(2 * self.middle - x, y) for x, y in half[::-1]]
        return self.area(half + other)

    def pair(self, shape):
        return [shape, affinity.scale(shape, -1, 1, origin=(0, 0))]

    def line(self, points, width):
        return LineString(self.place(points)).buffer(width / 2)

    def oval(self, middle, across, up, tilt=0.0):
        place = self.place([middle])[0]
        shape = affinity.scale(Point(place).buffer(1), across * self.scale, up * self.scale)
        return affinity.rotate(shape, tilt)


def build_head(is_brute):
    def shape(p):
        side = p * np.array([1, 1, 1.0])
        side[..., 0] = np.abs(side[..., 0])
        skull = egg(side, (0, 0.745, -0.02), (0.183, 0.195, 0.168))
        jaw = egg(side, (0, 0.635, 0.0), (0.165, 0.105, 0.135))
        muzzle = egg(side, (0, 0.615, 0.095), (0.098, 0.062, 0.062))
        tip = rod(side, (0, 0.85, -0.02), (0, 0.99, -0.03), 0.105, 0.008)
        head = blend(0.045, blend(0.05, skull, jaw), tip)
        head = blend(0.03, head, muzzle)
        # Ragged fur at the cheeks.
        tufts = [((0.205, 0.6, -0.01), 0.03), ((0.185, 0.562, 0.0), 0.028)]
        if is_brute:
            tufts = [((0.225, 0.61, -0.01), 0.034), ((0.21, 0.57, 0.0), 0.03),
                     ((0.17, 0.545, 0.01), 0.026)]
        for end, radius in tufts:
            head = blend(0.012, head, rod(side, (0.12, 0.65, -0.01), end, radius * 1.8, 0.004))
        if is_brute:
            # An old wound, bitten out of the top.
            bite = rod(p, (-0.13, 0.985, -0.03), (-0.05, 0.9, -0.03), 0.032, 0.004)
            head = np.maximum(head, -bite)
        return head

    part = Part()
    weigh = on("Head")
    points, faces = sculpt(shape, (-0.27, 0.5, -0.23), (0.27, 1.02, 0.2), 0.0125, 1500)
    normals = get_normals(shape, points)
    part.add(points, normals, FUR, weigh(points), faces)
    for side in (-1, 1):
        def ear(p, side=side):
            outer = egg(p, (0.192 * side, 0.735, -0.02), (0.05, 0.062, 0.03))
            dip = egg(p, (0.215 * side, 0.735, 0.02), (0.03, 0.042, 0.022))
            return np.maximum(outer, -dip)
        low, high = np.array((0.13, 0.66, -0.06)), np.array((0.26, 0.81, 0.03))
        if side < 0:
            low, high = np.array((-0.26, 0.66, -0.06)), np.array((-0.13, 0.81, 0.03))
        ear_points, ear_faces = sculpt(ear, low, high, 0.009, 160)
        part.add(ear_points, get_normals(ear, ear_points), FACE, weigh(ear_points), ear_faces)
    base = (points, faces, normals)
    (draw_brute_face if is_brute else draw_player_face)(
        lambda outline, slot, layer: stick(part, base, outline, slot, layer, weigh)
    )
    return part


def draw_player_face(add):
    d = Drawing(359, 170, 0.00134)
    face = d.whole([
        (359, 104), (330, 98), (290, 100), (262, 112), (247, 135), (241, 170), (243, 200),
        (255, 222), (275, 235), (280, 250), (277, 270), (283, 290), (305, 303), (340, 308),
        (359, 308)
    ])
    add(face.buffer(0.006), BLACK, 1)
    add(face, FACE, 2)
    eye = d.area([
        (256, 165), (262, 142), (285, 131), (320, 131), (340, 140), (347, 165), (345, 195),
        (332, 212), (310, 221), (285, 217), (264, 200)
    ])
    for shape in d.pair(eye):
        add(shape.buffer(0.0045), BLACK, 3)
        add(shape, WHITE, 4)
    for middle, shine in ((318, 299), (400, 383)):
        add(d.oval((middle, 177), 28, 34), BLACK, 5)
        add(d.oval((shine, 165), 10, 10), WHITE, 6)
    for shape in d.pair(d.oval((325, 115), 21, 8.5, -15)):
        add(shape.buffer(0.003), BLACK, 3)
        add(shape, WHITE, 4)
    for shape in d.pair(d.oval((342, 246), 7, 4, -15)):
        add(shape, BLACK, 3)
    mouth = [(305, 280), (314, 290), (328, 289), (345, 286), (359, 285), (373, 286),
             (390, 289), (404, 290), (413, 280)]
    add(d.line(mouth, 0.005), BLACK, 3)


def draw_brute_face(add):
    d = Drawing(370, 245, 0.00147)
    face = d.whole([
        (370, 174), (335, 170), (300, 180), (280, 205), (273, 240), (280, 268), (300, 288),
        (308, 300), (306, 320), (312, 340), (330, 350), (370, 353)
    ])
    add(face.buffer(0.006), BLACK, 1)
    add(face, FACE, 2)
    eye = d.area([
        (285, 213), (300, 206), (325, 217), (348, 229), (364, 235), (362, 262), (350, 280),
        (325, 287), (302, 278), (288, 255)
    ])
    for shape in d.pair(eye):
        add(shape.buffer(0.0065), GLOW, 3)
        add(shape, BLACK, 4)
    for shape in d.pair(d.oval((341, 204), 16, 9, -35)):
        add(shape, BLACK, 3)
    for shape in d.pair(d.oval((357, 305), 6, 4.5, -15)):
        add(shape, GLOW, 3)
    mouth = [(332, 334), (340, 329), (352, 330), (362, 333), (372, 330), (385, 331),
             (396, 329), (405, 337)]
    add(d.line(mouth, 0.0055), BLACK, 3)
    for shape in d.pair(d.area([(333, 305), (331, 329), (351, 331), (342, 322)])):
        add(shape, WHITE, 4)
    add(d.line([(366, 276), (398, 299), (429, 323)], 0.006), SCAR, 5)
    add(d.line([(328, 142), (350, 156), (374, 164)], 0.007), SCAR, 1)
    add(d.line([(274, 293), (289, 324), (302, 295)], 0.006), SCAR, 1)


def build_body(is_brute):
    def shape(p):
        belly = egg(p, (0, 0.3, 0), (0.135, 0.2, 0.115))
        chest = egg(p, (0, 0.43, -0.01), (0.15, 0.14, 0.11))
        neck = rod(p, (0, 0.45, -0.01), (0, 0.6, -0.01), 0.1, 0.085)
        return blend(0.05, blend(0.06, belly, chest), neck)

    part = Part()
    weigh = on("Chest")
    points, faces = sculpt(shape, (-0.2, 0.06, -0.16), (0.2, 0.72, 0.16), 0.014, 500)
    normals = get_normals(shape, points)
    part.add(points, normals, FUR, weigh(points), faces)
    # The drawing's body is stretched down, so that it reaches nearly to the ground.
    d = Drawing(359, 0, 0.00134)
    patch = [(359, 0), (313, 4), (300, 60), (294, 115), (300, 142), (359, 155)]
    whole = d.whole(patch)
    whole = affinity.scale(whole, 1.0, 1.55, origin=(0, EYE_HEIGHT))
    whole = affinity.translate(whole, 0, 0.475 - EYE_HEIGHT)
    base = (points, faces, normals)
    stick(part, base, whole.buffer(0.006), BLACK, 1, weigh)
    stick(part, base, whole, FACE, 2, weigh)
    crease = LineString([(-0.045, 0.255), (0, 0.262), (0.045, 0.255)]).buffer(0.0018)
    stick(part, base, crease, BLACK, 3, weigh)
    return part


def build_arms(is_brute):
    thick = 1.14 if is_brute else 1.0

    def shape(p):
        upper = rod(p, SHOULDER, ELBOW, 0.066 * thick, 0.066 * thick)
        end = WRIST - ARM_WAY * 0.03
        lower = rod(p, ELBOW, end, 0.066 * thick, 0.054 * thick)
        muscle = egg(p, ELBOW + ARM_WAY * 0.16, (0.077 * thick, 0.15, 0.077 * thick))
        return blend(0.04, upper, lower, muscle)

    part = Part()
    points, faces = sculpt(shape, (0.05, -0.45, -0.11), (0.44, 0.6, 0.11), 0.014, 420)
    normals = get_normals(shape, points)
    base = (points, faces, normals)
    for side in ("Left", "Right"):
        flip = np.ones(3) if side == "Left" else FLIP
        turned = faces if side == "Left" else faces[:, ::-1]
        weigh = on_arm(side)
        part.add(points * flip, normals * flip, FUR, weigh(points * flip), turned)
        if not is_brute:
            continue
        mirrored = (points * flip, turned, normals * flip)
        for i, scar in enumerate(get_arm_scars(side)):
            layer = 1 + 0.6 * (i % 3)
            stick(part, mirrored, LineString(scar).buffer(0.0035), SCAR, layer, weigh)
    return part


def get_arm_scars(side):
    """Scratches, given as (distance along the arm, distance across it)."""
    scars = [
        [(0.1, -0.045), (0.2, 0.04)], [(0.1, 0.035), (0.19, -0.04)],
        [(0.5, -0.05), (0.6, -0.02), (0.72, 0.045)],
    ]
    if side == "Right":
        scars += [[(0.56, 0.02), (0.68, -0.01), (0.74, -0.04)]]
    else:
        scars += [[(0.6, 0.0), (0.72, 0.0)], [(0.66, -0.035), (0.66, 0.035)]]
    beside = np.array([-ARM_WAY[1], ARM_WAY[0], 0])
    flip = -1 if side == "Right" else 1
    return [
        [tuple((SHOULDER + ARM_WAY * a + beside * b)[:2] * (flip, 1)) for a, b in scar]
        for scar in scars
    ]


def build_hand(side, is_brute):
    """Fingers point down and the palm faces +Z. The thumb is on the outside, which is the
    inside once the hand is turned over onto the ground."""
    wide = 1.1 if is_brute else 1.0

    def shape(p):
        q = (p - WRIST)
        palm = egg(q, (0, -0.045, 0), (0.07 * wide, 0.075, 0.05))
        cuff = rod(q, (0, 0.04, 0), (0, -0.02, 0), 0.05 * wide, 0.05 * wide)
        thumb = rod(q, (0.03, -0.045, 0.01), (0.1 * wide, -0.085, 0.015), 0.036, 0.027)
        first = rod(q, (0.0, -0.08, 0.008), (0.018, -0.15, 0.014), 0.04, 0.032)
        second = rod(q, (-0.03, -0.07, 0.008), (-0.07 * wide, -0.13, 0.014), 0.038, 0.029)
        return blend(0.014, blend(0.03, palm, cuff), thumb, first, second)

    low, high = WRIST + (-0.14, -0.21, -0.08), WRIST + (0.17, 0.11, 0.08)
    points, faces = sculpt(shape, low, high, 0.01, 340)
    normals = get_normals(shape, points)
    if side == "Right":
        points, normals, faces = points * FLIP, normals * FLIP, faces[:, ::-1]
    part = Part()
    part.add(points, normals, FUR, on_hand(side)(points), faces)
    return part


# --- wounds -----------------------------------------------------------------------------
def make_gash(random, middle, size, tilt):
    """A torn patch of blood that has run down a little, and the open flesh inside it."""
    x, y = middle
    angles = np.linspace(0, 2 * np.pi, 22, endpoint=False)
    ragged = 1 + random.uniform(-0.28, 0.3, len(angles))
    edge = np.stack([np.cos(angles) * ragged, np.sin(angles) * ragged * 0.55], 1) * size
    blood = affinity.rotate(Polygon(edge).buffer(0), tilt, origin=(0, 0))
    for _ in range(3):
        start = random.uniform(-0.6, 0.6) * size
        drip = LineString([(start, 0), (start, -size * random.uniform(0.9, 2.0))])
        blood = blood.union(drip.buffer(size * random.uniform(0.09, 0.15)))
    inside = np.stack([np.cos(angles), np.sin(angles) * 0.3], 1) * size * 0.68
    inside *= 1 + random.uniform(-0.16, 0.16, (len(angles), 1))
    flesh = affinity.rotate(Polygon(inside).buffer(0), tilt, origin=(0, 0))
    return affinity.translate(blood, x, y), affinity.translate(flesh, x, y)


def build_wounds(bases):
    """Extra pieces that lie on top of the player, and don't change the model itself. The
    first set shows after one hit, and both after two."""
    random = np.random.default_rng(5)
    body = [
        # part, middle, size, tilt, whether it is on the back
        [("Head", (0.1, 0.9), 0.04, -30, False), ("Body", (-0.05, 0.42), 0.05, 35, False),
         ("Body", (0.03, 0.4), 0.055, -25, True)],
        [("Head", (-0.12, 0.62), 0.036, 60, False), ("Head", (0.04, 0.84), 0.06, 15, True),
         ("Body", (0.045, 0.27), 0.062, -20, False), ("Body", (-0.04, 0.25), 0.06, 30, True)],
    ]
    # Distance along the arm and across it, size and tilt.
    arms = [
        [("Left", 0.2, 0.0, 0.042, 70, False), ("Right", 0.58, 0.01, 0.045, -60, False),
         ("Left", 0.6, 0.0, 0.04, 80, True)],
        [("Right", 0.2, 0.0, 0.045, 50, False), ("Left", 0.55, 0.01, 0.05, -70, False),
         ("Right", 0.62, 0.0, 0.045, 60, True), ("Right", 0.22, 0.0, 0.045, -50, True)],
    ]
    beside = np.array([-ARM_WAY[1], ARM_WAY[0], 0])
    parts = {}

    def cut(part, base, weigh, middle, size, tilt, is_behind):
        blood, flesh = make_gash(random, middle, size, tilt)
        # High enough to lie on top of the face and the belly.
        stick(part, base, blood, BLOOD, 3, weigh, 0.014, is_behind)
        stick(part, base, flesh, FLESH, 4, weigh, 0.014, is_behind)

    for stage in range(2):
        part = Part()
        for name, middle, size, tilt, is_behind in body[stage]:
            weigh = on("Head" if name == "Head" else "Chest")
            cut(part, bases[name], weigh, middle, size, tilt, is_behind)
        parts[f"BodyWounds{stage + 1}"] = part
        part = Part()
        for side, along, across, size, tilt, is_behind in arms[stage]:
            flip = 1 if side == "Left" else -1
            middle = (SHOULDER + ARM_WAY * along + beside * across)[:2] * (flip, 1)
            if is_behind:
                middle = middle * (-1, 1)
            cut(part, bases[side], on_arm(side), middle, size, tilt, is_behind)
        parts[f"ArmWounds{stage + 1}"] = part
    return parts


# --- writing the file -------------------------------------------------------------------
def to_frame(way):
    """A rotation whose Y axis points along `way`."""
    if way is None:
        return np.eye(3)
    y = np.array(way, float) / np.linalg.norm(way)
    z = np.array([0.0, 0.0, 1.0])
    return np.stack([np.cross(y, z), y, z], 1)


def to_quaternion(m):
    w = np.sqrt(max(0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    x = np.copysign(np.sqrt(max(0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2, m[2, 1] - m[1, 2])
    y = np.copysign(np.sqrt(max(0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2, m[0, 2] - m[2, 0])
    z = np.copysign(np.sqrt(max(0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2, m[1, 0] - m[0, 1])
    result = np.array([x, y, z, w])
    return (result / np.linalg.norm(result)).tolist()


def write(name, parts):
    out = {
        "asset": {"version": "2.0", "generator": "Bloxro art/apes/build.py"}, "scene": 0,
        "scenes": [{"nodes": [0]}], "nodes": [{"name": "Rig", "children": []}],
        "meshes": [], "skins": [], "accessors": [], "bufferViews": [], "buffers": [],
    }
    data = bytearray()

    def pack(values, kind, component, dtype, target=None, limits=False):
        data.extend(b"\0" * (-len(data) % 4))
        values = np.ascontiguousarray(values, dtype)
        view = {"buffer": 0, "byteOffset": len(data), "byteLength": values.nbytes}
        if target:
            view["target"] = target
        data.extend(values.tobytes())
        out["bufferViews"].append(view)
        accessor = {"bufferView": len(out["bufferViews"]) - 1, "componentType": component,
                    "count": len(values), "type": kind}
        if limits:
            accessor["min"] = values.min(0).tolist()
            accessor["max"] = values.max(0).tolist()
        out["accessors"].append(accessor)
        return len(out["accessors"]) - 1

    frames = {}
    for bone, parent, place, way in BONES:
        frame = np.eye(4)
        frame[:3, :3], frame[:3, 3] = to_frame(way), place
        frames[bone] = frame
        local = np.linalg.inv(frames[parent]) @ frame if parent else frame
        out["nodes"].append({"name": bone, "translation": local[:3, 3].tolist(),
                             "rotation": to_quaternion(local[:3, :3])})
        above = NAMES.index(parent) + 1 if parent else 0
        out["nodes"][above].setdefault("children", []).append(len(out["nodes"]) - 1)
    inverse = np.array([np.linalg.inv(frames[bone]).T.ravel() for bone in NAMES])
    out["skins"].append({
        "name": "Rig", "joints": list(range(1, len(NAMES) + 1)),
        "inverseBindMatrices": pack(inverse, "MAT4", 5126, np.float32)
    })
    total = 0
    for part_name, part in parts.items():
        weights = np.concatenate(part.weights)
        joints = np.argsort(-weights, 1)[:, :4]
        strongest = np.take_along_axis(weights, joints, 1)
        strongest /= strongest.sum(1, keepdims=True)
        slots = np.concatenate(part.slots)
        uv = np.stack([(slots + 0.5) / SLOTS, np.full(len(slots), 0.5)], 1)
        faces = np.concatenate(part.faces)
        total += len(faces)
        attributes = {
            "POSITION": pack(np.concatenate(part.points), "VEC3", 5126, np.float32, 34962, True),
            "NORMAL": pack(np.concatenate(part.normals), "VEC3", 5126, np.float32, 34962),
            "TEXCOORD_0": pack(uv, "VEC2", 5126, np.float32, 34962),
            "JOINTS_0": pack(joints, "VEC4", 5121, np.uint8, 34962),
            "WEIGHTS_0": pack(strongest, "VEC4", 5126, np.float32, 34962),
        }
        indices = pack(faces.reshape(-1, 1), "SCALAR", 5123, np.uint16, 34963)
        out["meshes"].append(
            {"name": part_name, "primitives": [{"attributes": attributes, "indices": indices}]}
        )
        out["nodes"].append(
            {"name": part_name + "Mesh", "mesh": len(out["meshes"]) - 1, "skin": 0}
        )
        out["nodes"][0]["children"].append(len(out["nodes"]) - 1)
    data.extend(b"\0" * (-len(data) % 4))
    out["buffers"].append({"byteLength": len(data)})
    text = json.dumps(out, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with (SCENES / name).open("wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)))
        file.write(struct.pack("<I4s", len(text), b"JSON") + text)
        file.write(struct.pack("<I4s", len(data), b"BIN\0") + data)
    print(f"{name}: {total} triangles, {(SCENES / name).stat().st_size} bytes")


def main():
    for name, is_brute in (("ape.glb", False), ("brute.glb", True)):
        parts = {
            "Body": build_body(is_brute), "Head": build_head(is_brute),
            "Arms": build_arms(is_brute), "LeftHand": build_hand("Left", is_brute),
            "RightHand": build_hand("Right", is_brute),
        }
        if not is_brute:
            # Each part's first piece is its fur, which the wounds are pressed onto.
            bases = {
                name: (part.points[0], part.faces[0], part.normals[0])
                for name, part in parts.items()
            }
            arms = parts["Arms"]
            for i, side in enumerate(("Left", "Right")):
                bases[side] = (
                    arms.points[i], arms.faces[i] - i * len(arms.points[0]), arms.normals[i]
                )
            parts |= build_wounds(bases)
        write(name, parts)


if __name__ == "__main__":
    main()
