# Refactoring editor foto — cosa sistemare

Analisi di `PhotoEditViewController.swift` (5.356 righe) e dei file collegati
(barre, slider, grana, filtri, preloader, integrazione con la Home), 19/12/2026.
I riferimenti `file:riga` sono allo stato del commit `863d027`.

Legenda priorità: **P0** bug visibile all'utente o perdita di dati · **P1** qualità/performance
che si nota · **P2** pulizia e manutenibilità.

---

## 1. Sintesi

L'editor funziona, ma ha cinque problemi strutturali:

1. **Nessuna pipeline unica.** Ogni effetto fa `UIImage → CIImage → render → CGImage → UIImage`.
   Uno scatto con filtro + esposizione + fade + blur + vignetta + grana fa **6–8 render completi**
   e altrettante immagini in memoria, sul **main thread**.
2. **Anteprima ≠ foto salvata.** La grana viene scalata nel verso sbagliato all'export, la
   foto salvata perde profilo colore P3 ed EXIF, e lo stato salvato può divergere dall'immagine.
3. **Stato sparso.** ~20 variabili (`brightness`, `exposure`, `filmGrainSize`, `smartVintageLook`…)
   lette/scritte a mano in 5 punti diversi (load ×2, save, reset, hasUnsavedChanges): ognuno
   ne dimentica qualcuna.
4. **Filtri incoerenti tra foto, camera e video** (§12) e **fluidità** limitata da resize e
   render ripetuti sul main thread e da ~230 MB di LUT sempre in memoria (§13).
5. **Molto codice morto.** Almeno un terzo del file (percorsi Metal/preloader mai usati,
   modalità "Strumenti" nascosta, premium/pubblicità, vecchia grana) più ~6 file vuoti o inutili.

La fotocamera ha già risolto lo stesso problema con `FramePipeline` + `CameraFilmLook`
(grafo `CIImage` puro, un solo render). L'editor dovrebbe usare la stessa architettura.

---

## 2. Bug da correggere subito (P0)

| # | Problema | Dove | Effetto |
|---|----------|------|---------|
| B1 | ✅ **Grana all'export più fine dell'anteprima.** All'export la dimensione veniva divisa per il fattore di risoluzione (giusto), ma `CleanGrainConfig` limita `size` a 0,38…0,75 *dopo* la divisione, quindi lo scaling si perdeva (a 48 MP il valore finiva sempre a 0,38). **Corretto:** nuovo `pixelScale` non limitato (`noiseScale = pixelScale / size`, anche il blur di pulizia scala), usato dall'editor in esportazione. | `PhotoEditViewController.swift`, `FilmGrainAssets.swift` | Su una foto 12–48 MP la grana salvata era più fine di quella vista in anteprima. |
| B2 | ✅ **Slider "Alte luci" con scala sbagliata.** `CIHighlightShadowAdjust.inputHighlightAmount` vale 1.0 = nessun effetto, 0 = recupero massimo. Il codice usa 0 come neutro. Appena le ombre (anche quelle del Vintage) sono ≠ 0, il filtro parte con `highlights = 0` → alte luci schiacciate al massimo; spostare lo slider verso 1 *riduce* l'effetto. | `:1041`, `HighlightsIntensityBarView.swift:64` | Comportamento invertito e "salto" di tono quando si attiva il Vintage. |
| B3 | ✅ **Selezione filtro persa.** Il binding della barra aggiorna `selectedFilterIndex` *prima* di `onFilterSelected`; poi il debounce di 0,3 s o il lock `isFilterOperationInProgress` fanno `return`. | `:3914`, `:3925` | Tocchi rapidi: la barra mostra il filtro nuovo, l'immagine resta col vecchio, e al salvataggio viene salvato il filtro nuovo senza che l'utente l'abbia visto. |
| B4 | ✅ **"Scarta modifiche" non scarta.** `saveCurrentEdits()` viene chiamato anche quando si tocca *Vintage* o *Strumenti*, cioè durante l'editing. | `:4137`, `:4167` | Se poi l'utente sceglie "Scarta", i parametri restano in `UserDefaults`: alla riapertura l'editor mostra modifiche che non erano state salvate e che non corrispondono al JPEG. |
| B5 | ✅ **Reset non azzera la grana.** `resetToOriginal()` azzera tutto tranne `filmGrainIntensity` e `filmGrainSize`. | `:1534` | Dopo "reset" la grana resta applicata al refresh successivo. |
| B6 | ✅ **Race durante il trascinamento.** `refreshCurrentImageSafely()` legge lo stato del controller da una coda in background mentre il main thread lo modifica, e i risultati non hanno un ID: un frame vecchio può arrivare dopo uno nuovo. | `:1217`, `:3602` | Immagine che "torna indietro" a fine slider; possibili crash (accessi non sincronizzati a proprietà Swift). |
| B7 | ✅ **Dimensione grana fuori range.** Default `filmGrainSize = 1.0`, ma lo slider va da 0.38 a 0.75 (invertito con `1.13 - x`) e il processore limita a 0.75. | `:85`, `FilmGrainControlsView.swift:187-190` | Alla prima apertura lo slider "Dimensione" ha il pallino fuori scala; il valore salvato (1.0) non è quello usato (0.75). |
| B8 | **Riconoscimento "foto già modificata" sbagliato** (percorso galleria): due foto sono considerate la stessa se hanno larghezza/altezza entro 10 pt. Tutte le foto iPhone hanno le stesse dimensioni → si caricherebbe l'*originale di un'altra foto*. Oggi `openPhotoEditFromGallery` non ha chiamanti, quindi il bug è dormiente: va rimosso il codice, non riattivato. | `HomeViewController.swift:2950-3020` | — |

---

## 3. Risoluzione e qualità dell'output (P1)

- **R1 — Anteprima a 3 MP ricalcolata ad ogni tocco.** `getCleanBaseImageForEditing()` ridimensiona
  l'originale (anche 48 MP) con `UIGraphicsBeginImageContext` **ad ogni refresh**, cioè ad ogni
  tick di slider e ad ogni filtro (`:766`). È probabilmente la causa principale del lag.
  → Calcolare l'immagine di anteprima **una volta** all'apertura e tenerla come `CIImage`.
- **R2 — Soglia in punti, non pixel.** `maxEditingPixels` confronta `image.size` (punti): con immagini
  con `scale > 1` la soglia è sbagliata (`:220`). Usare `cgImage.width/height`.
- **R3 — Anteprima troppo piccola per lo zoom 5×.** 2048×1536 su schermi da 1320×2868 px va bene a
  schermo intero ma è sgranata già a 2× di zoom. → Rendere l'anteprima alla risoluzione dello
  schermo (MTKView come `CameraPreviewView`) e ri-renderizzare la regione visibile quando si zooma.
- **R4 — Originale a piena risoluzione sempre in RAM.** `originalImage` (48 MP ≈ 190 MB decodificati)
  resta in memoria per tutta la sessione, più eventuali copie intermedie. → Aprire il file con
  `CGImageSource`: miniatura per l'anteprima (`kCGImageSourceCreateThumbnailAtIndex`), immagine
  intera solo all'export.
- **R5 — Perdita del colore P3.** `UIGraphicsBeginImageContextWithOptions` (resize,
  `optimizedForSaving`) e `createCGImage` senza colorspace producono sRGB 8 bit: le foto iPhone
  (Display P3) perdono saturazione nei rossi/verdi. → Render con `CIContext` in
  `CGColorSpace.displayP3` e export con `ciContext.heifRepresentation`/`jpegRepresentation`.
- **R6 — Perdita di EXIF/GPS/data.** `UIImage.jpegData` scarta tutti i metadati
  (`HomeViewController.swift:2604`). → Scrivere con `CGImageDestination` copiando le proprietà
  dell'originale (orientamento normalizzato a 1).
- **R7 — Doppia compressione.** L'originale viene salvato come JPEG 0,95 (`:2623`), l'editata viene
  ricompressa a 0,95 nella Home. Ogni riapertura+salvataggio parte dall'originale (bene), ma il file
  `original_` è già una ricompressione del file d'importazione (0,98). → Copiare il file sorgente
  byte per byte come originale invece di ricodificarlo.
- **R8 — Export sul main thread.** `saveInApp` fa l'intera pipeline a piena risoluzione e
  la Home codifica il JPEG, tutto sul main thread: UI bloccata per 1–3 s su 48 MP, rischio di
  watchdog. → Export asincrono con indicatore, come `PhotoCaptureProcessor` in fotocamera.
- **R9 — Effetti non proporzionati alla risoluzione.** Blur e grana vengono scalati a mano solo in
  export; vignetta usa `minSide` (ok); la grana *incorporata* nei filtri LUT (Sicilian Mood,
  Gold, Portra…) usa `CIRandomGenerator` senza scala → all'export è più fine che in anteprima.
  → Tutti i parametri spaziali espressi in frazione del lato corto dell'immagine.
- **R10 — Orientamento.** Ogni passo propaga `imageOrientation` a mano e `FilterManager.applyCIFilter`
  lo ricava dalle `properties`. Da verificare con test su foto `.right`/`.leftMirrored`;
  meglio normalizzare **una volta** all'apertura (`oriented(.fromEXIF)`) e lavorare sempre `.up`.

---

## 4. Pipeline di rendering e performance (P1)

