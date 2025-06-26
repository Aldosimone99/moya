import SwiftUI

enum AspectRatio: String, CaseIterable {
    case free = "Libero"
    case original = "Originale"
    case square = "1:1"
    case portrait = "4:5"
    case landscape = "5:4"
    case wide = "16:9"
    case ultraWide = "21:9"
    case story = "9:16"
    
    var ratio: CGFloat? {
        switch self {
        case .free: return nil
        case .original: return nil // Calcolato dinamicamente
        case .square: return 1.0
        case .portrait: return 4.0/5.0
        case .landscape: return 5.0/4.0
        case .wide: return 16.0/9.0
        case .ultraWide: return 21.0/9.0
        case .story: return 9.0/16.0
        }
    }
    
    var icon: String {
        switch self {
        case .free: return "crop"
        case .original: return "crop.rotate"
        case .square: return "square"
        case .portrait: return "rectangle.portrait"
        case .landscape: return "rectangle"
        case .wide: return "rectangle.wide"
        case .ultraWide: return "rectangle.ultra.wide"
        case .story: return "rectangle.portrait.fill"
        }
    }
}

struct PhotoCropView: View {
    @Binding var image: UIImage?
    @State private var cropRect: CGRect = .zero
    @State private var imageDisplayRect: CGRect = .zero
    @State private var containerSize: CGSize = .zero
    @State private var selectedAspectRatio: AspectRatio = .free
    @State private var showAspectRatioSelector: Bool = false
    @State private var showRotationSlider: Bool = false
    @State private var rotation: Double = 0
    @State private var scale: CGFloat = 1.0
    @State private var dragOffset: CGSize = .zero
    @GestureState private var magnifyBy = 1.0
    @State private var isResizing: Bool = false
    
    var onCropChanged: ((CGRect) -> Void)?
    var onRotationChanged: ((Double) -> Void)?
    var onDismiss: (() -> Void)?
    
    private let minCropSize: CGFloat = 50
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()
                
                if let image = image {
                    ZStack {
                        // Immagine di sfondo (dimmed)
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .scaleEffect(scale * magnifyBy)
                            .rotationEffect(.degrees(rotation))
                            .offset(dragOffset)
                            .opacity(0.5)
                        
                        // Immagine nella zona di crop (normale)
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .scaleEffect(scale * magnifyBy)
                            .rotationEffect(.degrees(rotation))
                            .offset(dragOffset)
                            .clipShape(
                                Rectangle()
                                    .size(width: cropRect.width, height: cropRect.height)
                                    .offset(x: cropRect.minX - imageDisplayRect.midX + cropRect.width/2,
                                           y: cropRect.minY - imageDisplayRect.midY + cropRect.height/2)
                            )
                        
                        // Overlay di crop
                        CropOverlayView(
                            cropRect: $cropRect,
                            containerSize: containerSize,
                            imageDisplayRect: imageDisplayRect,
                            isResizing: $isResizing,
                            selectedAspectRatio: selectedAspectRatio,
                            onCropChanged: { rect in
                                // Solo feedback visivo, non applica modifiche
                            }
                        )
                    }
                    .gesture(
                        SimultaneousGesture(
                            // Pan gesture
                            DragGesture()
                                .onChanged { value in
                                    if !isResizing {
                                        dragOffset = value.translation
                                    }
                                }
                                .onEnded { _ in
                                    // Mantieni l'offset per il prossimo drag
                                },
                            
                            // Zoom gesture
                            MagnificationGesture()
                                .updating($magnifyBy) { value, state, _ in
                                    if !isResizing {
                                        state = value
                                    }
                                }
                                .onEnded { value in
                                    if !isResizing {
                                        scale *= value
                                        scale = max(0.5, min(scale, 3.0))
                                    }
                                }
                        )
                    )
                    .onAppear {
                        setupInitialLayout(image: image, containerSize: geometry.size)
                    }
                    .onChange(of: geometry.size) { newSize in
                        if containerSize != newSize {
                            setupInitialLayout(image: image, containerSize: newSize)
                        }
                    }
                }
                
