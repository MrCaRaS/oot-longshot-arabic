#!/usr/bin/env python3
"""Generate a Longshot-compatible .pchtxt ExeFS patch by diffing baseline and modded NSO0 main binaries."""

import argparse
import os
import struct


def read_nso0_text(path: str):
    with open(path, "rb") as f:
        hdr = f.read(0x100)
        if len(hdr) < 0x100 or hdr[:4] != b"NSO0":
            raise ValueError(f"Not a valid NSO0 file: {path}")
        flags = struct.unpack_from("<I", hdr, 0x0C)[0]
        if flags & 0x01:
            raise ValueError(f"Compressed .text NSO0 is not supported: {path}")
        text_fo, text_mo, text_sz = struct.unpack_from("<III", hdr, 0x10)
        ro_fo, ro_mo, ro_sz = struct.unpack_from("<III", hdr, 0x20)
        text_csz = struct.unpack_from("<I", hdr, 0x60)[0]
        if text_csz != text_sz:
            raise ValueError(f".text size mismatch (compressed_size != size): {path}")
        module_id = hdr[0x40:0x60]
        f.seek(text_fo)
        text_bytes = f.read(text_sz)
        if len(text_bytes) != text_sz:
            raise ValueError(f"Truncated .text segment in {path}")
    return {
        "module_id": module_id,
        "text_mo": text_mo,
        "text_sz": text_sz,
        "ro_mo": ro_mo,
        "text_bytes": text_bytes,
    }


def generate_pchtxt(base_main: str, mod_main: str, out_path: str) -> tuple[int, int]:
    base = read_nso0_text(base_main)
    mod = read_nso0_text(mod_main)

    if base["module_id"] != mod["module_id"]:
        raise ValueError(
            f"NSO build ID mismatch: {base['module_id'].hex()} vs {mod['module_id'].hex()}"
        )
    if base["text_mo"] != mod["text_mo"] or base["ro_mo"] != mod["ro_mo"]:
        raise ValueError("Segment memory layout mismatch between baseline and modded main")
    if mod["text_sz"] > base["ro_mo"] - base["text_mo"]:
        raise ValueError("Modded .text extends past .rodata memory offset")

    region_len = max(base["text_sz"], mod["text_sz"])
    base_buf = base["text_bytes"].ljust(region_len, b"\x00")
    mod_buf = mod["text_bytes"].ljust(region_len, b"\x00")

    # Strip trailing zeros beyond base text_sz so we don't emit unnecessary padding
    last_diff = -1
    for i in range(region_len - 1, -1, -1):
        if base_buf[i] != mod_buf[i]:
            last_diff = i
            break
    if last_diff < 0:
        raise ValueError("No differences found between baseline and modded .text")

    # Short build ID (first 20 bytes / 40 uppercase hex chars, trailing zeros trimmed if desired; 40 chars matches standard)
    bid_hex = base["module_id"][:20].hex().upper()
    lines = [
        f"@nsobid-{bid_hex}",
        "@flag offset_shift 0x100",
        "@enabled",
    ]

    total_bytes = 0
    chunk_count = 0
    i = 0
    limit = last_diff + 1
    while i < limit:
        if base_buf[i] == mod_buf[i]:
            i += 1
            continue
        start = i
        while i < limit and base_buf[i] != mod_buf[i] and (i - start) < 32:
            i += 1
        mem_off = base["text_mo"] + start
        if mem_off + (i - start) > base["ro_mo"]:
            raise ValueError(f"Patch write at 0x{mem_off:x} crosses .rodata boundary 0x{base['ro_mo']:x}")
        hex_bytes = mod_buf[start:i].hex()
        lines.append(f"{mem_off:08x} {hex_bytes}")
        total_bytes += i - start
        chunk_count += 1

    lines.append("@stop")
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    return chunk_count, total_bytes


def main() -> None:
    p = argparse.ArgumentParser(description="Generate Longshot .pchtxt from baseline and modded NSO0 main")
    p.add_argument("--base", required=True, help="Baseline .longshot_exefs/main")
    p.add_argument("--mod", required=True, help="Modded Arabic main")
    p.add_argument("--out", required=True, help="Output .pchtxt path")
    args = p.parse_args()
    chunks, total = generate_pchtxt(args.base, args.mod, args.out)
    print(f"Wrote {args.out}: {chunks} patch lines, {total} changed bytes")


if __name__ == "__main__":
    main()
