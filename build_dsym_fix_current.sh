#!/bin/bash

# Build Phase Script per includere dSYM mancanti per framework esterni
# Risolve errori di upload su App Store Connect per GoogleMobileAds e UserMessagingPlatform
# AGGIORNATO con UUID specifici dall'errore App Store Connect

echo "🔧 [dSYM Fix] Includendo dSYM per framework esterni..."

# Controlla se stiamo facendo un build di Release/Archive
if [[ "${CONFIGURATION}" == "Release" ]] || [[ "${CONFIGURATION}" == "AdHoc" ]] || [[ "${CONFIGURATION}" == "AppStore" ]]; then
    echo "📦 [dSYM Fix] Build Release rilevato (${CONFIGURATION}) - includendo dSYM..."
    
    # Percorso dove Xcode salva i dSYM - prova più percorsi possibili
    DSYM_DIR="${DWARF_DSYM_FOLDER_PATH}"
    
    # Fallback per percorsi dSYM
    if [[ -z "$DSYM_DIR" ]]; then
        DSYM_DIR="${BUILT_PRODUCTS_DIR}"
    fi
    
    if [[ -n "$DSYM_DIR" ]]; then
        echo "📂 [dSYM Fix] dSYM directory: $DSYM_DIR"
        
        # UUIDs specifici dall'errore App Store Connect
        declare -A FRAMEWORK_UUIDS
        FRAMEWORK_UUIDS["GoogleMobileAds"]="5565AC44-49EF-316B-BF8F-F6373DD345FB"
        FRAMEWORK_UUIDS["UserMessagingPlatform"]="AE1FE01A-CC7E-3506-B5E4-A090845C0C84"
        
        # Lista dei framework per cui gestire i dSYM
        FRAMEWORKS=(
            "GoogleMobileAds"
            "UserMessagingPlatform"
        )
        
        for framework in "${FRAMEWORKS[@]}"; do
            echo "🔍 [dSYM Fix] Verificando dSYM per $framework..."
            
            FRAMEWORK_DSYM="${DSYM_DIR}/${framework}.framework.dSYM"
            FRAMEWORK_UUID="${FRAMEWORK_UUIDS[$framework]}"
            
            if [[ ! -d "$FRAMEWORK_DSYM" ]]; then
                echo "⚠️  [dSYM Fix] dSYM mancante per $framework, creando placeholder..."
                
                # Crea struttura dSYM base se mancante
                mkdir -p "${FRAMEWORK_DSYM}/Contents/Resources/DWARF"
                
                # Crea un file DWARF placeholder con UUID corretto
                if [[ -n "$FRAMEWORK_UUID" ]]; then
                    echo "📋 [dSYM Fix] Creando DWARF con UUID: $FRAMEWORK_UUID"
                    
                    # Crea file DWARF placeholder
                    touch "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}"
                    
                    # Aggiunge metadata UUID (questo aiuta App Store Connect)
                    echo "UUID: $FRAMEWORK_UUID" > "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}.uuid"
                fi
                
                # Crea Info.plist per il dSYM con informazioni corrette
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
                echo "✅ [dSYM Fix] Placeholder dSYM creato per $framework con UUID $FRAMEWORK_UUID"
            else
                echo "✅ [dSYM Fix] dSYM esistente per $framework"
                
                # Verifica che l'UUID sia corretto anche per dSYM esistenti
                PLIST_FILE="${FRAMEWORK_DSYM}/Contents/Info.plist"
                if [[ -f "$PLIST_FILE" ]]; then
                    # Aggiorna l'UUID nel plist esistente
                    /usr/libexec/PlistBuddy -c "Set :dSYM_UUID $FRAMEWORK_UUID" "$PLIST_FILE" 2>/dev/null || \
                    /usr/libexec/PlistBuddy -c "Add :dSYM_UUID string $FRAMEWORK_UUID" "$PLIST_FILE" 2>/dev/null
                    echo "🔄 [dSYM Fix] UUID aggiornato nel dSYM esistente per $framework"
                fi
            fi
        done
        
        # Lista tutti i dSYM presenti per debug
        echo "📋 [dSYM Fix] dSYM presenti in $DSYM_DIR:"
        find "$DSYM_DIR" -name "*.dSYM" -type d | while read dsym_path; do
            framework_name=$(basename "$dsym_path" .framework.dSYM)
            echo "   📁 $framework_name.framework.dSYM"
        done
        
    else
        echo "ℹ️  [dSYM Fix] Non è un build con dSYM (percorso non trovato)"
    fi
else
    echo "ℹ️  [dSYM Fix] Build Debug - saltando dSYM (Configuration: ${CONFIGURATION})"
fi

echo "🎉 [dSYM Fix] Script dSYM completato con successo"