                // Top bar con bottoni
                VStack {
                    HStack {
                        Button("Annulla") {
                            onDismiss?()
                        }
                        .foregroundColor(.white)
                        .padding()
                        
                        Spacer()
                        
                        Button("Fatto") {
                            applyCropAndDismiss()
                        }
                        .foregroundColor(.yellow)
                        .padding()
                    }
                    
                    Spacer()
                }
                VStack {
                    Spacer()
                    
                    if showRotationSlider {
                        // Slider per la rotazione
                        VStack(spacing: 12) {
                            Text("Rotazione")
                                .font(.headline)
                                .foregroundColor(.white)
                            
                            HStack {
                                Text("-45°")
                                    .font(.caption)
                                    .foregroundColor(.white)
                                
                                Slider(value: $rotation, in: -45...45, step: 1) { _ in
                                    onRotationChanged?(rotation)
                                }
                                .accentColor(.white)
                                
                                Text("45°")
                                    .font(.caption)
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal)
                        }
                        .padding()
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    
                    if showAspectRatioSelector {
                        // Selettore proporzioni
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(AspectRatio.allCases, id: \.self) { ratio in
                                    Button(action: {
                                        selectedAspectRatio = ratio
                                        applyAspectRatio(ratio)
                                    }) {
                                        VStack(spacing: 4) {
                                            Image(systemName: ratio.icon)
                                                .font(.system(size: 20))
                                                .foregroundColor(selectedAspectRatio == ratio ? .yellow : .white)
                                            
                                            Text(ratio.rawValue)
                                                .font(.caption)
                                                .foregroundColor(selectedAspectRatio == ratio ? .yellow : .white)
                                        }
                                    }
                                    .frame(width: 60, height: 60)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(selectedAspectRatio == ratio ? Color.yellow.opacity(0.2) : Color.clear)
                                    )
                                }
                            }
                            .padding(.horizontal)
                        }
                        .frame(height: 80)
                        .background(Color.black.opacity(0.8))
                    }
                    
                    // Toolbar inferiore
                    HStack(spacing: 30) {
                        // Bottone proporzioni
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showAspectRatioSelector.toggle()
                                if showAspectRatioSelector {
                                    showRotationSlider = false
                                }
                            }
                        }) {
                            VStack(spacing: 4) {
                                Image(systemName: "crop")
                                    .font(.system(size: 20))
                                    .foregroundColor(showAspectRatioSelector ? .yellow : .white)
                                
                                Text("Formato")
                                    .font(.caption)
                                    .foregroundColor(showAspectRatioSelector ? .yellow : .white)
                            }
                        }
                        
                        // Bottone rotazione
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showRotationSlider.toggle()
                                if showRotationSlider {
                                    showAspectRatioSelector = false
                                }
                            }
                        }) {
                            VStack(spacing: 4) {
                                Image(systemName: "rotate.right")
                                    .font(.system(size: 20))
                                    .foregroundColor(showRotationSlider ? .yellow : .white)
                                
                                Text("Ruota")
                                    .font(.caption)
                                    .foregroundColor(showRotationSlider ? .yellow : .white)
                            }
                        }
                        
                        // Bottone reset
                        Button(action: {
                            resetCrop()
                        }) {
                            VStack(spacing: 4) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 20))
                                    .foregroundColor(.white)
                                
                                Text("Reset")
                                    .font(.caption)
                                    .foregroundColor(.white)
                            }
                        }
                        
                        // Bottone flip orizzontale
                        Button(action: {
                            flipHorizontal()
                        }) {
                            VStack(spacing: 4) {
                                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                                    .font(.system(size: 20))
                                    .foregroundColor(.white)
                                
                                Text("Flip")
                                    .font(.caption)
                                    .foregroundColor(.white)
                            }
                        }
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 20)
                    .background(Color.black.opacity(0.8))
                }
            }
        }
    }
    
    private func setupInitialLayout(image: UIImage, containerSize: CGSize) {
        self.containerSize = containerSize
        
        // Reset trasformazioni
        rotation = 0
        scale = 1.0
        dragOffset = .zero
        
        // Calcola le dimensioni dell'immagine nel container
        let imageAspectRatio = image.size.width / image.size.height
        let containerAspectRatio = containerSize.width / containerSize.height
        
        // Spazio per i controlli (top bar + bottom toolbar)
        let topSpace: CGFloat = 80
        let bottomSpace: CGFloat = 160
        let availableHeight = containerSize.height - topSpace - bottomSpace
        let availableWidth = containerSize.width - 40 // Margini laterali
        
        var imageDisplaySize: CGSize
        if imageAspectRatio > (availableWidth / availableHeight) {
            // Immagine più larga - scala in base alla larghezza disponibile
            imageDisplaySize = CGSize(
                width: availableWidth,
                height: availableWidth / imageAspectRatio
            )
        } else {
            // Immagine più alta - scala in base all'altezza disponibile
            imageDisplaySize = CGSize(
                width: availableHeight * imageAspectRatio,
                height: availableHeight
            )
        }
        
        // Centra l'immagine nello spazio disponibile
        imageDisplayRect = CGRect(
            x: (containerSize.width - imageDisplaySize.width) / 2,
            y: topSpace + (availableHeight - imageDisplaySize.height) / 2,
            width: imageDisplaySize.width,
            height: imageDisplaySize.height
        )
        
        // Imposta il crop rect iniziale per coprire tutta l'immagine
        cropRect = imageDisplayRect
    }
    
    private func applyCropAndDismiss() {
        // Calcola il crop rect relativo all'immagine originale
        guard let originalImage = image else { return }
        
        let scaleX = originalImage.size.width / imageDisplayRect.width
        let scaleY = originalImage.size.height / imageDisplayRect.height
        
        let finalCropRect = CGRect(
            x: max(0, (cropRect.minX - imageDisplayRect.minX) * scaleX),
            y: max(0, (cropRect.minY - imageDisplayRect.minY) * scaleY),
            width: min(originalImage.size.width, cropRect.width * scaleX),
            height: min(originalImage.size.height, cropRect.height * scaleY)
        )
        
        onCropChanged?(finalCropRect)
        onRotationChanged?(rotation)
        onDismiss?()
    }
    
    private func applyAspectRatio(_ aspectRatio: AspectRatio) {
        selectedAspectRatio = aspectRatio
        
        withAnimation(.easeInOut(duration: 0.3)) {
            var newRect = cropRect
            
            if let ratio = aspectRatio.ratio {
                // Calcola le nuove dimensioni mantenendo il centro
                let centerX = cropRect.midX
                let centerY = cropRect.midY
                
                let maxWidth = min(imageDisplayRect.width, imageDisplayRect.width * 0.9)
                let maxHeight = min(imageDisplayRect.height, imageDisplayRect.height * 0.9)
                
                var newWidth: CGFloat
                var newHeight: CGFloat
                
                if ratio > 1 {
                    // Formato landscape
                    newHeight = min(cropRect.height, maxHeight)
                    newWidth = newHeight * ratio
                    
                    if newWidth > maxWidth {
                        newWidth = maxWidth
                        newHeight = newWidth / ratio
                    }
                } else {
                    // Formato portrait o quadrato
                    newWidth = min(cropRect.width, maxWidth)
                    newHeight = newWidth / ratio
                    
                    if newHeight > maxHeight {
                        newHeight = maxHeight
                        newWidth = newHeight * ratio
                    }
                }
                
                // Assicurati che rimanga dentro l'area dell'immagine
                let minX = imageDisplayRect.minX
                let maxX = imageDisplayRect.maxX - newWidth
                let minY = imageDisplayRect.minY
                let maxY = imageDisplayRect.maxY - newHeight
                
                let newX = max(minX, min(maxX, centerX - newWidth / 2))
                let newY = max(minY, min(maxY, centerY - newHeight / 2))
                
                newRect = CGRect(x: newX, y: newY, width: newWidth, height: newHeight)
            } else if aspectRatio == .original {
                // Usa le proporzioni originali dell'immagine
                guard let originalImage = image else { return }
                let originalRatio = originalImage.size.width / originalImage.size.height
                
                let centerX = cropRect.midX
                let centerY = cropRect.midY
                
                let maxWidth = min(imageDisplayRect.width, containerSize.width * 0.9)
                let maxHeight = min(imageDisplayRect.height, containerSize.height * 0.8)
                
                var newWidth: CGFloat
                var newHeight: CGFloat
                
                if originalRatio > 1 {
                    newHeight = min(cropRect.height, maxHeight)
                    newWidth = newHeight * originalRatio
                    
                    if newWidth > maxWidth {
                        newWidth = maxWidth
                        newHeight = newWidth / originalRatio
                    }
                } else {
                    newWidth = min(cropRect.width, maxWidth)
                    newHeight = newWidth / originalRatio
                    
                    if newHeight > maxHeight {
                        newHeight = maxHeight
                        newWidth = newHeight * originalRatio
                    }
                }
                
                let minX = imageDisplayRect.minX
                let maxX = imageDisplayRect.maxX - newWidth
                let minY = imageDisplayRect.minY
                let maxY = imageDisplayRect.maxY - newHeight
                
                let newX = max(minX, min(maxX, centerX - newWidth / 2))
                let newY = max(minY, min(maxY, centerY - newHeight / 2))
                
                newRect = CGRect(x: newX, y: newY, width: newWidth, height: newHeight)
            }
            
            cropRect = newRect
        }
    }
    
    private func resetCrop() {
        withAnimation(.easeInOut(duration: 0.3)) {
            // Reset tutte le trasformazioni
            rotation = 0
            scale = 1.0
            dragOffset = .zero
            selectedAspectRatio = .free
            
            // Reset crop rect alle dimensioni iniziali
            if let image = image {
                setupInitialLayout(image: image, containerSize: containerSize)
            }
        }
    }
    
    private func flipHorizontal() {
        withAnimation(.easeInOut(duration: 0.3)) {
            // Flip orizzontale invertendo la scala X
            scale *= -1
        }
    }
}

