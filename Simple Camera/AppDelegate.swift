//
//  AppDelegate.swift
//  Simple Camera
//
//  Created by Aldosimone on 10/04/25.
//

import UIKit
import GoogleMobileAds

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    
    var window: UIWindow?
    // Flag per tenere traccia se lo splash è già stato mostrato
    static var splashScreenAlreadyShown = false

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        // Inizializza AdMob
        MobileAds.shared.start(completionHandler: nil)
        print("🎯 AdMob inizializzato nell'AppDelegate")
        
        // Verifica automaticamente lo stato premium all'avvio
        if #available(iOS 15.0, *) {
            Task {
                await StoreKitManager.shared.refreshPremiumStatus()
            }
        }
        
        // Crea una nuova finestra con le dimensioni dello schermo
        window = UIWindow(frame: UIScreen.main.bounds)
        
        // Mostra direttamente la HomeViewController se lo splash è già stato mostrato
        if AppDelegate.splashScreenAlreadyShown {
            window?.rootViewController = HomeViewController()
        } else {
            // Altrimenti mostra lo splash screen
            window?.rootViewController = LaunchScreenViewController()
            AppDelegate.splashScreenAlreadyShown = true
        }
        
        // Rendi la finestra visibile
        window?.makeKeyAndVisible()
        
        return true
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }


}

