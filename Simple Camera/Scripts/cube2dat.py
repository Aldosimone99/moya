# cube2dat.py
#!/usr/bin/env python3
import os, sys, struct

def parse_cube(path):
    size = None; floats = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith(("#","TITLE")): continue
            if line.startswith("LUT_3D_SIZE"):
                size = int(line.split()[-1]); continue
            parts = line.split()
            if len(parts) == 3:
                floats.extend(map(float, parts))
    if size is None:
        raise RuntimeError(f"{path}: missing LUT_3D_SIZE")
    exp = size*size*size*3
    if len(floats) != exp:
        raise RuntimeError(f"{path}: {len(floats)} != {exp}")
    return size, floats

def main(src_dir, dst_dir):
    os.makedirs(dst_dir, exist_ok=True)
    for fn in os.listdir(src_dir):
        if not fn.lower().endswith(".cube"): continue
        size, floats = parse_cube(os.path.join(src_dir, fn))
        raw = struct.pack("<I", size) + struct.pack("<%sf" % len(floats), *floats)
        out = os.path.splitext(fn)[0] + ".dat"
        with open(os.path.join(dst_dir, out), "wb") as g:
            g.write(raw)
        print("✔︎", fn, "→", out, f"({len(raw)} bytes)")
if __name__ == "__main__":
    if len(sys.argv)!=3:
        print("Usage: cube2dat.py <src_dir> <dst_dir>"); sys.exit(1)
    main(sys.argv[1], sys.argv[2])