- **P1 — Una sola catena `CIImage`.** Oggi: `applyToneAdjustments` → render, filtro LUT → render
  (dentro la classe del filtro, con un **nuovo `CIContext` ogni volta**), fade → render,
  lift → render, blur → render, vignetta → render, grana → render. Con intensità ≠ 1,
  `FilterManager.blendImages` crea un altro `CIContext()`.
  → Un `PhotoEditRenderer` che costruisce il grafo `CIImage` (tono → filtro → fade/lift →
  blur → vignetta → grana) e fa **un solo render**, con un unico `CIContext` condiviso.
  Le ricette dei filtri esistono già per 7 filtri in `CameraFilmLook`: vanno estese a tutti
  i 64 (Sicilian Mood, Film, Expired, Cinematic) così editor, camera e video usano lo stesso codice.
- **P2 — Filtro scelto sul main thread.** `onFilterSelected` → `applyFilterThreadSafe` →
  `DispatchQueue.main.async { refreshCurrentImage() }`: tutto il lavoro è sul main thread
  nonostante il nome. → Render su coda dedicata con cancellazione (ultimo vince, ID di
  generazione), risultato pubblicato sul main.
- **P3 — Vintage ricalcolato ad ogni filtro.** `filterAI(forceReanalysis: true)` (Vision + 3
  `CIAreaAverage` + render) viene chiamato ad ogni selezione di filtro e ad ogni load
  (`:682, :707, :745, :1190, :3482, :3548, :3592`), ma `recommendLook` riceve `filterName: nil`,
  quindi il risultato non dipende dal filtro. → Analizzare una volta per foto e salvare il risultato.
- **P4 — Lavoro in background inutile.** `BackgroundProcessor.startIntelligentPreprocessing`
  calcola fino a 18 combinazioni filtro/intensità all'apertura (`:388`) che **nessuno legge**
  (l'unico lettore è `applyFilterAdvanced`, mai chiamato). Ruba GPU all'utente. Inoltre la
  `guard` alla riga 38 di `BackgroundProcessor.swift` esce senza rimettere `isProcessing = false`.
  `PhotoEditPreloader.performPreloading` è uno stub che non fa niente.
- **P5 — Timer mai fermato.** `startPerformanceMonitoring` crea un `Timer` ripetuto ogni 10 s
  (`:438`) che non viene mai invalidato: uno in più per ogni apertura dell'editor.
- **P6 — Barra filtri ricreata.** Ad ogni tocco `filtersBarHostingController.rootView =
  AnyView(createFiltersBarView())` ricostruisce l'intera barra SwiftUI (anche in
  `refreshFiltersBarUI`, `updateFiltersBarSelection`, `updateUIAfterLoadingSavedEdits`).
  → Un `ObservableObject` con `selectedIndex` pubblicato e una sola view.
- **P7 — Anteprima a bassa risoluzione durante il drag** (`prepareLowResImageForAdjustment`, 720 px)
  rifatta ad ogni inizio drag con un altro resize completo. Con la pipeline unica e una preview
  Metal non serve più: il grafo CI su 3 MP gira a 60 fps.

---

## 5. Filtri e barra filtri

- **F1 (P1) — Nessuna intensità del filtro nell'editor.** `effectiveFilterBlendIntensity` restituisce
  sempre 1.0 (`:855`), `saveFilterState` salva sempre `intensity: 1.0` (`:1583, :3718`),
  `loadFilterState` la legge ma viene scartata (`_`). La fotocamera invece ha l'intensità.
  `FilterIntensityBarView.swift` esiste ma non è usato. → Aggiungere lo slider (doppio tocco sul
  filtro selezionato, come in camera) e salvarla davvero.
- **F2 (P1) — Miniature statiche.** Le card mostrano immagini fisse dagli asset, non la foto
  dell'utente col filtro. → Miniature generate dalla foto (piccola, 150 px) con la pipeline unica,
  in background e in cache.
- **F3 (P2) — Struttura della barra hard-coded.** `index <= 7` per i filtri "base"
  (`PhotoEditFiltersBarView.swift:41`), categorie ricavate con `hasPrefix`, 4 rami `switch`
  quasi identici per le cartelle, logica premium (`folderRequiresPremium`, `isLocked`) sempre
  `false`. → Catalogo filtri tipizzato (id stabile, nome visualizzato, categoria, LUT) condiviso con
  `CameraFiltersBarView`; la barra lo itera.
- **F4 (P2) — L'indice dell'array come id.** Lo stato salvato usa il *nome* (ok), ma tutta la UI usa
  l'indice di `FilterManager.filters`: aggiungere/riordinare filtri rompe le selezioni. → Id stringa
  stabile ovunque.
- **F5 (P2) — Tocco sul filtro selezionato = torna a "Normale".** Comportamento poco scopribile e
  facile da attivare per errore; riservare il secondo tocco allo slider intensità (F1).
- **F6 (P2) — `FilterManager.applyFilterWithIntensity`** ha anche `grain` e `fade` propri
  (`FilterManager.swift:398`) diversi da quelli dell'editor: due implementazioni dello stesso effetto.

---

## 6. Strumenti: esposizione, alte luci, blur, grana, Vintage

- ✅ **T1 (P1) — Solo 4 regolazioni raggiungibili.** La modalità "Strumenti" (`PhotoEditToolsView`, con
  luminosità/contrasto/saturazione/ombre) non è raggiungibile: i bottoni modalità sono creati e
  subito nascosti (`:2338-2341`). Però quei valori vengono ancora caricati, salvati e applicati.
  → Decidere: o reintrodurre gli strumenti nel pannello "Strumenti" (consigliato: luminosità,
  contrasto, saturazione, ombre, temperatura, fade, vignetta mancano rispetto a qualsiasi editor),
  o eliminarli del tutto.
- **T2 (P1) — Valori morti.** `temperature`, `tint`, `gamma`, `filterGrain` vengono resettati e
  (in parte) salvati ma mai applicati. `smartLook.saturation`, `coolTint`, `filmGrainIntensity`,
  `filmGrainSize` vengono calcolati e salvati ma ignorati (`effectiveSaturation` a `:912`,
  `aiGrainIntensity = 0` a `:950`, `applyVintageColorCast` mai chiamato).
- **T3 (P1) — Esposizione.** Slider −1…+1 ma la pipeline accetta ±1,5 (Vintage incluso). Va bene,
  ma serve un valore visualizzato in EV e un doppio tocco per azzerare (vale per tutti gli slider).
- **T4 (P1) — Alte luci**: vedi B2. Servono anche le **ombre** come slider separato (oggi solo il
  Vintage le usa).
- **T5 (P2) — Blur.** È un `CIGaussianBlur` uniforme su tutta la foto (raggio 15 px × intensità):
  per un look "vintage" ha più senso un blur radiale/tilt-shift o un "glow/halation". Esiste un
  file `BlurTypeSelectorView.swift` vuoto: l'idea c'era. Decidere se tenerlo semplice e
  rinominarlo "Morbidezza".
- **T6 (P2) — Grana.** Due sistemi (`CleanGrainProcessor` in foto, `FilmGrainProcessor`/
  `FilmGrainVideoCompositor` nel video) + grana incorporata nei filtri + `applyGrainEffect` in
  `FilterManager`. → Un solo generatore di grana `CIImage`, deterministico (seed fisso per foto,
  così anteprima ed export coincidono) e scalato sulla risoluzione (vedi B1, R9).
- **T7 (P2) — Vintage on/off.** È un toggle binario, ma esiste `FilterAIIntensityBarView` (0…1)
  il cui valore viene arrotondato a 0/1 (`:4106`). → O intensità vera (moltiplica il look), o
  rimuovere la barra. Naming incoerente nel codice: `smartVintage*`, `filterAI*`, "Vintage" in UI:
  scegliere un nome solo.

---

## 7. Stato, salvataggio, persistenza

- **S1 (P1) — Un modello `PhotoEditState`.** Il file `PhotoEditState.swift` esiste ma è vuoto.
  → `struct PhotoEditState: Codable, Equatable` con tutti i parametri e i loro default,
  `isIdentity`, `hasChanges(from:)`. Sostituisce: le ~20 proprietà, `checkForSavedEdits` e
  `loadSavedEdits` (due copie quasi identiche, `:574` e `:1325`), `saveCurrentEdits`,
  `hasUnsavedChanges`, `hasAnyAdjustments`, `hasResetableChanges`, i reset parziali.
  Risolve B4, B5 e "unsaved changes" basato sul confronto con lo stato iniziale invece che con i default.
- **S2 (P1) — Chiavi duplicate.** Ogni parametro Vintage è salvato due volte (`filterAI*` e
  `smartVintage*`, `:3688-3711`) per compatibilità. → Migrazione una tantum al nuovo formato Codable.
- **S3 (P2) — `UserDefaults` come database.** Il dizionario `EditedPhotos` cresce senza limiti:
  `removeFilterState` non viene mai chiamato quando una foto viene eliminata.
  → Salvare lo stato come JSON accanto all'immagine (`edit_<id>.json`) e cancellarlo insieme.
- **S4 (P2) — File inesistente.** `resetToOriginal` cancella `edited_<id>.jpg`, che nessuno scrive
  (`:1567`).
- ✅ **S5 (P2) — Salvataggio solo nella galleria interna.** Non c'è "Esporta nel rullino" né
  "Condividi" dall'editor; valutare un pulsante.
- ✅ **S6 (P2) — Annulla/Ripristina.** Con `PhotoEditState` Equatable uno stack undo/redo è banale e
  manca del tutto.

---

## 8. UI, layout, localizzazione

