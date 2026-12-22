#!/usr/bin/env python3
"""Tara sul rullino vero quello che i datasheet non dicono: effetti interstrato e piccola correzione
della risposta degli strati. Riferimento: ColorChecker su Portra 400, Portra 800 ed Ektar 100 fresche, più
esposizioni ciascuna (Scripts/filmdata/*_colorchecker_scan.csv). A parità di luminosità dei grigi si riduce la
distanza di tinta e saturazione; i tasselli bruciati nel JPEG non contano.
Gold 200 e Cine 800T non hanno una tabella pubblica: usano i valori di Portra 400, le differenze vengono
dai datasheet. Velvia (diapositiva) e HP5 (bianco e nero) non si tarano qui.
Uso: python3 Scripts/filmlab/calibrate.py [film ...]   scrive films.json
     python3 Scripts/filmlab/calibrate.py --check  misura soltanto"""
import csv
import json
import os
import sys
import numpy as np
import filmlab as F

NAMES = """pelle_scura pelle_chiara cielo foglia fiore_blu turchese arancio blu_viola rosso_rosa viola
giallo_verde giallo_arancio blu verde rosso giallo magenta ciano""".split()
PATCHES = """735244 c29682 627a9d 576c43 8580b1 67bdaa d67e2c 505ba6 c15a63 5e3c6c 9dbc40 e0a32e
383d96 469449 af363c e7c71f bb5695 0885a1 f3f3f3 c8c8c8 a0a0a0 7a7a7a 555555 343434""".split()
SCENE = F.srgb_to_linear(np.array([[int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] for h in PATCHES]))
STOPS = np.linspace(-3, 3, 61)
OFF = [(i, j) for i in range(3) for j in range(3) if i != j]
COLORS = np.arange(18)


def lab(srgb):
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    t = F.srgb_to_linear(srgb) @ m.T / m.sum(1)
    f = np.where(t > 0.008856, np.cbrt(t), 7.787 * t + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def scan_path(name):
    return os.path.join(F.DATA, f"{name}_colorchecker_scan.csv")


def read_scans(name):
    with open(scan_path(name)) as f:
        rows = list(csv.reader(line for line in f if not line.startswith("#")))[1:]
    s = np.array([[[int(v) for v in p.split(",")] for p in r[1].split()] for r in rows])
    valid = (s.max(-1) < 252) & (s.min(-1) > 3)
    s = s / 255
    if name != "portra400":
        # Dominante della luce o del laboratorio: si toglie canale per canale con i sei grigi della tabella
        for shot in s:
            grey = shot[23:17:-1]
            for c in range(3):
                shot[:, c] = np.interp(shot[:, c], np.r_[0, grey[:, c], 1], np.r_[0, grey.mean(1), 1])
    return lab(s), valid


def matched(film, scans):
    """La stampa del modello all'esposizione che eguaglia i grigi di ogni scansione."""
    prints = lab(film.photograph(SCENE[None] * 2 ** STOPS[:, None, None]))
    return np.stack([prints[np.abs(prints[:, 19:23, 0] - s[19:23, 0]).mean(1).argmin()] for s in scans])


def set_parameters(film, p):
    k, c = np.zeros((3, 3)), np.zeros((3, 3))
    for n, (i, j) in enumerate(OFF):
        k[i, j], c[i, j] = p[n], p[6 + n]
    c[np.diag_indices(3)] = -c.sum(1)                     # i grigi non cambiano
    film.estimate["interlayer"], film.estimate["layer_correction"] = k, c


def error(film, scans, valid, patches=COLORS):
    m = matched(film, scans)[:, patches, 1:]
    s, ok = scans[:, patches, 1:], valid[:, patches]
    d = ((m - s) ** 2).sum(-1) / (1 + 0.03 * np.hypot(s[..., 0], s[..., 1])) ** 2
    return d[ok].mean()


def fit(film, scans, valid, patches=COLORS):
    p, step = np.r_[np.full(6, 0.1), np.zeros(6)], np.r_[np.full(6, 0.16), np.full(6, 0.04)]
    low, high = np.r_[np.zeros(6), np.full(6, -0.15)], np.r_[np.full(6, 0.6), np.full(6, 0.15)]

    def loss(q):
        set_parameters(film, q)
        return error(film, scans, valid, patches) + 20 * np.mean((q[:6] - 0.1) ** 2) + 300 * np.mean(q[6:] ** 2)

    best = loss(p)
    while step[0] > 0.009:
        improved = False
        for i in range(12):
            for sign in (1, -1):
                q = p.copy()
                q[i] = np.clip(q[i] + sign * step[i], low[i], high[i])
                v = loss(q)
                if v < best - 1e-6:
                    p, best, improved = q, v, True
        if not improved:
            step = step / 2
    set_parameters(film, p)
    return p


def report(film, scans, valid):
    m = matched(film, scans)
    a, b = m[..., 1] + 1j * m[..., 2], scans[..., 1] + 1j * scans[..., 2]
    hue = np.ma.masked_array(np.degrees(np.angle(a / b)), ~valid)[:, :18].mean(0)
    chroma = np.ma.masked_array(abs(a) / abs(b), ~valid)[:, :18].mean(0)
    print("  tinta: scarto medio %.1f gradi | saturazione modello/rullino %.2f | grigi: scarto L %.1f"
          % (abs(hue).mean(), np.ma.median(chroma), abs(m[:, 18:23, 0] - scans[:, 18:23, 0]).mean()))
    print("  " + ", ".join(f"{n} {h:+.0f}° ×{c:.2f}" for n, h, c in zip(NAMES, hue.filled(np.nan), chroma.filled(np.nan))))


def calibrate(film, check):
    scans, valid = read_scans(film.name)
    print(film.name, "adesso: errore %.1f" % error(film, scans, valid))
    report(film, scans, valid)
    if check:
        return
    held = []
    for i in range(6):                                    # prova onesta: tasselli esclusi dalla taratura
        test = COLORS[i::6]
        fit(film, scans, valid, np.setdiff1d(COLORS, test))
        held.append(error(film, scans, valid, test))
    print("  tasselli mai visti: errore %.1f" % np.mean(held))
    fit(film, scans, valid)
    print("  tarato: errore %.1f" % error(film, scans, valid))
    report(film, scans, valid)


if __name__ == "__main__":
    check = "--check" in sys.argv
    names = [a for a in sys.argv[1:] if a != "--check"]
    fitted = {f.name: f for f in F.load_films(names) if os.path.exists(scan_path(f.name))}
    for film in fitted.values():
        calibrate(film, check)
    if check:
        sys.exit()
    path = os.path.join(F.HERE, "films.json")
    with open(path) as f:
        specs = json.load(f)
    films = []
    for name, spec in specs.items():
        for key in ("interlayer", "layer_correction"):
            source = name if os.path.exists(scan_path(name)) else "portra400"
            if spec.get("type", "negative") == "negative" and source in fitted:
                spec["estimate"][key] = np.round(fitted[source].estimate[key], 3).tolist()
        est = ",\n".join(f"      {json.dumps(a)}: {json.dumps(b)}" for a, b in spec["estimate"].items())
        body = ",\n".join(f"    {json.dumps(a)}: {json.dumps(b, ensure_ascii=False)}" for a, b in spec.items() if a != "estimate")
        films.append(f"  {json.dumps(name)}: {{\n{body},\n    \"estimate\": {{\n{est}\n    }}\n  }}")
    with open(path, "w") as f:
        f.write("{\n" + ",\n".join(films) + "\n}\n")
