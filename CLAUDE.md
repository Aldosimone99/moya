# CLAUDE.md

Guida al progetto per Claude Code (e per chi ci lavora).

## Cos'è

App iOS di fotocamera ed editing con look "pellicola", pubblicata come **moya**
(display name `moya`, bundle id `com.aldosimones.moya`, categoria Photography).
Il progetto Xcode e la cartella si chiamano ancora "Simple Camera".

Funzioni principali: scatto foto e video con filtri live, galleria interna
(tocco = schermo intero, pressione lunga o "Seleziona" = selezione),
editing foto (filtri, intensità, 9 regolazioni, blur, grana, annulla/ripeti, prima/dopo, condividi),
editing video con filtri e grana, impostazioni e scelta lingua.

## Stack

- **UIKit programmatico** (niente SwiftUI). Swift 5, Xcode con `objectVersion = 77`.
- **Gruppi sincronizzati col file system**: ogni file dentro `Simple Camera/` entra
  automaticamente nel target. Non serve toccare `project.pbxproj` per aggiungere file,
  ma attenzione: anche file spazzatura in quella cartella finiscono nel bundle.
- Elaborazione immagini: **Core Image** (`CIColorCube` da LUT), **Metal**
  (`MetalGPUManager.swift`, `GPUKernels.metal`), **AVFoundation** per camera e video
  (`AVVideoComposition` con compositor custom).
- Deployment target app: **iOS 16.0** (i target di test sono a 18.2).
- Nessuna dipendenza esterna (Google Mobile Ads è stato rimosso a dicembre 2026).
- Localizzazioni: en, it, fr, es, de, ru, zh-Hans, zh-HK
  (`Localizable.strings`, helper `"chiave".loc` in `String+Localization.swift`).
- Font: Playfair Display (i `.ttf` sono nella root del repo e dichiarati in `Info.plist`).

## Build ed esecuzione

```bash
xcodebuild -project "Simple Camera.xcodeproj" -scheme "Simple Camera" \
  -destination 'generic/platform=iOS Simulator' build
```

