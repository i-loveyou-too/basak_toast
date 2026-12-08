"""Check the geometry buffers that ship in the Rojo build."""
import base64
import hashlib
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]
VISUALS = ROOT / "src/shared/Visuals"


class AssetPayloads(unittest.TestCase):
    def test_source_files(self):
        audit = json.loads((ROOT / "assets/library-index.json").read_text())
        models = audit["models"]
        self.assertEqual(len(models), 125)
        self.assertEqual(len({model["id"] for model in models}), len(models))
        for item in models:
            with self.subTest(source=item["source"]):
                data = (ROOT / "assets/Library" / item["source"]).read_bytes()
                self.assertEqual(hashlib.sha256(data).hexdigest(), item["sha256"])

    def test_geometry_headers_and_indices(self):
        metadata = json.loads((ROOT / "assets/runtime-geometry.json").read_text())
        files = {path.stem: path for path in (VISUALS / "AssetGeometry").glob("*.luau")}
        self.assertEqual(set(metadata), set(files))
        registry = (VISUALS / "AssetRegistry.luau").read_text()
        for asset, path in files.items():
            with self.subTest(asset=asset):
                self.assertIn(f"\t{asset} = ", registry)
                encoded = path.read_text().split("[=[\n")[1].split("\n]=]")[0]
                data = base64.b64decode(encoded)
                vertices, triangles, colors = struct.unpack_from("<HHB", data)
                self.assertEqual(triangles, metadata[asset]["triangles"])
                self.assertEqual(vertices, metadata[asset]["vertices"])
                self.assertGreater(triangles, 0)
                self.assertLessEqual(triangles, 10000)
                start = 5 + 4 * colors
                end = start + 9 * vertices
                self.assertEqual(len(data), end + 7 * triangles)
                for a, b, c, color in struct.iter_unpack("<HHHB", data[end:]):
                    self.assertLess(max(a, b, c), vertices)
                    self.assertLess(color, colors)
                    self.assertEqual(len({a, b, c}), 3)
                if asset.endswith(("_down", "_up")):
                    ys = [vertex[1] for vertex in struct.iter_unpack("<hhhbbb", data[start:end])]
                    if asset.endswith("_down"):
                        self.assertEqual(max(ys), 16380)
                    else:
                        self.assertEqual(min(ys), 16380)


if __name__ == "__main__":
    unittest.main()
