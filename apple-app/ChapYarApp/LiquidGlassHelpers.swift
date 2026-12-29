import SwiftUI
import PDFKit

enum ChapYarColors {
    static let orangeLight = Color(red: 0.984, green: 0.573, blue: 0.235)   // #FB923C
    static let orangePrimary = Color(red: 0.976, green: 0.451, blue: 0.086) // #F97316
    static let orangeDark = Color(red: 0.918, green: 0.345, blue: 0.047)    // #EA580C
    static let orangeSoft = Color(red: 1.0, green: 0.929, blue: 0.835)      // #FFEDD5
}

extension Font {
    static func chapYar(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Digikala New", size: size).weight(weight)
    }
}

struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            fallbackCard(content)
        }
        #else
        fallbackCard(content)
        #endif
    }

    @ViewBuilder
    private func fallbackCard(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.65),
                                Color.white.opacity(0.18),
                                ChapYarColors.orangePrimary.opacity(0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.06), radius: 14, x: 0, y: 6)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    var interactive: Bool = false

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
            .background(
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.82), Color.white.opacity(0.22), Color.white.opacity(0.45)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.15
                    )
            )
            .shadow(color: Color.black.opacity(0.14), radius: 20, x: 0, y: 10)
    }
}

extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassCapsule(interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsuleModifier(interactive: interactive))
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
