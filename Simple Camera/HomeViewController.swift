import UIKit

class HomeViewController: UIViewController {
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    private func setupUI() {
        // Sfondo scuro per l'interfaccia
        view.backgroundColor = UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        
        // Titolo principale dell'app - MODIFICATO
        let titleLabel = UILabel()
        titleLabel.text = "MOYA"  // Cambiato da "Simple Camera" a "MOYA"
        titleLabel.textColor = .white
        titleLabel.font = UIFont.systemFont(ofSize: 32, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        // Logo/Immagine app
        let logoImageView = UIImageView()
        logoImageView.image = UIImage(systemName: "camera.fill")
        logoImageView.contentMode = .scaleAspectFit
        logoImageView.tintColor = .white
        logoImageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(logoImageView)
        
        // Pulsante fotocamera standard
        let cameraButton = UIButton(type: .system)
        cameraButton.setTitle("Fotocamera Standard", for: .normal)
        cameraButton.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        cameraButton.backgroundColor = .white
        cameraButton.setTitleColor(.black, for: .normal)
        cameraButton.layer.cornerRadius = 12
        cameraButton.translatesAutoresizingMaskIntoConstraints = false
        cameraButton.addTarget(self, action: #selector(openCamera), for: .touchUpInside)
        view.addSubview(cameraButton)
        
        // Pulsante fotocamera con filtri
        let filmCameraButton = UIButton(type: .system)
        filmCameraButton.setTitle("Filtri Analogici", for: .normal)
        filmCameraButton.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        filmCameraButton.backgroundColor = .systemIndigo
        filmCameraButton.setTitleColor(.white, for: .normal)
        filmCameraButton.layer.cornerRadius = 12
        filmCameraButton.translatesAutoresizingMaskIntoConstraints = false
        filmCameraButton.addTarget(self, action: #selector(openFilmCamera), for: .touchUpInside)
        view.addSubview(filmCameraButton)
        
        // Crediti
        let creditsLabel = UILabel()
        creditsLabel.text = "MOYA v1.0 - Sviluppata da Aldosimone"  
        creditsLabel.textColor = UIColor.lightGray
        creditsLabel.font = UIFont.systemFont(ofSize: 12)
        creditsLabel.textAlignment = .center
        creditsLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(creditsLabel)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Logo
            logoImageView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            logoImageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60),
            logoImageView.widthAnchor.constraint(equalToConstant: 100),
            logoImageView.heightAnchor.constraint(equalToConstant: 100),
            
            // Titolo
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: logoImageView.bottomAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Bottoni
            cameraButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            cameraButton.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 80),
            cameraButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            cameraButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            cameraButton.heightAnchor.constraint(equalToConstant: 55),
            
            filmCameraButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            filmCameraButton.topAnchor.constraint(equalTo: cameraButton.bottomAnchor, constant: 20),
            filmCameraButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            filmCameraButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            filmCameraButton.heightAnchor.constraint(equalToConstant: 55),
            
            // Credits
            creditsLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            creditsLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20)
        ])
    }
    
    @objc private func openCamera() {
        let cameraVC = CameraViewController()
        cameraVC.modalPresentationStyle = .fullScreen
        present(cameraVC, animated: true)
    }
    
    @objc private func openFilmCamera() {
        let cameraVC = CameraViewController()
        cameraVC.startWithFilmFilter = true
        cameraVC.modalPresentationStyle = .fullScreen
        present(cameraVC, animated: true)
    }
}
