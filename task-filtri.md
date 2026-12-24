# Filtri: pulizia del catalogo e pellicole reali

Obiettivo: meno filtri ma tutti diversi tra loro, e una famiglia nuova di **emulazioni vere**
delle pellicole più famose (Gold, Portra, Ektar, Superia, Tri-X, HP5…), costruite da dati
misurati e non a occhio.

Analisi fatta il 20/12/2026 su `FilmLook.all` (63 filtri), sulle LUT `.dat` del bundle e sui
tratti misurati in `FilmCatalog.entries`. Script di misura: vedi §6 (da portare in `Scripts/`).

---

## 1. Cosa c'è oggi

| Famiglia | Filtri | Come è fatto | Peso |
|---|---|---|---|
| Base | 7 | Gold 200, Portra 800, Cine 800T: LUT. Ektar, Portra 400, Velvia, HP5: **non sono emulazioni**, solo `CIColorControls` + temperatura (il "look di riserva" scelto in FC1) | 3 LUT |
| Sicilian Mood | 10 | LUT 64³ + grana 0,18 | ~31 MB |
| Film | 10 | LUT 64³ + tone mapper "Film" applicato **due volte** + grana | ~31 MB |
| Expired | 16 + BW + Sepia | LUT 64³ + grana | ~56 MB |
| Cinematic | 17 | LUT 64³ + grana | ~53 MB |