struct CropOverlayView: View {
    @Binding var cropRect: CGRect
    let containerSize: CGSize
    let imageDisplayRect: CGRect
    @Binding var isResizing: Bool
    let selectedAspectRatio: AspectRatio
    var onCropChanged: ((CGRect) -> Void)?
    
    @State private var isDraggingCrop: Bool = false
    @State private var dragStartPosition: CGPoint = .zero
    @State private var initialCropRect: CGRect = .zero
    
    private let handleSize: CGFloat = 12
    private let minCropSize: CGFloat = 50
    
    var body: some View {
        ZStack {
            // Overlay scuro con effetto dimming
            Rectangle()
                .fill(Color.black.opacity(0.7))
                .mask(
                    Rectangle()
                        .fill(Color.black)
                        .overlay(
                            Rectangle()
                                .frame(width: cropRect.width, height: cropRect.height)
                                .position(x: cropRect.midX, y: cropRect.midY)
                                .blendMode(.destinationOut)
                        )
                )
            
            // Griglia di ritaglio (rule of thirds)
            CropGridView(cropRect: cropRect)
            
            // Bordo del crop
            Rectangle()
                .stroke(Color.white, lineWidth: 2)
                .frame(width: cropRect.width, height: cropRect.height)
                .position(x: cropRect.midX, y: cropRect.midY)
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            if !isResizing {
                                if !isDraggingCrop {
                                    isDraggingCrop = true
                                    dragStartPosition = CGPoint(x: cropRect.minX, y: cropRect.minY)
                                }
                                
                                // Calcola la nuova posizione basata sulla posizione iniziale + translation
                                let newX = max(imageDisplayRect.minX, min(imageDisplayRect.maxX - cropRect.width, dragStartPosition.x + value.translation.width))
                                let newY = max(imageDisplayRect.minY, min(imageDisplayRect.maxY - cropRect.height, dragStartPosition.y + value.translation.height))
                                
                                cropRect = CGRect(x: newX, y: newY, width: cropRect.width, height: cropRect.height)
                            }
                        }
                        .onEnded { _ in
                            if !isResizing {
                                isDraggingCrop = false
                                onCropChanged?(cropRect)
                            }
                        }
                )
            
