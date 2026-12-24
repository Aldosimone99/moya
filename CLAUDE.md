# CLAUDE.md

Guida al progetto per Claude Code (e per chi ci lavora).

## Cos'è

App iOS di fotocamera ed editing con look "pellicola", pubblicata come **moya**
(display name `moya`, bundle id `com.aldosimones.moya`, categoria Photography).
Il progetto Xcode e la cartella si chiamano ancora "Simple Camera".

Funzioni principali: scatto foto e video con filtri live, galleria interna
(tocco = schermo intero, pressione lunga = selezione),
editing foto (filtri, intensità, 9 regolazioni, blur, grana, annulla/ripeti, prima/dopo, condividi),
editing video con filtri e grana, impostazioni e scelta lingua.

## Stack

- **UIKit programmatico** (niente SwiftUI). Swift 5, Xcode con `objectVersion = 77`.
- **Gruppi sincronizzati col file system**: ogni file dentro `Simple Camera/` entra
  automaticamente nel target. Non serve toccare `project.pbxproj` per aggiungere file,
  ma attenzione: anche file spazzatura in quella cartella finiscono nel bundle.
- Elaborazione immagini: **Core Image** (`CIColorCube` da LUT, un `CIColorKernel` Metal per la grana,
  compilato al primo uso dal sorgente in `FilmGrain.swift`), **Metal** per disegnare le anteprime,
  **AVFoundation** per camera e video (`AVVideoComposition` con compositor custom).
- Deployment target app: **iOS 16.0** (i target di test sono a 18.2).
- Nessuna dipendenza esterna (Google Mobile Ads è stato rimosso a dicembre 2026).
- Localizzazioni: en, it, fr, es, de, ru, zh-Hans, zh-HK
  (`Localizable.strings`, helper `"chiave".loc` in `String+Localization.swift`). Una chiave nuova va aggiunta
  in tutte e 8 le lingue, come i motivi dei permessi in `InfoPlist.strings`: lo controlla `LocalizationTests`.
- `PrivacyInfo.xcprivacy`: se si usa un'altra API "con motivo" (spazio su disco, avvio del sistema…) va dichiarata lì.
- Font: Playfair Display (i `.ttf` sono nella root del repo e dichiarati in `Info.plist`).

## Build ed esecuzione

```bash
xcodebuild -project "Simple Camera.xcodeproj" -scheme "Simple Camera" \
  -destination 'generic/platform=iOS Simulator' build
```

