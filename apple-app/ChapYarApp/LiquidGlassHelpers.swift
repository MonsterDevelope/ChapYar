import SwiftUI
import PDFKit
import UIKit
import UniformTypeIdentifiers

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

/// Crystal-clear optical Liquid Glass lens (for moving tab bar droplet that refracts icons & content underneath).
struct LiquidGlassClearLensModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.clear.interactive(), in: Capsule())
        } else {
            fallbackLens(content)
        }
        #else
        fallbackLens(content)
        #endif
    }

    @ViewBuilder
    private func fallbackLens(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial.opacity(0.65), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.85), Color.white.opacity(0.18), Color.white.opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.2
                    )
            )
    }
}

extension View {
    func standardAppleCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(StandardAppleCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassCapsule(interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsuleModifier(interactive: interactive))
    }

    func liquidGlassClearLens() -> some View {
        modifier(LiquidGlassClearLensModifier())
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

/// Reliable UIKit document picker using `asCopy: true` so iOS copies selected files into app temp storage
/// before dismissing — fixes "Open" staying stuck in iOS Files picker on iOS 17/18/26 and sideloaded builds.
struct DocumentPickerPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onPick: ([URL]) -> Void
    var onError: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let vc = UIViewController()
        vc.view.backgroundColor = .clear
        vc.view.isUserInteractionEnabled = false
        return vc
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented else { return }
        guard context.coordinator.activePicker == nil else { return }

        DispatchQueue.main.async {
            guard self.isPresented, context.coordinator.activePicker == nil else { return }
            guard let presenter = Self.topPresenter(from: uiViewController) else { return }

            var contentTypes: [UTType] = [
                .data, .content, .pdf, .image, .text, .plainText, .rtf, .spreadsheet, .presentation
            ]
            for ext in ["dwg", "dxf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "heic", "heif", "png", "jpg", "jpeg"] {
                if let t = UTType(filenameExtension: ext), !contentTypes.contains(t) {
                    contentTypes.append(t)
                }
            }

            let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
            picker.delegate = context.coordinator
            picker.allowsMultipleSelection = true
            picker.shouldShowFileExtensions = true
            picker.modalPresentationStyle = .formSheet
            picker.presentationController?.delegate = context.coordinator
            context.coordinator.activePicker = picker
            presenter.present(picker, animated: true)
        }
    }

    private static func topPresenter(from root: UIViewController) -> UIViewController? {
        var current: UIViewController? = root.view.window?.rootViewController ?? root
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        var parent: DocumentPickerPresenter
        weak var activePicker: UIDocumentPickerViewController?

        init(parent: DocumentPickerPresenter) {
            self.parent = parent
        }

        private func stagePickedFiles(_ urls: [URL]) -> [URL] {
            let fm = FileManager.default
            let stagingRoot = fm.temporaryDirectory.appendingPathComponent("ChapYarPicked", isDirectory: true)
            try? fm.createDirectory(at: stagingRoot, withIntermediateDirectories: true)

            var staged: [URL] = []
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }

                let destDir = stagingRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try? fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                let destURL = destDir.appendingPathComponent(url.lastPathComponent)

                do {
                    if fm.fileExists(atPath: destURL.path) {
                        try fm.removeItem(at: destURL)
                    }
                    try fm.copyItem(at: url, to: destURL)
                    staged.append(destURL)
                } catch {
                    var coordError: NSError?
                    var copied = false
                    NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordError) { coordURL in
                        if let data = try? Data(contentsOf: coordURL), !data.isEmpty {
                            do {
                                try data.write(to: destURL, options: .atomic)
                                copied = true
                            } catch { }
                        }
                    }
                    if copied {
                        staged.append(destURL)
                    }
                }
            }
            return staged
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            let staged = stagePickedFiles(urls)
            let onPick = parent.onPick
            let onError = parent.onError
            activePicker = nil
            DispatchQueue.main.async {
                self.parent.isPresented = false
                if controller.presentingViewController != nil && !controller.isBeingDismissed {
                    controller.dismiss(animated: true)
                }
                if !urls.isEmpty && staged.isEmpty {
                    onError?("خواندن فایل انتخاب‌شده ممکن نشد.")
                } else if !staged.isEmpty {
                    onPick(staged)
                }
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            activePicker = nil
            DispatchQueue.main.async {
                self.parent.isPresented = false
                if controller.presentingViewController != nil && !controller.isBeingDismissed {
                    controller.dismiss(animated: true)
                }
            }
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            activePicker = nil
            DispatchQueue.main.async {
                self.parent.isPresented = false
            }
        }
    }
}
