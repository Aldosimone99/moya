#!/usr/bin/env python3
"""Laboratorio delle pellicole: costruisce una LUT dai dati dei datasheet (task-filtri.md §3).

Passi: sRGB → luce della scena → esposizione dei tre strati (sensibilità spettrale) → densità del
negativo (curva caratteristica) → stampa su carta Kodak (curva, sensibilità, coloranti) → sRGB.

Le pellicole "reversal" (Velvia) sono diapositive: niente carta, si guardano i coloranti in trasparenza.
Quelle "bw" (HP5) hanno uno strato solo e la carta Ilford Multigrade.

Tutto dai datasheet (CSV in Scripts/filmdata), tranne il campo "estimate" di films.json:
effetti interstrato e correzione degli strati, tarati su rullini veri (calibrate.py), e una stima
di quanto contrasto ha aggiunto il telefono alla foto. I coloranti della carta sono quelli di Endura Premier per tutte.

Uso: python3 Scripts/filmlab/filmlab.py <cartella uscita> [film ...]   (richiede numpy)
"""
import csv
import json
import os
import sys
import numpy as np

# numpy su macOS (Accelerate) segnala falsi "divide by zero" nei prodotti tra matrici
np.seterr(divide="ignore", over="ignore", invalid="ignore")

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "filmdata")
CH = "RGB"
NM = np.arange(400, 701, 10.0)
NM_WIDE = np.arange(400, 741, 5.0)
# Illuminante D65 (CIE), ogni 20 nm
D65 = np.interp(NM, np.arange(400, 701, 20), [82.75, 93.43, 104.86, 117.81, 115.92, 109.35, 104.79,
                104.41, 100.0, 95.79, 90.01, 87.70, 83.70, 80.21, 78.28, 71.61])


def srgb_to_linear(v):
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(v):
    v = np.clip(v, 0, 1)
    return np.where(v <= 0.0031308, v * 12.92, 1.055 * v ** (1 / 2.4) - 0.055)


def read_curves(name):
    out = {}
    with open(os.path.join(DATA, name)) as f:
        rows = csv.reader(line for line in f if not line.startswith("#"))
        next(rows)
        for key, x, y in rows:
            out.setdefault(key, []).append((float(x), float(y)))
    # x crescente, senza doppioni (np.interp lo richiede)
    return {k: np.array(sorted(dict(v).items())) for k, v in out.items()}


def color_matching():
    """CIE 1931, approssimazione analitica di Wyman, Sloan e Shirley (2013)."""
    def g(mu, s1, s2):
        s = np.where(NM < mu, s1, s2)
        return np.exp(-0.5 * ((NM - mu) / s) ** 2)
    x = 1.056 * g(599.8, 37.9, 31.0) + 0.362 * g(442.0, 16.0, 26.7) - 0.065 * g(501.1, 20.4, 26.2)
    y = 0.821 * g(568.8, 46.9, 40.5) + 0.286 * g(530.9, 16.3, 31.1)
    z = 1.217 * g(437.0, 11.8, 36.0) + 0.681 * g(459.0, 26.0, 13.8)
    return np.stack([x, y, z])


def reflectance_basis():
    """Tre riflettanze lisce (rosso, verde, blu) che sommate danno il bianco e viste sotto
    D65 danno i primari sRGB: spettro di un colore = combinazione lineare. Così l'esposizione
    degli strati è una matrice 3×3 e la LUT non ha spigoli. Minimi quadrati con vincoli (ADMM)."""
    xyz_to_rgb = np.array([[3.2406, -1.5372, -0.4986], [-0.9689, 1.8758, 0.0415], [0.0557, -0.2040, 1.0570]])
    w = color_matching() * D65
    to_rgb = xyz_to_rgb @ (w / w[1].sum())
    to_rgb /= to_rgb.sum(1, keepdims=True)          # il bianco piatto dà esattamente (1, 1, 1)
    n = len(NM)
    diff = np.diff(np.eye(n), axis=0)
    P = np.kron(np.eye(3), diff.T @ diff) + 1e-6 * np.eye(3 * n)
    A = np.vstack([np.kron(np.eye(3), to_rgb), np.kron(np.ones((1, 3)), np.eye(n))])
    b = np.concatenate([np.eye(3).ravel(), np.ones(n)])
    A, b = A[:-1], b[:-1]                            # un vincolo è ridondante
    rho = 1.0
    K = np.block([[P + rho * np.eye(3 * n), A.T], [A, np.zeros((len(A), len(A)))]])
    Kinv = np.linalg.pinv(K, rcond=1e-12)
    z, u = np.zeros(3 * n), np.zeros(3 * n)
    for _ in range(4000):
        x = (Kinv @ np.concatenate([rho * (z - u), b]))[:3 * n]
        z = np.clip(x + u, 0, 1)
        u += x - z
    basis = z.reshape(3, n)
    error = np.abs(basis @ to_rgb.T - np.eye(3)).max()
    if error > 0.02:
        raise RuntimeError(f"base spettrale non valida (errore {error:.3f})")
    return basis


