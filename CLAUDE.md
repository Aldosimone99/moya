# CLAUDE.md

Guida al progetto per Claude Code (e per chi ci lavora).

## Cos'è

App iOS di fotocamera ed editing con look "pellicola", pubblicata come **moya**
(display name `moya`, bundle id `com.aldosimones.moya`, categoria Photography).
Il progetto Xcode e la cartella si chiamano ancora "Simple Camera".

Funzioni principali: scatto foto e video con filtri live, galleria interna,
editing foto (filtri, intensità, esposizione, alte luci, blur, grana),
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
Debug pesa ~234 MB: quasi tutto sono le 64 LUT `.dat` (~3 MB l'una). I test unitari (`Simple CameraTests`) contengono
`FramePipelineTests` (pipeline filtri della fotocamera confrontata col vecchio percorso) e
`VideoRecorderTests` (dimensioni e file prodotto dal registratore video) e
`PhotoCaptureProcessorTests` (orientamento, mirror, crop, filtro e grana dello scatto) e
`CameraLayoutTests` (layout della camera su iPhone da 375×667 a 440×956) e
`GalleryThumbnailStoreTests` (ritaglio, orientamento e cache su disco delle miniature);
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
  HomeViewController.swift     # ~4.000 righe: griglia galleria interna, import (PHPicker),
                               #   apertura camera/editor, gestione file video, tema scuro
  CameraViewController.swift   # ~7.500 righe: UI della camera; usa CameraService (sessione),
                               #   CameraPreviewView (preview Metal) e VideoRecorder (video)
  PhotoEditViewController.swift# ~5.400 righe: editor foto
  VideoEditViewController.swift# ~4.300 righe: editor video
  GalleryViewController.swift  # galleria/import dal rullino Foto
  FullScreenImageViewController, PhotoPreviewViewController, PhotoReviewViewController (anteprima foto appena scattata)
  SettingsViewController.swift # impostazioni (~1.900 righe)
  LanguageSelectionViewController.swift

  # Barre e controlli UI
  FiltersBarView, FiltersPagingBarView, CameraFiltersBarView, PhotoEditFiltersBarView
  ToolsBarView, EditModesBarView, PhotoEditToolsView, PhotoEditEffectsToolsBarView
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
                               #   dal frame reale), LUTFilterCache, CameraFilmLook (ricette CIImage),
                               #   FramePipeline (filtro + intensità su CIImage, un solo render)
                               #   PhotoCaptureProcessor (foto in background a piena risoluzione),
                               #   CameraLog (`camLog`, os.Logger solo Debug: usalo al posto di print)
                               #   CameraSettings (impostazioni camera persistite in UserDefaults)
                               #   CameraLayout (modello puro: schermo + safe area → rettangoli di preview,
                               #   otturatore, zoom; testato con le misure di 8 iPhone. Per spostare
                               #   un controllo si cambia qui, non con soglie per modello)
  Freefilters/                 # Kodak Ektar/Gold/Portra, CineStill 800T, Ilford HP5,
                               #   Fuji Velvia, MonoChrome (+ file .cube)
  Sicilianmood/                # Sicilian Mood 1–10
  FilmFiltersPremium/          # Film 1–10 + FilmPremiumToneMapper
  ExpiredFilters/              # Expired 1–17, BW, Sepia
  CinematicFilters/            # Cinematic 1–17
  SmartVintageEngine.swift     # motore "vintage" procedurale

  # Grana e video
  FilmGrain*.swift, UIImage+FilmGrain.swift, GrainIntensityBarView
  VideoFilterCompositor.swift, FilmGrainVideoCompositor.swift (AVVideoCompositing)
  VideoFilterCache.swift, VideoEditingHelpers.swift

  # Cache, memoria, preload
  SmartCacheManager, AdvancedMemoryManager, IntensityCache,
  PhotoEditPreloader, BackgroundProcessor, MetalGPUManager
  GalleryThumbnailStore        # miniature griglia Home: ImageIO + cache su disco in
                               #   Caches/GridThumbnails (rigenerate se la foto è più recente)

  # Monetizzazione (oggi disattivata, vedi sotto)
  PremiumConfig, StoreKitManager, StoreKitConstants, AdManager,
  TemporaryPremiumManager, GlobalPremiumUnlockManager, GlobalPremiumUnlockTest,
  AppStoreLaunchManager

  LUTLoader.swift              # decodifica le LUT .dat (usato dai filtri Freefilters)
  *.lproj/                     # localizzazioni e storyboard

Scripts/cube2dat.py            # converte LUT .cube nel formato binario .dat
                               #   (fuori da Simple Camera/ per non finire nel bundle)
```

## Come funzionano i filtri

Ogni filtro è una classe singleton (`XxxFilter.shared`) in un proprio file, ~320 righe,
quasi identica alle altre: cambiano solo nome classe, nomi file della LUT e quantità
di grana. All'init cerca la LUT `.dat` nel bundle (header `UInt32` con la dimensione
+ N³ triplette RGB `Float32`), la espande in RGBA e crea un `CIColorCube`. I filtri
in `Freefilters/` usano `LUTLoader`; gli altri hanno ancora il loro codice copiato.
Nel repo non ci sono più file `.cube`: le LUT nuove vanno convertite con
`python3 Scripts/cube2dat.py <cartella_cube> <cartella_dat>`. Espone
`isCUBEFileAvailable` e un metodo `apply...(to: UIImage) -> UIImage?`.

`FilterManager.filters` è un array di nomi stringa (`"Normale"`, `"Kodak Ektar"`, …):
l'indice nell'array è usato come id del filtro in tutta la UI, e le miniature si trovano
convertendo il nome (`filterThumbnailNames`). Le categorie (normal/cinematic) sono
calcolate con `hasPrefix`.

**Aggiungere un filtro** richiede oggi: nuovo file classe (copia di uno esistente),
LUT `.dat` nella cartella, nome in `FilterManager.filters`, nuovo `case`
nello switch di `applyFilter`, eventuale mapping miniatura, imageset miniatura in
`Assets.xcassets`, e verificare i percorsi video (`VideoFilterCompositor`/`VideoFilterCache`).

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
  delegate e `NotificationCenter` (nomi in un'estensione di `Notification.Name`
  in cima a `HomeViewController.swift`).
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
  tutti i `.dat` nella root del bundle e `VideoFilterCache` li scopre da lì.
- `KodakPortra400Filter` forza la dimensione a 32 e `FujiVelviaFilter` a `min(dim, 32)`,
  ma le loro LUT sono 64³: `CIColorCube` rifiuta i dati, quindi probabilmente
  viene usato il filtro di fallback. Da verificare su dispositivo.
- Gli imageset hanno un'unica immagine "universal" (senza scale): non
  reintrodurre copie identiche 1x/2x/3x.
