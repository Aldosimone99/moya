# Galleria: difetti e piano di refactoring

Analisi del 22/12/2026. Copre la griglia Home (`HomeViewController`, 3.640 righe), l'import dal
rullino (`GalleryViewController`, 1.557 righe), `GalleryThumbnailStore` e la pulizia dello spazio in
`SettingsViewController`. I numeri di riga sono quelli del 22/12/2026, prima della fase 1.

**Provato** = riprodotto nel simulatore (iPhone 17, foto e video di prova).
**Letto** = ricavato dal codice, non riprodotto.

## 1. Perdita di dati

| # | Difetto | Dove | Stato |
|---|---|---|---|
| G1 | **Un indice illeggibile cancella tutte le foto.** L'elenco è un unico JSON in `UserDefaults`: se una sola voce non si decodifica, la galleria risulta vuota e `performSmartCleanup` tratta ogni `.jpg` come orfano e lo elimina. Restano solo gli `original_*`. | `HomeViewController.swift:1747`, `:2773` | Provato |
| G2 | **La "Pulizia Standard" ("Sicura e veloce") cancella gli originali.** Elimina gli `original_<id>.jpg`, che la pulizia della Home invece salta: la foto modificata non può più tornare all'originale. | `SettingsViewController.swift:655` | Provato |
| G3 | **La "Pulizia Aggressiva" riduce tutto a 2048 px e qualità 0,6** e perde i metadati. Il popup dichiara solo la qualità al 60%, non la riduzione di risoluzione. | `SettingsViewController.swift:696` | Letto |
| G4 | **"Salva tutto nel rullino e pulisci app" svuota la galleria senza attendere l'esito.** Se il permesso è negato o il salvataggio fallisce, le foto vanno perse. L'opzione compare oltre 1 GB. | `HomeViewController.swift:2934` | Letto |
| G5 | **Il messaggio di eliminazione è falso per gli scatti fatti con moya**: dice che la foto "rimarrà nella galleria del dispositivo", ma lo scatto è salvato solo nell'app. | `HomeViewController.swift:2356`, `CameraViewController.swift:4704` | Letto |

## 2. Video

| # | Difetto | Dove | Stato |
|---|---|---|---|
| G6 | **I video girati con moya ed eliminati ricompaiono al riavvio.** Il file sta in `Documents/Videos/`, l'eliminazione lo cerca in `Documents/`; all'avvio la scansione della cartella lo riaggiunge. | `HomeViewController.swift:2423`, `:1759` | Provato |
| G7 | **Ogni video lascia una copia nascosta** `<UUID>.mp4` che nessuno referenzia, quindi eliminare un video non libera spazio. La pulizia guarda solo i `.jpg`. Restano anche gli `original_video_*`. | `HomeViewController.swift:396`, `VideoEditViewController.swift:1212` | Provato (la copia) |
| G8 | **L'export di un video finisce in background usando un indice salvato prima.** Se intanto si elimina o si aggiunge qualcosa, sovrascrive l'elemento sbagliato o va in crash. | `HomeViewController.swift:1660` | Letto |
| G9 | La selezione usa gli indici: un video che arriva dalla camera a selezione aperta li sposta, e "Elimina" può colpire la foto accanto. | `HomeViewController.swift:1321`, `:2356` | Letto |

## 3. Import dal rullino

