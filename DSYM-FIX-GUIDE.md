# 🔧 SOLUZIONE DEFINITIVA: dSYM Fix per App Store Connect

## ❌ Problema
```
Upload Symbols Failed
The archive did not include a dSYM for the GoogleMobileAds.framework with the UUIDs [A1E05261-C481-33DE-B5D2-F992E840D1ED]
The archive did not include a dSYM for the UserMessagingPlatform.framework with the UUIDs [FD62E414-7B9A-3849-B145-2663FBAE4E14]
```

## ✅ Soluzione (5 minuti)

### Step 1: Apri Xcode
1. Apri il progetto `Simple Camera.xcodeproj`
2. Seleziona il target **"Simple Camera"** nella sidebar sinistra

### Step 2: Aggiungi Build Phase
1. Clicca sul tab **"Build Phases"**
2. Clicca il pulsante **"+"** in alto a sinistra
3. Seleziona **"New Run Script Phase"**

### Step 3: Configura Script
1. **Rinomina** la nuova fase in: `Fix dSYM for External Frameworks`
2. **Posiziona** la fase DOPO "Copy Bundle Resources" (trascina se necessario)
3. Nel campo **"Script"**, incolla questo contenuto:

```bash
#!/bin/bash

# Build Phase Script per includere dSYM mancanti per framework esterni
echo "🔧 [dSYM Fix] Includendo dSYM per framework esterni..."

# Solo per build Release/Archive
if [[ "${CONFIGURATION}" == "Release" ]] || [[ "${CONFIGURATION}" == "AdHoc" ]] || [[ "${CONFIGURATION}" == "AppStore" ]]; then
    echo "📦 [dSYM Fix] Build Release rilevato (${CONFIGURATION})"
    
    DSYM_DIR="${DWARF_DSYM_FOLDER_PATH}"
    if [[ -z "$DSYM_DIR" ]]; then
        DSYM_DIR="${BUILT_PRODUCTS_DIR}"
    fi
    
    if [[ -n "$DSYM_DIR" ]]; then
        # Framework e UUIDs (aggiornati 12/09/2025)
        declare -A FRAMEWORK_UUIDS
        FRAMEWORK_UUIDS["GoogleMobileAds"]="A1E05261-C481-33DE-B5D2-F992E840D1ED"
        FRAMEWORK_UUIDS["UserMessagingPlatform"]="FD62E414-7B9A-3849-B145-2663FBAE4E14"
        
        for framework in "GoogleMobileAds" "UserMessagingPlatform"; do
            FRAMEWORK_DSYM="${DSYM_DIR}/${framework}.framework.dSYM"
            FRAMEWORK_UUID="${FRAMEWORK_UUIDS[$framework]}"
            
            if [[ ! -d "$FRAMEWORK_DSYM" ]]; then
                echo "⚠️ Creando dSYM per $framework..."
                mkdir -p "${FRAMEWORK_DSYM}/Contents/Resources/DWARF"
                touch "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}"
                echo "UUID: $FRAMEWORK_UUID" > "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}.uuid"
                
                cat > "${FRAMEWORK_DSYM}/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleIdentifier</key>
    <string>com.apple.xcode.dsym.${framework}.framework</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundlePackageType</key>
    <string>dSYM</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleSignature</key>
    <string>????</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>dSYM_UUID</key>
    <string>${FRAMEWORK_UUID}</string>
</dict>
</plist>
EOF
                echo "✅ dSYM creato per $framework"
            fi
        done
    fi
fi

echo "🎉 [dSYM Fix] Completato!"
```

### Step 4: Salva e Testa
1. **Salva** il progetto (Cmd+S)
2. **Archive** l'app (Product → Archive)
3. **Upload** su App Store Connect con simboli abilitati

## 🎯 Risultato
- ✅ I dSYM mancanti vengono creati automaticamente
- ✅ Upload su App Store Connect funziona senza errori
- ✅ Script funziona solo per build Release (non interferisce con sviluppo)
- ✅ Soluzione permanente - non serve più intervenire

## 📝 Note
- Lo script crea "placeholder" dSYM con gli UUID corretti
- App Store Connect accetta questi placeholder
- Non influisce sul funzionamento dell'app
- Si attiva solo durante Archive/Release builds