- **U1 (P1) — Pannelli gestiti a mano.** 7 pannelli (filtri, strumenti, Vintage, grana, blur,
  esposizione, alte luci) ognuno con `setup/show/hide`, flag `isXxxVisible`, e in ogni `show`
  un elenco di `if isYyyVisible { hideYyy(showFiltersBar: false) }`. Le animazioni si
  sovrappongono (`asyncAfter` 0,15 s / 0,3 s / 0,5 s / 0,7 s). → Un enum
  `EditorPanel { filters, tools, grain, blur, exposure, highlights, … }` e un solo
  `show(panel:)` che fa la transizione.
- **U2 (P1) — Layout con costanti.** Altezze 168/100, offset −75/−2/−6, pillola in alto: tutte
  costanti locali. La fotocamera ora ha `CameraLayout` (modello puro testato su 8 iPhone):
  serve un `PhotoEditLayout` analogo per anteprima, barra in basso, pillola e pannelli.
- **U3 (P1) — Stringhe non localizzate.** `"\(resetType) rimosso"` (`:1631`), "Indietro"
  (`PhotoEditFiltersBarView.swift:92, 124…`), "PACK", "Normale" usato anche come nome
  visualizzato, "Intensità"/"Intensità grana"/"percento" in `GrainIntensityBarView`,
  messaggio pubblicità (`:5165`). I nomi delle categorie ("Sicilian Mood", "Cinematic"…) vanno
  bene come marchi.
- ✅ **U4 (P2) — "Tieni premuto per l'originale"** non è scopribile; aggiungere un pulsante
  prima/dopo visibile. Il toast "nessuna modifica" usa testo da verificare.
- **U5 (P2) — Accessibilità.** Bottoni della pillola senza `accessibilityLabel` espliciti, slider
  personalizzati senza `accessibilityAdjustableAction`, card filtri senza trait `.isSelected`.
- **U6 (P2) — SwiftUI in `AnyView`.** Tutti gli hosting controller sono `UIHostingController<AnyView>`:
  si perde il diffing. Tipizzarli.
- **U7 (P2) — Dark only / colori.** Colori RGB inline ripetuti (`#141416`, oro selezione,
  `MOYAColors`…). Raccoglierli in una palette condivisa con la fotocamera.

---

## 9. Codice morto da eliminare (P2)

Nel controller (verificato con ricerca dei chiamanti):

- `applyFilterAdvanced`, `applyFilterWithMetalGPU`, `trySmartCacheRetrieval` (ritorna sempre `nil`),
  `selectFilter(at:)`, `selectFilterSafely`, `applyFilter(at:)` (usato solo da codice morto),
  `applyFilterOnStartup`, `loadSavedEdits` (duplicato di `checkForSavedEdits`).
- `applyFilmGrainEffect`, `updateImageView(with:)`, `blendGrainWithImageGPU`, `setupGrainView`,
  `applyGrainEffect()`, `applyBlurEffect()`, `applyVintageColorCast`, tutti i metodi
  `*GrainIndicator*` / `*GrainIntensityBar*` vuoti, blocchi `if false { … }`.
- `EditMode`, `modeButtons`, `editModeSegmentedControl`, `editModeChanged`,
  `setupEditModeButtons`, `createEditModeButton`, `currentEditMode` (se T1 → elimina).
- `printAdvancedSystemsReport`, `performanceMetrics`, `startPerformanceMonitoring`,
  `logPerformanceMetrics`, `debugEditedPhotos`, `isCurrentPhotoUnlocked`.
- Tutta la sezione **Premium/pubblicità** (`:4849-5356`, ~500 righe): l'app è tutta sbloccata.
- Proprietà inutilizzate: `context` (secondo `CIContext`), `currentCIImage`,
  `baseImageForAdjustment`, `currentAdjustmentOperation`, `processingQueue`,
  `filterProcessingQueue`, `lowResImage` (dopo P7), `metalGPU`, `smartCache`, `memoryManager`.
- ~265 `print` nel controller: sostituire con un logger come `camLog` (solo Debug).

File:

| File | Stato |
|------|-------|
| `PhotoEditState.swift`, `BlurTypeSelectorView.swift`, `EditModesBarView.swift`, `BlurManager.swift` | vuoti (0 righe) |
| `ToolsBarView.swift` | `EmptyView` |
| `PhotoEditPreloader.swift` | preloading è uno stub |
| `BackgroundProcessor.swift`, `SmartCacheManager.swift`, `IntensityCache.swift` | risultati mai letti dall'editor (verificare uso in video prima di cancellare) |
| `MetalGPUManager.swift` | nell'editor serve solo a un controllo `!= nil` |
| `FilterIntensityBarView.swift` | non usato (riusarlo per F1) |
| `PhotoEditToolsView.swift` | irraggiungibile (vedi T1) |
| `FilmGrainProcessor.swift` / `FilmGrainView.swift` / `FilmGrainManager.swift` | verificare: nell'editor solo nel metodo morto `applyFilmGrainEffect` |

`HomeViewController`: `openPhotoEditFromGallery` e `checkIfPhotoWasEdited` (B8) non hanno chiamanti.

---

## 10. Architettura proposta

```
Simple Camera/PhotoEdit/
  PhotoEditState.swift          // Codable, Equatable: tutti i parametri + default + migrazione
  PhotoEditRenderer.swift       // (CIImage, PhotoEditState, outputScale) -> CIImage, nessun render
  PhotoEditSession.swift        // carica sorgente (CGImageSource), tiene preview CIImage,
                                //   coda di render con cancellazione, undo/redo, export async
  PhotoEditExporter.swift       // render full-res in P3 + CGImageDestination con metadati
  PhotoEditLayout.swift         // modello puro di layout (come CameraLayout), testato
  PhotoEditPreviewView.swift    // MTKView che disegna CIImage (riusa CameraPreviewView)
  PhotoEditViewController.swift // solo UI: < 800 righe
  Panels/                       // FiltersPanel, ToolsPanel, GrainPanel, SliderPanel generico
Simple Camera/Filters/
  FilmLook.swift                // estensione di CameraFilmLook a tutti i 64 filtri
  FilmGrain.swift               // un solo generatore di grana, seed + scala
```

Principi:

- **Un'unica funzione pura** `render(state, source, scale) -> CIImage`, usata da anteprima,
  miniature ed export: l'anteprima è per costruzione uguale al risultato.
- Tutti i parametri spaziali (blur, grana, vignetta) in unità relative al lato corto.
- Il controller non tocca pixel: osserva `PhotoEditSession` e mostra pannelli.
- Uno slider generico (`PhotoEditValueSlider` esiste già) configurato da una descrizione del
  parametro (nome, range, neutro, formato) invece di 5 file `*IntensityBarView` quasi uguali.

---

## 11. Piano a fasi

**Decisione (19/12/2026):** prima si ottimizza l'editor senza cambiare il look di nessun filtro.
Il lavoro sui filtri (§12: LUT, coerenza con il video, grana incorporata, nomi, didascalie,
intensità, miniature reali) è una fase separata, da fare dopo.

Regola per tutte le fasi di ottimizzazione: **i filtri non si toccano.** Le classi dei filtri,
`FilterManager.applyFilter`, le LUT e i loro caricamenti restano come sono; l'ottimizzazione
lavora solo su ciò che sta intorno (anteprima, regolazioni, effetti, stato, salvataggio, UI).
A parità di impostazioni l'immagine resta la stessa; cambiano solo i risultati dei bug P0
(B1–B7), che oggi sono sbagliati.

Ogni fase compila, si prova e si committa da sola.

### Ottimizzazione (adesso)

1. **Interventi rapidi**: anteprima base calcolata una volta (R1), niente debounce/lock sul
   tap dei filtri (B3), via `BackgroundProcessor` e timer di monitoraggio, Vintage analizzato
   una volta per foto (P3). ✅ *Fatto il 19/12/2026 (resta da provare su dispositivo).*
2. **Fix P0 rimanenti** (B1, B2, B4–B7). ✅ *Fatto il 19/12/2026 (resta da provare su dispositivo).*
   Come: B1 `pixelScale` in `CleanGrainConfig`; B2 `PhotoEditToneAdjustments` (alte luci 0 = nessun
   effetto, 1 = massimo recupero); B4 niente `saveCurrentEdits()` durante l'editing; B5 il reset
   azzera anche la grana; B6 snapshot dei parametri + `renderEditedImage` unica (con lock sui
   filtri) + `renderGeneration` che scarta i frame vecchi; B7 `CleanGrainConfig.defaultSize = 0.75`
   (stesso risultato di prima, ora coerente con lo slider). Test: `PhotoEditFixesTests`.
   **Cambio visibile voluto (B2):** le foto già salvate con alte luci > 0 ora si recuperano di più
   (prima lo slider agiva al contrario); con Vintage acceso le alte luci non si appiattiscono più.
3. **Pulizia**: codice e file morti dell'editor (§9), premium, `print` nel percorso caldo. ✅ *Fatto il 19/12/2026.*
   `PhotoEditViewController.swift` da 5.283 a ~3.660 righe: eliminate ~50 funzioni mai chiamate
   (vecchi percorsi filtro/Metal, reset duplicati, `loadSavedEdits`, grana vecchia), l'intero blocco
   premium/pubblicità (~500 righe), i sistemi "avanzati" non usati (memoria, preloader, smart cache,
   monitor prestazioni), le proprietà orfane, i rami `if false`, `FilterAIIntensityBarView.swift`
   e i `print` del percorso di render. Nessuna classe filtro toccata. Resta da fare (fase 4+): i
   `print` fuori dal percorso di render e il codice morto in `HomeViewController` (B8).
   Nessun cambio di comportamento. Obiettivo: controller sotto le 3.000 righe.
