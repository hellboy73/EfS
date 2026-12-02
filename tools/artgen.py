#!/usr/bin/env python3
"""PNGs -> full-screen art for the background, RLE bands packed into banks.

    python tools/artgen.py src/screens_art.s \
        LOGO=assets/png/bitmaps/MAD65_logo.png@22,158/128 \
        TITLE=assets/png/bitmaps/efs_title_scr.png@0,0/15

Each argument is NAME=png@X0,Y0/BAND: the picture authored upright, placed at
portrait (X0, Y0) - the player's view of the turned monitor - and cut into bands
of BAND framebuffer rows. The turn is bggen.py's, exactly: fb_x = portrait_y,
fb_y = 299 - portrait_x.

WHY BANDS, AND WHY THIS IS NOT bggen.py. bggen emits ONE band, which is right for
the radar's sparse ring. A title screen is 15,000 bytes raw and ~9.6 KB after RLE,
and one RECT_BG_RLE command has to fit in the 2 KB of PPRAM a frame - together
with the replay of the band before it, which the OS re-emits on the next frame
(the two-frame background rule). So a picture goes out as many bands, a few a
frame, each its own command with its own replay record, and each band is exactly
BAND rows (the GPU drives its decoder by WB*H output bytes; a short band would
read on into the next command - MAD-65 roms/rle.py band_blobs).

WHY BANKS. ~10 KB of art is more than one 8 KB bank, and a band is read by the OS
straight out of the cartridge window by bank + address, so no band may straddle
a bank boundary. This tool packs the bands in order into ART5 (a whole bank) and
then ART6, and writes a table the runtime walks - bank, window address and
destination row per band - so no address or bank number is typed anywhere.

WHAT IT EMITS (one .s, included by src/screens.s):
  <PFX>ART_<NAME>   offset of the picture's row in <PFX>ART_GEO
  ART_GEO      per picture: XB, WB, GAP, H, first, end  (offsets into ART_TAB)
  ART_TAB      per band:    bank, address.16, Y.16       (5 bytes)
  the blobs    in segments ART5 / ART6, which cart.cfg keeps in the window.
ART_GEO and ART_TAB go to UICODE, which runs in RAM (DEMO_RAM).

LAYERS. A picture may be COMPOSED from several, joined by '+':

    HUD=300x400@0,0+assets/png/tunnel_hud.png@0,50+assets/png/ship.png@224,348/15

Each layer is a PNG at portrait (X, Y), or WxH@X,Y - a blank of that size, which
puts nothing on but is the CANVAS: with one, the picture is exactly its rectangle,
and a PNG's black margin may hang over the edge (a LIT pixel there is an error);
without one, the picture is the bounding box of the layers. A pixel is lit if any
layer lights it (OR - black is never painted over anything). That is how the tunnel's cockpit becomes a whole screen:
its bands then rewrite every byte of the background, so nothing the sector left
there - the radar, the message bar - survives into the tunnel whatever CLEAR_BG
managed, and the ship's picture in the corner costs no frame anything.

OPTIONS (before the pictures), for a second set that lives with another tenant of
DEMO_RAM - the tunnel's HUD (src/tunnel_art.s), whose blobs are in bank 10:
  --banks 10:TUNART     the bank(s) and segment(s) the blobs go in (N:SEG[,N:SEG])
  --code-seg TUNCODE    where the geometry and band tables go (default UICODE)
  --pin NAME=29:TUNART  put that picture's bands in a bank of their own (its segment is
                        added to the output) instead of the sequence - for a picture that
                        will not fit what ART6 leaves after CODE6 (the HALL OF FAME's)
  --prefix TUN_         prepended to ART_GEO, ART_TAB and the ART_<NAME> constants,
                        so two generated files can be in one assembly
"""

import pathlib
import sys

from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from bggen import rle_blob                          # noqa: E402 - the one codec

ART_BANKS = ((5, "ART5"), (6, "ART6"))             # must match cart.cfg's MEMORY order
BANK_SIZE = 0x2000
FB_W, FB_H, ROW_BYTES = 400, 300, 50