            // Controlli di ridimensionamento agli angoli
            Group {
                // Angolo superiore sinistro
                CropHandle()
                    .position(x: cropRect.minX, y: cropRect.minY)
                    .gesture(resizeGesture(for: .topLeading))
                
                // Angolo superiore destro
                CropHandle()
                    .position(x: cropRect.maxX, y: cropRect.minY)
                    .gesture(resizeGesture(for: .topTrailing))
                
                // Angolo inferiore sinistro
                CropHandle()
                    .position(x: cropRect.minX, y: cropRect.maxY)
                    .gesture(resizeGesture(for: .bottomLeading))
                
                // Angolo inferiore destro
                CropHandle()
                    .position(x: cropRect.maxX, y: cropRect.maxY)
                    .gesture(resizeGesture(for: .bottomTrailing))
            }
            
            // Controlli sui lati (solo se non c'è un aspect ratio fisso)
            if selectedAspectRatio == .free {
                Group {
                    CropHandle()
                        .position(x: cropRect.midX, y: cropRect.minY)
                        .gesture(resizeGesture(for: .top))
                    
                    CropHandle()
                        .position(x: cropRect.midX, y: cropRect.maxY)
                        .gesture(resizeGesture(for: .bottom))
                    
                    CropHandle()
                        .position(x: cropRect.minX, y: cropRect.midY)
                        .gesture(resizeGesture(for: .leading))
                    
                    CropHandle()
                        .position(x: cropRect.maxX, y: cropRect.midY)
                        .gesture(resizeGesture(for: .trailing))
                }
            }
        }
    }
    
    @ViewBuilder
    private func CropHandle() -> some View {
        Rectangle()
            .fill(Color.white)
            .frame(width: handleSize, height: handleSize)
            .overlay(
                Rectangle()
                    .stroke(Color.black.opacity(0.3), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.2), radius: 2, x: 0, y: 1)
    }
    
    private func resizeGesture(for position: HandlePosition) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if !isResizing {
                    // Memorizza lo stato iniziale
                    isResizing = true
                    initialCropRect = cropRect
                }
                resizeCrop(with: value.translation, from: position, startRect: initialCropRect)
            }
            .onEnded { _ in
                isResizing = false
                onCropChanged?(cropRect)
            }
    }
    
    private func resizeCrop(with translation: CGSize, from position: HandlePosition, startRect: CGRect) {
        var newRect = startRect // Usa sempre il rect iniziale come base
        let maintainAspectRatio = selectedAspectRatio != .free
        let aspectRatio = selectedAspectRatio.ratio ?? (startRect.width / startRect.height)
        
        switch position {
        case .topLeading:
            // Angolo superiore sinistro: aggiusta left e top
            let deltaX = translation.width
            let deltaY = translation.height
            
            if maintainAspectRatio {
                // Usa il delta maggiore per mantenere l'aspect ratio
                let delta = max(abs(deltaX), abs(deltaY))
                let actualDeltaX = deltaX > 0 ? delta : -delta
                let actualDeltaY = actualDeltaX / aspectRatio
                
                let newWidth = max(minCropSize, startRect.width - actualDeltaX)
                let newHeight = max(minCropSize, startRect.height - actualDeltaY)
                
                newRect = CGRect(
                    x: max(imageDisplayRect.minX, startRect.maxX - newWidth),
                    y: max(imageDisplayRect.minY, startRect.maxY - newHeight),
                    width: newWidth,
                    height: newHeight
                )
            } else {
                let newWidth = max(minCropSize, startRect.width - deltaX)
                let newHeight = max(minCropSize, startRect.height - deltaY)
                
                newRect = CGRect(
                    x: max(imageDisplayRect.minX, startRect.maxX - newWidth),
                    y: max(imageDisplayRect.minY, startRect.maxY - newHeight),
                    width: newWidth,
                    height: newHeight
                )
            }
            
        case .topTrailing:
            // Angolo superiore destro: aggiusta right e top
            let deltaX = translation.width
            let deltaY = translation.height
            
            if maintainAspectRatio {
                let delta = max(abs(deltaX), abs(deltaY))
                let actualDeltaX = deltaX > 0 ? delta : -delta
                let actualDeltaY = actualDeltaX / aspectRatio
                
                let newWidth = max(minCropSize, startRect.width + actualDeltaX)
                let newHeight = max(minCropSize, startRect.height - actualDeltaY)
                
                newRect = CGRect(
                    x: startRect.minX,
                    y: max(imageDisplayRect.minY, startRect.maxY - newHeight),
                    width: min(newWidth, imageDisplayRect.maxX - startRect.minX),
                    height: newHeight
                )
            } else {
                let newWidth = max(minCropSize, startRect.width + deltaX)
                let newHeight = max(minCropSize, startRect.height - deltaY)
                
                newRect = CGRect(
                    x: startRect.minX,
                    y: max(imageDisplayRect.minY, startRect.maxY - newHeight),
                    width: min(newWidth, imageDisplayRect.maxX - startRect.minX),
                    height: newHeight
                )
            }
            
        case .bottomLeading:
            // Angolo inferiore sinistro: aggiusta left e bottom
            let deltaX = translation.width
            let deltaY = translation.height
            
            if maintainAspectRatio {
                let delta = max(abs(deltaX), abs(deltaY))
                let actualDeltaX = deltaX > 0 ? delta : -delta
                let actualDeltaY = actualDeltaX / aspectRatio
                
                let newWidth = max(minCropSize, startRect.width - actualDeltaX)
                let newHeight = max(minCropSize, startRect.height + actualDeltaY)
                
                newRect = CGRect(
                    x: max(imageDisplayRect.minX, startRect.maxX - newWidth),
                    y: startRect.minY,
                    width: newWidth,
                    height: min(newHeight, imageDisplayRect.maxY - startRect.minY)
                )
            } else {
                let newWidth = max(minCropSize, startRect.width - deltaX)
                let newHeight = max(minCropSize, startRect.height + deltaY)
                
                newRect = CGRect(
                    x: max(imageDisplayRect.minX, startRect.maxX - newWidth),
                    y: startRect.minY,
                    width: newWidth,
                    height: min(newHeight, imageDisplayRect.maxY - startRect.minY)
                )
            }
            
        case .bottomTrailing:
            // Angolo inferiore destro: aggiusta right e bottom
            let deltaX = translation.width
            let deltaY = translation.height
            
            if maintainAspectRatio {
                let delta = max(abs(deltaX), abs(deltaY))
                let actualDeltaX = deltaX > 0 ? delta : -delta
                let actualDeltaY = actualDeltaX / aspectRatio
                
                let newWidth = max(minCropSize, startRect.width + actualDeltaX)
                let newHeight = max(minCropSize, startRect.height + actualDeltaY)
                
                newRect = CGRect(
                    x: startRect.minX,
                    y: startRect.minY,
                    width: min(newWidth, imageDisplayRect.maxX - startRect.minX),
                    height: min(newHeight, imageDisplayRect.maxY - startRect.minY)
                )
            } else {
                let newWidth = max(minCropSize, startRect.width + deltaX)
                let newHeight = max(minCropSize, startRect.height + deltaY)
                
                newRect = CGRect(
                    x: startRect.minX,
                    y: startRect.minY,
                    width: min(newWidth, imageDisplayRect.maxX - startRect.minX),
                    height: min(newHeight, imageDisplayRect.maxY - startRect.minY)
                )
            }
            
        case .top:
            let newHeight = max(minCropSize, startRect.height - translation.height)
            newRect = CGRect(
                x: startRect.minX,
                y: max(imageDisplayRect.minY, startRect.maxY - newHeight),
                width: startRect.width,
                height: newHeight
            )
            
        case .bottom:
            let newHeight = max(minCropSize, startRect.height + translation.height)
            newRect = CGRect(
                x: startRect.minX,
                y: startRect.minY,
                width: startRect.width,
                height: min(newHeight, imageDisplayRect.maxY - startRect.minY)
            )
            
        case .leading:
            let newWidth = max(minCropSize, startRect.width - translation.width)
            newRect = CGRect(
                x: max(imageDisplayRect.minX, startRect.maxX - newWidth),
                y: startRect.minY,
                width: newWidth,
                height: startRect.height
            )
            
        case .trailing:
            let newWidth = max(minCropSize, startRect.width + translation.width)
            newRect = CGRect(
                x: startRect.minX,
                y: startRect.minY,
                width: min(newWidth, imageDisplayRect.maxX - startRect.minX),
                height: startRect.height
            )
        }
        
        // Assicurati che il nuovo rect sia dentro i bounds dell'immagine
        newRect.origin.x = max(imageDisplayRect.minX, min(imageDisplayRect.maxX - newRect.width, newRect.origin.x))
        newRect.origin.y = max(imageDisplayRect.minY, min(imageDisplayRect.maxY - newRect.height, newRect.origin.y))
        newRect.size.width = min(newRect.width, imageDisplayRect.maxX - newRect.origin.x)
        newRect.size.height = min(newRect.height, imageDisplayRect.maxY - newRect.origin.y)
        
        cropRect = newRect
    }
}