4. **`PhotoEditState`** + migrazione da `UserDefaults` (chiavi `filterAI*`/`smartVintage*`)
   + load/save/reset/unsaved basati sullo stato. ✅ *Fatto il 19/12/2026.*
   `PhotoEditState` (struct Equatable) contiene filtro, strumenti, effetti e Vintage; il controller
   ha un solo `state` + `initialState` e le vecchie proprietà ne sono inoltri. Load, save e
   "modifiche non salvate" (ora confronto con lo stato iniziale: una foto riaperta e non toccata
   non chiede più di salvare) passano dallo stato. Si leggono sia `filterAI*` sia i vecchi
   `smartVintage*`; si scrivono solo `filterAI*`. **Formato su disco invariato** (dizionario in
   `UserDefaults`): il passaggio a JSON accanto all'immagine (S3) resta per la fase 6.
5. **`PhotoEditRenderer`**: regolazioni ed effetti (tono, fade, lift, blur, vignetta, grana)
   in un unico grafo `CIImage` con un solo `CIContext` e coda di render con cancellazione
   (P1, P2). Il filtro resta una chiamata a `FilterManager.applyFilter` com'è oggi. ✅ *Fatto il 19/12/2026.*
   `PhotoEditRenderer.swift`: tono → filtro → lift/fade/blur/vignetta/grana con al massimo 2 render
   (prima e dopo il filtro), 1 senza filtro; prima erano fino a 7. Per avere lo stesso aspetto: clamp
   0…1 dove prima c'era un render a 8 bit, e grana calcolata in Display P3 come in `CleanGrainProcessor`
   (`grainedImage` ha ora un parametro `colorSpace` per i colori costanti; la camera usa il default).
   Un render in background già superato non parte nemmeno (`beginRequest`/`isLatest`).
   `PhotoEditRendererTests` confronta l'output con una copia della pipeline vecchia: differenza media
   < 0,6/255 su tutti i casi, massimo 7/255 su singoli pixel della grana.
6. **Sessione + anteprima Metal + export asincrono** (R1–R8): `CGImageSource`, P3, metadati,
   niente lavoro sul main thread. ✅ *Fatto in parte il 19/12/2026.*
   Fatto: **R4/R2** `PhotoEditSource`: se esiste `original_<id>.jpg` la base ~3 MP si legge con
   `CGImageSource` (miniatura con orientamento applicato) e l'originale si decodifica solo al
   salvataggio; la soglia ora è in pixel. **R8** `saveInApp` renderizza a piena risoluzione e scrive
   l'originale in background, con indicatore; l'avviso "salvare?" chiude l'editor solo a salvataggio
   finito. **S3** `PhotoEditStore`: modifiche in `Documents/edit_<id>.json`; le voci vecchie di
   `EditedPhotos` si leggono ancora e vengono tolte al primo salvataggio. Test: `PhotoEditSessionTests`.
   Eliminando una foto dalla Home si cancellano anche `edit_<id>.json` e la vecchia voce
   (`PhotoEditStore.delete`, accanto alla rimozione di `original_`).
   **Restano:** il JPEG dell'editata è
   ancora codificato sul main thread nella Home; **R3** anteprima Metal con zoom (fase 7);
   **R5** colore P3 e **R6/R7** metadati/doppia compressione (cambiano l'output o il flusso di import
   della Home: da decidere, insieme alla fase filtri).
7. **UI fluida**: pannelli guidati da un enum (U1) al posto degli `asyncAfter`, barra filtri
   osservabile invece di ricreata (P6), `PhotoEditLayout`, localizzazione. ✅ *Fatto in parte il 19/12/2026.*
   Fatto: **P6** barra filtri osservabile (`PhotoEditFilterSelection`): niente più `rootView = AnyView(...)`
   a ogni tocco, la barra tiene scorrimento e cartella aperta. **P2** il tap su un filtro aggiorna
   subito la selezione e renderizza in background (le richieste superate vengono saltate); anche
   l'apertura di una foto con modifiche renderizza in background. Il salvataggio parte dalla base di
   editing, non da `currentImage` (che può essere ancora in render). **U5** card filtri con nome e
   stato "selezionato" per VoiceOver. Provato nel simulatore: tap rapidi, salvataggio, riapertura
   dal JSON, chiusura senza avviso. **U3**: le stringhe visibili usano già `Text("chiave")` o `.loc`
   ("Indietro"/"Normale" sono identificativi interni); resta "PACK" senza traduzione.
   **Restavano:** U1, U2 (fatti nella fase 11) e R3 (fase 10b).

Misure (§13.3) e test dei filtri (§12.3) servono quando si lavorerà sui filtri; per
l'ottimizzazione basta lo scenario manuale di §13.3 prima/dopo ogni fase.

7b. **Rullino automatico** (§14): Vintage riscritto per scegliere il filtro adatto alla foto. ✅ *Fatto il 19/12/2026* (dettagli in §14.6).
   Usa i filtri esistenti senza cambiarne il look.

### Filtri (dopo, fase separata)

