#!/usr/bin/env python3
"""Toglie da una LUT .dat un'increspatura periodica lungo un asse.

Nato per FILM 9: lungo l'asse del verde la LUT ha un dente ogni 8 celle (residuo di una
conversione HALD → cubo), che sulle sfumature produce bande e piccole inversioni di tono.

Per ogni riga lungo l'asse: media mobile larga `period` (che annulla esattamente
quell'increspatura), residuo = riga - media, componente periodica = media del residuo per
posizione (i % period), riga corretta = riga - componente periodica. L'andamento della riga
(compresi i due estremi) resta quello originale: si toglie solo il dente.

Uso: python3 Scripts/fix_lut_ripple.py <file.dat> [--axis green] [--period 8] [--dry-run]
"""
import argparse
import struct
import sys

import numpy as np

AXES = {"blue": 0, "green": 1, "red": 2}  # layout .dat: rosso più veloce, poi verde, poi blu


def load(path):
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[:4])[0]
    # Legge i formati di pack_lut.py; scrive Float32, da ricompattare con pack_lut.py
    dtype, scale = {1: ("u1", 255), 2: ("<u2", 65535), 4: ("<f4", 1)}[(len(raw) - 4) // (n ** 3 * 3)]
    cube = np.frombuffer(raw[4:], dtype=dtype).reshape(n, n, n, 3).astype(np.float64) / scale
    return n, cube


def save(path, n, cube):
    with open(path, "wb") as f:
        f.write(struct.pack("<I", n))
        f.write(np.clip(cube, 0.0, 1.0).astype("<f4").tobytes())


def periodic_strength(cube, axis, period):
    """Residuo medio |riga - media dei vicini| per posizione i % period (diagnostica)."""
    m = np.moveaxis(cube, axis, 0)
    res = m[1:-1] - (m[:-2] + m[2:]) / 2
    idx = np.arange(1, m.shape[0] - 1)
    return [float(np.abs(res[idx % period == k]).mean()) for k in range(period)]


def remove_ripple(cube, axis, period, taper=None):
    taper = taper or period
    m = np.moveaxis(cube, axis, -2)  # (..., n, 3): l'asse da correggere è il penultimo
    n = m.shape[-2]
    pad = period // 2
    padded = np.concatenate([np.repeat(m[..., :1, :], pad, axis=-2), m,
                             np.repeat(m[..., -1:, :], pad, axis=-2)], axis=-2)
    kernel = np.ones(period) / period
    smooth = np.apply_along_axis(lambda v: np.convolve(v, kernel, mode="valid"), -2, padded)[..., :n, :]
    residual = m - smooth
    interior = slice(pad, n - pad)  # agli estremi la media mobile è falsata dal padding
    pos = np.arange(n) % period
    # Peso della correzione: 0 ai due estremi, 1 dopo il primo blocco e prima dell'ultimo,
    # così nero e bianco della LUT restano quelli originali
    i = np.arange(n, dtype=np.float64)
    ramp = np.clip(np.minimum(i, n - 1 - i) / taper, 0.0, 1.0)
    weight = (ramp * ramp * (3 - 2 * ramp))[:, None]
    corrected = m.copy()
    for k in range(period):
        sel = np.zeros(n, dtype=bool)
        sel[interior] = True
        sel &= pos == k
        component = residual[..., sel, :].mean(axis=-2, keepdims=True)
        corrected[..., pos == k, :] -= component * weight[pos == k]
    return np.moveaxis(corrected, -2, axis)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("path")
    parser.add_argument("--axis", default="green", choices=AXES)
    parser.add_argument("--period", type=int, default=8)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    n, cube = load(args.path)
    axis = AXES[args.axis]
    before = periodic_strength(cube, axis, args.period)
    fixed = remove_ripple(cube, axis, args.period)
    after = periodic_strength(fixed, axis, args.period)
    print("prima:", np.round(before, 4))
    print("dopo: ", np.round(after, 4))
    print("differenza massima:", round(float(np.abs(fixed - cube).max()), 4),
          "media:", round(float(np.abs(fixed - cube).mean()), 4))
    if not args.dry_run:
        save(args.path, n, fixed)
        print("salvato", args.path)


if __name__ == "__main__":
    sys.exit(main())
