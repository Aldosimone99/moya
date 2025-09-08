# Guida per Aggiungere Google AdMob alla tua App

## Passo 1: Crea Account AdMob
1. Vai su https://admob.google.com
2. Crea un account Google AdMob
3. Aggiungi la tua app iOS
4. Annota l'**App ID** che riceverai

## Passo 2: Aggiungi AdMob SDK al Progetto
### Opzione A: Swift Package Manager (Consigliato)
1. Apri Xcode
2. File → Add Package Dependencies
3. Inserisci URL: `https://github.com/googleads/swift-package-manager-google-mobile-ads`
4. Clicca "Add Package"
5. Seleziona "GoogleMobileAds" e clicca "Add Package"

### Opzione B: CocoaPods
1. Crea file `Podfile` nella root del progetto:
```ruby
platform :ios, '16.0'

target 'Simple Camera' do
  use_frameworks!
  pod 'Google-Mobile-Ads-SDK'
end
```
2. Esegui `pod install` nel terminale
3. Da ora usa sempre `Simple Camera.xcworkspace` invece di `.xcodeproj`

## Passo 3: Configura Info.plist
Aggiungi il tuo App ID AdMob al file `Info.plist`:
```xml
<key>GADApplicationIdentifier</key>
<string>ca-app-pub-XXXXXXXXXX~YYYYYYYYYY</string>
```
Sostituisci `XXXXXXXXXX~YYYYYYYYYY` con il tuo vero App ID.

## Passo 4: Crea Ad Unit IDs
1. Vai nella dashboard AdMob
2. Crea un "Rewarded Ad Unit" per la tua app
3. Annota l'**Ad Unit ID** (formato: `ca-app-pub-XXXXXXXXXX/YYYYYYYYYY`)

## Passo 5: Aggiorna AdManager.swift
Dopo aver installato l'SDK, aggiorna il file `AdManager.swift`:

1. **Decommenta l'import:**
```swift
import GoogleMobileAds
```

2. **Sostituisci gli Ad Unit IDs:**
```swift
#if DEBUG
private let rewardedAdUnitID = "ca-app-pub-3940256099942544/1712485313" // Test ID
#else
private let rewardedAdUnitID = "ca-app-pub-XXXXXXXXXX/YYYYYYYYYY" // Il tuo vero ID
#endif
```

3. **Decommenta tutti i metodi TODO**
   - Rimuovi tutti i commenti `/* TODO: ... */`
   - Rimuovi le implementazioni simulate
   - Decommenta l'estensione `GADFullScreenContentDelegate`

## Passo 6: Test
1. Compila l'app
2. Testa con gli Ad Unit ID di test prima
3. Quando funziona tutto, sostituisci con i tuoi veri ID per produzione

## Passo 7: Policy e Approval
1. Assicurati che la tua app rispetti le [Policy di AdMob](https://support.google.com/admob/answer/6008942)
2. Integra la pubblicità in modo non invasivo
3. Invia l'app per review AdMob se necessario

## Note Importanti
- ⚠️ Non cliccare mai sulle tue stesse pubblicità
- 🧪 Usa sempre gli Ad Unit ID di test durante lo sviluppo
- 📱 Test su dispositivi reali, non solo simulatore
- 🚀 Le pubblicità potrebbero non apparire immediatamente - è normale

## Codice Esempio (quando AdMob sarà configurato)
```swift
// In AppDelegate.swift
import GoogleMobileAds

func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    GADMobileAds.sharedInstance().start(completionHandler: nil)
    return true
}
```

## Debugging
Se le pubblicità non appaiono:
1. Controlla i log della console per errori AdMob
2. Verifica di aver configurato correttamente App ID e Ad Unit IDs
3. Assicurati di avere connessione internet
4. Su simulatore potrebbero non funzionare sempre - testa su device reale
