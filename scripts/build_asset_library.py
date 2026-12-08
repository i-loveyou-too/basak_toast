#!/usr/bin/env python3
"""Audit supplied files and bake selected GLB geometry for the client and Studio."""
import argparse
import base64
from collections import Counter
import hashlib
import json
from pathlib import Path
import struct

import numpy as np
import trimesh

from basak_asset_bindings import BINDINGS, HALVES

ROOT = Path(__file__).resolve().parents[1]
LIBRARY = ROOT / "assets/Library"
OUTPUT = ROOT / "src/shared/Visuals/AssetGeometry"
PLACEMENT = {
    "furniture": "shop_grid",
    "vehicle": "truck_shell",
    "building": "shop_shell",
    "kitchen": "kitchen_station",
    "ingredient": "item_or_counter_display",
    "tool": "counter_or_held",
    "theme": "shop_grid",
    "character": "staff_rig",
}
CATEGORIES = {
    "01_Furniture": "furniture", "02_Kitchen_and_Cafe": "kitchen",
    "03_Operations": "operations", "04_Guest_Support": "guest_support",
    "05_Cozy_Collections": "theme", "06_Character_V4": "character",
    "07_Archive_Early_Kitchen": "archive",
}


def glb_json(path):
    blob = path.read_bytes()
    magic, version, length, chunk, kind = struct.unpack_from("<5I", blob)
    if (magic, version, length, kind) != (0x46546C67, 2, len(blob), 0x4E4F534A):
        raise ValueError(f"Unsupported GLB file: {path}")
    return json.loads(blob[20:20 + chunk])


def write_json(path, content):
    path.write_text(json.dumps(content, ensure_ascii=False, indent=2) + "\n")


def audit():
    files = []
    for path in sorted(LIBRARY.rglob("*.glb")):
        rel = path.relative_to(LIBRARY)
        data = glb_json(path)
        nodes = [node["name"] for node in data["nodes"] if "mesh" in node]
        triangles = sum(
            data["accessors"][primitive.get("indices", primitive["attributes"]["POSITION"])]["count"] // 3
            for node in data["nodes"] if "mesh" in node
            for primitive in data["meshes"][node["mesh"]]["primitives"]
            if primitive.get("mode", 4) == 4
        )
        scene = trimesh.load_scene(path, process=False)
        bindings = [asset for asset, spec in BINDINGS.items() if spec[0] == rel.as_posix()]
        category = CATEGORIES[rel.parts[0]]
        if "Ingredients" in rel.parts:
            category = "ingredient"
        if bindings and category != "archive":
            categories = sorted({BINDINGS[asset][2] for asset in bindings})
        else:
            categories = [category]
        files.append({
            "id": "library/" + rel.with_suffix("").as_posix(),
            "source": rel.as_posix(),
            "categories": categories,
            "bounds": scene.bounds.round(5).tolist(),
            "triangles": triangles,
            "materials": len(data.get("materials", [])),
            "images": len(data.get("images", [])),
            "skins": len(data.get("skins", [])),
            "animations": len(data.get("animations", [])),
            "meshNodes": nodes,
            "preview": rel.with_suffix(".png").as_posix() if path.with_suffix(".png").exists() else None,
            "bindings": bindings,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        })
    previews = []
    for path in sorted(p for p in LIBRARY.rglob("*") if p.suffix in {".png", ".jpg"}):
        from PIL import Image
        with Image.open(path) as image:
            width, height = image.size
            image.verify()
        previews.append({"file": path.relative_to(LIBRARY).as_posix(), "size": [width, height]})
    scripts = [p.relative_to(LIBRARY).as_posix() for p in sorted(LIBRARY.rglob("*.py"))]
    write_json(ROOT / "assets/library-index.json", {"models": files, "previews": previews, "scripts": scripts})


def source_transform(path):
    if path.parts[0] in {"01_Furniture", "03_Operations", "04_Guest_Support"}:
        return np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1]])
    return np.eye(4)


def selection(scene, prefixes, axis_transform):
    pieces = []
    for node in sorted(scene.graph.nodes_geometry):
        if prefixes and not node.startswith(prefixes):
            continue
        transform, geometry = scene.graph[node]
        mesh = scene.geometry[geometry].copy()
        color = tuple(int(component) for component in mesh.visual.material.main_color)
        mesh.apply_transform(axis_transform @ transform)
        mesh.merge_vertices(merge_tex=True, merge_norm=True)
        pieces.append((node, mesh, color))
    if not pieces:
        raise ValueError(f"No glTF nodes matched {prefixes}")
    return pieces


def simplify(mesh, target):
    if len(mesh.faces) <= target:
        return mesh
    return mesh.simplify_quadric_decimation(face_count=target)


def unit_meshes(pieces, lower, upper):
    center = (lower + upper) * 0.5
    center[1] = lower[1]
    size = np.maximum(upper - lower, 0.001)
    for _, mesh, color in pieces:
        mesh.vertices = (mesh.vertices - center) / size
        yield mesh, color