Unico scheme: `Simple Camera`. La build compila (verificato 19/12/2026); il bundle
Debug pesa ~53 MB, di cui ~30 di LUT `.dat` (~0,8 MB l'una). I test unitari (`Simple CameraTests`) contengono
`FramePipelineTests` (pipeline filtri della fotocamera) e `FilmLookTests` (ricette dei filtri,
LUT, video senza grana, grana scalata) e `FilterCatalogTests` (catalogo, miniature) e `PhotoEditToolsTests` (regolazioni, annulla/ripeti) e `FilmCatalogMeasurementTests` (carattere misurato di ogni filtro:
se cambia, è cambiato un look) e `FilterQualityAuditTests` (inversioni di tono, banding, nero, B/N neutri) e
`VideoRecorderTests` (dimensioni e file prodotto dal registratore video) e
`PhotoCaptureProcessorTests` (orientamento, mirror, crop, filtro e grana dello scatto) e
`PhotoEditExporterTests` (P3, metadati, orientamento del JPEG salvato) e `PhotoEditLayoutTests`
(anteprima dell'editor sugli stessi iPhone) e
`CameraLayoutTests` (layout della camera su iPhone da 375×667 a 440×956) e
`GalleryThumbnailStoreTests` (proporzioni, orientamento e cache su disco delle miniature) e
`HalationTests` (alone rosso di Cine 800T) e
`VideoEditSettingsTests` (aprire l'editor video non perde le impostazioni salvate) e
`VideoEditExportTests` (video esportato: fotogrammi e tempi, orientamento, regolazioni, grana, errori, ripresa dal background) e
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
  AppDelegate.swift            # avvio; forza isPremiumUser = true
  SceneDelegate.swift          # crea la window → LaunchScreenViewController
  LaunchScreenViewController   # splash animato → HomeViewController

  # Schermate (view controller molto grandi)
  HomeViewController.swift     # ~980 righe: griglia, selezione, apertura di camera/import/editor.
                               #   Elenco e file li cambia solo `GalleryStore`, mai la Home; griglia = diffable su `stableID`.
                               #   Per aprire schermate usare `frontController` (sopra può esserci lo schermo intero)
  CameraViewController.swift   # ~7.500 righe: UI della camera; usa CameraService (sessione),
                               #   CameraPreviewView (preview Metal) e VideoRecorder (video)
  PhotoEditViewController.swift# ~2.700 righe: editor foto; un pannello in basso alla volta
                               #   (`EditorPanel`, cambiato solo da `show(_:)`)
  VideoEditViewController.swift# ~2.700 righe: editor video; le impostazioni si salvano solo a
                               #   esportazione riuscita, l'esito lo mostra la Home
  GalleryViewController.swift  # galleria/import dal rullino Foto
  PhotoReviewViewController (anteprima foto appena scattata)
  SettingsViewController.swift # impostazioni (~1.900 righe)
  LanguageSelectionViewController.swift

  # Galleria interna (piano in GALLERY_REFACTORING.md)
  Gallery/GalleryItem.swift    # modello di una voce (campi = JSON dell'indice: non rinominarli), `stableID`
  Gallery/GalleryStore.swift   # unico che modifica elenco, indice e file (add, replace, delete)
  Gallery/GalleryImporter.swift # import dal rullino: un file alla volta, originale, annullabile (HEIC → JPEG)
  Gallery/GalleryExport.swift  # "Salva" nel rullino e "Condividi" (senza posizione), sempre dal file
  Gallery/GalleryIndex.swift   # legge l'indice in UserDefaults e lo ripara dai file se è rovinato
  Gallery/GalleryStorage.swift # eliminazione, unica pulizia degli orfani (Home e Impostazioni), ricompressione
  Gallery/ImageCell, GalleryActionBarView, GalleryEmptyStateView, DeleteConfirmationView, GalleryFeedback
                               # viste della Home (cella, barra azioni, galleria vuota, conferma, toast)
  Gallery/GalleryViewerViewController.swift # schermo intero (tocco nella Home): scorrimento, barre, chiusura; le azioni le fa la Home
  Gallery/GalleryViewerPages.swift, GalleryViewerLayout.swift, VideoScrubberView.swift
                               # pagina foto (zoom) e video (player), geometria pura, cursore del video
  Gallery/MediaPreviewOverlay.swift # anteprima della pressione lunga nell'import
  HomeTabBarView.swift, Theme.swift # tab bar; ThemeManager, MOYAColors e .themeChanged

  # Barre e controlli UI
  FiltersBarView, FiltersPagingBarView, CameraFiltersBarView, PhotoEditFiltersBarView
  ToolsBarView, EditModesBarView, PhotoEditEffectsToolsBarView (fila degli strumenti)
  PhotoEditAdjustment.swift    # le 9 regolazioni a slider (enum) + il loro pannello unico
  PhotoEditHistory.swift       # annulla/ripeti (pila di PhotoEditState)
  PhotoEditPreviewView.swift   # anteprima Metal dell'editor: disegna il grafo CIImage (zoom nitido)
  PhotoEditLayout.swift        # geometria pura dell'anteprima (cornice, trasformazione dello zoom)
  PhotoEditExporter.swift      # JPEG della foto salvata: una codifica in background, P3, EXIF/GPS
  PhotoEditPalette.swift       # colori dell'editor (sfondo, pulsanti, pillola)
  *IntensityBarView.swift      # slider per filtro, esposizione, alte luci, blur, grana
  BlurTypeSelectorView, FilmGrainControlsView, SaveChangesAlertView
  PhotoEditControlComponents.swift, PhotoEditState.swift

  # Filtri
  FilterManager.swift          # elenco nomi filtri (stringhe) + switch che smista
                               #   al singleton del filtro giusto
  Camera/                      # tutto ciò che sta sotto la fotocamera:
                               #   CameraService (AVCaptureSession, coda sessione, permessi, zoom,
                               #   fuoco, interruzioni; avvisa il controller via CameraServiceDelegate),
                               #   Sul retro usa la fotocamera virtuale (tripla/doppia): le lenti
                               #   0,5×/1×/tele sono fattori di zoom, iOS cambia lente senza riconfigurare
                               #   la sessione (wideZoomFactor converte l'1× mostrato nel fattore del device)
                               #   SimulatorCameraService (frame di prova nel simulatore),
                               #   CameraPreviewView (CAMetalLayer, una drawable nuova per frame, riceve CIImage,
                               #   2 frame in volo; copre i cambi di fotocamera con l'ultimo frame sfocato),
                               #   VideoRecorder (AVAssetWriter unico, H.264 + audio AAC, dimensioni
                               #   dal frame reale), LUTFilterCache (LUT al primo uso),
                               #   FilmLook (ricetta CIImage di ognuno dei 42 filtri) e CameraFilmLook
                               #   (le 7 pellicole base), FramePipeline (filtro + intensità su CIImage,
                               #   un solo render; usato da camera, editor, FilterManager e video)
                               #   PhotoCaptureProcessor (foto in background a piena risoluzione),
                               #   CameraLog (`camLog`, os.Logger solo Debug: usalo al posto di print)
                               #   CameraSettings (impostazioni camera persistite in UserDefaults)
                               #   CameraLayout (modello puro: schermo + safe area → rettangoli di preview,
                               #   otturatore, zoom; testato con le misure di 8 iPhone. Per spostare
                               #   un controllo si cambia qui, non con soglie per modello)
  Freefilters/, Sicilianmood/, FilmFiltersPremium/, ExpiredFilters/, CinematicFilters/
                               # solo le LUT .dat dei filtri (niente codice)
  SmartVintageEngine.swift     # motore "vintage" procedurale

  # Grana e video
  FilmGrain*.swift, UIImage+FilmGrain.swift, GrainIntensityBarView
  VideoEditComposition.swift   # `VideoEditParameters` e l'unica composizione video (anteprima = esportazione)
  VideoEditExporter.swift      # esportazione; se l'app va in background riparte al rientro (niente GPU in background)
  VideoFilterCompositor.swift, FilmGrainVideoCompositor.swift (AVVideoCompositing)
  VideoEditingHelpers.swift

  # Cache, memoria, preload
  SmartCacheManager, AdvancedMemoryManager, IntensityCache,
  PhotoEditPreloader, BackgroundProcessor, MetalGPUManager
  GalleryThumbnailStore        # miniature griglia Home: ImageIO + cache su disco in
                               #   Caches/GalleryThumbnails (rigenerate se la foto è più recente)

  # Monetizzazione (oggi disattivata, vedi sotto)
  PremiumConfig, StoreKitManager, StoreKitConstants, AdManager,
  TemporaryPremiumManager, GlobalPremiumUnlockManager, GlobalPremiumUnlockTest,
  AppStoreLaunchManager

  LUTLoader.swift              # decodifica le LUT .dat (usato dai filtri Freefilters)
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
`FramePipeline.filtered(_:look:includeGrain:)` porta l'immagine nello spazio della ricetta,
la applica e torna indietro: lo usano camera, editor (dentro il grafo), `FilterManager`
(per le `UIImage`) e il video (con `includeGrain: false`: la grana fissa è sostituita dalla
sua media, così il colore è uguale alla foto). Nel repo non ci sono file `.cube`: le LUT
nuove vanno convertite con `python3 Scripts/cube2dat.py <cartella_cube> <cartella_dat>` e poi alleggerite con
`python3 Scripts/pack_lut.py <cartella_dat>`.

`FilterCatalog` (`FilterCatalog.swift`) è l'elenco tipizzato dei filtri: id stabile (il nome
salvato nelle modifiche, es. `"Kodak Ektar"`: non va mai rinominato), nome mostrato senza
marchi ("Ektar"), categoria (base o cartella) e miniatura dell'asset. L'editor foto e il
Rullino automatico lavorano con l'id; `FilterManager.filters` (`"Normale"` + gli id) resta per
la fotocamera e l'editor video, che usano l'indice (il video salva anche il nome). La barra
dell'editor (`PhotoEditFiltersBarView`, anche per il video) mostra la foto col filtro
(`FilterThumbnailRenderer`) e il nome; un secondo tocco apre l'intensità.

**Aggiungere un filtro** richiede oggi: LUT `.dat` in una delle cartelle, voce in
`FilmLook.all` e in `FilterCatalog.all` (stesso id), imageset miniatura in `Assets.xcassets`
(nome = id senza spazi, minuscolo) e i tratti misurati in `FilmCatalog.entries` (il test
`FilmCatalogMeasurementTests` stampa quelli reali se mancano). `FilmLookTests` e
`FilterCatalogTests` verificano ricette, LUT, miniature, nomi e che non restino LUT orfane.
**Togliere un filtro**: mai riusarne l'id; aggiungerlo a `FilterCatalog.removedIDs` col filtro
che lo sostituisce, così foto e video salvati si aprono ancora (Expired 7 → Expired 1 e i 20 doppioni tolti il 20/12/2026,
vedi `task-filtri.md`). I nomi mostrati delle cartelle sono numerati di seguito, senza buchi.

## Stato monetizzazione

Con il commit "removed premium" tutto è sbloccato:
`PremiumConfig.isPremiumActive` restituisce sempre `true`, `requiresPremium` sempre
`false`, `AppDelegate` imposta `isPremiumUser = true`, `AdManager` concede subito la
ricompensa senza mostrare annunci. Il codice StoreKit/premium temporaneo è ancora
presente ma inerte. L'SDK Google Mobile Ads, la chiave `GADApplicationIdentifier`
e lo script dSYM per i suoi framework sono stati rimossi: `AdManager` ora è solo
uno stub.

## Convenzioni del codice

- Commenti e log in italiano (con emoji). Molti `print` (oltre 2.300): sono solo debug.
- Stato globale tramite singleton e `UserDefaults`; comunicazione tra schermate con
  delegate e `NotificationCenter` (`.themeChanged` è in `Theme.swift`).
- Le foto/video dell'app vengono salvati in `Documents/` (JPEG + miniature);
  il rullino Foto si usa per import ed export.
- Messaggi di commit brevi in inglese ("fixed gallery", "fixed slide speed").

## Insidie note

- I view controller principali sono enormi: leggere solo la sezione che serve
  (cercare i `// MARK:`) invece del file intero.
- Molta logica usa `DispatchQueue.main.asyncAfter` con ritardi fissi per coordinare
  animazioni e caricamenti: cambiare un ritardo può rompere altro.
- `AppDelegate` crea una window anche se l'app usa le scene (quella valida è in
  `SceneDelegate`); `Info.plist` dichiara anche `Main.storyboard`.
- `Simple Camera.entitlements` contiene chiavi sandbox macOS che su iOS non servono.
- `NSPhotoLibraryUsageDescription` è in italiano nelle build settings mentre le altre
  descrizioni sono in inglese (per localizzarle usare `InfoPlist.strings`).
- I nomi delle LUT nel bundle devono essere unici: i gruppi sincronizzati copiano
  tutti i `.dat` nella root del bundle e `LUTFilterCache` li cerca da lì.
- I filtri Core Image "fotografici" (`CIPhotoEffect*`) dipendono dallo spazio di lavoro del contesto: se se ne
  aggiunge uno a una ricetta va calcolato sempre in sRGB. Oggi nessuna ricetta li usa.
- `CGImageDestinationCopyImageSource` senza `kCGImageDestinationMetadata` perde anche EXIF e orientamento.
- Gli imageset hanno un'unica immagine "universal" (senza scale): non
  reintrodurre copie identiche 1x/2x/3x.
