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
                                CropMaskShape(
                                    cropRect: cropRect,
                                    imageDisplayRect: imageDisplayRect
                                )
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
                            // Pan gesture - muove l'immagine, NON il crop
                            DragGesture()
                                .onChanged { value in
                                    if !isResizing {
                                        // Calcola il nuovo offset limitato all'area di crop
                                        let newDragOffset = CGSize(
                                            width: value.translation.width,
                                            height: value.translation.height
                                        )
                                        
                                        // Limita il movimento dell'immagine per non uscire dal crop
                                        dragOffset = limitImageMovement(newDragOffset)
                                    }
                                }
                                .onEnded { value in
                                    // Applica l'offset finale limitato
                                    let finalOffset = limitImageMovement(value.translation)
                                    dragOffset = finalOffset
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
                                        // Dopo lo zoom, limita il movimento
                                        dragOffset = limitImageMovement(dragOffset)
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
                // Calcola dimensioni ottimali basate sull'immagine, non sul crop corrente
                let centerX = cropRect.midX
                let centerY = cropRect.midY
                
                // Usa l'area massima disponible dell'immagine
                let maxWidth = imageDisplayRect.width * 0.95
                let maxHeight = imageDisplayRect.height * 0.95
                
                var newWidth: CGFloat
                var newHeight: CGFloat
                
                if ratio > 1 {
                    // Formato landscape - inizia dalla larghezza massima
                    newWidth = maxWidth
                    newHeight = newWidth / ratio
                    
                    // Se l'altezza è troppo grande, scala dalla altezza
                    if newHeight > maxHeight {
                        newHeight = maxHeight
                        newWidth = newHeight * ratio
                    }
                } else {
                    // Formato portrait o quadrato - inizia dall'altezza massima
                    newHeight = maxHeight
                    newWidth = newHeight * ratio
                    
                    // Se la larghezza è troppo grande, scala dalla larghezza
                    if newWidth > maxWidth {
                        newWidth = maxWidth
                        newHeight = newWidth / ratio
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
                
                // Usa l'area massima disponible dell'immagine
                let maxWidth = imageDisplayRect.width * 0.95
                let maxHeight = imageDisplayRect.height * 0.95
                
                var newWidth: CGFloat
                var newHeight: CGFloat
                
                if originalRatio > 1 {
                    // Immagine landscape
                    newWidth = maxWidth
                    newHeight = newWidth / originalRatio
                    
                    if newHeight > maxHeight {
                        newHeight = maxHeight
                        newWidth = newHeight * originalRatio
                    }
                } else {
                    // Immagine portrait
                    newHeight = maxHeight
                    newWidth = newHeight * originalRatio
                    
                    if newWidth > maxWidth {
                        newWidth = maxWidth
                        newHeight = newWidth / originalRatio
                    }
                }
                
                let minX = imageDisplayRect.minX
                let maxX = imageDisplayRect.maxX - newWidth
                let minY = imageDisplayRect.minY
                let maxY = imageDisplayRect.maxY - newHeight
                
                let newX = max(minX, min(maxX, centerX - newWidth / 2))
                let newY = max(minY, min(maxY, centerY - newHeight / 2))
                
                newRect = CGRect(x: newX, y: newY, width: newWidth, height: newHeight)
            } else {
                // Formato libero - ripristina alle dimensioni dell'immagine
                newRect = CGRect(
                    x: imageDisplayRect.minX + imageDisplayRect.width * 0.025,
                    y: imageDisplayRect.minY + imageDisplayRect.height * 0.025,
                    width: imageDisplayRect.width * 0.95,
                    height: imageDisplayRect.height * 0.95
                )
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
    
    // NUOVO: Limita il movimento dell'immagine per mantenerla sempre nell'area di crop
    private func limitImageMovement(_ proposedOffset: CGSize) -> CGSize {
        let currentScale = scale * magnifyBy
        
        // Calcola le dimensioni effettive dell'immagine scalata
        let scaledImageWidth = imageDisplayRect.width * currentScale
        let scaledImageHeight = imageDisplayRect.height * currentScale
        
        // Calcola i limiti per assicurarsi che l'immagine riempia sempre l'area di crop
        let minOffsetX = cropRect.minX - imageDisplayRect.minX - (scaledImageWidth - cropRect.width) / 2
        let maxOffsetX = cropRect.maxX - imageDisplayRect.maxX + (scaledImageWidth - cropRect.width) / 2
        
        let minOffsetY = cropRect.minY - imageDisplayRect.minY - (scaledImageHeight - cropRect.height) / 2
        let maxOffsetY = cropRect.maxY - imageDisplayRect.maxY + (scaledImageHeight - cropRect.height) / 2
        
        // Se l'immagine è più piccola del crop, centrata
        let limitedOffsetX: CGFloat
        let limitedOffsetY: CGFloat
        
        if scaledImageWidth <= cropRect.width {
            // Immagine più piccola del crop - centra orizzontalmente
            limitedOffsetX = (cropRect.midX - imageDisplayRect.midX)
        } else {
            // Immagine più grande del crop - limita il movimento
            limitedOffsetX = max(minOffsetX, min(maxOffsetX, proposedOffset.width))
        }
        
        if scaledImageHeight <= cropRect.height {
            // Immagine più piccola del crop - centra verticalmente
            limitedOffsetY = (cropRect.midY - imageDisplayRect.midY)
        } else {
            // Immagine più grande del crop - limita il movimento
            limitedOffsetY = max(minOffsetY, min(maxOffsetY, proposedOffset.height))
        }
        
        return CGSize(width: limitedOffsetX, height: limitedOffsetY)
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
                                let proposedX = dragStartPosition.x + value.translation.width
                                let proposedY = dragStartPosition.y + value.translation.height
                                
                                // Limita rigorosamente all'area dell'immagine
                                let newX = max(imageDisplayRect.minX, 
                                             min(imageDisplayRect.maxX - cropRect.width, proposedX))
                                let newY = max(imageDisplayRect.minY, 
                                             min(imageDisplayRect.maxY - cropRect.height, proposedY))
                                
                                // Verifica che il crop rimanga completamente dentro l'immagine
                                let newCropRect = CGRect(x: newX, y: newY, width: cropRect.width, height: cropRect.height)
                                
                                if newCropRect.minX >= imageDisplayRect.minX &&
                                   newCropRect.maxX <= imageDisplayRect.maxX &&
                                   newCropRect.minY >= imageDisplayRect.minY &&
                                   newCropRect.maxY <= imageDisplayRect.maxY {
                                    cropRect = newCropRect
                                }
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
        
        // Assicurati che il nuovo rect sia SEMPRE dentro i bounds dell'immagine
        // Prima limita le dimensioni
        let maxWidth = imageDisplayRect.maxX - max(newRect.origin.x, imageDisplayRect.minX)
        let maxHeight = imageDisplayRect.maxY - max(newRect.origin.y, imageDisplayRect.minY)
        
        newRect.size.width = min(newRect.width, maxWidth)
        newRect.size.height = min(newRect.height, maxHeight)
        
        // Poi limita la posizione
        newRect.origin.x = max(imageDisplayRect.minX, min(imageDisplayRect.maxX - newRect.width, newRect.origin.x))
        newRect.origin.y = max(imageDisplayRect.minY, min(imageDisplayRect.maxY - newRect.height, newRect.origin.y))
        
        // Verifica finale che il rect sia completamente dentro l'immagine
        if newRect.minX >= imageDisplayRect.minX && 
           newRect.maxX <= imageDisplayRect.maxX && 
           newRect.minY >= imageDisplayRect.minY && 
           newRect.maxY <= imageDisplayRect.maxY {
            cropRect = newRect
        }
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

struct CropMaskShape: Shape {
    let cropRect: CGRect
    let imageDisplayRect: CGRect
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        // Calcola la posizione del crop rect relativa al container dell'immagine
        let relativeX = cropRect.minX - imageDisplayRect.minX
        let relativeY = cropRect.minY - imageDisplayRect.minY
        
        // Crea il rettangolo di clip
        let clipRect = CGRect(
            x: relativeX,
            y: relativeY,
            width: cropRect.width,
            height: cropRect.height
        )
        
        path.addRect(clipRect)
        return path
    }
}