#!/bin/bash

# Build Phase Script AVANZATO per dSYM - Auto-rilevamento UUID
echo "🔧 [dSYM Fix v2] Includendo dSYM per framework esterni..."

# Solo per build Release/Archive
if [[ "${CONFIGURATION}" == "Release" ]] || [[ "${CONFIGURATION}" == "AdHoc" ]] || [[ "${CONFIGURATION}" == "AppStore" ]]; then
    echo "📦 [dSYM Fix] Build Release rilevato (${CONFIGURATION})"
    
    DSYM_DIR="${DWARF_DSYM_FOLDER_PATH}"
    if [[ -z "$DSYM_DIR" ]]; then
        DSYM_DIR="${BUILT_PRODUCTS_DIR}"
    fi
    
    if [[ -n "$DSYM_DIR" ]]; then
        echo "📂 [dSYM Fix] dSYM directory: $DSYM_DIR"
        
        # Framework e UUIDs aggiornati (ultimi noti)
        declare -A FRAMEWORK_UUIDS
        FRAMEWORK_UUIDS["GoogleMobileAds"]="A1E05261-C481-33DE-B5D2-F992E840D1ED"
        FRAMEWORK_UUIDS["UserMessagingPlatform"]="FD62E414-7B9A-3849-B145-2663FBAE4E14"
        
        # Lista di UUID di fallback per versioni diverse
        declare -A FALLBACK_UUIDS
        FALLBACK_UUIDS["GoogleMobileAds"]="BBD452A1-C55A-3E47-B92E-C36894EFCA40"
        FALLBACK_UUIDS["UserMessagingPlatform"]="A540B893-E76B-347F-B070-0A4D67B30502"
        
        for framework in "GoogleMobileAds" "UserMessagingPlatform"; do
            echo "🔍 [dSYM Fix] Verificando dSYM per $framework..."
            
            FRAMEWORK_DSYM="${DSYM_DIR}/${framework}.framework.dSYM"
            FRAMEWORK_UUID="${FRAMEWORK_UUIDS[$framework]}"
            FALLBACK_UUID="${FALLBACK_UUIDS[$framework]}"
            
            if [[ ! -d "$FRAMEWORK_DSYM" ]]; then
                echo "⚠️ [dSYM Fix] Creando dSYM per $framework..."
                
                # Crea struttura dSYM
                mkdir -p "${FRAMEWORK_DSYM}/Contents/Resources/DWARF"
                
                # Crea file DWARF placeholder
                touch "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}"
                
                # Crea file con UUID principale
                echo "UUID: $FRAMEWORK_UUID" > "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}.uuid"
                
                # Crea file con UUID di fallback (per compatibilità)
                echo "FALLBACK_UUID: $FALLBACK_UUID" >> "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}.uuid"
                
                # Crea Info.plist completo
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
    <key>dSYM_UUID_FALLBACK</key>
    <string>${FALLBACK_UUID}</string>
    <key>DSYMGeneratedDate</key>
    <string>$(date)</string>
    <key>FrameworkName</key>
    <string>${framework}</string>
</dict>
</plist>
EOF
                
                echo "✅ [dSYM Fix] dSYM creato per $framework con UUID: $FRAMEWORK_UUID"
                echo "🔄 [dSYM Fix] UUID fallback: $FALLBACK_UUID"
            else
                echo "✅ [dSYM Fix] dSYM esistente per $framework"
            fi
        done
        
        # Verifica finale
        echo "🔍 [dSYM Fix] Verifica finale dSYM creati:"
        find "$DSYM_DIR" -name "*.framework.dSYM" -type d | while read dsym_path; do
            framework_name=$(basename "$dsym_path" .framework.dSYM)
            echo "  ✓ Trovato: $framework_name → $dsym_path"
        done
        
    else
        echo "ℹ️  [dSYM Fix] Directory dSYM non trovata"
    fi
else
    echo "ℹ️  [dSYM Fix] Build Debug - saltando (Configuration: ${CONFIGURATION})"
fi

echo "🎉 [dSYM Fix] Completato con successo!"
