"""Makes scenes/monkey.glb from Monkey_4k.glb, for the game to pose in code.

- The head, arms and hands no longer hang from their parent bones, so an arm can be
  stretched without stretching or slanting what is attached to it.
- The mesh is split into Body, Head, Arms, LeftHand and RightHand. Players only see their
  own arms and hands, and those hands glow.
- The colours and the idle animation are left out, as the game makes its own.

Usage: python3 prepare.py   (needs numpy)
"""

import json
import struct
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent
SOURCE = HERE / "Monkey_4k.glb"
TARGET = HERE.parent.parent / "scenes" / "monkey.glb"
FREE_BONES = ["Head"] + [
    side + part for side in ("Left", "Right") for part in ("UpperArm", "LowerArm", "Hand")
]
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def to_matrix(node):
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    turn = np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])
    matrix = np.eye(4)
    matrix[:3, :3] = turn * np.array(node.get("scale", [1, 1, 1]))
    matrix[:3, 3] = node.get("translation", [0, 0, 0])
    return matrix


def to_quaternion(turn):
    w = np.sqrt(max(0.0, 1 + turn[0, 0] + turn[1, 1] + turn[2, 2])) / 2
    x = np.sqrt(max(0.0, 1 + turn[0, 0] - turn[1, 1] - turn[2, 2])) / 2
    y = np.sqrt(max(0.0, 1 - turn[0, 0] + turn[1, 1] - turn[2, 2])) / 2
    z = np.sqrt(max(0.0, 1 - turn[0, 0] - turn[1, 1] + turn[2, 2])) / 2
    x = np.copysign(x, turn[2, 1] - turn[1, 2])
    y = np.copysign(y, turn[0, 2] - turn[2, 0])
    z = np.copysign(z, turn[1, 0] - turn[0, 1])
    result = np.array([x, y, z, w])
    return (result / np.linalg.norm(result)).tolist()


def main():
    data = SOURCE.read_bytes()
    length = struct.unpack("<I", data[12:16])[0]
    source = json.loads(data[20:20 + length])
    binary = data[20 + length + 8:]

    def read(index):
        accessor = source["accessors"][index]
        view = source["bufferViews"][accessor["bufferView"]]
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        width = SIZES[accessor["type"]]
        values = np.frombuffer(
            binary, TYPES[accessor["componentType"]], accessor["count"] * width, start
        )
        return values.reshape(-1, width)

    nodes = source["nodes"]
    places = {}

    def place(index, parent):
        places[index] = parent @ to_matrix(nodes[index])
        for child in nodes[index].get("children", []):
            place(child, places[index])

    rig = next(i for i, node in enumerate(nodes) if node["name"] == "MonkeyRig")
    place(rig, np.eye(4))

    output = {
        "asset": {"version": "2.0", "generator": "Bloxro art/monkey/prepare.py"},
        "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [], "meshes": [], "skins": [],
        "accessors": [], "bufferViews": [], "buffers": [],
    }
    chunks = bytearray()

    def write(values, kind, component, target=None, limits=False):
        while len(chunks) % 4:
            chunks.append(0)
        raw = np.ascontiguousarray(values, TYPES[component]).tobytes()
        view = {"buffer": 0, "byteOffset": len(chunks), "byteLength": len(raw)}
        if target:
            view["target"] = target
        chunks.extend(raw)
        output["bufferViews"].append(view)
        accessor = {
            "bufferView": len(output["bufferViews"]) - 1, "componentType": component,
            "count": len(values), "type": kind,
        }
        if limits:
            accessor["min"] = values.min(0).tolist()
            accessor["max"] = values.max(0).tolist()
        output["accessors"].append(accessor)
        return len(output["accessors"]) - 1

    # Bones, with the free ones moved up to the rig.
    joints = source["skins"][0]["joints"]
    renamed = {rig: 0}
    output["nodes"].append({"name": "MonkeyRig", "children": []})
    for index in joints:
        renamed[index] = len(output["nodes"])
        output["nodes"].append({"name": nodes[index]["name"]})
    parents = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}
    for index in joints:
        node = output["nodes"][renamed[index]]
        parent = parents[index]
        if nodes[index]["name"] in FREE_BONES:
            parent = rig
            node["translation"] = places[index][:3, 3].tolist()
            turn = places[index][:3, :3]
            node["rotation"] = to_quaternion(turn / np.linalg.norm(turn, axis=0))
        else:
            for key in ("translation", "rotation"):
                if key in nodes[index]:
                    node[key] = nodes[index][key]
        output["nodes"][renamed[parent]].setdefault("children", []).append(renamed[index])

    primitive = source["meshes"][0]["primitives"][0]
    attributes = {name: read(index) for name, index in primitive["attributes"].items()}
    triangles = read(primitive["indices"]).reshape(-1, 3)
    names = [nodes[index]["name"] for index in joints]
    strongest = attributes["WEIGHTS_0"].argmax(1)
    owner = np.array([
        names[attributes["JOINTS_0"][i, strongest[i]]] for i in range(len(strongest))
    ])

    def get_part(name):
        for side in ("Left", "Right"):
            if name.startswith(side) and any(
                word in name for word in ("Hand", "Index", "Middle", "Little")
            ):
                return side + "Hand"
        if name.endswith(("UpperArm", "LowerArm")):
            return "Arms"
        is_head = name in ("Head", "Tongue") or name.endswith(("Ear", "Eye"))
        return "Head" if is_head else "Body"

    parts = np.array([get_part(name) for name in owner])
    # A triangle on a border goes with the body, unless most of it is elsewhere.
    triangle_parts = []
    for corners in triangles:
        values, counts = np.unique(parts[corners], return_counts=True)
        triangle_parts.append(values[counts.argmax()] if counts.max() > 1 else "Body")
    triangle_parts = np.array(triangle_parts)

    binds = write(read(source["skins"][0]["inverseBindMatrices"]), "MAT4", 5126)
    output["skins"].append({
        "name": "MonkeyRig", "inverseBindMatrices": binds,
        "joints": [renamed[index] for index in joints],
    })
    kinds = {
        "POSITION": ("VEC3", 5126), "NORMAL": ("VEC3", 5126), "TEXCOORD_0": ("VEC2", 5126),
        "JOINTS_0": ("VEC4", 5121), "WEIGHTS_0": ("VEC4", 5126),
    }
    for part in ("Body", "Head", "Arms", "LeftHand", "RightHand"):
        used, corners = np.unique(triangles[triangle_parts == part], return_inverse=True)
        written = {
            name: write(attributes[name][used], *kind, 34962, name == "POSITION")
            for name, kind in kinds.items()
        }
        indices = write(corners.reshape(-1, 1), "SCALAR", 5123, 34963)
        output["meshes"].append(
            {"name": part, "primitives": [{"attributes": written, "indices": indices}]}
        )
        output["nodes"].append(
            {"name": part + "Mesh", "mesh": len(output["meshes"]) - 1, "skin": 0}
        )
        output["nodes"][0]["children"].append(len(output["nodes"]) - 1)
        print(f"{part}: {len(used)} points, {len(corners.ravel()) // 3} triangles")

    while len(chunks) % 4:
        chunks.append(0)
    output["buffers"].append({"byteLength": len(chunks)})
    text = json.dumps(output, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with TARGET.open("wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(chunks)))
        file.write(struct.pack("<I4s", len(text), b"JSON") + text)
        file.write(struct.pack("<I4s", len(chunks), b"BIN\0") + chunks)
    print(f"{TARGET.name}: {TARGET.stat().st_size} bytes")


if __name__ == "__main__":
    main()
