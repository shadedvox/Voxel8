import argparse
import os
import sys

import gdstk
from PIL import Image


def find_runs(row, black):
    """Return half-open runs of black pixels in one row."""
    runs = []
    start = None

    for x, value in enumerate(row):
        if value == black and start is None:
            start = x
        elif value != black and start is not None:
            runs.append((start, x))
            start = None

    if start is not None:
        runs.append((start, len(row)))

    return runs


def build_rects(pixels, width, height, black):
    """Merge vertically adjacent identical pixel runs into rectangles."""
    rects = []
    open_spans = {}

    for row_index in range(height + 1):
        current = (
            set(find_runs(pixels[row_index], black))
            if row_index < height
            else set()
        )

        for span in list(open_spans):
            if span not in current:
                rects.append(
                    (span[0], span[1], open_spans.pop(span), row_index)
                )

        for span in current:
            if span not in open_spans:
                open_spans[span] = row_index

    return rects


def find_diagonal_contacts(pixels, width, height, black):
    """
    Find 2x2 checkerboard patterns.

    In each pattern, two diagonally opposite metal pixels touch at only
    one corner. A small square is added at that shared corner so the
    connection has a finite width instead of a zero-width point contact.
    """
    contacts = []

    for y in range(height - 1):
        for x in range(width - 1):
            tl = pixels[y][x] == black
            tr = pixels[y][x + 1] == black
            bl = pixels[y + 1][x] == black
            br = pixels[y + 1][x + 1] == black

            if tl and br and not tr and not bl:
                contacts.append((x + 1, y + 1))
            elif tr and bl and not tl and not br:
                contacts.append((x + 1, y + 1))

    return contacts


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
    parser = argparse.ArgumentParser(
        description="Convert a 1-bit PNG into a metal-art GDS and LEF macro."
    )
    parser.add_argument("png")
    parser.add_argument("--name", required=True, help="cell and macro name")
    parser.add_argument(
        "--pixel", type=float, default=1.0, help="pixel size in um (1.0 um default; use a 260x164 PNG for a 260x164 um macro)"
    )
    parser.add_argument(
        "--layer", type=int, required=True, help="GDS layer of the art metal"
    )
    parser.add_argument("--datatype", type=int, default=0)
    parser.add_argument(
        "--pr-layer", type=int, required=True, help="GDS layer of prBoundary"
    )
    parser.add_argument("--pr-datatype", type=int, required=True)
    parser.add_argument(
        "--obs",
        nargs="+",
        default=["Metal1", "Metal2", "Metal3"],
        help="LEF layer names to block",
    )
    parser.add_argument(
        "--invert", action="store_true", help="treat white pixels as metal"
    )
    parser.add_argument("--threshold", type=int, default=128)
    parser.add_argument(
        "--expect",
        type=int,
        nargs=2,
        metavar=("W", "H"),
        help="required image size in pixels",
    )
    parser.add_argument(
        "--bridge-width",
        type=float,
        default=0.50,
        help="width in um of bridges added at diagonal-only pixel contacts (0.50 um default for diagonal DRC margin)",
    )
    parser.add_argument(
        "--no-diagonal-bridges",
        action="store_true",
        help="disable diagonal-contact bridging",
    )
    parser.add_argument("--out", default=".", help="output folder")
    args = parser.parse_args()

    if args.pixel <= 0:
        sys.exit("--pixel must be greater than zero")

    if not args.no_diagonal_bridges:
        if args.bridge_width < 0.45:
            sys.exit(
                "--bridge-width must be at least 0.45 um; narrower square "
                "bridges can still fail the diagonal Metal3 minimum-width check"
            )
        if args.bridge_width >= args.pixel:
            sys.exit(
                "--bridge-width must be smaller than --pixel so that "
                "the bridge remains a local corner connection"
            )

    image = Image.open(args.png).convert("L")
    width, height = image.size

    if args.expect and (width, height) != tuple(args.expect):
        sys.exit(
            f"image is {width}x{height}, expected "
            f"{args.expect[0]}x{args.expect[1]}"
        )

    raw = image.load()
    pixels = [
        [1 if raw[x, y] < args.threshold else 0 for x in range(width)]
        for y in range(height)
    ]
    black = 0 if args.invert else 1

    rects = build_rects(pixels, width, height, black)
    if not rects:
        sys.exit("no metal pixels found, check --invert or --threshold")

    pixel_size = args.pixel
    box_width = round(width * pixel_size, 3)
    box_height = round(height * pixel_size, 3)

    polygons = []

    for x0, x1, row0, row1 in rects:
        x_min = round(x0 * pixel_size, 3)
        x_max = round(x1 * pixel_size, 3)
        y_min = round((height - row1) * pixel_size, 3)
        y_max = round((height - row0) * pixel_size, 3)

        polygons.append(
            gdstk.rectangle(
                (x_min, y_min),
                (x_max, y_max),
                layer=args.layer,
                datatype=args.datatype,
            )
        )

    bridge_count = 0

    if not args.no_diagonal_bridges:
        contacts = find_diagonal_contacts(
            pixels, width, height, black
        )
        half_bridge = args.bridge_width / 2

        for pixel_x, pixel_y in contacts:
            # Convert the shared PNG pixel corner to GDS coordinates.
            center_x = pixel_x * pixel_size
            center_y = (height - pixel_y) * pixel_size

            polygons.append(
                gdstk.rectangle(
                    (center_x - half_bridge, center_y - half_bridge),
                    (center_x + half_bridge, center_y + half_bridge),
                    layer=args.layer,
                    datatype=args.datatype,
                )
            )

        bridge_count = len(contacts)

    merged = gdstk.boolean(
        polygons,
        [],
        "or",
        layer=args.layer,
        datatype=args.datatype,
    )

    if not merged:
        sys.exit("GDS polygon generation failed")

    library = gdstk.Library(name=args.name)
    cell = library.new_cell(args.name)
    cell.add(*merged)

    cell.add(
        gdstk.rectangle(
            (0, 0),
            (box_width, box_height),
            layer=args.pr_layer,
            datatype=args.pr_datatype,
        )
    )

    os.makedirs(args.out, exist_ok=True)

    gds_path = os.path.join(args.out, f"{args.name}.gds")
    lef_path = os.path.join(args.out, f"{args.name}.lef")
    svg_path = os.path.join(args.out, f"{args.name}.svg")

    library.write_gds(gds_path)
    cell.write_svg(svg_path)
    write_lef(
        lef_path,
        args.name,
        box_width,
        box_height,
        args.obs,
    )

    metal_area = sum(poly.area() for poly in merged)

    print(f"image          : {width}x{height} px at {pixel_size} um")
    print(f"macro size     : {box_width} x {box_height} um")
    print(
        f"rectangles     : {len(rects)} before merge, "
        f"{len(merged)} polygons after"
    )
    print(f"diagonal bridges: {bridge_count}")
    print(f"bridge width   : {args.bridge_width:.3f} um")
    print(
        f"metal cover    : "
        f"{100 * metal_area / (box_width * box_height):.1f} percent "
        "of the box"
    )
    print(f"wrote          : {gds_path}, {lef_path}, {svg_path}")


if __name__ == "__main__":
    main()