| # | Difetto | Dove | Stato |
|---|---|---|---|
| G10 | **Tutte le foto scelte restano in memoria a piena risoluzione** (circa 190 MB l'una a 48 MP) e sono poi ricodificate sul main thread: blocchi e rischio di chiusura con molte foto. | `GalleryViewController.swift:1170`, `HomeViewController.swift:1562` | Letto |
| G11 | **EXIF, data e GPS si perdono**: si importa una `UIImage` ricodificata a 0,98 invece del file. | idem | Letto |
| G12 | **Dopo il timeout (30/60 s) le richieste continuano**: al loro termine l'import riparte e può duplicare. | `GalleryViewController.swift:1170`, `:1280`, `:665` | Letto |
| G13 | Gli avvisi di errore spariscono subito: `dismiss` è chiamato mentre l'avviso è presentato, quindi chiude quello e non la schermata. | `GalleryViewController.swift:1255` | Letto |
| G14 | L'avviso "importate X di Y" non compare per le sole foto: `totalSelected` è calcolato dalle foto riuscite. | `GalleryViewController.swift:1258` | Letto |
| G15 | L'ordine di import è casuale (`Set`) e il controllo iCloud guarda un solo elemento. | `GalleryViewController.swift:15`, `:1109` | Letto |
| G16 | Video sotto 1 s o sotto 480×270 nascosti senza spiegazione. Album di soli video esclusi. | `GalleryViewController.swift:627`, `:280` | Letto |
| G17 | "Data di aggiunta" ordina per data di modifica. | `GalleryViewController.swift:328` | Letto |
| G18 | Il prefetch usa dimensioni diverse da quelle delle celle, quindi la cache non serve. | `GalleryViewController.swift:1542` | Letto |

## 4. Griglia e uso

| # | Difetto | Dove | Stato |
|---|---|---|---|
| G19 | **Doppio ritaglio**: miniatura quadrata, poi ritagliata di nuovo dalla cella. Di una foto 4:3 si vede circa il 41% dell'area, contro il 76% possibile. | `GalleryThumbnailStore.swift:126`, `HomeViewController.swift:2017` | Provato |
| G20 | Manca la vista a schermo intero: il tocco seleziona soltanto. L'anteprima è una pressione di 0,1 s, facile da attivare scorrendo. | `HomeViewController.swift:2038`, `:798` | Letto |
| G21 | L'anteprima può restare aperta: se il dito si alza fuori da una cella, la chiusura viene saltata. Nell'import può aprirsi dopo il rilascio. | `HomeViewController.swift:818`, `GalleryViewController.swift:1000` | Letto |
| G22 | "Salva" mostra la spunta prima dell'esito. "Salva" e "Condividi" passano da `UIImage`, non dal file. | `HomeViewController.swift:2497`, `:2325` | Letto |
| G23 | **Le celle non esistono per VoiceOver**; le icone hanno etichette automatiche (la luna è "non disturbare"). | `ImageCell` | Provato |
| G24 | Diversi testi non tradotti ("Ottimizza spazio", "Download da iCloud", "Video aggiunto alla collezione"…). | Home e Gallery | Letto |
| G25 | La cache in memoria (60 MB) tiene circa 18 miniature da 900×900. | `GalleryThumbnailStore.swift:41` | Letto |

## 5. Struttura

- `HomeViewController` contiene modello, file, indice, pulizia, import, camera, editor, popup, tema e tab bar.
- `ImageItem` scrive su disco dentro gli `init` e ignora gli errori (`try?`).
- La pulizia legge `selectedImages` da un thread in background mentre il main lo modifica.
- La logica di pulizia è duplicata tra Home e Impostazioni, con regole diverse: è la causa di G2.
- L'import è scritto tre volte (foto, video, misto), l'overlay di anteprima due.
- Codice senza chiamanti: `openPhotoEditFromGallery`, `checkIfPhotoWasEdited`, `saveImageToDisk`,
  `resizeImage`, `applyFilter`, `cubeFilters`, `previewCache` (mai riempita), `picker(_:didFinishPicking:)`,
  `HomeView`/`FavoriteView`/`ChatView`/`ProfileView`, `FullScreenImageViewController`,
  `PhotoPreviewViewController` (file vuoto). L'import dalla condivisione non ha un App Group nelle entitlements.

## 6. Architettura proposta

```
Gallery/
  GalleryItem.swift          modello puro, id stabile (UUID), nessuna scrittura
  GalleryStore.swift         unico proprietario di indice e file: add, replace(id), delete(id)
  GalleryStorageCleaner.swift  unica pulizia, usata da Home e Impostazioni
  GalleryImporter.swift      import un elemento alla volta, dal file originale
  GalleryGridView + cella    diffable data source, selezione per id
  MediaPreviewOverlay.swift  anteprima unica per Home e import
HomeViewController           solo composizione e navigazione
```

Regole dello store: indice in un file JSON atomico con copia di riserva; voci decodificate una per
una; **nessuna pulizia se l'indice non è stato letto per intero**; file orfani mai cancellati al primo passaggio.

## 7. Fasi

1. ✅ **Sicurezza dei dati** (G1–G9): fatta il 22/12/2026, vedi sotto.
2. ✅ **`GalleryItem` e `GalleryStore`**: fatta il 22/12/2026, vedi sotto.
3. ✅ **Import** (G10–G18): fatta il 22/12/2026, vedi sotto.
4. ✅ **Griglia** (G19, G21–G25): fatta il 22/12/2026, vedi sotto.
5. ✅ **Esperienza** (G20): fatta il 22/12/2026, vedi sotto.

## 8. Fase 1: cosa è cambiato

- **`Gallery/GalleryIndex.swift`**: legge l'indice voce per voce. Se è rovinato lo ricostruisce dai file, ne tiene
  una copia in `gallery_index_damaged.json` e lo risalva (G1).
- **`Gallery/GalleryStorage.swift`**: unica pulizia per Home e Impostazioni. Non cancella nulla senza un indice
  leggibile per intero, tiene gli originali delle foto presenti, aspetta 24 ore prima di togliere un orfano e
  ora toglie anche i video orfani, comprese le vecchie copie nascoste (G1, G2, G7).
- **Pulizia aggressiva**: qualità 0,6 come dichiarato, ma risoluzione, metadati e originali restano (G3).
  Tolto dal testo "-70-80%", che valeva con la riduzione a 2048 px.
- **"Salva tutto nel rullino e pulisci app"**: toglie solo ciò che è arrivato davvero nel rullino (G4).
- **Messaggi di eliminazione** corretti nelle 8 lingue (G5).
- **Video**: l'eliminazione cerca anche in `Videos/`; un video già nell'app non viene più copiato (G6, G7).
- **Selezione e fine modifica** usano `stableID` invece della posizione (G8, G9).
- Un rapporto o una durata non numerici non possono più far fallire il salvataggio dell'indice.

Test: `GalleryStorageTests`. Riprovati nel simulatore: G1, G6, G7, G8. Non provati nell'app: G4 (serve una galleria
oltre 1 GB) e G9.