def lit_png(path):
    """bggen.py's pixel convention: not black and not transparent is a set bit."""
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    px = im.load()
    return w, h, {(ix, iy) for iy in range(h) for ix in range(w)
                  if px[ix, iy][3] > 127 and any(px[ix, iy][:3])}


def compose(spec):
    """'layer+layer+...' -> (w, h, lit set, x0, y0): the layers ORed together in
    their bounding box. A layer is png@X,Y or WxH@X,Y (a blank)."""
    layers = []
    for layer in spec.split("+"):
        what, at = layer.rsplit("@", 1)
        x, y = (int(v) for v in at.split(","))
        if not pathlib.Path(what).suffix and "x" in what:
            w, h = (int(v) for v in what.split("x"))
            layers.append((x, y, w, h, set()))
        else:
            w, h, on = lit_png(what)
            layers.append((x, y, w, h, on))
    box = [L for L in layers if not L[4] and L[2] * L[3]] or layers  # the blanks are the canvas
    x0 = min(L[0] for L in box)
    y0 = min(L[1] for L in box)
    w = max(L[0] + L[2] for L in box) - x0
    h = max(L[1] + L[3] for L in box) - y0
    on = {(lx - x0 + ix, ly - y0 + iy) for lx, ly, _, _, s in layers for ix, iy in s}
    off = [(x + x0, y + y0) for x, y in on if not (0 <= x < w and 0 <= y < h)]
    if off:
        sys.exit(f"{spec}: {len(off)} lit pixel(s) outside the canvas, e.g. portrait {off[0]}")
    return w, h, on, x0, y0


def raster(spec):
    """bggen.py's conversion: the picture turned into framebuffer rows of bytes."""
    w, h, on, x0, y0 = compose(spec)

    def lit(ix, iy):
        return (ix, iy) in on

    fbx0, fbx1 = y0, y0 + h - 1
    fby0, fby1 = 299 - x0 - (w - 1), 299 - x0
    if not (0 <= fbx0 and fbx1 < FB_W and 0 <= fby0 and fby1 < FB_H):
        sys.exit(f"{spec} at portrait ({x0},{y0}) falls off the framebuffer")
    col0 = fbx0 // 8
    ncol = fbx1 // 8 - col0 + 1
    raw = bytearray()
    for r in range(w):                              # fb row fby0 + r
        ipx = w - 1 - r
        for c in range(ncol):
            byte = 0
            for bit in range(8):
                ipy = (col0 + c) * 8 + bit - fbx0
                if 0 <= ipy < h and lit(ipx, ipy):
                    byte |= 0x80 >> bit
            raw.append(byte)
    return bytes(raw), col0, ncol, w, fby0


