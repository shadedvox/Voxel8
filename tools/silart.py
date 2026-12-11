import argparse
import os
import sys

import gdstk
from PIL import Image


def find_runs(row, black):
    runs = []
    start = None
    for x, v in enumerate(row):
        if v == black and start is None:
            start = x
        elif v != black and start is not None:
            runs.append((start, x))
            start = None
    if start is not None:
        runs.append((start, len(row)))
    return runs


def build_rects(pixels, width, height, black):
    rects = []
    open_spans = {}
    for r in range(height + 1):
        current = set(find_runs(pixels[r], black)) if r < height else set()
        for span in list(open_spans):
            if span not in current:
                rects.append((span[0], span[1], open_spans.pop(span), r))
        for span in current:
            if span not in open_spans:
                open_spans[span] = r
    return rects


def write_lef(path, name, width, height, obs_layers):
    with open(path, "w") as f:
        f.write("VERSION 5.8 ;\n")
        f.write("NAMESCASESENSITIVE ON ;\n")
        f.write('DIVIDERCHAR "/" ;\n')
        f.write('BUSBITCHARS "[]" ;\n')
        f.write("UNITS\n   DATABASE MICRONS 1000 ;\nEND UNITS\n\n")
        f.write(f"MACRO {name}\n")
        f.write("   CLASS BLOCK ;\n")
        f.write(f"   FOREIGN {name} 0 0 ;\n")
        f.write("   ORIGIN 0 0 ;\n")
        f.write(f"   SIZE {width:.3f} BY {height:.3f} ;\n")
        f.write("   SYMMETRY X Y ;\n")
        f.write("   OBS\n")
        for layer in obs_layers:
            f.write(f"      LAYER {layer} ;\n")
            f.write(f"         RECT 0.000 0.000 {width:.3f} {height:.3f} ;\n")
        f.write("   END\n")
        f.write(f"END {name}\n\nEND LIBRARY\n")


def main():
    p = argparse.ArgumentParser(description="Convert a 1-bit PNG into a metal-art GDS and LEF macro.")
    p.add_argument("png")
    p.add_argument("--name", required=True, help="cell and macro name")
    p.add_argument("--pixel", type=float, default=2.0, help="pixel size in um")
    p.add_argument("--layer", type=int, required=True, help="GDS layer of the art metal")
    p.add_argument("--datatype", type=int, default=0)
    p.add_argument("--pr-layer", type=int, required=True, help="GDS layer of prBoundary")
    p.add_argument("--pr-datatype", type=int, required=True)
    p.add_argument("--obs", nargs="+", default=["Metal1", "Metal2", "Metal3"], help="LEF layer names to block")
    p.add_argument("--invert", action="store_true", help="treat white pixels as metal")
    p.add_argument("--threshold", type=int, default=128)
    p.add_argument("--expect", type=int, nargs=2, metavar=("W", "H"), help="required image size in pixels")
    p.add_argument("--out", default=".", help="output folder")
    a = p.parse_args()

    img = Image.open(a.png).convert("L")
    w, h = img.size
    if a.expect and (w, h) != tuple(a.expect):
        sys.exit(f"image is {w}x{h}, expected {a.expect[0]}x{a.expect[1]}")

    raw = img.load()
    pixels = [[1 if raw[x, y] < a.threshold else 0 for x in range(w)] for y in range(h)]
    black = 0 if a.invert else 1

    rects = build_rects(pixels, w, h, black)
    if not rects:
        sys.exit("no metal pixels found, check --invert or --threshold")

    px = a.pixel
    box_w = round(w * px, 3)
    box_h = round(h * px, 3)

    polys = []
    for x0, x1, r0, r1 in rects:
        gx0 = round(x0 * px, 3)
        gx1 = round(x1 * px, 3)
        gy0 = round((h - r1) * px, 3)
        gy1 = round((h - r0) * px, 3)
        polys.append(gdstk.rectangle((gx0, gy0), (gx1, gy1)))

    merged = gdstk.boolean(polys, [], "or", layer=a.layer, datatype=a.datatype)

    lib = gdstk.Library(name=a.name)
    cell = lib.new_cell(a.name)
    cell.add(*merged)
    cell.add(gdstk.rectangle((0, 0), (box_w, box_h), layer=a.pr_layer, datatype=a.pr_datatype))

    os.makedirs(a.out, exist_ok=True)
    gds_path = f"{a.out}/{a.name}.gds"
    lef_path = f"{a.out}/{a.name}.lef"
    svg_path = f"{a.out}/{a.name}.svg"
    lib.write_gds(gds_path)
    cell.write_svg(svg_path)
    write_lef(lef_path, a.name, box_w, box_h, a.obs)

    metal_area = sum(poly.area() for poly in merged)
    print(f"image      : {w}x{h} px at {px} um")
    print(f"macro size : {box_w} x {box_h} um")
    print(f"rectangles : {len(rects)} before merge, {len(merged)} polygons after")
    print(f"metal cover: {100 * metal_area / (box_w * box_h):.1f} percent of the box")
    print(f"wrote      : {gds_path}, {lef_path}, {svg_path}")


if __name__ == "__main__":
    main()