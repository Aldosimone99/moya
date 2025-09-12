# Temporary Premium Manager

## 📖 Panoramica

Il `TemporaryPremiumManager` è un sistema che permette di attivare temporaneamente il premium per tutti gli utenti, indipendentemente dal loro stato di acquisto. È particolarmente utile per:

- 🧪 **TestFlight e sviluppatori**: Permette agli sviluppatori e tester di accedere a tutte le funzionalità premium
- 🎯 **Demo e presentazioni**: Attiva il premium per dimostrazioni o eventi speciali  
- 🔧 **Testing e debug**: Facilita il testing delle funzionalità premium
- 🎁 **Promozioni temporanee**: Permette di offrire accesso premium temporaneo

## ⚙️ Configurazione

### Attivazione del Premium Temporaneo

Nel file `TemporaryPremiumManager.swift`, modifica queste costanti:

```swift
/// Attiva il premium temporaneo per TUTTI gli utenti (non solo TestFlight)
/// ATTENZIONE: Impostare su false prima del rilascio in App Store!
static let ENABLE_TEMPORARY_PREMIUM_FOR_ALL = true

/// Durata del premium temporaneo in giorni
static let TEMPORARY_PREMIUM_DURATION_DAYS = 30

/// Descrizione del motivo del premium temporaneo (per debug)
static let TEMPORARY_PREMIUM_REASON = "Accesso sviluppatori TestFlight"
```

### ⚠️ IMPORTANTE: Prima del Rilascio App Store

**RICORDATI di impostare `ENABLE_TEMPORARY_PREMIUM_FOR_ALL = false` prima di inviare l'app all'App Store!**

## 🚀 Utilizzo

### 1. Attivazione Automatica

Il sistema si attiva automaticamente all'avvio dell'app se `ENABLE_TEMPORARY_PREMIUM_FOR_ALL = true`:

- Si integra automaticamente con `AppDelegate`
- Controlla e aggiorna lo stato quando l'app diventa attiva
- Gestisce automaticamente la scadenza

### 2. Controllo Manuale

```swift
// Controlla se il premium temporaneo è attivo
let isActive = TemporaryPremiumManager.isTemporaryPremiumActive()

// Attiva manualmente il premium per X giorni
TemporaryPremiumManager.forceActivateTemporaryPremium(days: 7, reason: "Demo speciale")

// Rimuovi il premium temporaneo
TemporaryPremiumManager.removeTemporaryPremium()

// Ottieni informazioni dettagliate
let info = TemporaryPremiumManager.getTemporaryPremiumInfo()
print("Giorni rimanenti: \(info.daysRemaining ?? 0)")
```

### 3. Debug e Testing

In modalità DEBUG, puoi accedere al menu di debug:

1. Vai in **Impostazioni**
2. Fai **triplo tap** sul titolo della schermata
3. Seleziona una delle opzioni:
   - **Print Temporary Premium Status**: Mostra lo stato attuale
   - **Force Activate Temporary Premium**: Attiva manualmente per 30 giorni
   - **Remove Temporary Premium**: Rimuove il premium temporaneo

## 📊 Monitoraggio

### Log Console

Il sistema stampa informazioni dettagliate nella console:

```
🎁 Temporary Premium: Attivato per 30 giorni
🗓️ Scadenza: 12 ott 2025, 14:30
📝 Motivo: Accesso sviluppatori TestFlight
```

### Status Debug

Usa `TemporaryPremiumManager.printTemporaryPremiumStatus()` per una panoramica completa:

```
🔍 TEMPORARY PREMIUM STATUS:
💾 Configurazione: ABILITATO
✅ Status: ATTIVO
🗓️ Scadenza: 12 ott 2025, 14:30
⏰ Giorni rimanenti: 30
📝 Motivo: Accesso sviluppatori TestFlight
👤 Premium User Status: ATTIVO
🧪 TestFlight Premium: PRESENTE
📱 Environment: TestFlight
```

## 🔄 Integrazione con Altri Sistemi

Il `TemporaryPremiumManager` si integra perfettamente con:

- **StoreKit Manager**: Non interferisce con gli acquisti reali
- **TestFlight Premium**: Lavora insieme al sistema TestFlight esistente
- **UserDefaults**: Usa chiavi separate per evitare conflitti

### Priorità dei Premium

1. **Temporary Premium** (se abilitato e valido)
2. **TestFlight Premium** (se in TestFlight e valido)  
3. **Creator Bypass** (per lo sviluppatore)
4. **StoreKit Purchases** (acquisti reali App Store)

## 🗂️ Chiavi UserDefaults

Il sistema usa queste chiavi in UserDefaults:

- `temporaryPremiumGranted`: Timestamp di attivazione
- `temporaryPremiumExpiry`: Timestamp di scadenza
- `temporaryPremiumReason`: Motivo dell'attivazione
- `isPremiumUser`: Status premium generale (condiviso)

## 🛡️ Sicurezza

- ✅ Il sistema è completamente locale (UserDefaults)
- ✅ Non interferisce con il sistema di acquisti App Store
- ✅ La configurazione è centralizzata e facilmente controllabile
- ⚠️ Ricorda di disabilitare prima del rilascio App Store!

## 📝 Note di Sviluppo

- Il file è completamente indipendente e può essere facilmente rimosso
- Non ha dipendenze da StoreKit (evita problemi di inizializzazione)
- Include il proprio sistema di rilevamento TestFlight per evitare dipendenze circolari
- È thread-safe e può essere chiamato da qualsiasi thread

## 🎯 Casi d'Uso Comuni

### Per TestFlight
```swift
// Nel file TemporaryPremiumManager.swift
static let ENABLE_TEMPORARY_PREMIUM_FOR_ALL = true
static let TEMPORARY_PREMIUM_DURATION_DAYS = 90 // Durata beta TestFlight
static let TEMPORARY_PREMIUM_REASON = "TestFlight Beta Access"
```

### Per Demo/Presentazioni
```swift
// Attivazione rapida per demo
TemporaryPremiumManager.forceActivateTemporaryPremium(days: 1, reason: "Demo evento")
```

### Per Testing
```swift
// In test
TemporaryPremiumManager.forceActivateTemporaryPremium(days: 7, reason: "Testing periodo")
// ... esegui test
TemporaryPremiumManager.removeTemporaryPremium()
```
