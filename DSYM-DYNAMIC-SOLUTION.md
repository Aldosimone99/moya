# 🔄 Fix dSYM Dinamico - Gestione Automatica UUID

## 🤔 Perché gli UUID cambiano sempre?

Gli UUID dei framework esterni (GoogleMobileAds, UserMessagingPlatform) cambiano ogni volta perché:

1. **Aggiornamenti SDK**: Google rilascia nuove versioni frequentemente
2. **Ricompilazione**: Ogni build genera nuovi UUID univoci
3. **Gestori dipendenze**: CocoaPods/SPM aggiornano automaticamente i framework
4. **Build diversi**: Ogni versione compilata ha identificatori diversi

## 💡 Soluzione: Script Dinamico

Invece di hard-codare gli UUID (che diventano obsoleti), usa uno script che li estrae automaticamente dai framework presenti nel progetto.

## 🛠️ Implementazione

### 1. Script Dinamico

Il file `build_dsym_fix_dynamic.sh` estrae automaticamente gli UUID dai framework presenti:

```bash
# Estrae UUID dal framework usando dwarfdump/otool
extract_uuid_from_framework() {
    local framework_name="$1"
    local framework_path="${FRAMEWORKS_DIR}/${framework_name}.framework/${framework_name}"
    
    if [[ -f "$framework_path" ]]; then
        # Usa dwarfdump per estrarre UUID
        local uuid=$(dwarfdump --uuid "$framework_path" 2>/dev/null | head -1 | awk '{print $2}')
        if [[ -n "$uuid" ]]; then
            echo "$uuid"
            return 0
        fi
        
        # Fallback: usa otool
        local uuid_otool=$(otool -l "$framework_path" 2>/dev/null | grep -A 1 "LC_UUID" | grep "uuid" | awk '{print $2}' | head -1)
        if [[ -n "$uuid_otool" ]]; then
            echo "$uuid_otool"
            return 0
        fi
    fi
    
    return 1
}
```

### 2. Come usarlo in Xcode

1. **Apri Xcode** e il progetto Simple Camera
2. **Seleziona il target "Simple Camera"**
3. **Vai a Build Phases**
4. **Sostituisci** il contenuto della build phase esistente con il contenuto di `build_dsym_fix_dynamic.sh`
5. **Salva** il progetto

### 3. Vantaggi della soluzione dinamica

✅ **Non richiede aggiornamenti manuali**
✅ **Funziona con qualsiasi versione dei framework**
✅ **Estrae UUID reali dai framework presenti**
✅ **Gestisce automaticamente gli aggiornamenti**
✅ **Debug dettagliato con UUID mostrati nell'output**

### 4. Output dello script

Quando funziona correttamente vedrai:

```
🔧 [dSYM Fix] Includendo dSYM per framework esterni (DINAMICO)...
📦 [dSYM Fix] Build Release rilevato (Release) - includendo dSYM...
🔎 [dSYM Fix] Estraendo UUID da GoogleMobileAds...
📋 [dSYM Fix] UUID trovato per GoogleMobileAds: 5565AC44-49EF-316B-BF8F-F6373DD345FB
✅ [dSYM Fix] Placeholder dSYM creato per GoogleMobileAds con UUID 5565AC44-49EF-316B-BF8F-F6373DD345FB
🔎 [dSYM Fix] Estraendo UUID da UserMessagingPlatform...
📋 [dSYM Fix] UUID trovato per UserMessagingPlatform: AE1FE01A-CC7E-3506-B5E4-A090845C0C84
✅ [dSYM Fix] Placeholder dSYM creato per UserMessagingPlatform con UUID AE1FE01A-CC7E-3506-B5E4-A090845C0C84
📋 [dSYM Fix] dSYM presenti in /path/to/dsym:
   📁 GoogleMobileAds.framework.dSYM
      🔑 UUID: 5565AC44-49EF-316B-BF8F-F6373DD345FB
   📁 UserMessagingPlatform.framework.dSYM
      🔑 UUID: AE1FE01A-CC7E-3506-B5E4-A090845C0C84
🎉 [dSYM Fix] Script dSYM dinamico completato con successo
```

## 🔧 Troubleshooting

**Se non trova gli UUID:**
- Verifica che i framework siano presenti nel progetto
- Controlla che `dwarfdump` sia disponibile (`which dwarfdump`)
- Verifica i percorsi dei framework nell'output

**Se il problema persiste:**
- Controlla che la build phase sia posizionata correttamente
- Verifica che sia un build Release/Archive
- Controlla l'output completo per eventuali errori

## 📝 Alternative

Se preferisci mantenere il controllo manuale, puoi:

1. **Controllare UUID attuali:**
```bash
# Per GoogleMobileAds
dwarfdump --uuid /path/to/GoogleMobileAds.framework/GoogleMobileAds

# Per UserMessagingPlatform  
dwarfdump --uuid /path/to/UserMessagingPlatform.framework/UserMessagingPlatform
```

2. **Aggiornare UUID nello script fisso** quando necessario

## 🎯 Raccomandazione

**Usa lo script dinamico** (`build_dsym_fix_dynamic.sh`) perché:
- Non richiede manutenzione
- Si adatta automaticamente agli aggiornamenti
- Risolve il problema una volta per tutte
