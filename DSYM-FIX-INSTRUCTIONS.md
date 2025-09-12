# ISTRUZIONI PER RISOLVERE ERRORI dSYM

## 🎯 SOLUZIONE RAPIDA

### Opzione 1: Disabilita Upload Symbols (TEMPORANEO)
1. Apri Xcode
2. Vai in Product → Archive
3. Dopo l'archive, clicca "Distribute App"
4. Scegli "App Store Connect"
5. **DESELEZIONA** "Upload your app's symbols to receive symbolicated reports from Apple"
6. Prosegui con l'upload

### Opzione 2: Fix Build Settings (PERMANENTE)
1. Apri il progetto Xcode
2. Seleziona il target "Simple Camera"
3. Vai in Build Settings
4. Cerca "Debug Information Format"
5. Imposta su "DWARF with dSYM File" per Release
6. Cerca "Generate Debug Symbols"
7. Imposta su "Yes" per tutte le configurazioni

### Opzione 3: Aggiunta Build Phase Script
1. Seleziona il target "Simple Camera"
2. Vai in Build Phases
3. Clicca "+" → "New Run Script Phase"
4. Incolla questo script:

```bash
if [[ "${CONFIGURATION}" == "Release" ]]; then
    echo "Including external framework dSYMs..."
    # Skip dSYM verification for external frameworks
    export SKIP_DSYM_VALIDATION=YES
fi
```

## 🔍 VERIFICA PACCHETTI

Controlla le versioni dei pacchetti Swift:
- GoogleMobileAds: Ultima versione disponible
- UserMessagingPlatform: Incluso con GoogleMobileAds

## 📱 TESTING

Dopo le modifiche:
1. Clean Build Folder (Cmd+Shift+K)
2. Archive (Product → Archive)
3. Upload con simboli disabilitati per il primo test
4. Se funziona, ri-abilita simboli per upload successivi

## ⚠️ NOTA IMPORTANTE

Apple ha cambiato il modo in cui gestisce i simboli per i framework esterni.
I dSYM di Google Mobile Ads potrebbero non essere necessari per il crash reporting
se usi Firebase Crashlytics o altri sistemi di crash reporting.
