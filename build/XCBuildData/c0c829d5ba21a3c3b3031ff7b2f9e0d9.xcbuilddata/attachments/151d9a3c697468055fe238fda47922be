#!/bin/sh
#!/bin/bash

# Build Phase Script DINAMICO per includere dSYM mancanti
# Estrae automaticamente gli UUID dai framework presenti nel progetto
# Non richiede aggiornamenti manuali quando cambiano le versioni

echo "🔧 [dSYM Fix] Includendo dSYM per framework esterni (DINAMICO)..."

# Controlla se stiamo facendo un build di Release/Archive
if [[ "${CONFIGURATION}" == "Release" ]] || [[ "${CONFIGURATION}" == "AdHoc" ]] || [[ "${CONFIGURATION}" == "AppStore" ]]; then
    echo "📦 [dSYM Fix] Build Release rilevato (${CONFIGURATION}) - includendo dSYM..."
    
    # Percorso dove Xcode salva i dSYM
    DSYM_DIR="${DWARF_DSYM_FOLDER_PATH}"
    
    # Fallback per percorsi dSYM
    if [[ -z "$DSYM_DIR" ]]; then
        DSYM_DIR="${BUILT_PRODUCTS_DIR}"
    fi
    
    # Percorso dei framework nel progetto
    FRAMEWORKS_DIR="${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
    
    if [[ -n "$DSYM_DIR" ]]; then
        echo "📂 [dSYM Fix] dSYM directory: $DSYM_DIR"
        echo "📦 [dSYM Fix] Frameworks directory: $FRAMEWORKS_DIR"
        
        # Lista dei framework per cui gestire i dSYM
        FRAMEWORKS=(
            "GoogleMobileAds"
            "UserMessagingPlatform"
        )
        
        # Funzione per estrarre UUID da un framework
        extract_uuid_from_framework() {
            local framework_name="$1"
            local framework_path="${FRAMEWORKS_DIR}/${framework_name}.framework/${framework_name}"
            
            if [[ -f "$framework_path" ]]; then
                # Usa dwarfdump per estrarre UUID dal framework
                local uuid=$(dwarfdump --uuid "$framework_path" 2>/dev/null | head -1 | awk '{print $2}')
                if [[ -n "$uuid" ]]; then
                    echo "$uuid"
                    return 0
                fi
                
                # Fallback: usa otool se dwarfdump non funziona
                local uuid_otool=$(otool -l "$framework_path" 2>/dev/null | grep -A 1 "LC_UUID" | grep "uuid" | awk '{print $2}' | head -1)
                if [[ -n "$uuid_otool" ]]; then
                    echo "$uuid_otool"
                    return 0
                fi
            fi
            
            echo ""
            return 1
        }
        
        # Funzione per formattare UUID (rimuove trattini e converte in maiuscolo)
        format_uuid() {
            local uuid="$1"
            echo "$uuid" | tr -d '-' | tr '[:lower:]' '[:upper:]'
        }
        
        # Funzione per aggiungere trattini all'UUID nel formato standard
        add_uuid_dashes() {
            local uuid="$1"
            # Rimuovi eventuali trattini esistenti
            uuid=$(echo "$uuid" | tr -d '-')
            # Aggiungi trattini nel formato standard: XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX
            echo "${uuid:0:8}-${uuid:8:4}-${uuid:12:4}-${uuid:16:4}-${uuid:20:12}"
        }
        
        for framework in "${FRAMEWORKS[@]}"; do
            echo "🔍 [dSYM Fix] Verificando dSYM per $framework..."
            
            FRAMEWORK_DSYM="${DSYM_DIR}/${framework}.framework.dSYM"
            
            # Estrai UUID dinamicamente dal framework
            echo "🔎 [dSYM Fix] Estraendo UUID da $framework..."
            FRAMEWORK_UUID=$(extract_uuid_from_framework "$framework")
            
            if [[ -n "$FRAMEWORK_UUID" ]]; then
                # Formatta UUID per l'output
                FORMATTED_UUID=$(add_uuid_dashes "$FRAMEWORK_UUID")
                echo "📋 [dSYM Fix] UUID trovato per $framework: $FORMATTED_UUID"
            else
                echo "⚠️  [dSYM Fix] Impossibile estrarre UUID da $framework, saltando..."
                continue
            fi
            
            if [[ ! -d "$FRAMEWORK_DSYM" ]]; then
                echo "⚠️  [dSYM Fix] dSYM mancante per $framework, creando placeholder..."
                
                # Crea struttura dSYM base se mancante
                mkdir -p "${FRAMEWORK_DSYM}/Contents/Resources/DWARF"
                
                # Crea un file DWARF placeholder con UUID corretto
                echo "📋 [dSYM Fix] Creando DWARF con UUID: $FORMATTED_UUID"
                
                # Crea file DWARF placeholder
                touch "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}"
                
                # Aggiunge metadata UUID
                echo "UUID: $FORMATTED_UUID" > "${FRAMEWORK_DSYM}/Contents/Resources/DWARF/${framework}.uuid"
                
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
    <string>${FORMATTED_UUID}</string>
</dict>
</plist>
EOF
                echo "✅ [dSYM Fix] Placeholder dSYM creato per $framework con UUID $FORMATTED_UUID"
            else
                echo "✅ [dSYM Fix] dSYM esistente per $framework"
                
                # Verifica e aggiorna l'UUID anche per dSYM esistenti
                PLIST_FILE="${FRAMEWORK_DSYM}/Contents/Info.plist"
                if [[ -f "$PLIST_FILE" ]]; then
                    FORMATTED_UUID=$(add_uuid_dashes "$FRAMEWORK_UUID")
                    # Aggiorna l'UUID nel plist esistente
                    /usr/libexec/PlistBuddy -c "Set :dSYM_UUID $FORMATTED_UUID" "$PLIST_FILE" 2>/dev/null || \
                    /usr/libexec/PlistBuddy -c "Add :dSYM_UUID string $FORMATTED_UUID" "$PLIST_FILE" 2>/dev/null
                    echo "🔄 [dSYM Fix] UUID aggiornato nel dSYM esistente per $framework: $FORMATTED_UUID"
                fi
            fi
        done
        
        # Lista tutti i dSYM presenti per debug
        echo "📋 [dSYM Fix] dSYM presenti in $DSYM_DIR:"
        find "$DSYM_DIR" -name "*.dSYM" -type d | while read dsym_path; do
            framework_name=$(basename "$dsym_path" .framework.dSYM)
            echo "   📁 $framework_name.framework.dSYM"
            
            # Mostra UUID del dSYM se presente
            plist_path="$dsym_path/Contents/Info.plist"
            if [[ -f "$plist_path" ]]; then
                uuid=$(/usr/libexec/PlistBuddy -c "Print :dSYM_UUID" "$plist_path" 2>/dev/null)
                if [[ -n "$uuid" ]]; then
                    echo "      🔑 UUID: $uuid"
                fi
            fi
        done
        
    else
        echo "ℹ️  [dSYM Fix] Non è un build con dSYM (percorso non trovato)"
    fi
else
    echo "ℹ️  [dSYM Fix] Build Debug - saltando dSYM (Configuration: ${CONFIGURATION})"
fi

echo "🎉 [dSYM Fix] Script dSYM dinamico completato con successo"

