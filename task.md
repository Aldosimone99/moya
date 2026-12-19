# Refactoring fotocamera

Obiettivo: rendere la fotocamera fluida, affidabile e manutenibile, e sistemarne il
design. Oggi è quasi tutta in `Simple Camera/CameraViewController.swift`
(**7.740 righe, ~190 funzioni, ~150 proprietà, 280 `print`**) che fa da sessione
AVFoundation, pipeline filtri, registratore video, editor di anteprima e UI.

Ogni fase si chiude con build verde e con la checklist manuale in fondo superata
su iPhone vero (il simulatore non ha fotocamera).

---

## 1. Cosa non va (analisi)

### 1.1 Prestazioni della preview live (il problema più grosso)
In `captureOutput(_:didOutput:from:)` (~riga 2205), per **ogni frame** (30 fps):
- si fa `ciContext.createCGImage(...)` → `UIImage` → `cameraView.image` sul main
  thread: copia GPU→CPU e ridisegno di una `UIImageView` a ogni frame;
- con un filtro attivo, `applyFilter(named:to:)` (~riga 2248) crea **un nuovo
  `CIContext()` per frame**, rende in `CGImage`, passa da `UIImage` a
  `FilterManager.applyFilter` (che a sua volta rende di nuovo e stampa log) e torna a
  `CIImage`: 3 render completi per frame invece di zero;
- si fa `DispatchQueue.main.async { previewLayer.isHidden = ... }` per ogni frame;
- `print` nel percorso caldo.

Risultato atteso: scatti, surriscaldamento e consumo batteria con i filtri accesi.

### 1.2 Concorrenza e thread
- `isApplyingLUT`, `cameraSelectedFilterName`, `cameraFilterIntensity`,
  `filmGrainIntensity`, `isFrontCamera`, `isRecordingVideo` vengono scritte sul main
  e lette sulla coda video senza sincronizzazione (data race).
- La sessione viene configurata sul main (`setupCameraSession`, ~riga 1620) e avviata
  su code globali diverse; esiste `cameraConfigurationQueue` ma è usata solo in parte.
- Riprova con `asyncAfter(0.3)` se `startRunning` non è partito, invece di osservare
  `AVCaptureSession` (`.wasInterrupted`, `.runtimeError`, `isRunning`).
- `photoOutput(_:didFinishProcessingPhoto:)` (~riga 2404) fa filtro + crop + flip
  della foto a piena risoluzione dentro `Task { @MainActor }`: l'interfaccia si blocca
  dopo lo scatto, soprattutto a 48 MP.

### 1.3 Bug funzionali
- **Microfono sempre attivo:** l'input audio viene aggiunto alla sessione al setup
  (~riga 1890), quindi l'indicatore arancione del microfono compare anche in modalità
  Foto.
- **Video con filtro senza audio:** il percorso `AVAssetWriter`
  (`startVideoRecordingWithFilters`, ~riga 6800) scrive solo la traccia video.
- **Video con sola grana senza grana:** si sceglie `AVAssetWriter` solo se c'è un
  filtro LUT (`isApplyingLUT && cameraSelectedFilterName != nil`); con la sola grana
  si usa `AVCaptureMovieFileOutput`, che registra il segnale grezzo.
- **Corsa sulla grana in foto:** l'anteprima della foto viene mostrata prima che la
  grana sia applicata in background; se l'utente salva subito, salva senza grana.
- **Metadati persi:** la foto passa per `UIImage(data:)` → `CGImage` → re-encode, quindi
  si perdono EXIF, profilo colore e posizione.
- **Preset variabile:** il preset dipende dalla memoria libera del momento
  (`getAvailableMemory`), quindi la qualità cambia a ogni apertura.
- **Observer persi:** gli observer di orientamento e grana si registrano in
  `viewDidLoad` ma si rimuovono in `viewWillDisappear`, quindi dopo il primo ritorno
  sulla schermata non funzionano più.