def planck(kelvin):
    """Luce di una lampada a incandescenza (corpo nero), scala arbitraria."""
    return (NM / 560) ** -5 / (np.exp(1.4388e7 / (NM * kelvin)) - 1)


def layer_matrix(sensitivity, basis, layers=CH, light=D65):
    """Righe: strati R, G, B. Colonne: sRGB lineare. Bianco → esposizione 1 in ogni strato."""
    m = []
    for c in layers:
        pts = sensitivity[c]
        s = 10 ** np.interp(NM, pts[:, 0], pts[:, 1], left=-9, right=-9)
        m.append(basis @ (s * light))
    m = np.array(m)
    return m / m.sum(1, keepdims=True)


def band(center, width):
    """Filtro di un densitometro, approssimato con una campana normalizzata."""
    g = np.exp(-0.5 * ((NM - center) / width) ** 2)
    return g / g.sum()


# Picchi dei filtri ISO 5-3: Status M per i negativi, Status A per le stampe (forma approssimata)
STATUS_M = {"R": band(640, 15), "G": band(545, 18), "B": band(450, 18)}
STATUS_A = {"R": band(620, 15), "G": band(530, 18), "B": band(440, 18)}


def adapt(xyz_white):
    """Bradford: dal bianco della carta illuminata al D65 di sRGB."""
    m = np.array([[0.8951, 0.2664, -0.1614], [-0.7502, 1.7135, 0.0367], [0.0389, -0.0685, 1.0296]])
    d65 = np.array([0.95047, 1.0, 1.08883])
    return np.linalg.inv(m) @ np.diag((m @ d65) / (m @ xyz_white)) @ m


class Paper:
    """Carta Kodak RA-4: esposizione dei tre strati → coloranti → spettro riflesso → sRGB lineare."""

    def __init__(self, name):
        curves = read_curves(f"{name}_characteristic.csv")
        dyes = read_curves("endura_premier_dye.csv")
        self.sensitivity = read_curves("endura_premier_sensitivity.csv")
        self.dyes = np.stack([np.interp(NM, *dyes[d].T) for d in "CMY"])
        # Densità Status A di ogni colorante: serve a passare dalle curve (densità) ai coloranti
        read = np.array([[self.dyes[k] @ STATUS_A[c] for k in range(3)] for c in CH])
        self.log_h = np.linspace(-3, 0.6, 721)
        density = np.stack([np.interp(self.log_h, curves[c][:, 0], np.maximum.accumulate(curves[c][:, 1]))
                            for c in CH], -1)
        amounts = (density - density[0]) @ np.linalg.inv(read).T
        self.amounts = np.maximum.accumulate(np.maximum(amounts, 0), 0)
        self.neutral = density
        w = color_matching() * D65
        w /= w[1].sum()
        to_rgb = np.array([[3.2406, -1.5372, -0.4986], [-0.9689, 1.8758, 0.0415], [0.0557, -0.2040, 1.0570]])
        self.view = to_rgb @ adapt(w.sum(1)) @ w         # bianco della carta = bianco dello schermo

    def reflect(self, log_h):
        dye = np.stack([np.interp(log_h[..., i], self.log_h, self.amounts[:, i]) for i in range(3)], -1)
        return 10 ** -(dye @ self.dyes) @ self.view.T


