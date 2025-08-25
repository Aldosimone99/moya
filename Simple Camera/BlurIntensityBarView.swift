import SwiftUI
import Foundation

#if canImport(UIKit)
import UIKit
#endif

struct BlurIntensityBarView: View {
    @Binding var intensity: CGFloat
    @Binding var isVisible: Bool
    
    let onIntensityChanged: (CGFloat) -> Void
    
    @State private var isDragging = false
    @State private var dragStartIntensity: CGFloat = 0
    @State private var coalesceScheduled: Bool = false
    @State private var dragGrabOffset: CGFloat = 0
    @State private var draggingThumb: Bool = false
    @State private var thumbHitSlop: CGFloat = 10
    
    var body: some View {
        VStack(spacing: 0) {
            if isVisible {
                blurIntensityContent
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(backgroundGradient)
        .animation(.easeOut(duration: 0.2), value: isVisible)
    }
    
    private var blurIntensityContent: some View {
        VStack(spacing: 6) {
            intensityHeaderView
            intensitySliderView
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(containerBackground)
        .overlay(containerBorder)
        .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, -24)
    }
    
    private var intensityHeaderView: some View {
        HStack(spacing: 4) {
            Image(systemName: "camera.filters")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.9))
            Text("Blur")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.95))
        }
        .padding(.vertical, 0)
        .accessibilityAddTraits(.isHeader)
    }
    
    private var intensitySliderView: some View {
        GeometryReader { geometry in
            let trackH: CGFloat = 5
            let thumb: CGFloat = 20
            let width = max(20, geometry.size.width)
            let left = thumb / 2
            let right = max(left, width - thumb / 2)
            let range = max(1, right - left)
            let safeIntensity = clamped(intensity)
            let centerX = left + range * safeIntensity

            ZStack(alignment: .leading) {
                sliderTrack(height: trackH)
                sliderThumb(size: thumb, centerX: centerX)
                if isDragging {
                    intensityLabel(centerX: centerX)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(sliderGesture(left: left, right: right, range: range, thumb: thumb))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Intensità blur"))
            .accessibilityValue(Text("\(Int(safeIntensity * 100)) percento"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    intensity = min(intensity + 0.05, 1)
                    onIntensityChanged(intensity)
                case .decrement:
                    intensity = max(intensity - 0.05, 0)
                    onIntensityChanged(intensity)
                default:
                    break
                }
            }
            .onTapGesture(count: 2) {
                intensity = 0.5
                onIntensityChanged(intensity)
            }
        }
        .frame(height: 32)
    }
    
    private func sliderTrack(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height/2)
            .fill(Color.white.opacity(0.2))
            .frame(height: height)
    }
    
    private func sliderThumb(size: CGFloat, centerX: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color.white,
                        Color.white.opacity(0.95)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: size/2
                )
            )
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .stroke(Color.black.opacity(0.2), lineWidth: isDragging ? 2 : 1.5)
            )
            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
            .scaleEffect(isDragging ? 1.1 : 1.0)
            .offset(x: centerX - size/2)
    }
    
    private func intensityLabel(centerX: CGFloat) -> some View {
        Text("\(Int(intensity * 100))%")
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.8))
                    .overlay(
                        Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
            )
            .foregroundColor(.white)
            .offset(x: centerX - 16, y: -22)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }
    
    private func sliderGesture(left: CGFloat, right: CGFloat, range: CGFloat, thumb: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    let currentCenter = left + range * intensity
                    draggingThumb = abs(value.startLocation.x - currentCenter) <= (thumb/2 + thumbHitSlop)
                    dragGrabOffset = draggingThumb ? (value.startLocation.x - currentCenter) : 0
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                }
                let proposedCenter = draggingThumb ? (value.location.x - dragGrabOffset) : value.location.x
                let clampedCenter = min(max(proposedCenter, left), right)
                let new = max(0, min(1, (clampedCenter - left) / range))
                
                if abs(new - intensity) > 0.001 {
                    intensity = new
                    coalescedCallback(new)
                }
            }
            .onEnded { _ in
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                #endif
                isDragging = false
                draggingThumb = false
                onIntensityChanged(intensity)
            }
    }
    
    private var containerBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.75),
                        Color.black.opacity(0.65)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
    }
    
    private var containerBorder: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(Color.white.opacity(0.15), lineWidth: 1)
    }
    
    private var backgroundGradient: some View {
        LinearGradient(
            gradient: Gradient(colors: [
                Color.clear,
                Color(red: 0.08, green: 0.08, blue: 0.09)
            ]),
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    private func clamped(_ v: CGFloat) -> CGFloat { 
        let value = max(0, min(1, v))
        return value.isFinite ? value : 0.0
    }
    
    private func coalescedCallback(_ value: CGFloat) {
        if coalesceScheduled { return }
        
        guard value.isFinite && value >= 0 && value <= 1 else {
            print("⚠️ BlurIntensityBarView: Valore non valido ignorato: \(value)")
            return
        }
        
        coalesceScheduled = true
        DispatchQueue.main.async {
            self.coalesceScheduled = false
            self.onIntensityChanged(value)
        }
    }
    
    private func intensity(fromX x: CGFloat, width: CGFloat, thumb: CGFloat) -> CGFloat {
        let left = thumb / 2
        let right = width - thumb / 2
        let clampedX = min(max(x, left), right)
        return (clampedX - left) / max(1, right - left)
    }
}

// MARK: - Preview
struct BlurIntensityBarView_Previews: PreviewProvider {
    @State static var intensity: CGFloat = 0.5
    @State static var isVisible: Bool = true
    
    static var previews: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.09).ignoresSafeArea()
            
            VStack {
                Spacer()
                
                BlurIntensityBarView(
                    intensity: $intensity,
                    isVisible: $isVisible
                ) { newIntensity in
                    print("Blur intensity changed to: \(newIntensity)")
                }
                .padding(.bottom, 50)
            }
        }
        .preferredColorScheme(.dark)
    }
}
