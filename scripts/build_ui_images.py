"""Convert selected PNGs from the Basak Toast UI asset pack into Luau modules.

Usage: python3 scripts/build_ui_images.py <unzipped asset pack folder>

Each image is resized with macOS `sips` to the size it is shown at, decoded to RGBA and
written as base64 to src/shared/Visuals/UIImages/<key>.luau. The client turns these into
EditableImages (src/client/UI/UIImage.luau), so no Roblox asset upload is needed for
Studio tests. No third-party packages are required.
"""
import base64
import pathlib
import struct
import subprocess
import sys
import tempfile
import zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "src/shared/Visuals/UIImages"

# key: (file in pack, max width, max height)
ICON = 64
SELECTION = {
    # 공통 입체 아이콘 (오른쪽 아이콘 메뉴, 상단 바, 주문 카드)
    **{f"icon_{name}": (f"icons_glossy/{name}.png", ICON, ICON) for name in (
        "coin", "star", "help", "settings", "shop", "orders", "camera", "upgrade", "dine_in", "bag",
        "delivery", "timer", "check", "trash", "storage_rack", "board", "grill", "left", "right", "up", "down", "spatula",
    )},
    **{f"btn_{name}": (f"buttons_glossy/{name}.png", 160, 44) for name in (
        "cancel", "help", "recipe", "storage",
    )},
    **{f"icon_{name}": (f"icons/{name}.png", 32, 32) for name in ("close", "flip", "bank")},
    "ing_bread_raw": ("ingredients/bread_raw.png", 44, 44),
    # 재료 (펼친 주문 카드의 쌓는 순서)
    **{f"ing_{name}": (f"ingredients/{name}.png", 44, 44) for name in (
        "bread_toasted", "egg_patty", "ham", "bacon", "cheese", "butter", "sauce_red",
    )},
    "ing_sauce_red_zigzag": ("ingredients/sauce_red_zigzag.png", 96, 28),
    # 재료 이름 레터링 (펼친 주문 카드 쌓는 순서 줄)
    **{f"ingl_{name}": (f"ingredient_labels/{name}.png", 120, 30) for name in (
        "bread_raw", "bread_toasted", "cheese", "egg_patty", "ham", "sauce_red",
    )},
    # 완성 음식 3종 (주문 카드, 손님 말풍선) + 정확한 층 분해도
    **{f"food_{name}": (f"food/{name}.png", 112, 112) for name in ("egg", "ham_egg", "ham_cheese")},
    **{f"food_exploded_{name}": (f"food/exploded_{name}.png", 120, 210) for name in ("egg", "ham_egg", "ham_cheese")},
    "panel_speech_bubble": ("panels/speech_bubble.png", 120, 72),
    # 주문 종류 (포장·매장 식사·배달) 와 주문 상태
    **{f"type_{name}": (f"order_types/{name}.png", 52, 60) for name in ("takeout", "dine_in", "delivery")},
    **{f"status_{name}": (f"status/{name}.png", 96, 34) for name in ("order", "cooking", "done")},
    # 한글 레터링 (튜토리얼 안내바·환영·축하)
    **{f"tut_{name}": (f"tutorial/{name}.png", 640, 52) for name in (
        "welcome", "start_truck", "startup_loan", "startup_success", "kitchen_tour", "practice", "grill",
        "hold_cooked", "stack", "bread_on_board", "wrap", "first_customer", "expand_recipe", "free_play",
    )},
    # 효과 레터링 (축하 팝업, 정산, 보유금)
    **{f"fx_{name}": (f"effects/{name}.png", 520, 64) for name in (
        "first_sale", "level_up", "loan_paid", "menu_unlock", "burned", "golden", "perfect",
        "shift_summary", "next_goal", "sales", "profit", "cash", "xp", "rating",
    )},
    # 고정 한글 버튼·제목 레터링
    **{f"lbl_{name}": (f"labels/{name}.png", 360, 44) for name in (
        "apply", "back", "basak_egg", "basak_ham_cheese", "basak_ham_egg", "buy", "close_shop",
        "cosmetics_shop", "decorate", "delivery", "dine_in", "enter_kitchen", "equipment_shop", "help",
        "open_shop", "open_status", "open_window", "orders", "ready_status", "recipe", "save", "settings",
        "staff", "takeout", "venue",
    )},
    "lbl_brand": ("labels/brand.png", 160, 120),
    # 관리 화면 레터링
    **{f"mg_{name}": (f"management/{name}.png", 420, 44) for name in (
        "assembly_order", "assign", "bank", "buy_store", "delivery_order", "expand_store", "first_order",
        "hire", "repay", "skill", "stack_order", "toast_dash", "visit_friend", "waiting",
    )},
}


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def decode_png(path):
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", path
    pos, idat, palette, trns = 8, b"", None, None
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, depth, color, _, _, interlace = struct.unpack(">IIBBBBB", body)
        elif kind == b"PLTE":
            palette = body
        elif kind == b"tRNS":
            trns = body
        elif kind == b"IDAT":
            idat += body
    assert depth == 8 and interlace == 0, (path, depth, interlace)
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    raw = zlib.decompress(idat)
    stride = width * channels
    rows, prev, i = [], bytearray(stride), 0
    for _ in range(height):
        f = raw[i]
        line = bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        for x in range(stride):
            a = line[x - channels] if x >= channels else 0
            b = prev[x]
            c = prev[x - channels] if x >= channels else 0
            if f == 1:
                line[x] = (line[x] + a) & 255
            elif f == 2:
                line[x] = (line[x] + b) & 255
            elif f == 3:
                line[x] = (line[x] + ((a + b) >> 1)) & 255
            elif f == 4:
                line[x] = (line[x] + paeth(a, b, c)) & 255
        rows.append(line)
        prev = line
    out = bytearray()
    for line in rows:
        for x in range(width):
            px = line[x * channels:(x + 1) * channels]
            if color == 6:
                out += px
            elif color == 2:
                out += px + b"\xff"
            elif color == 4:
                out += bytes((px[0], px[0], px[0], px[1]))
            elif color == 0:
                out += bytes((px[0], px[0], px[0], 255))
            else:
                index = px[0]
                alpha = trns[index] if trns and index < len(trns) else 255
                out += palette[index * 3:index * 3 + 3] + bytes((alpha,))
    return width, height, bytes(out)