def compress_gamut(rgb, knee=0.85):
    """Colori della stampa fuori da sRGB: rientrano dolcemente, senza tagli né salti di tinta."""
    top = np.maximum(rgb.max(-1, keepdims=True), 1e-6)
    d = (top - rgb) / top                                 # 0 = grigio, 1 = bordo di sRGB
    over = np.maximum(d - knee, 0) / (1 - knee)
    return top * (1 - np.where(d > knee, knee + (1 - knee) * np.tanh(over), d))


class Film:
    def __init__(self, name, spec, basis):
        self.name, self.spec, self.estimate = name, spec, spec["estimate"]
        # "taking_light": pellicole per luce artificiale, esposte alla loro temperatura (K)
        light = planck(spec["taking_light"]) if "taking_light" in spec else D65
        self.matrix = layer_matrix(read_curves(f"{name}_sensitivity.csv"), basis, light=light)
        self.curves = read_curves(f"{name}_characteristic.csv")
        self.paper = Paper(spec["paper"])
        self.ref = spec["log_h_ref"]
        self.mid = np.array([self._density(c, self.ref) for c in CH])
        self.printing = self._printing_factors()
        self._expose_paper()
        if self.estimate.get("neutral_highlights"):
            self._balance_highlights()

    def _balance_highlights(self):
        """Rifinisce la pendenza stampata di rosso e blu perché anche un grigio chiaro (60 %) resti
        del colore del grigio medio: pellicola e carta sono progettate per questo."""
        light = np.array([0.6, 0.6, 0.6])
        def cast():
            v = np.log10(self.paper.reflect(self.offset - self.negative(light) * self.printing))
            v = v - np.log10(self.estimate.get("print_balance", [1, 1, 1]))
            return np.array([v[0] - v[1], v[2] - v[1]])
        for _ in range(30):
            f, J = cast(), []
            for i in (0, 2):
                self.printing[i] += 0.01
                J.append((cast() - f) / 0.01)
                self.printing[i] -= 0.01
            self.printing[[0, 2]] -= np.clip(np.linalg.solve(np.array(J).T, f), -0.05, 0.05)

    def _density(self, c, log_h):
        p = self.curves[c]
        # Il blu di Gold ha un piccolo ritorno nel piede: densità mai decrescente
        # "development": contrasto in più di uno sviluppo diverso da quello del datasheet
        return np.interp(log_h, p[:, 0], np.maximum.accumulate(p[:, 1])) * self.estimate.get("development", 1)

    def _printing_factors(self):
        """Le curve sono in Status M, la carta però "vede" il negativo ad altre lunghezze d'onda
        (blu 475, verde 550, rosso 695 nm): rapporto tra le due densità, dagli spettri del datasheet."""
        dye = read_curves(f"{self.name}_dye.csv")
        image = np.interp(NM_WIDE, *dye["neutral"].T) - np.interp(NM_WIDE, *dye["dmin"].T)
        out = []
        for c in CH:
            pts = self.paper.sensitivity[c]
            s = 10 ** np.interp(NM_WIDE, pts[:, 0], pts[:, 1], left=-9, right=-9)
            seen = -np.log10((s * 10 ** -image).sum() / s.sum())
            out.append(seen / (np.interp(NM, NM_WIDE, image) @ STATUS_M[c]))
        # Negativo e carta sono progettati insieme perché i grigi restino neutri a ogni esposizione:
        # la pendenza stampata dei tre strati si pareggia, restano le differenze di piede e spalla
        x = np.linspace(self.ref - 0.9, self.ref + 0.7, 60)
        self.slope = np.array([np.polyfit(x, self._density(c, x), 1)[0] for c in CH])
        return (self.slope * out).mean() / self.slope

    def scene(self, linear):
        """Foto del telefono (sRGB lineare) → luce della scena."""
        # La foto è già "sviluppata" per lo schermo: si toglie il contrasto aggiunto dal telefono
        # e si riaprono le alte luci compresse. Senza, il contrasto della carta si sommerebbe
        k = self.estimate["highlight_expansion"]
        scene = 0.18 * (np.maximum(linear, 0) / 0.18) ** (1 / self.estimate["display_contrast"])
        return scene * (1 - 0.18 * k) / (1 - k * scene)

    def negative(self, scene):
        """Luce della scena (…, 3) → densità del negativo sopra il grigio medio."""
        exposure = np.maximum(scene @ (self.matrix + np.array(self.estimate.get("layer_correction", 0))).T, 0) + 0.001     # luce parassita: niente log(0)
        log_h = np.log10(exposure / 0.181) + self.ref
        d = np.stack([self._density(c, log_h[..., i]) for i, c in enumerate(CH)], -1) - self.mid
        # Effetti interstrato (DIR): ogni strato frena gli altri due. I grigi sono già nelle curve
        # del datasheet, quindi conta solo la differenza tra gli strati
        k = np.array(self.estimate["interlayer"])         # k[i][j]: quanto lo strato j frena lo strato i
        relative = d / self.slope
        return d + self.slope * (relative * k.sum(1) - relative @ k.T)

    def _expose_paper(self):
        """Ingranditore: esposizione e filtri scelti perché il grigio medio esca al 18 %, neutro salvo print_balance."""
        self.offset = np.array([-1.2, -1.2, -1.2])
        # "print_balance": filtri dell'ingranditore (o dello scanner) scelti da chi stampa, 1 = neutro
        target = 0.18 * np.array(self.estimate.get("print_balance", [1, 1, 1]))
        for _ in range(60):                               # Newton su tre incognite
            f = np.log10(self.paper.reflect(self.offset)) - np.log10(target)
            J = np.stack([(np.log10(self.paper.reflect(self.offset + 0.01 * e)) - np.log10(target) - f) / 0.01
                          for e in np.eye(3)], -1)
            self.offset = self.offset - np.clip(np.linalg.solve(J, f), -0.2, 0.2)

    def render(self, srgb):
        return self.photograph(self.scene(srgb_to_linear(srgb)))

    def photograph(self, scene):
        """Scena vera (lineare) → stampa in sRGB: è il percorso da confrontare con una foto su pellicola."""
        log_h = self.offset - self.negative(scene) * self.printing
        # Riflesso della superficie della stampa: alza appena i neri
        glare = self.estimate["glare"]
        return linear_to_srgb(compress_gamut(self.paper.reflect(log_h)) * (1 - glare) + glare)


