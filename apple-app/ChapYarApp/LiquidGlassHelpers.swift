import SwiftUI
import PDFKit
import UIKit

enum ChapYarHaptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

enum ChapYarColors {
    static let orangeLight = Color(red: 0.984, green: 0.573, blue: 0.235)   // #FB923C
    static let orangePrimary = Color(red: 0.976, green: 0.451, blue: 0.086) // #F97316
    static let orangeDark = Color(red: 0.918, green: 0.345, blue: 0.047)    // #EA580C
    static let orangeSoft = Color(red: 1.0, green: 0.929, blue: 0.835)      // #FFEDD5

    static let groupedBackground = Color(UIColor.systemGroupedBackground)
    static let cardSurface = Color(UIColor.secondarySystemGroupedBackground)
    static let innerSurface = Color(UIColor.tertiarySystemGroupedBackground)
    static let digitalDisplayBg = Color(red: 0.055, green: 0.075, blue: 0.125) // Deep obsidian like reference counter
}

/// Soft ambient warm-orange glow fading downward from the top (inspired by Apple Liquid Glass dashboard).
struct AmbientOrangeBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .top) {
            ChapYarColors.groupedBackground
                .ignoresSafeArea()

            LinearGradient(
                colors: colorScheme == .dark
                    ? [
                        Color(red: 0.24, green: 0.13, blue: 0.06),
                        Color(red: 0.14, green: 0.10, blue: 0.09).opacity(0.65),
                        Color.clear
                    ]
                    : [
                        Color(red: 1.0, green: 0.87, blue: 0.74),
                        Color(red: 1.0, green: 0.94, blue: 0.88).opacity(0.75),
                        Color.clear
                    ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 300)
            .ignoresSafeArea(edges: .top)
        }
    }
}

extension Font {
    static func chapYar(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Digikala New", size: size).weight(weight)
    }
}

/// Standard Apple content card surface (opaque grouped surface — avoids glass-on-glass stacking per Apple Liquid Glass HIG).
struct StandardAppleCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18

    @ViewBuilder
    func body(content: Content) -> some View {
        content
            .background(
                ChapYarColors.cardSurface,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.055), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.035), radius: 10, x: 0, y: 4)
    }
}

/// True Liquid Glass floating control modifier (for floating bars, toasts, and floating action pills above content).
struct LiquidGlassCapsuleModifier: ViewModifier {
    var interactive: Bool = false

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if interactive {
                content
                    .glassEffect(.regular.interactive(), in: Capsule())
            } else {
                content
                    .glassEffect(.regular, in: Capsule())
            }
        } else {
            fallbackCapsule(content)
        }
        #else
        fallbackCapsule(content)
        #endif
    }

    @ViewBuilder
    private func fallbackCapsule(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.75), Color.white.opacity(0.2)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.12), radius: 14, x: 0, y: 6)
    }
}

/// Liquid Glass tinted floating primary action button (for prominent floating CTA like "ارسال به پرینتر").
struct LiquidGlassProminentButtonModifier: ViewModifier {
    var tint: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.tint(tint).interactive(), in: Capsule())
        } else {
            content
                .background(tint, in: Capsule())
                .shadow(color: tint.opacity(0.28), radius: 12, x: 0, y: 6)
        }
        #else
        content
            .background(tint, in: Capsule())
            .shadow(color: tint.opacity(0.28), radius: 12, x: 0, y: 6)
        #endif
    }
}

extension View {
    func standardAppleCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(StandardAppleCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassCapsule(interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsuleModifier(interactive: interactive))
    }

    func liquidGlassProminent(tint: Color) -> some View {
        modifier(LiquidGlassProminentButtonModifier(tint: tint))
    }
}

struct PDFKitPreviewView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.dataRepresentation() != data {
            uiView.document = PDFDocument(data: data)
        }
    }
}