struct CropGridView: View {
    let cropRect: CGRect
    
    var body: some View {
        Path { path in
            // Linee verticali (regola dei terzi)
            let thirdWidth = cropRect.width / 3
            path.move(to: CGPoint(x: cropRect.minX + thirdWidth, y: cropRect.minY))
            path.addLine(to: CGPoint(x: cropRect.minX + thirdWidth, y: cropRect.maxY))
            
            path.move(to: CGPoint(x: cropRect.minX + 2 * thirdWidth, y: cropRect.minY))
            path.addLine(to: CGPoint(x: cropRect.minX + 2 * thirdWidth, y: cropRect.maxY))
            
            // Linee orizzontali (regola dei terzi)
            let thirdHeight = cropRect.height / 3
            path.move(to: CGPoint(x: cropRect.minX, y: cropRect.minY + thirdHeight))
            path.addLine(to: CGPoint(x: cropRect.maxX, y: cropRect.minY + thirdHeight))
            
            path.move(to: CGPoint(x: cropRect.minX, y: cropRect.minY + 2 * thirdHeight))
            path.addLine(to: CGPoint(x: cropRect.maxX, y: cropRect.minY + 2 * thirdHeight))
        }
        .stroke(Color.white.opacity(0.5), lineWidth: 0.5)
    }
}

enum HandlePosition {
    case topLeading, topTrailing, bottomLeading, bottomTrailing
    case top, bottom, leading, trailing
}

struct PhotoCropView_Previews: PreviewProvider {
    static var previews: some View {
        PhotoCropView(
            image: .constant(UIImage(systemName: "photo")!)
        )
    }
}