class ReversalFilm(Film):
    """Diapositiva: la densità cala con la luce e i coloranti si guardano in trasparenza."""

    def __init__(self, name, spec, basis):
        self.name, self.spec, self.estimate = name, spec, spec["estimate"]
        self.matrix = layer_matrix(read_curves(f"{name}_sensitivity.csv"), basis)
        self.curves = read_curves(f"{name}_characteristic.csv")
        self.dyes = np.stack([np.interp(NM, *read_curves(f"{name}_dye.csv")[d].T) for d in "CMY"])
        self.read = np.array([[self.dyes[k] @ STATUS_A[c] for k in range(3)] for c in CH])
        self.dmin = np.array([self.curves[c][:, 1].min() for c in CH])
        w = color_matching() * D65
        w /= w[1].sum()
        to_rgb = np.array([[3.2406, -1.5372, -0.4986], [-0.9689, 1.8758, 0.0415], [0.0557, -0.2040, 1.0570]])
        self.view = to_rgb @ adapt(w.sum(1)) @ w          # base trasparente = bianco dello schermo
        # Esposizione e filtri dello scanner: grigio medio al 18 %, neutro salvo print_balance
        self.ref = np.full(3, float(spec["log_h_ref"]))
        target = np.log10(0.18 * np.array(self.estimate.get("print_balance", [1, 1, 1])))
        for _ in range(60):
            f = np.log10(self._view(self._density_at(self.ref))) - target
            J = np.stack([(np.log10(self._view(self._density_at(self.ref + 0.01 * e))) - target - f) / 0.01
                          for e in np.eye(3)], -1)
            self.ref = self.ref - np.clip(np.linalg.solve(J, f), -0.2, 0.2)
        self.mid = self._density_at(self.ref)
        self.slope = (self._density_at(self.ref + 0.2) - self._density_at(self.ref - 0.2)) / 0.4

    def _density_at(self, log_h):
        return np.stack([np.interp(log_h[..., i], self.curves[c][:, 0], np.minimum.accumulate(self.curves[c][:, 1]))
                         for i, c in enumerate(CH)], -1)

    def _view(self, density):
        dye = np.maximum((density - self.dmin) @ np.linalg.inv(self.read).T, 0)
        return np.maximum(10 ** -(dye @ self.dyes) @ self.view.T, 1e-5)

    def photograph(self, scene):
        exposure = np.maximum(scene @ (self.matrix + np.array(self.estimate.get("layer_correction", 0))).T, 0) + 0.001
        relative = np.log10(exposure / 0.181)
        # Effetti interstrato: agiscono sull'esposizione, così la densità resta dentro la curva misurata
        k = np.array(self.estimate["interlayer"])
        d = self._density_at(self.ref + relative + relative * k.sum(1) - relative @ k.T)
        glare = self.estimate["glare"]
        return linear_to_srgb(compress_gamut(self._view(d)) * (1 - glare) + glare)


