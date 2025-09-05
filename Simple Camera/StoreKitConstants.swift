// StoreKit Configuration for MOYA App
// 
// IMPORTANT: Questi Product IDs devono essere configurati in App Store Connect
// prima che gli acquisti in-app funzionino in produzione.
//
// Per il beta testing con TestFlight:
// 1. I prodotti devono essere nello stato "Ready to Submit" in App Store Connect
// 2. Gli utenti di test devono essere aggiunti come "Sandbox Testers"
// 3. Durante il testing, assicurati di usare un account sandbox diverso dal tuo account sviluppatore
//
// Steps per configurare in App Store Connect:
// 1. Vai su https://appstoreconnect.apple.com
// 2. Seleziona la tua app
// 3. Vai su "In-App Purchases"
// 4. Crea due nuovi prodotti:
//    - Type: Auto-Renewable Subscription
//    - Product ID: com.moya.premium.monthly.subscription
//    - Reference Name: MOYA Premium Monthly
//    - Price: €0.99 (Tier 1)
//    - Subscription Duration: 1 Month
//
//    - Type: Auto-Renewable Subscription  
//    - Product ID: com.moya.premium.yearly.subscription
//    - Reference Name: MOYA Premium Yearly
//    - Price: €9.99 (Tier 10)
//    - Subscription Duration: 1 Year
//
// 5. Aggiungi localizzazioni per ogni prodotto
// 6. Configura un Subscription Group
// 7. Sottometti i prodotti per review (devono essere "Ready to Submit")

import Foundation

struct StoreKitConstants {
    static let monthlyProductID = "com.moya.premium.monthly.subscription"
    static let yearlyProductID = "com.moya.premium.yearly.subscription"
    
    // Prezzi di fallback per testing quando i prodotti non sono ancora configurati
    static let fallbackMonthlyPrice = "€0,99"
    static let fallbackYearlyPrice = "€9,99"
    
    // Shared secret per la verifica delle ricevute (opzionale)
    // Ottieni questo valore da App Store Connect > In-App Purchases > Manage
    static let sharedSecret = "YOUR_SHARED_SECRET_HERE"
}

// MARK: - Sandbox Testing Notes
/*
 Per testare gli acquisti in-app durante lo sviluppo:
 
 1. Usa sempre un account sandbox diverso dal tuo account sviluppatore
 2. Vai su Impostazioni > App Store > Account Sandbox
 3. Accedi con un account di test creato in App Store Connect
 4. Durante il testing, quando fai un acquisto:
    - Apparirà una schermata che dice "[Sandbox Environment]"
    - Gli acquisti sono gratuiti in sandbox
    - Puoi testare più volte lo stesso acquisto
 
 5. Per testare il ripristino acquisti:
    - Fai logout dall'account sandbox
    - Riavvia l'app
    - Prova a ripristinare gli acquisti
    - Dovrebbe chiederti di accedere al sandbox
 
 6. Per TestFlight:
    - I prodotti devono essere nello stato "Ready to Submit"
    - Gli utenti TestFlight vedranno i prezzi reali ma non verranno addebitati
    - Assicurati che i tester siano anche configurati come Sandbox Testers
*/