- **Sessione mai fermata** in `viewWillDisappear`/background; nessuna gestione delle
  interruzioni (chiamata, multitasking, fotocamera usata da un'altra app).
- **API private:** `UIDevice.current.setValue(..., forKey: "orientation")` è una API
  privata via KVC.
- La griglia viene ricreata a ogni `viewDidLayoutSubviews`.
- La risoluzione video con filtro è calcolata come larghezza 1920/1280 diviso il
  rapporto: con 3:4 si ottiene 1920×2560, più grande del frame della fotocamera
  (upscaling).

### 1.4 Struttura del codice
- Tutto in un file; altre classi ed estensioni globali nello stesso file
  (`PortraitNavController`, `extension CGFloat`, `extension UIImage`, funzioni
  `private` a livello di file con indentazione da metodo).
- Layout misto: 149 constraint ma anche 32 `.frame =` e 14 `UIScreen.main.bounds`;
  dimensioni decise da `isMaxDevice` (35 usi) invece che dallo spazio disponibile.
- La UI mescola UIKit e SwiftUI (6 `UIHostingController`) senza un modello di stato
  comune; la comunicazione con la grana passa da `NotificationCenter` con nomi stringa.
- Due percorsi di registrazione video paralleli (`AVCaptureMovieFileOutput` e
  `AVAssetWriter`).
- Codice premium e cartelle premium (~riga 6468) ancora nel controller, anche se il
  premium è stato rimosso.
- Codice solo per simulatore mescolato a quello reale (~righe 1700 e 2100).
- Stringhe non localizzate negli alert ("Errore Video", "Sessione camera non attiva"…).
- Il delegate espone solo `didCaptureImage(_:)`, mentre i video passano per altre strade.

### 1.5 Design e UX (dallo screenshot)
- **Sovrapposizione:** il pulsante "scintilla" (effetti/grana) si sovrappone
  all'angolo sinistro della barra dello zoom.
- **Spazio sprecato:** la preview 3:4 è attaccata in alto e lascia un grande buco nero
  tra preview e controlli; i controlli sono ammassati in basso.
- **Troppi stili di pulsante:** chiudi e menu sono cerchi grandi con bordo, Foto/Video
  è una pillola dorata, lo zoom ha bottoni grandi con bordo rosa, filtri e cambio
  camera sono cerchi grigi, lo scatto è un anello giallo. Gli accenti sono tre
  (oro, rosa, giallo) senza una regola.
- **Zoom troppo grande:** cerchi da ~50 pt (60 pt quello selezionato) dentro una
  pillola; nella fotocamera di sistema sono ~36 pt, sovrapposti alla preview.
- **Icona ambigua:** la "scintilla" non dice cosa fa; il suo nome VoiceOver è
  "scintilla" (nome del simbolo SF).
- **Accessibilità:** il pulsante di scatto non ha etichetta VoiceOver; le dimensioni
  sono fisse e non seguono Dynamic Type.
- **Opzioni nascoste:** flash, formato e griglia stanno tutte nel menu "…", senza
  indicazione dello stato attivo nella schermata principale.
- **Simulatore:** la preview finta mostra testo di debug con emoji
  ("Opzioni semplificate: 12MP + 48MP (24MP rimosso)") e offre il 5× su un dispositivo
  finto.

---

## 2. Architettura obiettivo

```
Camera/
  CameraViewController.swift      solo UI e binding (obiettivo < 800 righe)
  CameraState.swift               stato osservabile della UI (modalità, zoom, flash,
                                  formato, filtro, intensità, grana, registrazione)
  CameraSettings.swift            impostazioni persistenti (Codable + UserDefaults)
  Service/
    CameraService.swift           AVCaptureSession su una coda seriale dedicata:
                                  dispositivi, zoom, focus/esposizione, flash,
                                  interruzioni, permessi
    PhotoCaptureProcessor.swift   scatto async, elaborazione in background,
                                  conserva i metadati
    VideoRecorder.swift           unico percorso AVAssetWriter, video e audio,
                                  frame già elaborati
  Rendering/
    FramePipeline.swift           CIImage → CIImage: mirror, LUT, intensità, grana.
                                  Usato da preview, foto e video
    LUTFilterCache.swift          un CIColorCube per filtro, creato da LUTLoader e
                                  riusato
    PreviewView.swift             MTKView + un solo CIContext Metal
  UI/
    CameraTopBar.swift            chiudi, Foto/Video, impostazioni rapide
    ZoomControl.swift
    ShutterBar.swift              filtri, scatto, cambio camera
    ExposureFocusOverlay.swift
    CameraMenuView.swift
    PhotoReviewViewController.swift   anteprima dopo lo scatto (oggi è un overlay
                                      nel controller)
```

Regole:
- Stato condiviso tra code solo tramite `CameraService`/`FramePipeline`, protetto
  (coda seriale o lock); la UI legge da `CameraState` sul main.
- Nessuna conversione `UIImage` nel percorso dei frame; un solo `CIContext` per
  pipeline.
- Niente `asyncAfter` per sincronizzare: callback, `async/await` o KVO.

---

## 3. Piano a fasi

### Fase 0 — Rete di sicurezza
- [ ] Misurare su iPhone la situazione di partenza (Instruments): fps della preview
      senza e con filtro, CPU %, tempo all'apertura, tempo scatto→anteprima a 12 e 48 MP.
- [ ] Unit test per `LUTLoader` e per il futuro `FramePipeline` (stessa uscita
      di oggi su un'immagine di prova a intensità 0, 0,5 e 1).
- [ ] Usare la checklist manuale della sezione 4 come test di regressione.

### Fase 1 — Bug veloci (senza ristrutturare)
- [x] Aggiungere l'input audio solo in modalità Video e toglierlo in Foto (niente
      indicatore microfono in Foto).
- [ ] ~~Usare il percorso filtrato anche quando c'è solo la grana.~~ **Spostato in Fase 5**:
      oggi il percorso filtrato non registra l'audio, quindi si scambierebbe un bug con
      un altro. Va fatto insieme al registratore unico con audio.
- [x] Disabilitare "Salva" finché la foto non è completa (grana inclusa); il risultato
      della grana viene ignorato se la foto è già stata scartata.
- [x] Spostare la registrazione degli observer in `viewWillAppear` (o registrarli una
      volta sola e rimuoverli in `deinit`).
- [x] Fermare la sessione in `viewWillDisappear` e riavviarla al ritorno (in background
      ci pensa iOS con l'interruzione automatica).
- [x] Gestire `AVCaptureSession.wasInterruptedNotification` / `interruptionEnded` /
      `runtimeError` con un messaggio in UI.
- [x] Preset fisso (`.photo` in Foto, risoluzione scelta in Video) invece che basato
      sulla memoria libera.
- [x] Rimuovere il KVC `UIDevice.setValue(_:forKey: "orientation")`: su iPhone
      l'app supporta già solo il portrait da Info.plist; per iPad usare
      `supportedInterfaceOrientations` del controller.
- [x] Ricreare la griglia solo quando cambiano dimensioni o stato.
- [x] Non ricreare l'effetto vetro (iOS 26) a ogni `viewDidLayoutSubviews`.
- [ ] Verifica su iPhone vero (checklist sezione 4): microfono, interruzioni con una
      chiamata, salvataggio con grana, uscita e rientro nella fotocamera.

### Fase 2 — Pipeline filtri nativa CIImage (guadagno di prestazioni maggiore)
- [x] `LUTFilterCache` (`Camera/LUTFilterCache.swift`): LUT `.dat` decodificate una
      volta sola via `LUTLoader`, thread-safe, svuotata su memory warning.
- [x] `CameraFilmLook` (`Camera/CameraFilmLook.swift`): una ricetta `CIImage` per
      ognuno dei 7 filtri della fotocamera, con lo stesso look di oggi.
- [x] `FramePipeline` (`Camera/FramePipeline.swift`): filtro + intensità (stesso blend
      di prima) in un unico grafo, senza render intermedi né `UIImage`.
- [x] Preview, foto e frame video passano dalla pipeline (`applyFilter(named:to:)`
      ora la chiama; il vecchio percorso resta solo come riserva per filtri senza
      ricetta). La grana live usa `CleanGrainProcessor.grainedImage(from:config:)`,
      senza render per frame.
- [x] Confronto vecchio/nuovo: `Simple CameraTests/FramePipelineTests.swift`, 17 test.
      Differenza media ≤ 0,6/255, massima 4/255 (Ilford); grana identica.
- [x] Tolti i `print` dal percorso dei frame; `previewLayer.isHidden` aggiornato solo
      quando cambia invece che con un dispatch sul main a ogni frame.
- [ ] Verificare su dispositivo fluidità della preview e aspetto dei filtri.

> **Decisione (19/12/2026)**: Kodak Ektar, Portra 400, Ilford HP5 e Fuji Velvia non
> hanno mai applicato la loro LUT (dimensione sbagliata → `CIColorCube` rifiuta i
> dati → filtro di riserva). La pipeline riproduce il look **attuale**, cioè quello di
> riserva. Passare alle LUT vere è un cambio di prodotto da fare a parte, insieme
> all'editor (che usa le stesse classi).

### Fase 3 — `CameraService` ✅
- [x] `CameraService` (`Camera/CameraService.swift`) possiede sessione, input/output,
      dispositivo corrente, zoom, fuoco/esposizione, microfono e dimensioni foto, con
      la coda seriale `sessionQueue`. Il controller non tocca più `AVCaptureSession`.
- [x] Il controller riceve frame, audio, interruzioni ed errori da `CameraServiceDelegate`.
- [x] Permessi camera/microfono con stati espliciti (`CameraAuthorization`).
- [x] `SimulatorCameraService`: nel simulatore frame animati di prova passano dalla stessa
      pipeline (filtri, grana, registrazione); niente più testo di debug nella preview.
- [x] Errore runtime della sessione: al massimo 3 riavvii in 10 s, poi si ferma (prima
      poteva ripartire all'infinito).
- [ ] Il flash resta un'impostazione dello scatto (`AVCapturePhotoSettings`), non del
      servizio; si sistema con `CameraSettings` nella Fase 8.

### Fase 4 — Preview su Metal ✅
- [x] `CameraPreviewView` (`MTKView`): il frame `CIImage` va direttamente nella drawable,
      aspect fill, senza `CGImage`/`UIImage` e senza main thread. Massimo due frame in
      volo (se la GPU è indietro si scartano), niente render in background.
- [x] Rimossi `UIImageView` come preview, `previewLayer` (non veniva mai creato) e il
      toggle per frame.
- [ ] Verificare 30 fps stabili con filtro e grana su iPhone di fascia bassa.

### Fase 5 — Video ✅
- [x] `VideoRecorder` unico su `AVAssetWriter` con audio (`AVCaptureAudioDataOutput`) e
      timestamp reali; anche con la sola grana il video ha la grana.
- [x] Dimensioni dal frame reale e dal formato (mai ingrandito), lati multipli di 16:
      3:4 → 1072×1440, 9:16 → 800×1440 da un frame 3:4; 720p scala a 720.
- [x] Rimossi `AVCaptureMovieFileOutput` e il doppio percorso.
- [x] Interruzioni, errori e passaggio in background chiudono il file (anche con
      `beginBackgroundTask`); un frame ogni volta che la scrittura è indietro viene
      scartato invece di accumulare memoria.
- [x] Test: `VideoRecorderTests` (dimensioni, file riproducibile, nessun frame).
- [ ] Verificare su dispositivo: audio presente e sincronizzato, durata e orientamento.

### Fase 6 — Foto ✅ (HEIC escluso)
- [x] `PhotoCaptureProcessor` in background: orientamento EXIF, mirror, crop del formato,
      `FramePipeline` e grana nello stesso grafo `CIImage` a piena risoluzione, un solo
      render. Test: `PhotoCaptureProcessorTests`.
- [x] Metadati dello scatto (EXIF, GPS, TIFF) e profilo Display P3 conservati: il JPEG
      codificato dal processore (`CaptureResult.jpegData`) va su disco così com'è
      (orientamento riportato a 1, dimensioni aggiornate). Verificato nel simulatore:
      1080×1440, Display P3, e con un test sui metadati.
- [x] Spinner di elaborazione, pulsante bloccato, errore con alert localizzato.
- [x] Delegate unificato: `CameraViewControllerDelegate.didCapture(_ result: CaptureResult)`
      (la Home salva i dati già codificati). Il video resta salvato nella libreria Foto
      dalla camera, come prima.
- [ ] HEIC: non fatto di proposito. Tutta l'app (galleria, editor, miniature, esportazione)
      assume file `.jpg` nei Documents; passare a HEIC va fatto insieme a quelle schermate.
- [ ] Verificare su dispositivo: 12 MP e 48 MP, tempo di elaborazione, memoria.

### Fase 7 — UI e design ✅ (Auto Layout solo in parte)
- [x] Pulsante Effetti sulla riga filtri · scatto · cambio camera (niente sovrapposizione).
- [x] Etichette VoiceOver su tutti i controlli principali, tradotte in 8 lingue.
- [x] Accento unico `MOYAColors.cameraAccent` (giallo) per stato attivo; il rosso resta solo
      per la registrazione in corso.
- [x] Stati attivi visibili: chip sulla preview con flash, griglia, formato 9:16, dimensione
      foto e nome del filtro; menu in giallo se c'è qualcosa di attivo.
- [x] Target da 44 pt (pillola Foto/Video portata a 52 pt) e Dynamic Type con tetto sulle
      etichette Foto/Video e sul chip.
- [x] Alert e messaggi della camera localizzati in tutte le lingue.
- [x] Anteprima post-scatto in `PhotoReviewViewController` (Auto Layout, safe area, zoom a
      pizzico e doppio tap, etichette VoiceOver). Verificata nel simulatore con scatto
      simulato → anteprima → salva → Home.
- [x] Niente più `UIScreen.main` né `isMaxDevice`: `screenSize` dalla view e `metric(_:large:)`
      che interpola le misure tra iPhone compatti e Max/Plus.
- [ ] Layout della schermata camera interamente in Auto Layout: la barra superiore è già a
      vincoli; zoom, riga inferiore, anelli dello scatto e barra filtri restano a frame/offset.
      Riscriverli senza vedere il risultato su più modelli è rischioso.
- [ ] Anteprima video ancora nel vecchio overlay (non è nella Fase 7).

### Fase 8 — Pulizia ✅
- [x] Codice premium morto rimosso dal controller; `PortraitNavController` eliminato;
      `CGFloat.clean` in file proprio; `croppedToAspect` cancellata.
- [x] `print` → `camLog` (`os.Logger`, solo Debug) nel controller e nei file di `Camera/`;
      nel resto dell'app `print` è silenziato in Release (`ReleaseLogSilence.swift`).
- [x] `CameraSettings` (`Camera/CameraSettings.swift`): flash, griglia, formato foto, dimensione
      foto, grana (intensità e dimensione) persistiti. Il filtro scelto NON viene ricordato:
      la barra filtri parte sempre da "Normale".
- [x] Notifiche "MoyaGrain…": nessuno le ascoltava più (osservatori già commentati);
      rimosse le post e il codice commentato.
- [x] CLAUDE.md aggiornato.
- [ ] Codice StoreKit/premium inerte fuori dalla camera (PremiumConfig, StoreKitManager,
      AdManager…): non toccato, è un lavoro a parte.

### Fase 7b — Riprogettazione grafica adattiva ✅ (verifica visiva parziale)
Critica di design (skill `design-critique`): misure e posizioni dipendevano da soglie per
modello e da quattro punti di codice che si pestavano.
- [x] `Camera/CameraLayout.swift`: un solo modello (dimensione + safe area → rettangoli) per
      barra, preview 3:4 e 9:16, pillola zoom, otturatore e riga comandi. Il controller non usa
      più calcoli propri per preview, zoom e otturatore.
- [x] Preview 3:4 sotto la barra e centrata nello spazio libero (più grande di prima: quasi a
      tutta larghezza); su telefoni bassi (SE, 8) lo zoom si appoggia sul fondo della preview.
- [x] 9:16 a tutto schermo con sfumature scure dietro barra e comandi (contrasto).
- [x] Pillola zoom più compatta (54 pt, bottoni ≥ 44 pt), otturatore e riga comandi ancorati alla
      safe area; pulsanti laterali 56 pt (64 pt sui Max) con distanza dall'otturatore calcolata.
- [x] `CameraLayoutTests`: 8 iPhone (SE/8, 8 Plus, 13 mini, 14, 15 Pro, 17 Pro, 14 Pro Max,
      17 Pro Max): otturatore dentro la safe area, comandi dentro i margini, preview nello spazio
      giusto con rapporto esatto, zoom sopra l'otturatore.
- [x] Verificato a schermo su iPhone 17 Pro (3:4 e 9:16).
- [ ] Verifica a schermo su SE e Pro Max: non avevo il permesso per usare quei simulatori;
      da provare a mano (SE 3ª gen., 17 Pro Max).
- [x] Menu impostazioni (2×2, sopra l'otturatore, accento solo sulle voci attive) e pannello grana
      (intestazione unica: indietro · Intensità/Dimensione · valore) con frame da `CameraLayout`;
      verificati a schermo su 17 Pro Max.
- [x] Barra filtri: pannello a vetro con intestazione (filtro attivo + chiusura), card con nome sotto, frame da `CameraLayout` (verificata su 17 Pro Max).

---

## 4. Checklist manuale (su iPhone, a ogni fase)
- [ ] Apertura fotocamera: preview entro 1 s, nessun indicatore microfono in Foto.
- [ ] Zoom 0.5×/1×/2×/(5×) e pinch; focus e esposizione con tap e trascinamento.
- [ ] Flash off/on/auto; griglia; formato 3:4 e 9:16; 12 MP e 48 MP.
- [ ] Ogni categoria di filtro (Free, Sicilian Mood, Film, Expired, Cinematic) con
      intensità 0/50/100%, con e senza grana: preview fluida, foto uguale alla preview.
- [ ] Fotocamera frontale: preview e foto specchiate in modo coerente.
- [ ] Video senza filtro, con filtro, con sola grana: audio presente, durata e
      orientamento corretti, 720p e 1080p.
- [ ] Chiamata in arrivo o app in background durante preview e durante registrazione.
- [ ] Permessi negati per camera e microfono: messaggio chiaro e link alle Impostazioni.
- [ ] Salvataggio: la foto in galleria ha filtro e grana; EXIF conservati.
- [ ] VoiceOver attivo: tutti i controlli hanno un nome sensato.

## 5. Fuori scopo (per ora)
- Riscrivere i 65 file filtro in una sola classe (refactoring dei filtri a parte;
  la Fase 2 li aggira con `LUTFilterCache`).
- Editor foto e video.
