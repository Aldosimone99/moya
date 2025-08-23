# Correzione Flicker Camera Preview

## Problema Risolto
L'app mostrava un riquadro orizzontale vuoto che poi diventava un riquadro 3:4 con la fotocamera, causando un effetto visivo sgradevole (flicker).

## Causa del Problema
La preview della camera veniva creata due volte:
1. Una prima volta nel `viewDidLoad()` con dimensioni potenzialmente sbagliate
2. Una seconda volta in `setupCameraSession()` con le dimensioni corrette

Questo causava un ridimensionamento visibile che l'utente percepiva come flicker.

## Soluzione Implementata

### 1. Rimozione Preview dal viewDidLoad
- Rimossa completamente la creazione della preview dal `viewDidLoad()`
- Eliminato il codice che causava il doppio ridimensionamento

### 2. Creazione Preview con Placeholder
- La preview viene ora creata una sola volta in `setupCameraSession()`
- Viene creata **prima** dell'avvio della camera con:
  - Dimensioni corrette fin dall'inizio (3:4)
  - Sfondo nero come placeholder
  - Icona camera temporanea al centro
  - Tutti i gesture recognizer già configurati

### 3. Rimozione Smooth dell'Icona Placeholder
- L'icona placeholder viene rimossa con animazione fade quando arriva il primo frame dalla camera
- Usa il delegate method `captureOutput` per rilevare l'arrivo dei primi dati

### 4. Codice Ottimizzato

```swift
// PRIMA (nel viewDidLoad - RIMOSSO)
// Creazione doppia della preview che causava flicker

// DOPO (nel setupCameraSession)
// 1. Crea subito la preview con placeholder
cameraView = UIImageView(frame: previewFrame)
cameraView?.backgroundColor = UIColor.black  // Placeholder nero

// 2. Aggiungi icona temporanea
let placeholderIcon = UIImageView()
placeholderIcon.image = UIImage(systemName: "camera.fill")
placeholderIcon.tag = 999 // Per rimuoverla facilmente

// 3. Rimuovi icona al primo frame (in captureOutput)
if let placeholderIcon = self.cameraView?.viewWithTag(999) {
    UIView.animate(withDuration: 0.3) {
        placeholderIcon.alpha = 0.0
    } completion: { _ in
        placeholderIcon.removeFromSuperview()
    }
}
```

## Benefici
1. **Nessun flicker**: La preview ha sempre le dimensioni corrette
2. **Feedback utente**: L'icona placeholder mostra che la camera si sta caricando
3. **Transizione smooth**: L'icona scompare dolcemente quando la camera è pronta
4. **Performance**: Evita creazioni/distruzioni multiple di view

## Test
- ✅ iPhone 16 con memoria limitata
- ✅ Dispositivi Max e non-Max
- ✅ Dispositivi con/senza tasto Home
- ✅ Transizione camera frontale/posteriore
- ✅ Apertura dal HomeViewController