8. Tutto §12 (FC2–FC9) e §5 (F1–F6): ricette `CIImage` per tutti i filtri (estendere
   `CameraFilmLook`) con snapshot di confronto, LUT in un'unica cache al primo uso (§13.2 #3–4),
   un `CIContext` condiviso (FC8), coerenza foto/camera/video, grana dei filtri separata e
   scalata, catalogo tipizzato, nomi "friendly" e didascalie, intensità del filtro, miniature
   generate dalla foto, `MonoChrome`. Per FC1 il look resta quello attuale (vedi §12).
   **8a ✅ *Fatto il 20/12/2026*:** i 64 filtri sono ricette `FilmLook` (`Camera/FilmLook.swift`:
   LUT standard, LUT "Film" col tone mapper, LUT in sRGB lineare per Expired BW/Sepia, più le 7
   pellicole di `CameraFilmLook`), confrontate pixel per pixel con le vecchie classi prima di
   cancellarle (media ~0,3/255, max 1–4). Un'unica cache LUT (`LUTFilterCache`, caricamento al
   primo uso) e un `CIContext` condiviso (FC8). L'editor applica il filtro dentro il grafo, con un
   solo render (niente più `UIImage` intermedia né lock). `FilterManager.applyFilter` è un
   inoltro alla ricetta, senza switch. Video: stessa ricetta della foto, con la grana fissa
   sostituita dalla sua media (stesso colore, niente puntini; c'è la grana animata);
   eliminati `VideoFilterCache` e la barra di caricamento che precompilava tutti i filtri.
   Cancellate le 62 classi filtro, `FilmPremiumToneMapper`, `MonoChrome` (FC4) e le 5 LUT mai usate
   (Ektar, Portra 400, HP5, Velvia, MonoChrome: ~13 MB). `CIPhotoEffectMono` (HP5) è
   calcolato in sRGB in ogni contesto. Test: `FilmLookTests` (ricetta per ogni nome, LUT valide,
   nessuna LUT orfana, ogni filtro cambia l'immagine, video = foto senza grana);
   `FilmCatalogMeasurementTests` sorveglia il look di ogni filtro.
   **8b ✅ *Fatto il 20/12/2026*:**
   - **F3/F4** `FilterCatalog` (id stabile = nome salvato, nome visualizzato, categoria, miniatura)
     guida la barra, `FilterManager.filters`, `FilmCatalog` e il Rullino automatico. L'editor foto
     lavora con l'id (`PhotoEditState.filterID`); l'editor video tiene l'indice ma salva anche
     il nome (`VideoSettings.filterName`), così riordinare i filtri non cambia i video salvati.
     La fotocamera usa ancora l'indice (non lo salva). Cancellati `CameraFiltersBarView` (non
     usata), gli switch dei nomi e delle miniature, `applyFilterWithIntensity` (F6) e il
     salvataggio vecchio in `UserDefaults`.
   - **F1/F5** secondo tocco sul filtro selezionato = slider dell'intensità (icona sulla card),
     salvata nel JSON (`filterIntensity`, solo se < 1). Non torna più a "Normale" (c'è il suo
     pulsante). Cambiare filtro riporta l'intensità al 100%. Nell'editor video niente slider.
   - **F2** miniature dalla foto (o da un fotogramma del video), 270×222 px, calcolate in
     background solo per le card visibili, con la stessa ricetta (grana media, senza puntini).
     Le cartelle tengono la loro grafica.
   - **FC5** la grana del filtro scala col rapporto export/anteprima come gli altri effetti:
     l'export ha la grana vista in anteprima. A misura di anteprima il look non cambia.
     Non fatto: renderla un valore iniziale dello strumento "Grana" (cambierebbe l'uso).
   - **FC6/FC7** nomi senza marchi d'azienda ("Portra 400", "Cine 800T", "Mono HP5"…) sulle
     card, nel Rullino automatico e per VoiceOver. Restano i nomi delle pellicole e la grafica
     delle cartelle.
9. **Funzioni nuove**: strumenti completi (T1), undo/redo, prima/dopo, esporta.
   ✅ *Fatto il 20/12/2026:*
   - **T1** "Strumenti" è una fila scorrevole con 11 strumenti: Esposizione, Luminosità,
     Contrasto, Alte luci, Ombre, Saturazione, Calore, Sbiadito, Vignetta, Grana, Blur. Le nove
     regolazioni a slider sono un enum (`PhotoEditAdjustment`: key path nello stato,
     intervallo, valore neutro, formato) servito da un solo pannello
     (`PhotoEditAdjustmentPanelView`): al posto dei pannelli di esposizione e alte luci e di tre
     coppie setup/show/hide nel controller (U1 per questi strumenti). Doppio tocco sul titolo o
     ↺ riporta al neutro (T3). Nuovi `warmth` (−1…1, `CITemperatureAndTint` 6500 K →
     4500/8500 K) e `vignette` (0…1, si somma a quella del Vintage) in `PhotoEditState` e nel
     JSON. Cancellato `PhotoEditToolsView` (irraggiungibile). L'editor video usa la stessa
     barra con i suoi 4 strumenti e tiene i suoi pannelli.
   - **S6** `PhotoEditHistory` (passato/futuro, max 50): uno stato si registra 0,45 s dopo
     l'ultima modifica e mai a dito appoggiato, così un trascinamento è un solo passo; due
     scelte uguali non creano un passo. Pulsanti ↶ ↷ sotto "Indietro".
   - **U4** pulsante "Prima e dopo" in alto a destra: tenendolo premuto si vede l'originale.
   - **S5** "Condividi": render a piena risoluzione come il salvataggio (`makeExportRender`,
     ora condiviso), JPEG temporaneo e foglio di condivisione (Salva immagine, File, app…).
   - **Bug trovato e risolto**: trascinando uno slider la foto si ingrandiva (anche prima della
     fase 9): cornice e zoom dell'anteprima dipendevano dai pixel dell'immagine e l'anteprima
     ridotta (720 px) li sballava. Ora la vista è grande quanto l'anteprima, zoom 1×–5×.
     L'anteprima lascia spazio in alto alla nuova fila di pulsanti.
   - Test: `PhotoEditToolsTests` (neutri, round-trip e render di ogni regolazione, calore
     caldo/freddo, cronologia).

10. **Export e anteprima** (residui di R3, R5–R8).
   **10a ✅ *Fatto il 20/12/2026* — export:**
   - `PhotoEditExporter`: il JPEG della foto editata si codifica **una volta**, in background,
     con `CGImageDestination` (qualità 0,95). La Home riceve i byte (`onImageEdited(image, data)`)
     e li scrive così come sono: prima li ricodificava due volte sul main thread (0,95 e 0,98). (R8, R7)
   - **R5** il renderer esce in Display P3 (`PhotoEditRenderer(outputColorSpace:)`, sRGB solo nei
     test di confronto con la vecchia pipeline) e il file ha il profilo P3. Con un filtro il look
     resta uguale (i filtri lavorano in sRGB: test `filtersLookTheSameInP3`); senza filtro i colori
     fuori sRGB della foto non vengono più tagliati. Tolto `optimizedForSaving()` dall'export
     (ridisegnava in sRGB).
   - **R6** EXIF, TIFF e GPS dell'originale vengono copiati, con dimensioni e orientamento nuovi.
     "Condividi" toglie il GPS.
   - **R7** l'editor apre il file della galleria (`imageFileURL`) invece della `UIImage` e al primo
     salvataggio lo **copia byte per byte** in `original_<id>.jpg` (prima lo ricodificava). Dopo la
     copia l'editor lavora sull'originale, perché la Home sovrascrive il file della galleria.
   - Test: `PhotoEditExporterTests`.
   - Resta: l'import nella Home ricodifica ancora il file del rullino (0,95–0,98).

   **10b ✅ *Fatto il 20/12/2026* — anteprima Metal con zoom (R3, §13.2 #10):**
   - `PhotoEditPreviewView` (`CAMetalLayer`, Display P3): disegna il **grafo** `CIImage`
     dell'editor (`PhotoEditRenderer.graph`) direttamente nella drawable, alla risoluzione dello
     schermo e solo per la parte visibile. Cambiare filtro o slider non fa più un render completo
     in `CGImage` sul main thread né il ricaricamento della bitmap nella `UIImageView`.
   - Lo scroll view resta per gesti e zoom (1×–5×): la sua vista di contenuto è trasparente e un
     `CADisplayLink` ne legge la posizione (dal presentation layer, così segue anche le animazioni
     di doppio tocco e rimbalzo) e ridisegna solo quando cambia qualcosa.
   - **Base di dettaglio**: oltre 1,8× di zoom si carica in background l'originale fino a ~12 MP
     (`PhotoEditSource.detailBase`), con blur e grana scalati come nell'export; tornando sotto 1,2×
     si libera. Durante il trascinamento di uno slider resta la base ridotta di sempre.
   - `PhotoEditLayout`: geometria pura della cornice (prima in `computedImagePreviewLayout`) e
     trasformazione della `CIImage` nella drawable. Senza Metal si torna alla `UIImageView`.
   - Le basi da file escono sempre dritte, anche quelle piccole (orientamento applicato ai pixel).
   - Test: `PhotoEditLayoutTests` (8 iPhone × 6 formati × con/senza barre, trasformazione dello
     zoom), `PhotoEditSessionTests` (base di dettaglio).

11. **UI: pannelli, layout, colori** (residui della fase 7: U1, U2, U6, U7).
   ✅ *Fatto il 20/12/2026:*
   - **U1** `EditorPanel` (filtri, strumenti, grana, blur, regolazione) e un solo `show(_:)`:
     il pannello nuovo entra in dissolvenza, gli altri escono, e i flag `isXxxVisible` sono
     calcolati da `currentPanel`. Tolte 10 funzioni show/hide con animazioni e ritardi propri
     (`asyncAfter` 0,1–0,15 s) e il flag `isShowingBlurMode`. Il pannello della grana si crea una
     volta e si aggiorna ai valori correnti a ogni apertura. Tolti anche i ritardi fissi
     dell'apertura (0,7 / 0,5 / 0,3 / 0,1 s): nell'editor non resta nessun `asyncAfter`.
     **Cambio di comportamento:** "Indietro" in alto con un pannello aperto (strumenti, grana,
     regolazioni) torna alla barra dei filtri, come già faceva il blur; prima chiudeva l'editor.
   - **U2** altezze e distanze delle barre in basso in `PhotoEditLayout` (con la cornice
     dell'anteprima della fase 10b).
   - **U6** hosting controller tipizzati (`ObservedPhotoEditFiltersBar`,
     `PhotoEditEffectsToolsBarView`) al posto di `AnyView`.
   - **U7** `PhotoEditPalette`: i colori del controller e dell'anteprima. I pannelli SwiftUI
     hanno ancora i loro colori; la palette comune con la fotocamera resta da fare.
   - Provato nel simulatore: filtri → strumenti → grana → indietro → blur → "Indietro" in alto →
     filtri; "Strumenti" apre e chiude; il filtro salvato risulta selezionato all'apertura.

### Test da aggiungere (`Simple CameraTests`)

- `PhotoEditStateTests`: default, `isIdentity`, Codable round-trip, migrazione dal vecchio dizionario.
- `PhotoEditRendererTests`: stato neutro = immagine invariata; ogni filtro uguale al vecchio
  percorso entro tolleranza; anteprima ridotta vs export pieno confrontati dopo downscale
  (copre B1 e R9); orientamenti `.up/.right/.leftMirrored`.
- `PhotoEditExporterTests`: colorspace P3 preservato, EXIF copiato, orientamento = 1.
- `PhotoEditLayoutTests`: stesse 8 misure di iPhone di `CameraLayoutTests`.

---

## 12. Controllo dei filtri (fase separata, dopo l'ottimizzazione)

Verifica statica di tutti i 64 filtri (file LUT, dimensioni, nomi, miniature, percorsi
foto/camera/video). Fatta il 19/12/2026 leggendo i file e gli header `.dat`; il look a schermo
va ancora confrontato su dispositivo (vedi 12.4).

### 12.1 Cosa risulta a posto

- **Tutte le 64 LUT `.dat` sono integre**: la dimensione del file corrisponde all'header
  (`4 + N³·3·4` byte). 62 sono 64³, `KodakGold200` e `MonoChrome` sono 32³.
- **Ogni nome in `FilterManager.filters` ha un `case`** nello switch di `applyFilter` e una
  classe che trova la sua LUT (i nomi in `possibleNames` coincidono con i file nel bundle).
- **Tutte le miniature esistono** in `Assets.xcassets` (manca solo `normale`, che però è
  disegnato come pulsante e non come card).

### 12.2 Problemi trovati

| # | Problema | Dove | Effetto |
|---|----------|------|---------|
| FC1 (P1) | **4 filtri non usano la loro LUT.** Ektar prova le dimensioni `[16, 8, 32]`, HP5 `[16, 8]`, Portra 400 forza 32, Velvia `min(dim, 32)`, ma le LUT sono 64³: `CIColorCube` rifiuta i dati e parte il filtro "di riserva" (CIColorControls + temperatura). | `Freefilters/KodakEktarFilter.swift:120`, `IlfordHP5Filter.swift:106`, `KodakPortra400Filter.swift`, `FujiVelviaFilter.swift` | Il look visto dagli utenti è quello di riserva (scelta confermata a dicembre 2026 e copiata in `CameraFilmLook`). Le 4 LUT (~12 MB) sono nel bundle senza essere usate in foto e camera. **Deciso (19/12/2026): si tiene il look attuale.** Nella fase filtri il video dovrà usare la stessa ricetta di riserva (oggi usa la LUT, vedi FC2); a quel punto le 4 LUT si possono togliere dal bundle. |
| FC2 (P1) | **Lo stesso filtro ha un look diverso in foto e in video.** `VideoFilterCache` scopre i `.dat` dal bundle e applica *solo la LUT*: in video, Ektar/HP5/Portra 400/Velvia usano la LUT vera (in foto no) e nessun filtro ha la grana incorporata né il `FilmPremiumToneMapper` dei filtri Film. | `VideoFilterCache.swift:207-260`, `FilmFiltersPremium/Film1Filter.swift:285` | La stessa foto/video con "Film 3" o "Kodak Ektar" non ha lo stesso colore. Con la ricetta unica (§4 P1) foto, camera e video usano lo stesso codice. |
| FC3 (P1) | **Riprova con dimensioni sbagliate.** Se la LUT fallisce, quasi tutte le classi riprovano `[32, 16, 8]` con dati 64³: non può funzionare, costa tempo e nasconde l'errore. | p.es. `Sicilianmood/SicilianMood1Filter.swift:204-209` | Fallimenti silenziosi: si vede l'immagine senza filtro (o il fallback) senza nessun log in Release. |
| FC4 (P2) | **`MonoChrome` orfano.** Ha classe, LUT (32³) e `case` nello switch, ma non è in `FilterManager.filters`: non si può selezionare. | `Freefilters/MonoChromeFilter.swift`, `FilterManager.swift:163` | Codice e asset morti (oppure filtro da riattivare). |
| FC5 (P2) | **Grana incorporata e fissa.** Quasi tutte le classi filtro (60 file su 64 usano `CIRandomGenerator`) aggiungono la loro grana (`CIRandomGenerator`, 0,12–0,22) non controllabile, che si somma a quella dello strumento "Grana" e non scala con la risoluzione (vedi R9). | tutte le classi LUT | Doppia grana; anteprima ≠ export. Proposta: separare la grana del filtro e renderla un default dello strumento "Grana". |
| FC6 (P2) | **Nomi con marchi registrati.** La barra non mostra i nomi, ma "Kodak", "Fuji", "Ilford", "CineStill" compaiono come nomi interni, nei log e nel video. Esiste già `friendlyFilterName` ("Analog Ektar"…), ma non è usato da nessuna parte. | `FilterManager.swift` | Rischio per App Store se i nomi diventano visibili; usare sempre il nome "friendly" in UI. |
| FC7 (P2) | **La barra dell'editor non mostra i nomi dei filtri** (la camera ha le didascalie dal commit `6764ff1`). Le card sono anche senza `accessibilityLabel`. | `PhotoEditFiltersBarView.swift` | 64 miniature quasi uguali: difficile ritrovare un filtro. |
| FC8 (P2) | **Ogni chiamata crea un `CIContext` nuovo** e un `MTLDevice` per classe (`CIContext(options:)` in ogni `renderFinalImage`). | p.es. `SicilianMood1Filter.swift:317` | Decine di ms sprecati per ogni filtro applicato (vedi §13). |
| FC9 (P2) | **Nomi LUT e cartelle incoerenti**: `CINEMATIC 1.dat`, `EXPIRED 18 BW.dat`, `sicilianmood1.dat`, `Fuji Velvia 100.dat` (il filtro si chiama "Fuji Velvia"), alias in `VideoFilterCache.resolveFilterName` ("Sicilian Mood 1" → "Sicilian 1"). File Swift `expired1.swift` minuscoli vs `Cinematic1.swift`. | cartelle filtri | Ogni lookup prova 4–5 varianti di nome. Con il catalogo tipizzato (F3) ogni filtro dichiara una volta il nome del file. |

### 12.2b Stato dopo le fasi 8a, 8b e la fase filtri (20/12/2026)

- **FC1** ✅ look di riserva tenuto ovunque (anche video); le 4 LUT inutilizzate tolte in 8a.
- **FC2** ✅ una ricetta per filtro (`FilmLook`) per foto, camera e video (8a).
- **FC3** ✅ classi filtro cancellate: niente più riprove con dimensioni sbagliate (8a).
- **FC4** ✅ `MonoChrome` cancellato (8a).
- **FC5** ✅ grana del filtro scalata con l'export, media nel video e nelle miniature (8a/8b).
- **FC6/FC7** ✅ nomi senza marchi e didascalie sulle card (8b).
- **FC8** ✅ un solo `CIContext` (`FramePipeline`).
- **FC9** ✅ nella sostanza: ogni filtro dichiara una volta il suo file in `FilmLook.all`, niente
  più varianti di nome. I file `.dat` non sono stati rinominati (nessun vantaggio per l'utente).

### 12.5 Fase filtri: verifica di qualità e correzioni (20/12/2026)

`FilterQualityAuditTests` passa ogni filtro su tre rampe (grigi, cielo, pelle) e misura
inversioni di tono, nero/bianco, gradini, ombre/luci tagliate e neutralità dei B/N; le soglie
sono ora un test di regressione. Con `TEST_RUNNER_FILTER_AUDIT_OUTPUT=<cartella>` scrive la
tabella completa. Trovato e corretto:

- **Expired BW e Expired Sepia slavati.** Le vecchie classi applicavano la LUT a valori sRGB
  lineari: il nero diventava grigio 158/255 (contrasto misurato 0,35). Ora lavorano in sRGB come
  gli altri Expired: nero 87 e 80, contrasto 0,74, BW neutro. Il look cambia (voluto).
- **Film 9 a bande.** La LUT ha un dente ogni 8 celle lungo l'asse del verde (residuo di una
  conversione HALD → cubo): inversioni 12,7 sul cielo e 10,3 sulla pelle. `Scripts/fix_lut_ripple.py`
  toglie solo la componente periodica (nero e bianco invariati): cielo 0, pelle 0,6, grigi da
  14,9 a 8,2 livelli (restano piccoli ritorni nelle ombre profonde, come negli Expired).
  Il carattere misurato del filtro resta lo stesso.

Trovato e **non** cambiato (scelte di look o difetti lievi):

- **Expired 1 ed Expired 7 erano lo stesso filtro** (LUT identica byte per byte dal primo commit).
  ✅ Expired 7 tolto (LUT, miniatura, ricetta, riga del catalogo): i filtri sono 63. Le modifiche
  salvate con "Expired 7" si aprono come Expired 1 (`FilterCatalog.removedIDs`). I nomi degli
  altri Expired restano invariati come id, ma i nomi mostrati sono numerati di seguito (1–16, senza
  buco: "Expired 8" si vede come "Expired 7").
- **Expired 1–17**: piccolo ritorno nelle ombre sollevate (5–10 livelli su 255), parte del look
  "scaduto".
- **Cinematic 1–4, 6–15**: circa il 10% più scuro della scala finisce a nero (ombre chiuse da
  cinema). Cinematic 2 e 8 hanno un gradino più marcato ogni 8 celle (salto 5–7), entro soglia.
  Lo stesso dente, lieve (rapporto ~2 contro 4,5 di Film 9), c'è in una ventina di LUT.
- **Ilford HP5**: alla misura su rampe è a posto (nero 18, bianco 232, neutro con un filo di
  seppia); il "contrasto 0" del catalogo veniva dalla sua vignetta, nera sulla tavola colori stretta. ✅ Corretto il
  20/12/2026: `CIVignette` è nero oltre una distanza pari al lato corto, quindi sulle immagini più
  strette di ~1,73:1 (video 9:16, foto 9:19,5, tavola) gli angoli diventavano neri, anche nella vignetta
  del Vintage. Ora `CIImage.vignette(intensity:radius:)` la calcola su un quadrato; HP5 rimisurato
  (contrasto 1,02).
- **Fuji Velvia** e **Kodak Ektar** tagliano qualche gradino di luci e ombre (saturazione alta).

Resta la verifica a occhio su dispositivo (12.4), soprattutto camera e video.

### 12.3 Come verificarli in modo automatico (test da aggiungere)

- **`FilterCatalogTests`**: per ogni filtro del catalogo → la LUT esiste, l'header corrisponde
  alla dimensione, `CIColorCube` la accetta (`outputImage != nil`), esiste la miniatura,
  il nome "friendly" non è vuoto.
- **`FilterLookTests`**: un'immagine di prova fissa (rampa di grigi + patch colore tipo
  ColorChecker) passata in ogni filtro; il risultato **deve essere diverso** dall'input
  (rileva i filtri che falliscono in silenzio, FC1/FC3) e **uguale** tra percorso foto,
  camera e video entro una tolleranza (rileva FC2).
- **Snapshot di riferimento**: salvare una volta le 64 uscite su un'immagine campione
  (PNG piccoli, in `Simple CameraTests/`, *non* in `Simple Camera/`) e confrontarle a ogni
  modifica della pipeline, come fa `FramePipelineTests` per i 7 filtri della camera.

### 12.4 Verifica manuale su dispositivo

Per ogni categoria (base, Sicilian Mood, Film, Expired, Cinematic):

1. Aprire una foto con pelle, cielo e ombre profonde; scorrere tutti i filtri.
2. Controllare che ogni filtro cambi l'immagine (nessuno "vuoto"), che non ci siano bande
   nei cieli né colori clippati, e che i B/N siano davvero neutri.
3. Salvare con lo stesso filtro e confrontare la foto salvata con l'anteprima (colore, grana).
4. Fare lo stesso filtro in camera e in un video: il look deve coincidere.

---

## 13. Fluidità

L'obiettivo è che ogni interazione risponda entro un frame o quasi. Prima di toccare il codice
conviene **misurare** (fase 0 del piano), così ogni fase può dimostrare il miglioramento.

### 13.1 Obiettivi misurabili

| Interazione | Obiettivo | Oggi (stima dal codice, da misurare) |
|-------------|-----------|---------------------------------------|
| Apertura editor (tap → foto visibile) | < 300 ms | resize 48 MP sul main + pipeline completa se ci sono modifiche + analisi Vintage, tutto in `init`/`viewDidLoad` |
| Tap su un filtro → immagine aggiornata | < 100 ms, mai hang | resize + 1–7 render + nuovo `CIContext`, sul main; primo tap su un filtro "Film" carica anche la LUT |
| Trascinamento slider | 60 fps (120 su ProMotion) | refresh ogni 50 ms su coda in background, con race (B6) |
| Rilascio slider | < 150 ms | pipeline completa a 3 MP sul main |
| Apertura/chiusura pannelli | animazione senza scatti | 7 pannelli con `asyncAfter` e animazioni sovrapposte |
| Salvataggio 48 MP | < 2 s, interfaccia sempre reattiva | tutto sul main thread |
| Memoria di picco | < 500 MB con 48 MP | originale + 3–7 immagini intermedie + ~230 MB di LUT (13.2 #3) |

### 13.2 Cause di lentezza trovate

1. **Resize ad ogni refresh** (`getCleanBaseImageForEditing`, `:766`): ridimensiona di nuovo
   l'originale a ogni tocco e a ogni tick di slider. È il costo singolo più grande.
2. **Catena di render** (§4 P1): 1 render per effetto + 1 dentro il filtro, ognuno con
   `CGImage` e `UIImage` intermedi; le classi filtro creano un `CIContext` a ogni chiamata (FC8).
3. **LUT tutte in memoria.** `FiltersPreloader` (avviato dalla Home) inizializza tutte le
   classi: ognuna tiene un `CIColorCube` 64³ RGBA float ≈ **4 MB** → circa **230 MB** fissi,
   più le copie di `LUTFilterCache` (camera) e `VideoFilterCache` (video). Con poca memoria
   il sistema comprime/libera pagine e l'interfaccia scatta.
4. **I filtri Film 1–10 non sono nel preloader**: il primo tap su ciascuno legge 3 MB dal disco
   e li espande sul main thread → scatto visibile.
5. **Vintage (Vision + 3 medie) ricalcolato a ogni filtro** (§4 P3), sul main thread.
6. **Lavoro inutile in background** che compete per la GPU: `BackgroundProcessor` (fino a 18
   render all'apertura), timer di monitoraggio mai fermati (§4 P5).
7. **Barra filtri SwiftUI ricostruita** a ogni tocco (§4 P6), 64 card con ombre e blur.
8. **14 `asyncAfter` con ritardi fissi** (0,1–0,7 s) per coordinare UI e caricamento:
   aggiungono attesa percepita e possono riordinare gli aggiornamenti.
9. **Debounce di 0,3 s sul tap dei filtri** (B3): oltre a perdere la selezione, rende
   "lenta" la barra quando si scorre toccando.
10. **`UIImageView` con immagine da 3 MP ri-assegnata** a ogni frame: decodifica/upload
    texture a ogni cambio. Una `MTKView` che disegna direttamente il `CIImage` (come
    `CameraPreviewView`) evita copie e conversioni.
11. **Oltre 260 `print`** nel controller (e migliaia nei filtri) eseguiti anche durante i
    drag: in Debug rallentano molto, e falsano le misure.

### 13.3 Come misurare

- **Signpost**: aggiungere `os_signpost` (categoria `PhotoEdit`) intorno a: apertura,
  selezione filtro, refresh, render, export. Con `OSSignposter` si leggono in Instruments.
- **Instruments** su dispositivo reale (meglio il modello più vecchio supportato, es. iPhone XS/11,
  e uno Pro con foto 48 MP), build **Release**:
  - *Time Profiler* + *Hangs*: cosa occupa il main thread al tap sui filtri e al salvataggio.
  - *Animation Hitches*: scorrimento barra filtri, apertura pannelli, drag degli slider.
  - *Allocations / VM Tracker*: picco memoria all'apertura di una foto 48 MP e dopo aver
    visitato tutte le cartelle filtri.
  - *Metal System Trace*: se la GPU è satura durante il drag.
- **Test di performance in XCTest** (`measure(metrics: [XCTClockMetric(), XCTMemoryMetric()])`):
  rendering anteprima con 3 effetti attivi, export 48 MP, applicazione di ciascun filtro.
  Servono come soglia: un refactoring che peggiora i tempi fa fallire il test.
- **Scenario manuale fisso** da ripetere a ogni fase: apri foto 48 MP → scorri e tocca 10
  filtri → apri Strumenti → trascina esposizione 5 s → grana 5 s → salva. Registrare tempi
  e hitch prima/dopo.

### 13.4 Interventi, in ordine di resa

1. Anteprima calcolata una volta (R1) + niente debounce sui filtri (B3): massimo guadagno, poco codice.
2. Togliere `BackgroundProcessor`, timer, `print` nel percorso caldo (§9).
3. Vintage analizzato una volta per foto (P3).
4. Pipeline `CIImage` unica con un solo `CIContext` (P1) e coda di render con cancellazione (P2).
5. LUT caricate al primo uso e condivise in un'unica cache (`LUTFilterCache`) tra camera,
   editor e video, con limite di memoria (NSCache), invece di 64 singleton sempre in RAM.
6. Anteprima Metal al posto di `UIImageView` (R3, 13.2 #10). ✅ *Fase 10b.*
7. Barra filtri osservabile invece di ricreata (P6), miniature generate in background.
8. Sostituire gli `asyncAfter` con transizioni guidate dallo stato dei pannelli (U1).

---

## 14. Vintage: com'è oggi e come trasformarlo in "rullino automatico"

**Idea di partenza:** analizzare la foto e applicare il filtro più adatto per farla sembrare
scattata su pellicola. **Oggi non lo fa:** Vintage non sceglie nessun filtro.

### 14.1 Come funziona oggi

`SmartVintageEngine.recommendLook(for:filterName:)` (`SmartVintageEngine.swift:120`):

1. **Analisi** (`analyze`, `:643`) sull'immagine di editing (3 MP): media colore totale e
   del centro (`CIAreaAverage`), minimo/massimo (`CIAreaMinimum/Maximum`), quantità di
   dettaglio (`CIEdges` + media) e volti (Vision `VNDetectFaceRectanglesRequest`) con il
   colore medio del volto più grande. Ne escono 12 numeri: luminosità media, gamma dinamica,
   saturazione, calore, dettaglio, copertura/luce/calore dei volti, luce/saturazione/calore
   del centro.
2. **Look**: l'editor chiama sempre con `filterName: nil`, quindi si usa **solo
   `buildAutoLook`** (`:132`). Il risultato è una micro-correzione:

   | Parametro | Intervallo possibile | Effetto reale |
   |-----------|----------------------|---------------|
   | Esposizione | −0,06 … +0,10 EV | quasi invisibile |
   | Ombre | 0 … 0,08 | — (vedi sotto) |
   | Contrasto | 0,95 … 1,04 | quasi invisibile |
   | Black lift | 0,010 … 0,040 | quasi invisibile |
   | Vignetta | 0,012 … 0,045 | invisibile (×1,1, ridotta sulle foto allungate) |
   | Colore, fade, grana, blur, filtro | sempre 0 / nessuno | — |

3. **Applicazione nell'editor**: esposizione/contrasto/ombre prima del filtro manuale, lift e
   vignetta dopo (`applyFilterAIPreFilterAdjustments`, `applyCurrentToneAndVintageEffects`).

**Il cambiamento più visibile quando si accende Vintage è in realtà un bug**: le ombre
diventano > 0, quindi parte `CIHighlightShadowAdjust` con `highlights = 0`, cioè recupero
alte luci al massimo (B2). Le alte luci si appiattiscono: è quello che l'utente vede come "effetto".

### 14.2 Problemi

| # | Problema | Dove |
|---|----------|------|
| V1 | **Non sceglie un filtro.** L'idea "il rullino giusto per questa foto" non esiste nel codice. | — |
| V2 | **~460 righe mai eseguite.** `buildLook`, `baseLook`, `baseStrength` e `VintageFilterFamily` (ricette per famiglia: expired, film, cinematic, sicilianMood, analogSunlight, classic) partono solo con un nome di filtro, ma l'editor passa sempre `nil`. Il ramo "nessun filtro → scegli una famiglia" (`analogSunlight`/`film`/`autoRoll`) non viene mai raggiunto perché `isStandalone` esce prima. | `SmartVintageEngine.swift:176-634`, `:879` |
| V3 | **Valori calcolati e buttati.** `coolTint` viene forzato a 0; saturazione, grana e `skinProtection` vengono calcolati e salvati, ma l'editor non li applica (vedi T2). | `:451`, editor `:912`, `:950` |
| V4 | **Misure poco affidabili.** `CIAreaMinimum/Maximum` lavorano per canale su tutta l'immagine: basta un pixel nero e uno bianco e la "gamma dinamica" vale quasi 1. La saturazione viene calcolata sul *colore medio*, quindi una scena con rosso e blu forti risulta grigia (saturazione bassa). Il calore usa solo la media globale. | `analyze` |
| V5 | **Volti nel posto sbagliato.** Vision riceve l'orientamento EXIF, ma il campione di colore viene preso sul `CIImage` non ruotato: con foto non `.up` (quelle non ridimensionate) il colore "del volto" viene da un'altra zona. Lo stesso vale per la zona "centro". | `detectFaceMetrics`, `:745` |
| V6 | **Lento e sul main thread**: `CIEdges` a 3 MP + 5 riduzioni + Vision, tutto sincrono quando si tocca il pulsante (dopo la fase 1 almeno una sola volta per foto). Per le statistiche bastano 256–512 px. | `filterAI` |
| V7 | **UI.** Toggle binario; la barra d'intensità `FilterAIIntensityBarView` esiste ma non viene mai mostrata (`showFilterAIIntensityBar` non ha chiamanti) e comunque arrotonda a 0/1. Tre nomi per la stessa cosa: Vintage, `smartVintage*`, `filterAI*`. | editor `:3984-4130` |

### 14.3 Proposta: "Rullino automatico"

Obiettivo: un tocco → l'app sceglie il filtro (rullino) adatto, una correzione di base e
quantità di grana/vignetta coerenti, e spiega in breve perché. L'utente può scorrere le
alternative e regolare l'intensità.

**1. Analisi v2 (veloce e affidabile)**
- Lavora su una miniatura 256 px già ruotata (`oriented(.fromEXIF)`), in background,
  una volta per foto (< 50 ms).
- Statistiche lette direttamente dai pixel della miniatura (64×64 basta per i colori):
  percentili di luminosità p5/p50/p95 (gamma dinamica vera, sotto/sovraesposizione),
  *colorfulness* (metrica Hasler–Süsstrunk) invece della saturazione del colore medio,
  temperatura stimata (grigio-mondo) separata per ombre e luci, dominante verde/magenta.
- **Tipo di scena con Vision on-device**: `VNClassifyImageRequest` (etichette tipo
  spiaggia, tramonto, neve, cibo, città, interno, notte, ritratto, paesaggio, vegetazione),
  più volti (`VNDetectFaceRectanglesRequest`) e persone. Nessun modello da scaricare, nessun dato
  che lascia il telefono.
- Dati EXIF se presenti: ora dello scatto, flash, ISO (notte/interno).

**2. Profilo della scena** → un piccolo struct, per esempio:
`luce: bassa/normale/forte`, `contrasto: piatto/normale/duro`, `colore: spento/normale/vivace`,
`temperatura: fredda/neutra/calda`, `soggetto: ritratto/paesaggio/città/cibo/notte/…`.

**3. Catalogo dei filtri con caratteristiche** (solo metadati, il look dei filtri non cambia):
per ogni filtro poche etichette, per esempio *caldo/freddo, contrasto, saturazione,
B/N, adatto alla pelle, adatto a luce bassa, adatto a cielo/mare/vegetazione*. 64 righe da
compilare una volta guardando i filtri; si possono anche misurare in automatico applicando
ogni filtro a una tavola colori di prova (spostamento di tinta, contrasto, saturazione).

**4. Scelta in due passi**
- *Regole*: punteggio di compatibilità scena ↔ filtro (es. ritratto caldo → filtri
  "pelle", niente Expired forti; paesaggio piatto e spento → rullino saturo e contrastato;
  notte/interno → Cinematic/800T; cielo e mare → filtri che non virano il blu).
- *Verifica sull'immagine vera*: i 3–5 candidati migliori vengono applicati alla miniatura
  128 px con `FilterManager.applyFilter` (pochi ms l'uno) e si misura il risultato:
  niente alte luci bruciate o ombre chiuse, tono della pelle dentro l'intervallo naturale,
  mezzitoni vicini al target. Vince il punteggio combinato.

**5. Ricetta finale** = filtro scelto + intensità (0,6–1,0 secondo quanto "spinge" il filtro
su quella foto) + correzione di base (esposizione per portare la mediana a ~0,45–0,5,
bilanciamento del bianco leggero) + grana e vignetta "da pellicola" proporzionate alla scena
(meno grana sui volti e sui cieli lisci, più su scene ricche di dettaglio). Tutti valori che
l'editor già sa applicare con i suoi strumenti.

**6. UI**
- Pulsante "Auto" (o il nome che preferisci, al posto di "Vintage"): applica la scelta e
  mostra una didascalia breve tipo "Portra · luce calda, ritratto".
- Nella barra filtri, una riga "Consigliati" in testa con i primi 3 candidati.
- Toccando di nuovo "Auto" si passa al candidato successivo; uno slider regola l'intensità
  dell'intera ricetta (`SmartVintageLook.scaled(by:)` esiste già).
- Tutto finisce in `PhotoEditState` come valori normali (filtro, intensità, regolazioni):
  l'utente può ritoccarli, e salvataggio/riapertura non richiedono una nuova analisi.

**7. Personalizzazione (opzionale, dopo)**: ricordare in locale quali suggerimenti l'utente
tiene o cambia e alzare il punteggio dei filtri che preferisce per scene simili.
`SmartCacheManager.recordFilterUsage` raccoglie già l'uso dei filtri, ma oggi nessuno lo legge.

### 14.6 Com'è stato fatto (19/12/2026)

- **Catalogo misurato**, non compilato a mano: `FilmCatalog.swift` contiene il carattere di
  ognuno dei 64 filtri (calore, verde/magenta, contrasto, luminosità, saturazione, B/N,
  quanto sposta la pelle, grana propria), misurato applicandolo a una tavola colori di prova
  (`FilmCatalogChart`: rampa di grigi, tre pelli, cielo, mare, verde, rosso, giallo).
  `FilmCatalogMeasurementTests` rimisura tutto: se un filtro cambia il test fallisce e scrive le
  righe nuove in `FilmCatalog.generated.txt` (cartella `FILM_CATALOG_OUTPUT` o tmp).
  Dalla misura: **Ilford HP5** nell'editor ha contrasto 0 e luminosità −0,16 sui grigi
  (appiattisce tutto): da guardare nella fase filtri, intanto è escluso dalla scelta.
- **Analisi** (`AutoRoll.analyze`, `FilmLookMetrics`): miniatura 256 px, percentili p5/p50/p95,
  colorfulness Hasler–Süsstrunk, calore e verde/magenta sui mezzitoni, dettaglio; volti e
  `VNClassifyImageRequest` → soggetti (ritratto, notte, mare, neve, tramonto, cibo, città,
  natura, paesaggio). Nel simulatore Vision non restituisce etichette: va provato su dispositivo.
- **Scelta** (`AutoRoll.recommend`): punteggio dal catalogo sul risultato previsto, poi i 6
  migliori vengono applicati a una miniatura 160 px e rimisurati (dominanti, gamma, colore,
  clipping in più, "deriva dei neutri" cioè nebbia/cielo/muri che prendono una dominante).
  Ritratti: penalità a chi sposta la pelle. Luce bassa: piccolo premio alla grana.
  B/N solo per foto senza colore (colorfulness < 0,06). Restituisce 3 candidati di famiglie
  diverse (Base, Sicilian Mood, Film, Expired, Cinematic). Deterministico.
- **Ricetta** (`AutoRoll.look`): esposizione verso mediana ~0,47 (max ±0,35), lift dei neri da
  pellicola, vignetta 0,25. Dipende solo dalle statistiche (non da Vision), così riaprendo la
  foto si ricalcola identica. Grana aggiunta solo se il filtro ne ha poca (0,15 ritratti,
  0,22 normale, 0,35 luce bassa), e mai se l'utente ne aveva già impostata.
- **UI**: il pulsante resta "Vintage". Primo tocco: analisi in background (pulsante disattivato
  intanto) e primo candidato; tocchi successivi: 2/3, 3/3; poi si spegne e tornano filtro e
  grana di prima. Didascalia breve sotto la barra ("Kodak Ektar · luce calda 1/3"), annunciata
  anche a VoiceOver; testi in 8 lingue (`auto_*`).
- **Tolto**: tutto il vecchio motore `SmartVintageEngine` (~820 righe: famiglie, ricette, analisi
  min/max). Resta solo la struttura `SmartVintageLook` usata da stato, salvataggio e renderer.
- **Test**: `AutoRollTests` (11, immagini sintetiche calda/fredda/scura/grigia: statistiche,
  3 famiglie diverse, niente B/N su foto a colori, nessun calore in più su foto calde,
  determinismo, esposizione, grana, etichette Vision, didascalie tradotte, ritratti).
- **Provato nel simulatore** sulla foto della cascata: Kodak Ektar → Sicilian Mood 4 →
  Cinematic 10 → spento (torna CineStill). Un primo giro proponeva Cinematic 16 (quasi B/N)
  perché la soglia del B/N era troppo alta: corretta.
- **Non fatto**: riga "Consigliati" nella barra filtri, slider d'intensità della ricetta,
  personalizzazione (punto 7), EXIF (ora, ISO). Il nome "Vintage" resta.

### 14.4 Cosa si butta e cosa si tiene

- **Si tiene**: l'idea delle "protezioni" (volti, scene lisce, scene scure), `smoothstep`,
  `SmartVintageLook.scaled(by:)`, la rilevazione dei volti (corretta per l'orientamento).
- **Si butta**: `buildLook`/`baseLook`/`VintageFilterFamily` (V2), le misure min/max e la
  saturazione del colore medio (V4), la barra 0/1 (V7), le chiavi doppie `smartVintage*`/`filterAI*` (S2).

### 14.5 Dove entra nel piano

- Dipende da: **B2** (alte luci), **fase 1** (già fatta: analisi una volta per foto),
  **`PhotoEditState`** (fase 4) e **pipeline unica** (fase 5), così la ricetta si applica in un
  solo render.
- Usa i filtri esistenti **senza cambiarne il look**: serve solo il catalogo di metadati.
  Per questo può stare tra l'ottimizzazione e la fase filtri, come fase a sé:
  **7b. Rullino automatico** (analisi v2 → profilo → catalogo → scelta → UI).
- Test: `SceneAnalysisTests` (immagini sintetiche: piatta, contrastata, calda, fredda, scura,
  con un volto ruotato → valori attesi), `AutoRollTests` (per una serie di foto campione il
  filtro scelto appartiene all'insieme atteso, il risultato non brucia le alte luci),
  determinismo (stessa foto → stessa scelta).