## 9. Fase 2: cosa è cambiato

- **`GalleryItem`** (modello puro) e **`GalleryStore`** (unico che modifica elenco, indice e file) sostituiscono `ImageItem`.
  Una scrittura fallita ora si segnala e non lascia più una cella senza foto.
- **Differenza dal piano**: l'indice resta in `UserDefaults` con lo stesso formato e gli id restano `stableID`. `UserDefaults`
  scrive già in modo atomico e dalla fase 1 l'indice si ricostruisce dai file; un file nuovo avrebbe reso l'indice vecchio
  agli occhi delle versioni precedenti, la cui pulizia cancella ciò che non trova in elenco.
- **Viste separate** (cella, barra azioni, galleria vuota, conferma, tab bar, tema). `HomeViewController`: da 3.565 a ~960 righe.
- **Un solo import** (`onMediaImported`) al posto di tre e **una sola anteprima** per Home e import. L'anteprima ora si chiude
  sempre al rilascio e non si apre dopo (G21).
- **Codice morto** tolto, compresi `FullScreenImageViewController` e `PhotoPreviewViewController`. Resta l'import dalla
  condivisione, che senza App Group nelle entitlements non può partire.
- Rimandato alla fase 4 (fatto): lo spinner di esportazione era fermo sullo schermo e non seguiva la cella.

Test: `GalleryStoreTests`. Confronto con la versione precedente su iPhone 17: vuota, piena, selezione ed eliminazione identiche
pixel per pixel. Provati nel simulatore: modifica di foto e video, eliminazione, riavvio, tema, anteprime, import misto.
Non provati: scatto dalla fotocamera reale, video girato con moya, "Salva" e "Condividi".

## 10. Fase 3: cosa è cambiato

