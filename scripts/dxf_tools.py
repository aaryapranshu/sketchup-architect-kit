"""DXF helpers for the SketchUp Architect Kit.

Look at a drawing before Plomada infers it, and split sheets that hold several floors.
Runs on Plomada's own environment (ezdxf + PyMuPDF), through the `scripts/dxf` wrapper.

    info     units, extents, layers with entity counts, blocks, xrefs, texts, dimensions, warnings
    clusters the separate drawings on one sheet (floors, sections, details), with bbox and title
    render   a PNG of the drawing, or of a bbox / some layers of it, with its scale
    crop     one bbox of a sheet into its own DXF, optionally moved to the origin

All coordinates are in drawing units; `info` says what those are.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter, defaultdict, deque
from pathlib import Path

import ezdxf
from ezdxf import bbox as ezbbox
from ezdxf import disassemble

UNIT_NAMES = {0: "unitless", 1: "in", 2: "ft", 3: "mi", 4: "mm", 5: "cm", 6: "m", 7: "km",
              10: "yd", 13: "micron", 14: "dm"}
TO_MM = {"in": 25.4, "ft": 304.8, "mm": 1.0, "cm": 10.0, "m": 1000.0, "dm": 100.0, "km": 1e6, "yd": 914.4}
ANNOTATION = {"TEXT", "MTEXT", "ATTRIB", "ATTDEF", "DIMENSION", "ARC_DIMENSION", "LARGE_RADIAL_DIMENSION",
              "LEADER", "MULTILEADER", "MLEADER", "TOLERANCE", "VIEWPORT"}
LEVEL_RE = re.compile(r"^[±+\-]?\s?\d{1,3}[.,]\d{2,3}$")


def is_label(text: str) -> bool:
    """A room name or a title, not a grid bubble (A, 1, X1) or a bare number."""
    return len(text) >= 3 and sum(ch.isalpha() for ch in text) >= 2


def fail(msg: str, code: int = 2) -> None:
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(code)


def load(path: str):
    p = Path(path).expanduser()
    if not p.is_file():
        fail(f"no such file: {p}")
    if p.suffix.lower() == ".dwg":
        fail("this is a DWG. Save it as DXF from AutoCAD (Save As > DXF), or let Plomada read it "
             "(preview_plan / plan_from_dxf convert DWG when the ODA File Converter is installed).")
    try:
        return ezdxf.readfile(p)
    except ezdxf.DXFStructureError:
        from ezdxf import recover
        doc, auditor = recover.readfile(p)
        print(f"note: the file had structure errors; recovered ({len(auditor.fixes)} fixes)", file=sys.stderr)
        return doc


def units_of(doc) -> tuple[str, float | None]:
    code = doc.header.get("$INSUNITS", 0)
    name = UNIT_NAMES.get(code, f"code {code}")
    return name, TO_MM.get(name)


def text_of(e) -> tuple[str, float, tuple[float, float]] | None:
    t = e.dxftype()
    try:
        if t == "TEXT":
            return e.dxf.text.strip(), float(e.dxf.height), (e.dxf.insert.x, e.dxf.insert.y)
        if t == "MTEXT":
            return e.plain_text().strip(), float(e.dxf.char_height), (e.dxf.insert.x, e.dxf.insert.y)
    except Exception:
        return None
    return None


def all_texts(msp) -> list[tuple[str, float, tuple[float, float]]]:
    out = []
    for e in msp:
        if e.dxftype() in ("TEXT", "MTEXT"):
            t = text_of(e)
            if t and t[0]:
                out.append(t)
        elif e.dxftype() == "INSERT":
            try:
                for a in e.attribs:
                    if not a.dxf.get("invisible", 0) and a.dxf.text.strip():
                        out.append((a.dxf.text.strip(), float(a.dxf.height), (a.dxf.insert.x, a.dxf.insert.y)))
            except Exception:
                pass
    return out


def rnd(v: float) -> float:
    return round(v, 1)


# --------------------------------------------------------------------------- info

def cmd_info(args) -> None:
    doc = load(args.file)
    msp = doc.modelspace()
    unit, to_mm = units_of(doc)

    per_layer: dict[str, Counter] = defaultdict(Counter)
    inserts: Counter = Counter()
    for e in msp:
        per_layer[e.dxf.get("layer", "0")][e.dxftype()] += 1
        if e.dxftype() == "INSERT":
            inserts[e.dxf.name] += 1

    layer_rows = []
    for name, counts in sorted(per_layer.items(), key=lambda kv: -sum(kv[1].values())):
        row = {"layer": name, "entities": sum(counts.values()),
               "types": dict(counts.most_common(6))}
        if name in doc.layers:
            lay = doc.layers.get(name)
            row["off"] = lay.is_off()
            row["frozen"] = lay.is_frozen()
        layer_rows.append(row)

    ext = ezbbox.extents(msp, fast=True)
    extents = None
    if ext.has_data:
        extents = {"min": [rnd(ext.extmin.x), rnd(ext.extmin.y)], "max": [rnd(ext.extmax.x), rnd(ext.extmax.y)],
                   "size": [rnd(ext.size.x), rnd(ext.size.y)]}
        if to_mm:
            extents["size_m"] = [round(ext.size.x * to_mm / 1000, 2), round(ext.size.y * to_mm / 1000, 2)]

    xrefs = [b.name for b in doc.blocks if getattr(b.block, "is_xref", False) or getattr(b.block, "is_xref_overlay", False)]

    texts = all_texts(msp)
    big = sorted((t for t in texts if is_label(t[0])), key=lambda t: -t[1])[: args.texts]
    levels = [t[0] for t in texts if LEVEL_RE.match(t[0])][:20]

    dims = []
    for e in msp:
        if e.dxftype() == "DIMENSION" and len(dims) < 25:
            try:
                m = e.get_measurement()
                val = m if isinstance(m, (int, float)) else getattr(m, "magnitude", None)
                if val is not None:
                    dims.append(round(float(val), 1))
            except Exception:
                pass

    paper = {}
    for lay in doc.layouts:
        if lay.name != "Model":
            n = len(lay)
            if n:
                paper[lay.name] = n

    warnings = []
    if not len(msp):
        warnings.append("model space is empty; the drawing may live in paper space or in xrefs")
    if xrefs:
        warnings.append(f"{len(xrefs)} xref(s) not bound: {', '.join(xrefs[:5])}. Their geometry is NOT in this file: "
                        "bind them in AutoCAD (XREF > Bind) and export again")
    if unit in ("unitless",) or unit.startswith("code"):
        warnings.append("units not declared ($INSUNITS 0): confirm the unit with the user (look at a door: ~800-900 mm)")
    if unit in ("in", "ft"):
        warnings.append("imperial units: pass units='in'/'ft' to Plomada, or 'mm' if the header lies")
    if extents and to_mm and to_mm != 1.0:
        span_m = max(ext.size.x, ext.size.y) * to_mm / 1000
        if span_m > 500 and 3 <= max(ext.size.x, ext.size.y) / 1000 <= 500:
            warnings.append(f"the header says {unit}, which makes this {span_m / 1000:.1f} km across; read as mm it is "
                            f"{max(ext.size.x, ext.size.y) / 1000:.1f} m. The header probably lies: treat it as mm "
                            "(Plomada: units='mm') and confirm on a door width")
    if extents and to_mm:
        far = max(abs(ext.extmin.x), abs(ext.extmin.y), abs(ext.extmax.x), abs(ext.extmax.y)) * to_mm
        if far > 1_000_000:
            warnings.append(f"geometry is {far / 1e6:.1f} km from the origin: crop each floor with --origin X Y "
                            "(far coordinates cause SketchUp precision glitches)")
    if extents and to_mm and max(ext.size.x, ext.size.y) * to_mm > 150_000:
        warnings.append("the sheet is over 150 m across: it probably holds several drawings; run `clusters`")
    proxies = sum(c.get("ACAD_PROXY_ENTITY", 0) for c in per_layer.values())
    if proxies:
        warnings.append(f"{proxies} proxy entities (from vertical apps like AutoCAD Architecture): explode them "
                        "or use EXPORTTOAUTOCAD before saving the DXF")
    solids = sum(c.get("3DSOLID", 0) + c.get("BODY", 0) + c.get("REGION", 0) for c in per_layer.values())
    if solids:
        warnings.append(f"{solids} 3D solids / regions: Plomada reads 2D linework only")

    result = {
        "file": str(Path(args.file).expanduser()), "dxf_version": doc.dxfversion, "units": unit,
        "unit_to_mm": to_mm, "extents": extents, "entities": len(msp), "layers": layer_rows,
        "blocks_inserted": dict(inserts.most_common(25)), "xrefs": xrefs,
        "largest_texts": [{"text": t[0][:60], "height": rnd(t[1]), "at": [rnd(t[2][0]), rnd(t[2][1])]} for t in big],
        "level_marks": levels, "dimension_values_sample": dims, "paper_space": paper, "warnings": warnings,
    }
    if args.json:
        print(json.dumps(result, indent=1, ensure_ascii=False))
        return

    print(f"{result['file']}  ({doc.dxfversion})")
    print(f"units: {unit}" + (f"  (1 unit = {to_mm} mm)" if to_mm else ""))
    if extents:
        print(f"extents: {extents['min']} to {extents['max']}  size {extents['size']}"
              + (f"  = {extents['size_m'][0]} x {extents['size_m'][1]} m" if "size_m" in extents else ""))
    print(f"entities in model space: {len(msp)}")
    print("\nlayers (most entities first):")
    for r in layer_rows[: args.layers]:
        flags = (" OFF" if r.get("off") else "") + (" FROZEN" if r.get("frozen") else "")
        types = ", ".join(f"{k} {v}" for k, v in r["types"].items())
        print(f"  {r['layer']:<32} {r['entities']:>6}{flags}  [{types}]")
    if len(layer_rows) > args.layers:
        print(f"  ... {len(layer_rows) - args.layers} more layers (--layers N to show more)")
    if inserts:
        print("\nblocks inserted: " + ", ".join(f"{k} x{v}" for k, v in inserts.most_common(15)))
    if big:
        print("\nlargest texts (titles, room names):")
        for t in big:
            print(f"  h={rnd(t[1]):<8} at ({rnd(t[2][0])}, {rnd(t[2][1])})  {t[0][:60]!r}")
    if levels:
        print("\nlevel marks: " + ", ".join(levels))
    if dims:
        print("dimension values (sample): " + ", ".join(str(d) for d in dims))
    if paper:
        print("paper space: " + ", ".join(f"{k} ({v})" for k, v in paper.items()))
    print("\nwarnings:" if warnings else "\nwarnings: none")
    for w in warnings:
        print(f"  ! {w}")


# --------------------------------------------------------------------------- clusters

def find_clusters(doc, grid: int = 256, dilate: int = 1, min_share: float = 0.002):
    msp = doc.modelspace()
    segments: list[tuple[float, float, float, float]] = []
    for prim in disassemble.to_primitives(disassemble.recursive_decompose(msp)):
        ent = prim.entity
        if ent is None or ent.dxftype() in ANNOTATION:
            continue
        try:
            pts = [(v.x, v.y) for v in prim.vertices()]
        except Exception:
            continue
        if len(pts) == 1:
            segments.append((pts[0][0], pts[0][1], pts[0][0], pts[0][1]))
        for a, b in zip(pts, pts[1:]):
            segments.append((a[0], a[1], b[0], b[1]))
    if not segments:
        return [], None

    xs = [s[0] for s in segments] + [s[2] for s in segments]
    ys = [s[1] for s in segments] + [s[3] for s in segments]
    x0, y0, x1, y1 = min(xs), min(ys), max(xs), max(ys)
    span = max(x1 - x0, y1 - y0) or 1.0
    cell = span / grid
    nx, ny = int((x1 - x0) / cell) + 1, int((y1 - y0) / cell) + 1

    occ: dict[tuple[int, int], int] = defaultdict(int)
    for sx, sy, ex, ey in segments:
        length = max(abs(ex - sx), abs(ey - sy))
        steps = max(1, int(length / (cell * 0.5)))
        for i in range(steps + 1):
            t = i / steps
            cx = int((sx + (ex - sx) * t - x0) / cell)
            cy = int((sy + (ey - sy) * t - y0) / cell)
            occ[(cx, cy)] += 1

    filled = set()
    for (cx, cy) in occ:
        for dx in range(-dilate, dilate + 1):
            for dy in range(-dilate, dilate + 1):
                filled.add((cx + dx, cy + dy))

    seen, comps = set(), []
    for start in filled:
        if start in seen:
            continue
        q, cells = deque([start]), []
        seen.add(start)
        while q:
            c = q.popleft()
            cells.append(c)
            for n in ((c[0] + 1, c[1]), (c[0] - 1, c[1]), (c[0], c[1] + 1), (c[0], c[1] - 1)):
                if n in filled and n not in seen:
                    seen.add(n)
                    q.append(n)
        real = [c for c in cells if c in occ]
        if not real:
            continue
        minx = min(c[0] for c in real); maxx = max(c[0] for c in real)
        miny = min(c[1] for c in real); maxy = max(c[1] for c in real)
        comps.append({"bbox": [x0 + minx * cell, y0 + miny * cell, x0 + (maxx + 1) * cell, y0 + (maxy + 1) * cell],
                      "weight": sum(occ[c] for c in real)})

    total = sum(c["weight"] for c in comps)
    big = [c for c in comps if c["weight"] >= total * min_share]
    small = len(comps) - len(big)
    big.sort(key=lambda c: (-(c["bbox"][1] + c["bbox"][3]) / 2, (c["bbox"][0] + c["bbox"][2]) / 2))

    texts = all_texts(msp)
    for i, c in enumerate(big, 1):
        bx0, by0, bx1, by1 = c["bbox"]
        h = by1 - by0
        inside = [t for t in texts if bx0 <= t[2][0] <= bx1 and by0 - 0.2 * h <= t[2][1] <= by1 + 0.05 * h]
        c["id"] = f"C{i}"
        c["titles"] = [t[0][:50] for t in sorted((t for t in inside if is_label(t[0])), key=lambda t: -t[1])[:3]]
        c["share"] = round(c["weight"] / total, 3)
    for c in big:
        bx0, by0, bx1, by1 = c["bbox"]
        c["frame"] = any(o is not c and bx0 <= o["bbox"][0] and by0 <= o["bbox"][1] and o["bbox"][2] <= bx1
                         and o["bbox"][3] <= by1 for o in big)
    return big, {"cell": cell, "small_clusters_dropped": small, "extents": [x0, y0, x1, y1]}


def cmd_clusters(args) -> None:
    doc = load(args.file)
    unit, to_mm = units_of(doc)
    clusters, meta = find_clusters(doc, grid=args.grid, dilate=args.dilate)
    if meta is None:
        fail("no geometry in model space")
    if args.json:
        print(json.dumps({"units": unit, "clusters": clusters, **meta}, indent=1, ensure_ascii=False))
        return
    print(f"units: {unit}; grid cell {meta['cell']:.0f} units; {len(clusters)} drawing(s)"
          f" ({meta['small_clusters_dropped']} small fragments ignored)")
    for c in clusters:
        x0, y0, x1, y1 = c["bbox"]
        size = f"{x1 - x0:.0f} x {y1 - y0:.0f}"
        if to_mm:
            size += f" ({(x1 - x0) * to_mm / 1000:.1f} x {(y1 - y0) * to_mm / 1000:.1f} m)"
        kind = "  FRAME (contains other drawings: a sheet border or title block, don't build it)" if c["frame"] else ""
        print(f"  {c['id']}: bbox {x0:.0f} {y0:.0f} {x1:.0f} {y1:.0f}  size {size}  share {c['share']}"
              + (f"  titles: {c['titles']}" if c["titles"] else "") + kind)
    print("\ncrop one with: scripts/dxf crop <in.dxf> <out.dxf> --bbox x1 y1 x2 y2 --origin X Y"
          "\n  grow the bbox a little (clusters are approximate to one grid cell);"
          "\n  X Y = the same physical point on every floor (a grid intersection or a building corner), so floors stack")


# --------------------------------------------------------------------------- render

def cmd_render(args) -> None:
    from ezdxf.addons.drawing import Frontend, RenderContext, config, layout
    from ezdxf.addons.drawing.pymupdf import PyMuPdfBackend

    doc = load(args.file)
    msp = doc.modelspace()
    layers = {s.strip().lower() for s in args.layers.split(",")} if args.layers else None
    box = args.bbox

    def keep(e) -> bool:
        if layers is not None and e.dxf.get("layer", "0").lower() not in layers:
            return False
        if args.no_text and e.dxftype() in ANNOTATION:
            return False
        if box:
            bb = ezbbox.extents([e], fast=True)
            if not bb.has_data:
                return False
            c = bb.center
            return box[0] <= c.x <= box[2] and box[1] <= c.y <= box[3]
        return True

    kept = [e for e in msp if keep(e)]
    if not kept:
        fail("nothing to draw with these filters")
    ext = ezbbox.extents(kept, fast=True)
    w, h = max(ext.size.x, 1e-9), max(ext.size.y, 1e-9)

    page_w, page_h = (420.0, 297.0) if w >= h else (297.0, 420.0)
    margin = 5.0
    backend = PyMuPdfBackend()
    cfg = config.Configuration(background_policy=config.BackgroundPolicy.WHITE,
                               color_policy=config.ColorPolicy.BLACK,
                               lineweight_scaling=0.5)
    kept_ids = {id(e) for e in kept}
    # draw_layout (not draw_entities) paints the white page background
    Frontend(RenderContext(doc), backend, config=cfg).draw_layout(msp, filter_func=lambda e: id(e) in kept_ids)
    page = layout.Page(page_w, page_h, layout.Units.mm, margins=layout.Margins.all(margin))
    dpi = max(36, int(args.width / (page_w / 25.4)))
    png = backend.get_pixmap_bytes(page, fmt="png", settings=layout.Settings(fit_page=True), dpi=dpi)
    out = Path(args.out).expanduser()
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(png)

    draw_w_mm = page_w - 2 * margin
    draw_h_mm = page_h - 2 * margin
    mm_per_unit = min(draw_w_mm / w, draw_h_mm / h)
    px_per_unit = mm_per_unit / 25.4 * dpi
    unit, to_mm = units_of(doc)
    print(f"wrote {out}  ({len(kept)} entities, {dpi} dpi)")
    print(f"drawn area: {ext.extmin.x:.0f} {ext.extmin.y:.0f} to {ext.extmax.x:.0f} {ext.extmax.y:.0f} {unit}")
    print(f"scale: 1 px = {1 / px_per_unit:.1f} {unit}" + (f" = {to_mm / px_per_unit:.1f} mm" if to_mm else "")
          + "  (approximate; read dimensions from the drawing, not from pixels)")


# --------------------------------------------------------------------------- crop

def cmd_crop(args) -> None:
    doc = load(args.input)
    msp = doc.modelspace()
    x0, y0, x1, y1 = args.bbox
    removed = kept = 0
    for e in list(msp):
        bb = ezbbox.extents([e], fast=True)
        inside = bb.has_data and x0 <= bb.center.x <= x1 and y0 <= bb.center.y <= y1
        if inside:
            kept += 1
        else:
            msp.delete_entity(e)
            removed += 1
    moved_fail = 0
    shift = None
    if args.origin:
        shift = (-args.origin[0] or 0.0, -args.origin[1] or 0.0)
    elif args.to_origin:
        shift = (-x0 or 0.0, -y0 or 0.0)
    if shift:
        for e in msp:
            try:
                e.translate(shift[0], shift[1], 0)
            except Exception:
                moved_fail += 1
    ext = ezbbox.extents(msp, fast=True)
    if ext.has_data:
        doc.header["$EXTMIN"] = (ext.extmin.x, ext.extmin.y, 0)
        doc.header["$EXTMAX"] = (ext.extmax.x, ext.extmax.y, 0)
    out = Path(args.output).expanduser()
    out.parent.mkdir(parents=True, exist_ok=True)
    doc.saveas(out)
    print(f"wrote {out}: kept {kept}, removed {removed}"
          + (f", moved by ({shift[0]:.0f}, {shift[1]:.0f})" if shift else "")
          + (f", {moved_fail} entities could not be moved" if moved_fail else ""))
    if args.to_origin and not args.origin:
        print("note: --to-origin uses this bbox's corner. For a building with several floors, use --origin X Y with "
              "the same physical point on every floor, or the floors won't stack")


# --------------------------------------------------------------------------- main

def main() -> None:
    ap = argparse.ArgumentParser(prog="dxf", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("info", help="units, layers, blocks, xrefs, texts, warnings")
    p.add_argument("file")
    p.add_argument("--json", action="store_true")
    p.add_argument("--layers", type=int, default=40, help="layers to list (default 40)")
    p.add_argument("--texts", type=int, default=15, help="largest texts to list (default 15)")
    p.set_defaults(fn=cmd_info)

    p = sub.add_parser("clusters", help="separate drawings on one sheet")
    p.add_argument("file")
    p.add_argument("--json", action="store_true")
    p.add_argument("--grid", type=int, default=256, help="grid cells across the sheet (default 256)")
    p.add_argument("--dilate", type=int, default=1, help="cells of gap that still join (default 1)")
    p.set_defaults(fn=cmd_clusters)

    p = sub.add_parser("render", help="PNG of the drawing or part of it")
    p.add_argument("file")
    p.add_argument("out")
    p.add_argument("--bbox", type=float, nargs=4, metavar=("X1", "Y1", "X2", "Y2"))
    p.add_argument("--layers", help="comma-separated layer names to draw (default all)")
    p.add_argument("--no-text", action="store_true", help="leave out texts and dimensions")
    p.add_argument("--width", type=int, default=2000, help="image width in px (default 2000)")
    p.set_defaults(fn=cmd_render)

    p = sub.add_parser("crop", help="one bbox of a sheet into its own DXF")
    p.add_argument("input")
    p.add_argument("output")
    p.add_argument("--bbox", type=float, nargs=4, metavar=("X1", "Y1", "X2", "Y2"), required=True)
    p.add_argument("--to-origin", action="store_true", help="move the bbox's lower-left corner to 0,0")
    p.add_argument("--origin", type=float, nargs=2, metavar=("X", "Y"),
                   help="move this point (a grid intersection, a building corner) to 0,0; use the same point on every floor")
    p.set_defaults(fn=cmd_crop)

    args = ap.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()