Unico scheme: `Simple Camera`. La build compila (verificato 19/12/2026); il bundle
Debug pesa ~53 MB, di cui ~30 di LUT `.dat` (~0,8 MB l'una). I test unitari (`Simple CameraTests`) contengono
`FramePipelineTests` (pipeline filtri della fotocamera), `FilmGrainTests` (grana: toni, media, colore, stessa misura a ogni risoluzione), `CameraZoomTests` (livelli di zoom e punto di messa a fuoco), `CameraPhotoOptionsTests` (12/48 MP e miniature della barra filtri), `StorageCleanerTests` ("Ottimizza Spazio"), `LocalizationTests` (stesse chiavi e segnaposto in ogni lingua) e `FilmLookTests` (ricette dei filtri,
LUT, colore uguale con e senza grana) e `FilterCatalogTests` (catalogo, miniature) e `PhotoEditToolsTests` (regolazioni, annulla/ripeti) e `FilmCatalogMeasurementTests` (carattere misurato di ogni filtro:
se cambia, è cambiato un look) e `FilterQualityAuditTests` (inversioni di tono, banding, nero, B/N neutri) e
`VideoRecorderTests` (dimensioni e file prodotto dal registratore video) e
`PhotoCaptureProcessorTests` (orientamento, mirror, crop, filtro e grana dello scatto) e
`PhotoEditExporterTests` (P3, metadati, orientamento del JPEG salvato) e `PhotoEditLayoutTests`
(anteprima dell'editor sugli stessi iPhone) e
`CameraLayoutTests` (layout della camera su iPhone da 375×667 a 440×956) e
`GalleryThumbnailStoreTests` (proporzioni, orientamento e cache su disco delle miniature) e
`HalationTests` (alone rosso di Cine 800T) e
`VideoEditSettingsTests` (aprire l'editor video non perde le impostazioni salvate) e
`VideoEditExportTests` (video esportato: fotogrammi e tempi, orientamento, colori, regolazioni, grana in movimento, errori, ripresa dal background) e
`GalleryImporterTests` (ordine, annullamento, metadati e colore dei file importati, condivisione senza posizione) e
`GalleryStoreTests` (elenco, file e indice sempre d'accordo; modifica ed eliminazione per id) e
`GalleryViewerTests` (schermo intero: geometria, voce mostrata dopo eliminazioni, decodifica) e
`GalleryStorageTests` (indice rovinato, pulizia, eliminazione e ricompressione: nessuna foto persa) e
`FilterComparisonSheetTests` (fogli JPEG di confronto dei filtri, gira solo con
`TEST_RUNNER_FILTER_SHEET_OUTPUT`, vedi `task-filtri.md`);
si lanciano con `xcodebuild test ... -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`. La fotocamera reale richiede un dispositivo:
nel simulatore la camera mostra una scena animata di prova (`SimulatorCameraService`) con filtri, grana e
registrazione video funzionanti; lo scatto foto, l'audio e le lenti reali vanno provati su dispositivo.

## Struttura

```
Simple Camera/                 # sorgenti dell'app (target principale)
  AppDelegate, SceneDelegate   # la window la crea SceneDelegate → LaunchScreenViewController (splash) → Home
  Theme.swift                  # ThemeManager, MOYAColors (anche i colori comuni a camera ed editor), .themeChanged, UIFont.moyaTitle

  Home/HomeViewController.swift # griglia (diffable su `stableID`), selezione, apertura di camera/import/schermo intero.
                               #   Elenco e file li cambia solo `GalleryStore`, mai la Home
  Home/GalleryActions.swift    # modifica, condividi, salva, elimina (per selezione e schermo intero); errori e avvisi
                               #   vanno sulla schermata davanti a tutte
  Home/GallerySpaceAdvisor.swift # pulizia automatica e proposta di liberare spazio
  Home/HomeHeaderView.swift, HomeTabBarView.swift # riga in alto; tab bar (`embedTabBar`, anche per l'import)

  Import/GalleryViewController.swift # import dal rullino Foto: griglia e selezione
  Import/PhotoLibraryQuery.swift, ImportFilterBar.swift, ImportProgressView.swift
                               # album/tipo/ordine da mostrare, i loro menu, avanzamento

  # Galleria interna (piano in GALLERY_REFACTORING.md)
  Gallery/GalleryItem.swift    # modello di una voce (campi = JSON dell'indice: non rinominarli), `stableID`
  Gallery/GalleryStore.swift   # unico che modifica elenco, indice e file (add, replace, delete)
  Gallery/GalleryVideo.swift   # video già letto (miniatura, durata): le attese stanno qui, lo store resta sincrono
  Gallery/GalleryImporter.swift # un file alla volta, originale, annullabile (HEIC → JPEG)
  Gallery/GalleryExport.swift  # "Salva" nel rullino e "Condividi" (senza posizione), sempre dal file
  Gallery/GalleryIndex.swift   # legge l'indice in UserDefaults e lo ripara dai file se è rovinato
  Gallery/GalleryStorage.swift # eliminazione, unica pulizia degli orfani (Home e Impostazioni), ricompressione
  Gallery/GalleryViewer*.swift, VideoScrubberView # schermo intero: schermata, pagine foto/video, geometria pura
  Gallery/ImageCell, GalleryActionBarView, GalleryEmptyStateView, DeleteConfirmationView, GalleryFeedback, MediaPreviewOverlay
  GalleryThumbnailStore.swift  # miniature: ImageIO + cache su disco in Caches/GalleryThumbnails

  Camera/CameraViewController.swift # schermata: controlli, pannelli (`Panel`), impostazioni
                               #   +Session: sessione, permessi, zoom, fuoco, esposizione; +Capture: scatto e registrazione
  Camera/CameraFrameEffects.swift # specchio, filtro e grana di ogni frame: uguali per anteprima, video e foto
  Camera/CameraService.swift   # AVCaptureSession, coda sessione, permessi, interruzioni; avvisa via CameraServiceDelegate.
                               #   Sul retro usa la fotocamera virtuale: le lenti sono fattori di zoom (`CameraLenses` in CameraZoom)
  Camera/CameraZoom.swift      # livelli della pillola (`ZoomLevels`, puro) e lenti
  Camera/CameraLayout.swift    # modello puro: schermo + safe area → rettangoli. Per spostare un controllo si cambia qui
  Camera/CameraPreviewView.swift # CAMetalLayer, riceve CIImage, 2 frame in volo
  Camera/VideoRecorder.swift   # AVAssetWriter, H.264 + AAC, dimensioni dal frame reale
  Camera/PhotoCaptureProcessor.swift # foto in background a piena risoluzione
  Camera/CaptureReviewViewController.swift, CapturedVideo.swift # revisione di foto e video, salvataggio del video
  Camera/SimulatorCameraService.swift, CameraSettings.swift, CameraLog.swift (`camLog`)
  Camera/Controls/             # otturatore, pillola zoom, menu, barra filtri, fuoco/esposizione
                               #   `FiltersBarView`: striscia di pellicola con famiglie a linguette, sopra l'otturatore
  Camera/CameraFilterThumbnails.swift # le sue miniature dall'inquadratura, una volta al secondo a barra aperta

  # Filtri e grana
  Camera/FilmLook.swift, CameraFilmLook.swift, FramePipeline.swift, LUTFilterCache.swift # ricette e loro applicazione
  Camera/FilmGrain.swift       # l'unica grana dell'app (filtri e strumento), vedi sotto
  FilterCatalog.swift, FilterManager.swift, FilmCatalog.swift, FilmLookMetrics.swift, LUTLoader.swift
  Freefilters/, Sicilianmood/, FilmFiltersPremium/, ExpiredFilters/, CinematicFilters/, RetroFilters/ # solo LUT .dat

  PhotoEdit/PhotoEditViewController.swift # editor: `state` aggiorna anteprima, barre e cronologia; +AutoRoll = "Vintage"
  PhotoEdit/PhotoEditCanvasView, PhotoEditPreviewView, PhotoEditLayout # zoom, anteprima Metal, geometria pura
  PhotoEdit/PhotoEditRenderer, PhotoEditToneAdjustments # grafo CIImage: tono → filtro → effetti
  PhotoEdit/PhotoEditExportJob, PhotoEditExporter # render a piena risoluzione; JPEG P3 con EXIF
  PhotoEdit/PhotoEditState, PhotoEditStore, PhotoEditHistory, PhotoEditSource # stato, salvataggio, annulla/ripeti, foto di partenza
  PhotoEdit/EditorPanelHost.swift # un pannello in basso alla volta (anche per l'editor video)
  PhotoEdit/Panels/            # filtri, strumenti, regolazioni, blur, grana (condivisi con video e fotocamera)

  VideoEdit/VideoEditViewController.swift # editor; le impostazioni si salvano solo a esportazione riuscita (VideoEditSaver)
  VideoEdit/VideoEditComposition.swift    # `VideoEditParameters` e l'unica composizione (anteprima = esportazione)
  VideoEdit/VideoTrackInfo.swift          # dati della traccia, letti una volta (API asincrone)
  VideoEdit/VideoFilterCompositor.swift   # il grafo di ogni fotogramma
  VideoEdit/VideoEditExporter.swift       # se l'app va in background riparte al rientro
  VideoEdit/VideoColor.swift              # Rec. 709: spazio e metadati di ogni video letto o scritto

  Settings/                    # impostazioni, "Ottimizza Spazio" (StorageCleaner)
  *.lproj/                     # localizzazioni e storyboard

Scripts/cube2dat.py            # converte LUT .cube nel formato binario .dat
Scripts/filmlab/, filmdata/    # pellicole da datasheet: modello, parametri (films.json), curve CSV
Scripts/pack_lut.py            # alleggerisce le LUT .dat (8 o 16 bit, numpy)
Scripts/lut_similarity.py      # misura le LUT: coppie simili, cluster, asse dei grigi (numpy)
Scripts/fix_lut_ripple.py      # toglie il dente periodico di una LUT (usato per FILM 9)
                               #   (fuori da Simple Camera/ per non finire nel bundle)
```

## Come funzionano i filtri

Ogni filtro è una ricetta `FilmLook` (`Camera/FilmLook.swift`, elenco `FilmLook.all`):
`.lut` (LUT + grana),
`.gradedGrainLUT` (Expired BW/Sepia, grana più contrastata)
o `.classic` (le 7 pellicole base di `CameraFilmLook`: tutte LUT costruite dai datasheet di Kodak, Fujifilm e
Ilford: negativo + carta da stampa, diapositiva per Velvia, uno strato solo per HP5). Si ritoccano in
`Scripts/filmlab/films.json`, si rigenerano con `python3 Scripts/filmlab/filmlab.py build/filmlab` e si copiano in
`Freefilters/`: `ektar100`→`KodakEktar100`, `gold200`→`KodakGold200`, `portra400`→`KodakPortra400`,
`portra800`→`KodakPortra800`, `vision500t`→`CineStill800T`, `velvia100`→`FujiVelvia100`, `hp5`→`IlfordHP5`; poi si
rigenerano i tratti di `FilmCatalog`). Cine 800T aggiunge l'alone rosso attorno alle luci (`CIImage.halation()`, prima della LUT). La LUT `.dat` (header `UInt32` con la
dimensione + N³ triplette RGB a 8 bit, 16 bit o `Float32`) la carica `LUTFilterCache` al primo uso.
`FramePipeline.filtered(_:look:grain:)` porta l'immagine nello spazio della ricetta,
la applica e torna indietro: lo usano camera, editor (dentro il grafo), `FilterManager`
(per le `UIImage`) e il video. Nel repo non ci sono file `.cube`: le LUT
nuove vanno convertite con `python3 Scripts/cube2dat.py <cartella_cube> <cartella_dat>` e poi alleggerite con
`python3 Scripts/pack_lut.py <cartella_dat>`.

`FilterCatalog` (`FilterCatalog.swift`) è l'elenco tipizzato dei filtri: id stabile (il nome
salvato nelle modifiche, es. `"Kodak Ektar"`: non va mai rinominato), nome mostrato senza
marchi ("Ektar"), categoria (base o cartella) e miniatura dell'asset. L'editor foto e il
Rullino automatico lavorano con l'id; `FilterManager.filters` (`"Normale"` + gli id) resta per
la fotocamera e l'editor video, che usano l'indice (il video salva anche il nome). La barra
dell'editor (`PhotoEditFiltersBarView`, anche per il video) mostra la foto col filtro
(`FilterThumbnailRenderer`) e il nome; un secondo tocco apre l'intensità.

**Grana** (`FilmGrain`): grumi morbidi di due misure, più forte nei mezzi toni bassi e quasi nulla nel bianco e nel
nero; neutra sui grigi, con poca parte di colore per canale; non cambia la luminosità media. La misura è una frazione
del lato lungo (`referenceSide`), quindi anteprima, file e video coincidono senza fattori di scala. Nei video il
disegno cambia 24 volte al secondo (`FilmGrain.seed(at:)`, dipende solo dal tempo). Il "velo" della vecchia grana in
soft light fa parte del colore dei filtri e resta (`grainVeil`); `FilmGrainOptions.averaged` = solo il colore
(miniature). Il kernel vuole valori non lineari in [0, 1].

**Aggiungere un filtro** richiede oggi: LUT `.dat` in una delle cartelle, voce in
`FilmLook.all` e in `FilterCatalog.all` (stesso id), imageset miniatura in `Assets.xcassets`
(nome = id senza spazi, minuscolo) e i tratti misurati in `FilmCatalog.entries` (il test
`FilmCatalogMeasurementTests` stampa quelli reali se mancano). `FilmLookTests` e
`FilterCatalogTests` verificano ricette, LUT, miniature, nomi e che non restino LUT orfane.
**Togliere un filtro**: mai riusarne l'id; aggiungerlo a `FilterCatalog.removedIDs` col filtro
che lo sostituisce, così foto e video salvati si aprono ancora (Expired 7 → Expired 1 e i 20 doppioni tolti il 20/12/2026,
vedi `task-filtri.md`). I nomi mostrati delle cartelle sono numerati di seguito, senza buchi.

## Stato monetizzazione

L'app è tutta gratuita: codice premium, StoreKit e annunci sono stati tolti il 22/12/2026 (è nella cronologia di git).

## Convenzioni del codice

- Commenti e log in italiano. Niente `print`: si usa `camLog` (solo Debug).
- Stato globale tramite singleton e `UserDefaults`; comunicazione tra schermate con
  delegate e `NotificationCenter` (`.themeChanged` è in `Theme.swift`).
- Le foto/video dell'app vengono salvati in `Documents/` (JPEG + miniature);
  il rullino Foto si usa per import ed export.
- Messaggi di commit brevi in inglese ("fixed gallery", "fixed slide speed").

## Insidie note

- File sotto le ~600 righe: una schermata tiene stato e coordinamento, viste e lavoro sui file stanno in tipi propri.
- Fotocamera: mai impostare `activeFormat` a mano. Un formato a 1080p non offre i 48 MP, e ogni cambio di preset azzera
  zoom, cadenza e dimensioni dello scatto (li rimette `setSessionPreset`). Le foto usano sempre il preset `.photo`.
- Due grane sovrapposte (filtro + strumento) devono avere semi diversi, o si vedono striature.
- `focusPointOfInterest` è in coordinate del sensore in orizzontale: la conversione è in `CameraViewController.sensorPoint`.
- Video: rendere e leggere sempre con `VideoColor.space`. Con `CGColorSpace.itur_709` o sRGB ogni passaggio schiarisce.
- I testi dei permessi nelle build settings sono di riserva: quelli mostrati sono in `InfoPlist.strings`.
- I nomi delle LUT nel bundle devono essere unici: i gruppi sincronizzati copiano
  tutti i `.dat` nella root del bundle e `LUTFilterCache` li cerca da lì.
- I filtri Core Image "fotografici" (`CIPhotoEffect*`) dipendono dallo spazio di lavoro del contesto: se se ne
  aggiunge uno a una ricetta va calcolato sempre in sRGB. Oggi nessuna ricetta li usa.
- `CGImageDestinationCopyImageSource` senza `kCGImageDestinationMetadata` perde anche EXIF e orientamento.
- Gli imageset hanno un'unica immagine "universal" (senza scale): non
  reintrodurre copie identiche 1x/2x/3x.