class BlackAndWhiteFilm(Film):
    """Uno strato solo, stampato su carta Ilford Multigrade IV con il filtro 2,5."""

    def __init__(self, name, spec, basis):
        self.name, self.spec, self.estimate = name, spec, spec["estimate"]
        # Lo spettrogramma è fatto con una lampada a 2850 K: si toglie il suo spettro
        # e si mette la luce diurna fotografica (5500 K), quella della sensibilità ISO
        light = planck(5500) / planck(2850)
        self.matrix = layer_matrix(read_curves(f"{name}_sensitivity.csv"), basis, "W", light)
        self.curve = read_curves(f"{name}_characteristic.csv")["W"]
        self.paper = read_curves(f"{spec['paper']}_characteristic.csv")["W"]
        self.paper[:, 1] = np.maximum.accumulate(self.paper[:, 1]) - self.paper[:, 1].min()
        self.ref = spec["log_h_ref"]
        x = np.linspace(0, 4.5, 4501)
        self.offset = x[np.abs(self._print(x) - 0.18).argmin()]

    def _print(self, log_h):
        return 10 ** -np.interp(log_h, *self.paper.T)

    def photograph(self, scene):
        log_h = np.log10((np.maximum(scene @ self.matrix.T, 0)[..., 0] + 0.001) / 0.181) + self.ref
        negative = np.interp(log_h, *self.curve.T) - np.interp(self.ref, *self.curve.T)
        glare = self.estimate["glare"]
        grey = linear_to_srgb(self._print(self.offset - negative) * (1 - glare) + glare)
        return np.repeat(grey[..., None], 3, -1)


KINDS = {"negative": Film, "reversal": ReversalFilm, "bw": BlackAndWhiteFilm}


def build(film, path, n=64):
    g = np.linspace(0, 1, n)
    b, gr, r = np.meshgrid(g, g, g, indexing="ij")    # .dat: rosso più veloce, poi verde, poi blu
    lut = film.render(np.stack([r, gr, b], -1))
    with open(path, "wb") as f:
        f.write(np.array(n, "<u4").tobytes() + np.round(lut * 65535).astype("<u2").tobytes())


def load_films(names=None):
    with open(os.path.join(HERE, "films.json")) as f:
        specs = json.load(f)
    basis = reflectance_basis()
    return [KINDS[s.get("type", "negative")](n, s, basis) for n, s in specs.items() if not names or n in names]


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    os.makedirs(sys.argv[1], exist_ok=True)
    for film in load_films(sys.argv[2:]):
        out = os.path.join(sys.argv[1], film.name + ".dat")
        build(film, out)
        print(film.name, "→", out)
        print("  strati (righe R G B):", np.round(film.matrix, 3).tolist(), " stampa:", np.round(getattr(film, "printing", 1), 3).tolist())
        ramp = np.repeat(np.linspace(0, 1, 6)[:, None], 3, 1)
        print("  grigi:", np.round(film.render(ramp) * 255).astype(int).tolist())