def encode(pieces, lower, upper, side, budget, studio_path):
    vertices, faces, normals, colors = [], [], [], []
    original_count = sum(len(mesh.faces) for _, mesh, _ in pieces)
    for mesh, color in unit_meshes(pieces, lower, upper):
        mesh = simplify(mesh, max(8, round(len(mesh.faces) / original_count * budget)))
        if side:
            mesh = mesh.slice_plane([0, 0.5, 0], [0, side, 0])
        if mesh is None or not len(mesh.faces):
            continue
        mesh.remove_unreferenced_vertices()
        color_index = colors.index(color) if color in colors else len(colors)
        if color_index == len(colors):
            colors.append(color)
        faces.extend((*map(int, face + len(vertices)), color_index) for face in mesh.faces)
        vertices.extend(mesh.vertices)
        normals.extend(mesh.vertex_normals)
    if not faces or len(faces) > 10000 or len(vertices) > 60000 or len(colors) > 255:
        raise ValueError(f"Unexpected geometry size: {len(vertices)} vertices, {len(faces)} faces")
    result = bytearray(struct.pack("<HHB", len(vertices), len(faces), len(colors)))
    result.extend(bytes(value for color in colors for value in color))
    for vertex, normal in zip(vertices, normals):
        result.extend(struct.pack("<hhhbbb", *np.rint(np.clip(vertex, -1, 1) * 32760).astype(int),
                                  *np.rint(np.clip(normal, -1, 1) * 127).astype(int)))
    for a, b, c, material in faces:
        result.extend(struct.pack("<HHHB", a, b, c, material))
    if studio_path:
        groups = {}
        for a, b, c, material in faces:
            groups.setdefault(material, []).append([a, b, c])
        scene = trimesh.Scene()
        for material, indices in groups.items():
            mesh = trimesh.Trimesh(vertices=vertices, faces=indices, process=False)
            mesh.remove_unreferenced_vertices()
            mesh.visual = trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(
                name=f"Material_{material + 1}", baseColorFactor=colors[material],
                metallicFactor=0, roughnessFactor=0.8))
            scene.add_geometry(mesh, geom_name=f"Material_{material + 1}")
        scene.export(studio_path)
    return base64.b64encode(result).decode(), len(faces), len(vertices)


def bake(studio_dir):
    OUTPUT.mkdir(parents=True, exist_ok=True)
    scenes, registry = {}, {}
    for asset, (source, prefixes, category) in BINDINGS.items():
        if source not in scenes:
            scenes[source] = trimesh.load_scene(LIBRARY / source, process=False)
        pieces = selection(scenes[source], prefixes, source_transform(Path(source)))
        lower = np.min([mesh.bounds[0] for _, mesh, _ in pieces], axis=0)
        upper = np.max([mesh.bounds[1] for _, mesh, _ in pieces], axis=0)
        variants = [(asset, None)] if asset not in HALVES else [(asset + "_down", -1), (asset + "_up", 1)]
        for name, side in variants:
            budget = 2600 if category in {"vehicle", "building", "furniture"} else 1450
            payload, faces, vertices = encode([(n, m.copy(), c) for n, m, c in pieces], lower, upper, side, budget,
                studio_dir / f"{name}.glb" if studio_dir else None)
            chunks = "\n".join(payload[i:i + 112] for i in range(0, len(payload), 112))
            (OUTPUT / f"{name}.luau").write_text("-- Generated by scripts/build_asset_library.py\nreturn [=[\n" + chunks + "\n]=]\n")
            registry[name] = {
                "category": category, "source": source, "nodes": list(prefixes),
                "nativeSize": (upper - lower).round(5).tolist(), "triangles": faces, "vertices": vertices,
            }
    write_json(ROOT / "assets/runtime-geometry.json", registry)
    lua = ["--!nonstrict", "-- Generated by scripts/build_asset_library.py", "return {"]
    for name, entry in registry.items():
        category = entry["category"]
        size = ", ".join(map(str, entry["nativeSize"]))
        source = json.dumps(entry["source"])
        unlock = 1 if category in {"building", "furniture", "theme"} else 0
        lua.append(f'\t{name} = {{ category = "{category}", source = {source}, nativeSize = Vector3.new({size}),'
                   f' placement = "{PLACEMENT[category]}", minShopLevel = {unlock}, pivot = "bottom_center",'
                   f' interaction = "existing_proxy", triangles = {entry["triangles"]} }},')
    (OUTPUT.parent / "AssetRegistry.luau").write_text("\n".join(lua + ["}", ""]))
    for path in OUTPUT.glob("*.luau"):
        if path.stem not in registry:
            path.unlink()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--studio-dir", type=Path, help="Also export normalized, simplified GLBs for the Studio importer")
    args = parser.parse_args()
    if args.studio_dir:
        args.studio_dir.mkdir(parents=True, exist_ok=True)
    audit()
    bake(args.studio_dir)