Le 56 LUT pesano ~170 MB (64³ × Float32 = 3,1 MB l'una): quasi tutto il bundle.

### 1.1 Cosa risulta dalla misura

Distanza media RGB tra le LUT (su 17³ punti, in livelli /255) e asse dei grigi:

- **Sicilian Mood**: stessa curva dei grigi per 1, 7, 9 (cambia solo la saturazione).
  Quasi uguali: 3 ≈ 5 (5,2), 6 ≈ 8 (6,3), 1 ≈ 10 (7,1), 1 ≈ 9 (solo saturazione −8%).
  Tutte tranne la 4 hanno nero ~20–27 e bianco ~210–223: la famiglia è in pratica una sola
  ricetta "calda e sbiadita" con piccole varianti.
- **Film**: è la famiglia più debole. Contrasto misurato **0,55–0,68** (le altre 0,75–1,1),
  bianco a 220, grigio medio portato da 128 a 160–180: foto slavate. Gruppi quasi identici:
  {1, 4, 5} (5,9–9,0), {3, 7} (8,2), {2, 8, 10} (stesso asse dei grigi). Film 9 è quasi B/N
  (saturazione 0,06) ma non è dichiarato tale. Parte della piattezza viene dal tone mapper
  applicato due volte (`FilmLook.apply`, ramo `.filmLUT`).
- **Expired**: coppie vicine 1 ≈ 2 (7,5), 3 ≈ 13 (7,1), 9 ≈ 15 (7,8), 8 ≈ 11/12 (9,8),
  9 ≈ 14 (10,2). Expired 4 e 15 hanno lo stesso nero e lo stesso bianco.
- **Cinematic**: 1, 3, 9 hanno la stessa curva dei grigi (131/130/144 a metà scala);
  {7, 11, 13} entro 9,4; 1 ≈ 12 (10,0). Ci sono **tre** B/N (15, 17 e 16 quasi B/N),
  oltre a HP5, Expired BW e Film 9: sei bianco e nero in tutto.
- **Base**: Ektar/Portra 400/Velvia sono la stessa operazione con numeri diversi; HP5 ha
  una vignetta incorporata (il "contrasto 0" del catalogo era un difetto della vignetta sulle
  immagini strette, corretto il 20/12/2026: ora misura 1,02). Nessuno dei sette
  riproduce davvero la pellicola di cui porta il nome.

---

## 2. Cosa tenere e cosa togliere (proposta)

Nella tabella i numeri sono gli **id** (per gli Expired diversi dal nome mostrato, che è
rinumerato: l'id "Expired 11" si vede come "Expired 10"; i fogli mostrano entrambi).

Criterio: si toglie un filtro se ce n'è un altro della stessa famiglia a distanza < ~10/255
o con la stessa curva e solo la saturazione diversa. Il sostituto è il più vicino, e va in
`FilterCatalog.removedIDs` (le modifiche salvate si riaprono col sostituto, come Expired 7).

**Da confermare a occhio** su 5–6 foto vere (pelle, cielo, notte, interni) prima di togliere:
la misura dice cosa è simile, non cosa piace.

| Famiglia | Tenere | Togliere → sostituto |
|---|---|---|
| Sicilian Mood (10 → 5) | 1, 2, 4, 6, 7 | 3 → 1, 5 → 1, 9 → 1, 10 → 1, 8 → 6 |
| Film (10 → 5) | 1, 2, 3, 6, 9 | 4 → 1, 5 → 1, 7 → 3, 8 → 2, 10 → 2 |
| Expired (18 → 12) | 1, 3, 4, 5, 6, 8, 9, 10, 16, 17, BW, Sepia | 2 → 1, 13 → 3, 14 → 9, 15 → 9, 11 → 8, 12 → 8 |
| Cinematic (17 → 13) | 1–10, 14, 15, 16 | 11 → 7, 12 → 1, 13 → 1, 17 → 15 |
| Base | tutti, ma da rifare come emulazioni (§3) | — |

Risultato: **63 → 42 filtri**, 20 LUT in meno.

✅ **Applicata il 20/12/2026** (confermata sui fogli di confronto): bundle Debug da ~197 a ~136 MB.
I nomi mostrati sono rinumerati di seguito in ogni famiglia (es. l'id "Film 6" si vede come
"Film 4"); gli id e le modifiche salvate restano validi tramite `FilterCatalog.removedIDs`.

Altre decisioni sui filtri tenuti:
- **Film**: provare il tone mapper una volta sola invece di due. Cambia il look (più
  contrasto, meno slavato): va visto e deciso, non fatto in silenzio.
- **Film 9** e gli altri B/N: dichiarati nel nome ("B&W") il 24/12/2026.
- **Rinumerare** i nomi mostrati dopo la pulizia (come già fatto per Expired), gli id restano.

### 2.1 Cartella Retro (24/12/2026): 42 → 54 filtri

12 LUT scelte tra le 1002 del pacchetto "Film LUTs Video Filter Bundle" di LYLYCREATES, acquistato (è anche
l'origine di Cinematic e Sicilian Mood: conservare le condizioni che permettono l'uso in un'app). Lo stile forte
non è un difetto: scartate solo le LUT con gradini o inversioni di tono peggiori del peggior filtro dell'app (58)
e quelle quasi uguali a un filtro già presente (89). Nomi nuovi, senza marchi né titoli di film.

| Filtro | LUT di origine | Carattere |
|---|---|---|
| Retro Airy | Wedding 12 Kiss Me | chiaro e luminoso |
| Retro Pastel | Sailor Anime 4 | pastello, arancioni e azzurri |
| Retro Honey | Moonrise Kingdom 2 Soft | giallo dorato, sbiadito |
| Retro Blush | Super 8 13 | cielo rosato, ombre verdi |
| Retro Lagoon | Retro 60s 2 | cielo turchese, resto naturale |
| Retro Sunset | Retro 70s 3 | ombre rosse, cielo verde acqua |
| Retro Miami | Retro 90s 16 | rosa e lilla |
| Retro Flash | Flash Film 19 | verdi accesi, da usa e getta |
| Retro Cobalt | Cinestill 19 | blu profondi, tono freddo |
| Retro Shadow | Dark Feed 15 | scuro e drammatico |
| Retro Booth | Photobooth 2 | seppia contrastato |
| Retro Neon | Cyberpunk 12 Fade | magenta e ciano, il più forte |

Due LUT ritoccate rispetto all'originale: Honey ricampionata da 16³ a 32³ (ΔE medio 0,07), Neon ammorbidita
per togliere un piccolo ritorno di tono sul cielo (ΔE medio 0,7).

Riserve: Dark Academia 20, Old Money 8. Ancora da provare su ritratti veri.

---

## 3. Pellicole reali: come costruirle

### 3.1 Da dove si parte: l'immagine dell'iPhone non è un negativo

La fotocamera e l'editor danno un'immagine già "sviluppata" da Apple (sRGB/P3, curva e
nitidezza applicate). Un'emulazione seria deve:

1. **Riportare l'immagine in luce lineare di scena** (stimata): togliere la curva sRGB e
   una curva "Apple" media (misurata una volta con una scala di grigi fotografata).
2. **Esporre il negativo**: trasformare l'RGB della fotocamera nelle tre esposizioni degli
   strati della pellicola (matrice 3×3 di *crosstalk*, ricavata dalle curve di sensibilità
   spettrale della pellicola e dagli spettri di una ColorChecker).
3. **Curva caratteristica** (D-log E) di ogni strato: piede, spalla, pendenza (gamma) dai
   dati tecnici. Qui nascono latitudine, ombre e luci "morbide" del negativo.
4. **Stampa / scansione**: inversione del negativo con la curva di uno scanner da
   laboratorio (stile Frontier/Noritsu) o di una carta da stampa. È qui che si decide gran
   parte del "look" (Portra pastello, Gold caldo e saturo, Ektar contrastato): i datasheet
   non lo dicono, va tarato sulle scansioni vere (§3.3).
5. **Ritorno in sRGB** e **cottura in una LUT** 33³ o 64³: a runtime resta una `CIColorCube`,
   come oggi.

Gli effetti **spaziali** non stanno in una LUT e vanno in codice, per pellicola:
- **Grana** legata agli ISO e alla luminosità (più nei mezzitoni, meno nelle luci; un po'
  di grana colorata per il colore, solo luminanza per il B/N), dimensione dal valore
  di granularità RMS del datasheet, scalata con l'export come già fa `FilmGrainOptions`.
- **Halation** (alone rosso attorno alle luci forti): indispensabile per CineStill 800T
  (pellicola cinema senza strato anti-alone), lieve per le altre.
- Un filo di **morbidezza/bloom** nelle luci.

### 3.2 Fonti dei dati

- **Datasheet ufficiali** di Kodak, Fujifilm, Ilford: curve caratteristiche, sensibilità
  spettrale, densità dei coloranti, granularità RMS. Sono pubblici; vanno digitalizzati
  (es. con WebPlotDigitizer) in CSV dentro `Scripts/filmdata/`.
- **Scansioni di riferimento proprie** (§3.3): l'unico modo per tarare il passo 4.
- Progetti open source di simulazione spettrale delle pellicole (es. *agx-emulsion*) si
  possono studiare e usare **solo come strumento offline** per generare LUT, dopo aver letto
  la licenza (molti sono GPL: il codice non può entrare nell'app).
- **Da non usare**: pacchetti di LUT "film" scaricati da internet di provenienza incerta
  (spesso derivati da prodotti commerciali) e preset di altre app.

### 3.3 Taratura con rullini veri

Per ogni pellicola: un rullino con la stessa serie di scene, fotografate **anche con
l'iPhone** dallo stesso punto:
- ColorChecker + cartoncino grigio, a luce di giorno e in tungsteno (per CineStill);
- scala di esposizioni −2 / 0 / +2 / +4 stop (latitudine);
- pelle chiara, media, scura; cielo; verde; una notte con luci (halation).

Stesso laboratorio e stesso scanner per tutti i rullini, con istruzioni di **non correggere**
colore e densità (o con correzione fissa dichiarata). Si adattano i parametri del modello
finché la differenza media sulla ColorChecker è **ΔE2000 < 4** e la scala dei grigi segue
quella del negativo. Costo indicativo: pellicola + sviluppo + scansione, un rullino per
pellicola.

### 3.4 Quali pellicole (in ordine di priorità)

| # | Pellicola | Carattere da ottenere | Note |
|---|---|---|---|
| 1 | Kodak Gold 200 | caldo, gialli e rossi saturi, ombre morbide | sostituisce la LUT attuale |
| 2 | Kodak Portra 400 | pelle naturale, pastello, enorme latitudine | sostituisce il look di riserva |
| 3 | Kodak Ultramax 400 | caldo e contrastato, più grana di Gold | nuova |
| 4 | Kodak Ektar 100 | saturazione alta, blu profondi, grana finissima | sostituisce il look di riserva |
| 5 | Fuji Superia 400 / C200 | verdi e ciano freddi, magenta nelle ombre | nuova |
| 6 | CineStill 800T | tungsteno, freddo di giorno, **halation rossa** | sostituisce la LUT attuale |
| 7 | Kodak Portra 160 / 800 | 160 più pulita, 800 più calda e granulosa | 800 sostituisce la LUT attuale |
| 8 | Kodak Tri-X 400 | B/N contrastato, grana visibile | nuova |
| 9 | Ilford HP5 Plus | B/N più morbido di Tri-X | sostituisce il look di riserva (senza vignetta) |
| 10 | Fuji Velvia 50 / Provia 100F | diapositiva: contrasto alto, poca latitudine | Velvia sostituisce il look di riserva |
| 11 | Kodak ColorPlus 200 | economica, calda, un po' slavata | nuova |
| 12 | Kodak Gold 100 / Kodachrome 64 | storiche, fuori produzione | solo da scansioni di archivio e dati d'epoca, o da Gold 200 con grana più fine: da decidere |

Le pellicole fuori produzione (Gold 100, Kodachrome, Fuji Pro 400H) non si possono tarare con
rullini freschi: o si usano rullini scaduti (e il risultato è "scaduto"), o si dichiarano
"ispirate a".

### 3.5 Nomi e marchi (decisione da prendere)

Kodak, Fuji, Ilford, CineStill **e anche** Portra, Ektar, Gold, Velvia, Tri-X, Superia sono
marchi. Oggi l'app mostra già "Portra 400", "Ektar", "Velvia 100" (FC6 ha tolto solo i nomi
delle aziende). Rischio in revisione App Store (proprietà intellettuale) e con i titolari.
Opzioni:
- **A (consigliata)**: nomi propri + sigla ("Golden 200", "P400", "Mono 400"…) e nessun
  marchio in UI, metadati o screenshot dell'App Store;
- **B**: nomi delle pellicole senza azienda, come oggi (rischio basso ma non nullo);
- **C**: licenza dai titolari.

---

## 4. Come entra nel codice

- Nuova ricetta in `FilmLook.Recipe`, per esempio
  `.emulation(file: String, grain: FilmGrainProfile, halation: HalationProfile?)`:
  LUT generata + grana per pellicola + halation, sempre su CIImage (camera, editor, video).
  Nel video la grana resta animata e l'halation uguale alla foto.
- Nuova categoria `FilterCategory.film35` (o simile) in prima pagina della barra, con le
  emulazioni; le 7 "base" attuali spariscono dalla prima pagina.
- **Id**: le emulazioni hanno id nuovi (es. `"Emu Gold 200"`), e gli id vecchi
  (`"KodakGold200"`, `"KodakPortra400"`…) vanno in `removedIDs` verso la nuova versione.
  Alternativa: tenere gli id e cambiare la ricetta (le modifiche salvate si riaprono col look
  nuovo). Decisione da prendere; il JPEG già salvato non cambia in nessun caso.
- `FilmCatalog.entries` con i tratti misurati, miniatura in `Assets.xcassets`, voce in
  `FilterCatalog.all` (procedura in `CLAUDE.md`, "Aggiungere un filtro").
- Il Rullino automatico (`AutoRoll`) usa i tratti: controllare che proponga le pellicole nuove.

---

## 5. Task

### Fase A — Pulizia del catalogo
- [x] Script di misura in `Scripts/lut_similarity.py` (distanze tra LUT, cluster,
      asse dei grigi); l'output è in §6.
- [x] Fogli di confronto (`FilterComparisonSheetTests`, 20/12/2026): un JPEG per famiglia
      (una riga per filtro, una colonna per foto, l'originale in cima) e uno per foto con tutti
      i 63 filtri. I filtri proposti per la rimozione hanno l'etichetta rossa col sostituto.
      Grana sostituita dalla media (si confronta il colore). Gira solo se si chiede:
      ```bash
      TEST_RUNNER_FILTER_SHEET_OUTPUT="$PWD/build/filter-sheets" \
      TEST_RUNNER_FILTER_SHEET_INPUT="<cartella con le proprie foto>" \
      xcodebuild test -project "Simple Camera.xcodeproj" -scheme "Simple Camera" \
        -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
        -only-testing:"Simple CameraTests/FilterComparisonSheetTests"
      ```
      Prima uscita in `build/filter-sheets/` con le 6 foto di esempio del simulatore
      (paesaggi e fiori: **mancano pelle, notte e interni**, da rifare con foto proprie).
      A colpo d'occhio confermano i gruppi misurati: Sicilian 1/3/5/9/10, Film 1/4/5,
      Film 3/7, Film 2/8/10 sono quasi indistinguibili.
- [x] Lista finale di §2 confermata sui fogli (20/12/2026).
- [x] Tolti i 20 filtri: LUT, miniatura, `FilmLook.all`, `FilterCatalog.all` (numeri tenuti in
      `FilterCatalog.sicilianMoodNumbers`/`filmNumbers`/`expiredNumbers`/`cinematicNumbers`),
      `FilmCatalog.entries`; ognuno in `FilterCatalog.removedIDs` col sostituto.
- [x] Test: ogni id tolto si apre col sostituto in catalogo, ricetta, indice della fotocamera e
      stato dell'editor (`FilterCatalogTests`, un caso per id); LUT tolte assenti dal bundle;
      nomi mostrati numerati senza buchi. Tutti i test passano.
- [ ] Prova a mano nel simulatore/iPhone: barra filtri dell'editor foto e video, fotocamera,
      apertura di una foto salvata con un filtro tolto.
- [x] Film: tolto del tutto il tone mapper (21/12/2026), scelto sul confronto 2 volte / 1 volta /
      solo LUT. Contrasto misurato da 0,55–0,68 a 0,79–0,94; i filtri Film usano ora la ricetta
      `.lut` come gli altri. Le modifiche già salvate con un Film si riaprono col look nuovo.
- [x] Film 9 si vede come "Film B&W", Cinematic 15 e 16 come "Cinematic B&W 1" e "2" (24/12/2026). Il Rullino
      automatico li trattava già come B/N.

### Fase B — LUT più leggere
- [x] LUT senza perdita (21/12/2026): i valori erano già a 8 bit salvati in Float32.
      `Scripts/pack_lut.py` li riscrive in `UInt8` (36 LUT) o `UInt16` (Film 9 e Gold 200);
      `LUTLoader` riconosce il formato dalla lunghezza. Da 117 a 30 MB, differenza massima
      0,002/255; bundle Debug da 136 a 53 MB.
- [x] LUT 33³ scartate: errore medio 0,2–0,9/255, ma fino a 29/255 su Cinematic 2 e 8.

### Fase C — Laboratorio delle pellicole (offline, in `Scripts/`)
- [ ] Decidere nomi e marchi (§3.5).
- [x] `Scripts/filmlab/filmlab.py` (21/12/2026): sRGB → luce lineare → esposizione dei tre strati →
      curve caratteristiche → scansione → stampa → sRGB; scrive direttamente il `.dat` a 16 bit.
      LUT 64³ contro modello esatto: errore massimo sotto 1/255.
- [x] Datasheet di Gold 200 (E-7022, 06/2023) e Portra 400 (E-4050, 01/2025) in
      `Scripts/filmdata/*.csv`, estratti dai tracciati vettoriali dei PDF (`pdf_paths.py`).
- [ ] Datasheet di Ultramax 400.
- [ ] Misurare la curva "Apple" (scala di grigi fotografata con iPhone) per il passo 1.
- [x] Gold 200 e Portra 400 **nell'app dal 21/12/2026**, stessi id e nomi: le modifiche salvate si
      riaprono col look nuovo. Grana 0,12 e 0,10.
- [x] Seconda versione (21/12/2026): la stampa non è più a occhio. Il negativo passa sulla carta Kodak
      misurata: curve di Endura Premier (E-4070) per Gold e di Portra Endura (E-4021) per Portra,
      sensibilità e coloranti di Endura Premier per entrambe. Dallo spettro della stampa si ricava sRGB.
      Pareggiata la pendenza dei tre strati, perché i grigi restino neutri.
- [x] Terza versione (21/12/2026): taratura su un rullino vero, `Scripts/filmlab/calibrate.py`. Riferimento:
      ColorChecker su Portra 400 fresca a cinque esposizioni, scansione di laboratorio, trovata online
      (`Scripts/filmdata/portra400_colorchecker_scan.csv`: solo i valori misurati, non le foto).
      Grigi: scarto 1,5 L già senza taratura. Colori: errore 67,8 → 11,4 (19,9 sui tasselli esclusi dalla
      taratura); tinta 9° → 6°. Il Portra vero porta il cielo al ciano (−23°) e gli arancioni al rosso.
      Gold 200 usa la stessa taratura: nessuna ColorChecker pubblica trovata, quindi **non è verificato**.
      Resta stimato il contrasto aggiunto dal telefono (1,45) e le alte luci.
- [x] Gold 200, quarta versione (21/12/2026): stampa sulle curve di Portra Endura come Portra (l'unica catena
      verificata su una scansione vera; Endura Premier chiudeva troppo le ombre) e stampa più calda
      (`print_balance` in `films.json`). Il calore è una scelta di gusto, vicina al preset Lightroom
      "Kodak Gold 200 Sunset" di chi sviluppa l'app; blu spenti e velo del preset non sono copiati.
- [x] Ektar 100, Portra 800, Cine 800T, Velvia 100 e HP5 dai datasheet (21/12/2026): sostituiscono le ricette
      Core Image (scelta FC1 superata) e le due vecchie LUT. Ektar e Portra 800 tarate su rullini veri con
      ColorChecker (album di "ezwal"); su Ektar l'errore scende anche sui tasselli esclusi (19,5 → 16,7), su
      Portra 800 no (18,9 → 20,3): lì la taratura corregge soprattutto la saturazione. Cine 800T = Vision3 500T
      stampata un po' fredda, contrasto +15 % per lo sviluppo C-41 (stime). Velvia: diapositiva, effetto
      interstrato 0,08 stimato. HP5: carta Multigrade IV filtro 2,5; via seppia e vignettatura.
- [ ] Limite comune ai tre rullini misurati: la pelle chiara esce meno satura del vero (×0,68–0,76).
- [x] Halation di Cine 800T (21/12/2026): `CIImage.halation()` in `CameraFilmLook.swift`, prima della LUT, su luce
      lineare; raggio relativo all'immagine (uguale in anteprima, export e video). Intensità e colore sono stime a occhio.
- [ ] Provarla su iPhone di notte: resa e fluidità dell'anteprima e del video.
- [ ] Verificare Gold 200 su una scansione vera (tabella colori o stessa scena anche in digitale).

### Fase D — Rullini di riferimento
- [ ] Scattare la serie di §3.3 con Gold 200, Portra 400, Ultramax 400, Ektar 100
      (+ iPhone dallo stesso punto); stesso laboratorio, scansioni senza correzione.
- [ ] Tarare il modello fino a ΔE2000 medio < 4 sulla ColorChecker; salvare i valori in
      `Scripts/filmdata/`.
- [ ] Poi Superia/C200, CineStill 800T (con luci di notte), Tri-X, HP5, Velvia, Portra 160/800,
      ColorPlus.

### Fase E — Nell'app
- [x] Grana per luminosità, con parte di colore e misura legata alla quantità, animata nei video: fatta il
      22/12/2026 in `FilmGrain`, per tutti i filtri (senza ricetta `.emulation`).
- [ ] Ricetta `.emulation` in `FilmLook` con `FilmGrainProfile` (ISO, dimensione, grana
      colore/luminanza, dipendenza dalla luminosità) e `HalationProfile`.
- [ ] Test: grana più fine a ISO bassi, halation solo attorno alle luci, video = foto
      senza grana, stesso look in camera/editor/video (`FramePipelineTests`).
- [ ] Categoria nuova nella barra, id nuovi e `removedIDs` per le 7 base.
- [ ] Tratti in `FilmCatalog.entries`, miniature, nomi localizzati, VoiceOver.
- [ ] Prova su iPhone: camera, scatto, editor, video, export P3 (checklist §12.4 di
      `PHOTO_EDITOR_REFACTORING.md`).
- [ ] Aggiornare `CLAUDE.md` (come funzionano i filtri, come si genera una pellicola).

---

## 6. Dati della misura (20/12/2026)

Coppie più vicine (distanza media RGB, livelli /255):

```
 5.2  Sicilian 3 ~ 5      7.1  Expired 3 ~ 13     8.6  Cinematic 11 ~ 13
 5.9  Film 1 ~ 4          7.1  Sicilian 1 ~ 10    9.0  Film 1 ~ 5
 6.3  Sicilian 6 ~ 8      7.5  Expired 1 ~ 2      9.1  Cinematic 7 ~ 11
 6.7  Film 4 ~ 5          7.7  Cinematic 1 ~ 13   9.8  Expired 8 ~ 11, 8 ~ 12
 7.0  Film 3 ~ 4          7.8  Expired 9 ~ 15    10.0  Cinematic 1 ~ 12
 8.2  Film 3 ~ 7          8.3  Film 1 ~ 3        10.2  Expired 9 ~ 14
```

Asse dei grigi (ingresso 0,25 / 0,50 / 0,75 → uscita R G B), estratto:

```
Film 2        107 103 104 | 181 172 175 | 214 211 206   (grigio medio +50: slavato)
Film 1        100  96  93 | 163 159 156 | 193 193 191
Sicilian 1     88  80  67 | 148 140 127 | 186 179 169
Sicilian 9     87  79  68 | 147 139 126 | 187 180 170   (= Sicilian 1)
Cinematic 1    58  65  71 | 131 130 144 | 183 179 193
Cinematic 9    58  65  73 | 131 130 144 | 184 178 192   (= Cinematic 1)
Gold 200       70  63  59 | 139 129 116 | 189 178 162
Portra 800     84  78  64 | 143 137 125 | 188 179 172
```
