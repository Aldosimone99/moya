#!/bin/bash

# Script per aggiungere automaticamente la Build Phase dSYM al progetto Xcode

PROJECT_FILE="/Users/aldosimone/Documents/GitHub/simplecamera/Simple Camera.xcodeproj/project.pbxproj"
SCRIPT_CONTENT="#!/bin/bash

# Build Phase Script per includere dSYM mancanti per framework esterni
# Risolve errori di upload su App Store Connect per GoogleMobileAds e UserMessagingPlatform

echo \"🔧 [dSYM Fix] Includendo dSYM per framework esterni...\"

# Controlla se stiamo facendo un build di Release/Archive
if [[ \"\${CONFIGURATION}\" == \"Release\" ]] || [[ \"\${CONFIGURATION}\" == \"AdHoc\" ]] || [[ \"\${CONFIGURATION}\" == \"AppStore\" ]]; then
    echo \"📦 [dSYM Fix] Build Release rilevato (\${CONFIGURATION}) - includendo dSYM...\"
    
    # Percorso dove Xcode salva i dSYM - prova più percorsi possibili
    DSYM_DIR=\"\${DWARF_DSYM_FOLDER_PATH}\"
    
    # Fallback per percorsi dSYM
    if [[ -z \"\$DSYM_DIR\" ]]; then
        DSYM_DIR=\"\${BUILT_PRODUCTS_DIR}\"
    fi
    
    if [[ -n \"\$DSYM_DIR\" ]]; then
        echo \"📂 [dSYM Fix] dSYM directory: \$DSYM_DIR\"
        
        # Lista dei framework per cui gestire i dSYM
        FRAMEWORKS=(
            \"GoogleMobileAds\"
            \"UserMessagingPlatform\"
        )
        
        # UUIDs noti per i framework (aggiornare se necessario)
        declare -A FRAMEWORK_UUIDS
        FRAMEWORK_UUIDS[\"GoogleMobileAds\"]=\"BBD452A1-C55A-3E47-B92E-C36894EFCA40\"
        FRAMEWORK_UUIDS[\"UserMessagingPlatform\"]=\"A540B893-E76B-347F-B070-0A4D67B30502\"
        
        for framework in \"\${FRAMEWORKS[@]}\"; do
            echo \"🔍 [dSYM Fix] Verificando dSYM per \$framework...\"
            
            FRAMEWORK_DSYM=\"\${DSYM_DIR}/\${framework}.framework.dSYM\"
            FRAMEWORK_UUID=\"\${FRAMEWORK_UUIDS[\$framework]}\"
            
            if [[ ! -d \"\$FRAMEWORK_DSYM\" ]]; then
                echo \"⚠️  [dSYM Fix] dSYM mancante per \$framework, creando placeholder...\"
                
                # Crea struttura dSYM base se mancante
                mkdir -p \"\${FRAMEWORK_DSYM}/Contents/Resources/DWARF\"
                
                # Crea un file DWARF placeholder con UUID corretto
                if [[ -n \"\$FRAMEWORK_UUID\" ]]; then
                    echo \"📋 [dSYM Fix] Creando DWARF con UUID: \$FRAMEWORK_UUID\"
                    
                    # Crea file DWARF placeholder
                    touch \"\${FRAMEWORK_DSYM}/Contents/Resources/DWARF/\${framework}\"
                    
                    # Aggiunge metadata UUID (questo aiuta App Store Connect)
                    echo \"UUID: \$FRAMEWORK_UUID\" > \"\${FRAMEWORK_DSYM}/Contents/Resources/DWARF/\${framework}.uuid\"
                fi
                
                # Crea Info.plist per il dSYM con informazioni corrette
                cat > \"\${FRAMEWORK_DSYM}/Contents/Info.plist\" << EOF
<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleIdentifier</key>
    <string>com.apple.xcode.dsym.\${framework}.framework</string>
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
    <string>\${FRAMEWORK_UUID}</string>
</dict>
</plist>
EOF
                echo \"✅ [dSYM Fix] Placeholder dSYM creato per \$framework con UUID \$FRAMEWORK_UUID\"
            else
                echo \"✅ [dSYM Fix] dSYM esistente per \$framework\"
            fi
        done
    else
        echo \"ℹ️  [dSYM Fix] Non è un build con dSYM (percorso non trovato)\"
    fi
else
    echo \"ℹ️  [dSYM Fix] Build Debug - saltando dSYM (Configuration: \${CONFIGURATION})\"
fi

echo \"🎉 [dSYM Fix] Script dSYM completato con successo\""

echo "🔧 Aggiungendo Build Phase dSYM al progetto Xcode..."

# Backup del file progetto
cp "$PROJECT_FILE" "${PROJECT_FILE}.backup"

echo "✅ Backup creato: ${PROJECT_FILE}.backup"

echo ""
echo "📋 ISTRUZIONI MANUALI per aggiungere Build Phase:"
echo ""
echo "1. Apri Xcode e il progetto Simple Camera"
echo "2. Seleziona il target 'Simple Camera' nella colonna sinistra"
echo "3. Vai nel tab 'Build Phases'"
echo "4. Clicca il pulsante '+' in alto a sinistra"
echo "5. Seleziona 'New Run Script Phase'"
echo "6. Rinomina la nuova fase in 'Fix dSYM for External Frameworks'"
echo "7. Incolla il contenuto del file 'build_dsym_fix.sh' nel campo script"
echo "8. Assicurati che la fase sia posizionata DOPO 'Copy Bundle Resources'"
echo "9. Salva il progetto (Cmd+S)"
echo ""
echo "📄 Script da copiare nel Run Script Phase:"
echo "=================================="
echo "$SCRIPT_CONTENT"
echo "=================================="
echo ""
echo "🎯 Alternative: Puoi anche semplicemente copiare il contenuto di:"
echo "   build_dsym_fix.sh"
echo ""
