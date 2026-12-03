"""Puts icons/sahur.ico into an exported Sahur.exe, in place.

Godot 3 changes the .exe's icon only through rcedit (a Windows tool, run under wine). This does
the same from Linux without moving a byte of the file: the Windows template carries six PNG icons
(16, 32, 48, 64, 128, 256), and each is overwritten with ours where it sits (ours must not be
larger; if one is, it is re-encoded with a palette until it fits). The embedded game data, the
sections and every offset stay as they were.

needs: pip install pefile pillow
usage: python3 tools/win_icon.py build/windows/Sahur.exe [icons/sahur.ico]
"""
import io
import os
import struct
import sys

import pefile
from PIL import Image, IcoImagePlugin

RT_ICON, RT_GROUP_ICON = 3, 14


def png_bytes(im, budget):
    for colors in (None, 256, 128, 64):
        b = io.BytesIO()
        (im if colors is None else im.quantize(colors, method=Image.FASTOCTREE)).save(b, "PNG", optimize=True)
        if len(b.getvalue()) <= budget:
            return b.getvalue()
    raise SystemExit("icon %dx%d does not fit in %d bytes" % (im.size[0], im.size[1], budget))


def main():
    exe = sys.argv[1]
    ico = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "icons", "sahur.ico")
    icons = IcoImagePlugin.IcoFile(open(ico, "rb"))
    pe = pefile.PE(exe, fast_load=True)
    pe.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_RESOURCE"]])
    data = bytearray(open(exe, "rb").read())
    slots = {}
    group = None
    for t in pe.DIRECTORY_ENTRY_RESOURCE.entries:
        for e in t.directory.entries:
            for lang in e.directory.entries:
                if t.id == RT_ICON:
                    slots[e.id] = lang.data.struct
                elif t.id == RT_GROUP_ICON and group is None:
                    group = lang.data.struct
    if group is None or not slots:
        raise SystemExit("no icon in " + exe)
    goff = pe.get_offset_from_rva(group.OffsetToData)
    count = struct.unpack_from("<H", data, goff + 4)[0]
    for i in range(count):
        at = goff + 6 + i * 14
        w, h, _, _, _, _, _, rid = struct.unpack_from("<BBBBHHIH", data, at)
        w, h = w or 256, h or 256
        slot = slots[rid]
        img = icons.getimage((w, h)).convert("RGBA")
        if img.size != (w, h):
            img = img.resize((w, h), Image.LANCZOS)
        png = png_bytes(img, slot.Size)
        off = pe.get_offset_from_rva(slot.OffsetToData)
        data[off:off + slot.Size] = png + bytes(slot.Size - len(png))
        # the sizes: in the resource's data entry, and in the group's directory
        struct.pack_into("<I", data, slot.get_file_offset() + 4, len(png))
        struct.pack_into("<I", data, at + 8, len(png))
        print("  %3dx%-3d  %6d / %6d bytes" % (w, h, len(png), slot.Size))
    open(exe, "wb").write(data)
    print("icon set in", exe)


if __name__ == "__main__":
    main()