def main():
    pack = pathlib.Path(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.luau"):
        old.unlink()
    total = 0
    with tempfile.TemporaryDirectory() as tmp:
        for key, (file, max_w, max_h) in sorted(SELECTION.items()):
            source = pack / file
            # 원본 비율 유지: 폭과 높이 제한 중 더 작게 줄어드는 쪽에 맞춘다
            info = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(source)],
                                  capture_output=True, text=True, check=True).stdout.split()
            w, h = int(info[info.index("pixelWidth:") + 1]), int(info[info.index("pixelHeight:") + 1])
            scale = min(1.0, max_w / w, max_h / h)
            target = pathlib.Path(tmp) / (key + ".png")
            tw, th = max(1, round(w * scale)), max(1, round(h * scale))
            subprocess.run(["sips", "-s", "format", "png", "-z", str(th), str(tw), str(source), "--out", str(target)],
                           capture_output=True, check=True)
            width, height, rgba = decode_png(target)
            encoded = base64.b64encode(rgba).decode()
            lines = "\n".join(encoded[i:i + 200] for i in range(0, len(encoded), 200))
            (OUT / f"{key}.luau").write_text(
                f"-- {file} ({width}x{height}) · scripts/build_ui_images.py 로 생성\n"
                f"return {{ width = {width}, height = {height}, data = [[\n{lines}\n]] }}\n", encoding="utf-8")
            total += len(rgba)
            print(f"{key:24} {width:4}x{height:<4} {file}")
    print(f"{len(SELECTION)} images, {total / 1024:.0f} KB RGBA")


if __name__ == "__main__":
    main()