- **`Gallery/GalleryImporter.swift`**: un elemento alla volta, dal file originale. I JPEG e i video arrivano identici byte per
  byte; HEIC, PNG e TIFF diventano JPEG (0,95) con gli stessi EXIF, data, posizione e profilo colore; i RAW li sviluppa Foto (G10, G11).
- **Niente più timeout**: c'è "Importazione 2 di 5" con l'avanzamento e il pulsante Annulla. Ciò che è già arrivato resta in
  galleria, il resto rimane selezionato per riprovare (G12). Gli avvisi compaiono davvero e con i numeri giusti (G13, G14).
- Le più recenti finiscono in cima. Tolto l'avviso iCloud preventivo, che guardava un solo elemento (G15).
- Compaiono tutti i video e gli album di soli video (G16). "Per data di aggiunta" segue l'ordine vero del rullino (G17).
- Prefetch e celle chiedono la stessa miniatura (G18).
- **Se un elemento è stato modificato in Foto si importa la versione modificata**, anche per i video (prima l'originale).
- Trovato provando: l'anteprima scattava dopo 0,1 s, quindi un tocco un po' lento non selezionava. Ora 0,3 s, in Home e import.

## 11. Fase 4: cosa è cambiato

- **Miniature con le proporzioni della foto**, ritagliate solo dalla cella (G19); cartella nuova `GalleryThumbnails`, la vecchia
  si cancella da sola. In memoria fino a 120 MB, circa 40 miniature (G25).
- **Griglia con diffable data source** sugli `stableID`: uno scatto e un aggiornamento insieme non possono più farla andare in crash.
- Lo spinner di esportazione sta nella cella e la segue.
- **`Gallery/GalleryExport.swift`**: "Salva" e "Condividi" usano il file. La spunta compare solo a salvataggio riuscito; se manca
  il permesso lo dice (G22). La foto condivisa perde solo la posizione, come nell'editor.
- **VoiceOver** legge celle (tipo, durata, modifiche, data) e pulsanti (G23).
- Testi di Home, import e avvisi tradotti nelle 8 lingue; i messaggi lunghi vanno a capo (G24).

Test: `GalleryImporterTests`, `GalleryThumbnailStoreTests`. Provati nel simulatore: import di JPEG, HEIC, PNG e video (anche da
1,5 GB), annullamento, foto ruotata, modifica, esportazione video, salvataggio, condivisione, eliminazione.
Non provati: download da iCloud, RAW, video modificati in Foto, spazio esaurito, permesso negato, scatto dalla fotocamera reale.

## 12. Fase 5: cosa è cambiato

- **Un tocco apre a schermo intero** (`Gallery/GalleryViewerViewController.swift`, pagine in `GalleryViewerPages.swift`): si scorre
  tra foto e video, zoom con due dita o doppio tocco, un tocco nasconde le barre, si trascina in basso per chiudere. La foto cresce
  dalla sua cella e ci torna; la griglia si sposta su quella da cui si esce.
- **Selezione** con "Seleziona" in alto o con la pressione lunga (0,35 s). Resta aperta finché non si tocca Annulla; le voci
  non segnate mostrano un cerchio vuoto.
- **Stesse azioni nei due casi** (Modifica, Condividi, Salva, Elimina): le esegue la Home. Dopo una modifica la vista mostra la foto nuova,
  dopo un'eliminazione passa alla vicina, durante un'esportazione mostra lo spinner. Mentre si scorre i pulsanti sono fermi, o
  agirebbero sulla voce precedente.
- **Video**: non partono da soli; play, cursore e tempo (`VideoScrubberView`). Si sentono anche in modalità silenziosa, come in Foto.
- **Memoria**: la foto si decodifica alla misura dello schermo e, solo quando si ingrandisce, fino a 6144 px di lato.
- L'anteprima con pressione lunga (`MediaPreviewOverlay`) resta solo nell'import, dove il tocco seleziona.

Test: `GalleryViewerTests`. Provati nel simulatore anche tema scuro, tedesco e galleria svuotata dalla vista. Da provare su iPhone:
fluidità con foto da 48 MP, audio in silenzioso, vibrazione della pressione lunga, VoiceOver.