def main(dst, specs, banks=ART_BANKS, code_seg="UICODE", prefix="", pin=None):
    ART_BANKS = banks                               # noqa: N806 - this run's banks
    pin = pin or {}                                 # NAME -> (bank, segment): its own bank
    ART_BANKS = tuple(ART_BANKS) + tuple(sorted({v for v in pin.values()} - set(ART_BANKS)))  # noqa: N806
    pics = []
    for spec in specs:
        name, rest = spec.split("=", 1)
        path, band = rest.rsplit("/", 1)
        band = int(band)
        raw, xb, wb, rows, fby0 = raster(path)
        pad = (-rows) % band
        if fby0 + rows + pad > FB_H:
            sys.exit(f"{name}: {rows} rows do not divide into bands of {band}, and "
                     f"padding them would write past framebuffer row {FB_H - 1}")
        raw += bytes(pad * wb)
        rows += pad
        blobs = [rle_blob(raw[y * wb:(y + band) * wb]) for y in range(0, rows, band)]
        pics.append((name.upper(), path, xb, wb, band, fby0, blobs, len(raw)))

    # Pack every band, in order, into the art banks.
    placed = {bank: [] for bank, _ in ART_BANKS}
    k, used = 0, 0
    pused = {}                                      # a pinned bank's own fill
    tab = []                                        # (bank, label, y)
    for name, _, xb, wb, band, fby0, blobs, _ in pics:
        for i, b in enumerate(blobs):
            if name in pin:                         # (the bank may hold other files' bytes too:
                bank = pin[name][0]                 #   the linker is what checks it fits)
                pused[bank] = pused.get(bank, 0) + len(b)
                if pused[bank] > BANK_SIZE:
                    sys.exit(f"{name} does not fit in bank {bank}")
            else:
                if used + len(b) > BANK_SIZE:
                    k, used = k + 1, 0
                    if k == len(banks):
                        sys.exit("the art does not fit in the art banks - add one to "
                                 "cart.cfg and to ART_BANKS")
                bank = ART_BANKS[k][0]
                used += len(b)
            label = f"{name}_B{i}"
            placed[bank].append((label, b))
            tab.append((bank, label, fby0 + i * band))
            continue

    out = []
    A = out.append
    A("; ===========================================================================")
    A(f"; {pathlib.Path(dst).name} - GENERATED by tools/artgen.py. Do not edit; edit the PNGs")
    A("; and run make.")
    A("; ===========================================================================")
    geo, first = [], 0
    for n, (name, path, xb, wb, band, fby0, blobs, nraw) in enumerate(pics):
        size = sum(len(b) for b in blobs)
        A(f"; {name}: {path} - {len(blobs)} band(s) of {band} rows x {wb} bytes,")
        A(f";   {nraw} B raw -> {size} B RLE ({nraw / size:.2f}x), from row {fby0}")
        A(f"{prefix}ART_{name} = {n * 6}")
        geo.append((xb, wb, 0, band, first * 5, (first + len(blobs)) * 5))
        first += len(blobs)
    if first * 5 > 255:
        sys.exit("ART_TAB is indexed by a byte and has outgrown it")
    A("")
    for bank, seg in ART_BANKS:
        A(f'        .segment "{seg}"                ; bank {bank}, read in the window')
        A(f"; {sum(len(b) for _, b in placed[bank])} of {BANK_SIZE} B")
        for label, b in placed[bank]:
            A(f"{label}:")
            for i in range(0, len(b), 16):
                A("        .byte   " + ",".join(f"${v:02X}" for v in b[i:i + 16]))
        A("")
    A(f'        .segment "{code_seg}"')
    A(f"{prefix}ART_GEO:".ljust(40) + "; XB, WB, GAP, H, first, end")
    for g in geo:
        A("        .byte   " + ", ".join(str(v) for v in g))
    A(f"{prefix}ART_TAB:".ljust(40) + "; bank, blob, Y")
    for bank, label, y in tab:
        A(f"        .byte   {bank}")
        A(f"        .addr   {label}")
        A(f"        .word   {y}")
    A("")
    pathlib.Path(dst).write_text("\n".join(out), newline="\n")
    print(f"wrote {dst}: " + ", ".join(
        f"{p[0]} {len(p[6])} bands {sum(len(b) for b in p[6])} B" for p in pics)
        + " | " + ", ".join(f"bank {bk} {sum(len(b) for _, b in placed[bk])} B"
                            for bk, _ in ART_BANKS))


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    args, opts = sys.argv[2:], {}
    while args and args[0].startswith("--"):
        opts[args[0][2:]] = args[1]
        args = args[2:]
    kw = {}
    if "banks" in opts:
        kw["banks"] = tuple((int(b), seg) for b, seg in (x.split(":") for x in opts["banks"].split(",")))
    if "code-seg" in opts:
        kw["code_seg"] = opts["code-seg"]
    if "prefix" in opts:
        kw["prefix"] = opts["prefix"]
    if "pin" in opts:                               # NAME=BANK:SEG
        n, bs = opts["pin"].split("=")
        b, sg = bs.split(":")
        kw["pin"] = {n.upper(): (int(b), sg)}
    main(sys.argv[1], args, **kw)
