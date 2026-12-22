import sys
import os
from PIL import Image, ImageDraw, ImageOps
import numpy as np

MAP_SIZE = (1920, 1080)
CELL_SIZE = 256
FRAMES = 4


def process_map(input_path: str, output_path: str) -> None:
    im = Image.open(input_path).convert("RGB").resize(MAP_SIZE, Image.Resampling.LANCZOS)
    os.makedirs(os.path.dirname(output_path) or ".", exist_ok=True)
    im.save(output_path, optimize=True)
    print(f"[MAP OK] {output_path} ({im.size[0]}x{im.size[1]})")


def trim_and_place_bottom_center(rgba: Image.Image, cell: int, dx: int = 0, dy: int = 0, scale_y: float = 1.0) -> Image.Image:
    bbox = rgba.getbbox()
    if bbox:
        rgba = rgba.crop(bbox)
    max_w = int(cell * 0.86)
    max_h = int(cell * 0.86)
    ratio = min(max_w / max(1, rgba.width), max_h / max(1, rgba.height))
    nw = max(1, int(rgba.width * ratio))
    nh = max(1, int(rgba.height * ratio * scale_y))
    resized = rgba.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
    sd = ImageDraw.Draw(canvas)
    foot_y = int(cell * 0.92)
    sd.ellipse([cell // 2 - 54, foot_y - 11, cell // 2 + 54, foot_y + 9], fill=(10, 14, 20, 110))
    canvas.alpha_composite(resized, ((cell - nw) // 2 + dx, foot_y - nh + dy))
    return canvas


def chroma_key_rgba(bgr_frame: np.ndarray) -> Image.Image:
    import cv2
    hsv = cv2.cvtColor(bgr_frame, cv2.COLOR_BGR2HSV)
    mask = cv2.inRange(hsv, np.array([38, 65, 55]), np.array([85, 255, 255]))
    alpha = cv2.bitwise_not(mask)
    rgba = cv2.cvtColor(bgr_frame, cv2.COLOR_BGR2RGBA)
    rgba[:, :, 3] = alpha
    return Image.fromarray(rgba)


def flow_mp4_to_4frame_strip(mp4_path: str, output_png: str) -> None:
    import cv2
    cap = cv2.VideoCapture(mp4_path)
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    assert total >= FRAMES, f"Video too short: {total} frames"
    sample_indices = [int(total * (i + 0.5) / FRAMES) for i in range(FRAMES)]
    strip = Image.new("RGBA", (CELL_SIZE * FRAMES, CELL_SIZE), (0, 0, 0, 0))
    for i, fidx in enumerate(sample_indices):
        cap.set(cv2.CAP_PROP_POS_FRAMES, fidx)
        ok, bgr = cap.read()
        if not ok:
            continue
        cell = trim_and_place_bottom_center(chroma_key_rgba(bgr), CELL_SIZE)
        strip.alpha_composite(cell, (i * CELL_SIZE, 0))
    cap.release()
    os.makedirs(os.path.dirname(output_png) or ".", exist_ok=True)
    strip.save(output_png, optimize=True)
    print(f"[FLOW STRIP OK] {output_png} ({strip.size[0]}x{strip.size[1]})")


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "map":
        process_map(sys.argv[2], sys.argv[3])
    elif cmd == "flow2strip":
        flow_mp4_to_4frame_strip(sys.argv[2], sys.argv[3])
