#!/usr/bin/env python3
"""Alleggerisce le LUT .dat: da Float32 a 8 bit per canale se i valori sono già a 8 bit
(senza perdita), altrimenti a 16 bit (errore massimo 1/131070).

Formato: UInt32 con la dimensione N, poi N³ triplette RGB in UInt8, UInt16 o Float32
little-endian; `LUTLoader` riconosce il tipo dalla lunghezza del file.

Uso: python3 Scripts/pack_lut.py <file.dat o cartella> ...   (richiede numpy; riscrive i file)
"""
import os
import sys
import numpy as np


def pack(path):
    raw = open(path, "rb").read()
    n = int(np.frombuffer(raw[:4], "<u4")[0])
    if len(raw) != 4 + n ** 3 * 3 * 4:
        print(f"-  {os.path.basename(path)}: non è Float32, saltato")
        return
    values = np.clip(np.frombuffer(raw[4:], "<f4").astype(np.float64), 0, 1)
    if np.abs(values * 255 - np.round(values * 255)).max() < 0.01:
        bits, data = 8, np.round(values * 255).astype("u1")
    else:
        bits, data = 16, np.round(values * 65535).astype("<u2")
    with open(path, "wb") as f:
        f.write(raw[:4] + data.tobytes())
    print(f"✔︎  {os.path.basename(path)}: {bits} bit, {len(raw)} → {4 + data.nbytes} byte")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for arg in sys.argv[1:]:
        if os.path.isdir(arg):
            for name in sorted(os.listdir(arg)):
                if name.endswith(".dat"):
                    pack(os.path.join(arg, name))
        else:
            pack(arg)
