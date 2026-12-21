import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ComposeApp

@main
struct iOSApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    if url.scheme == "chapyar" {
                        IosIncomingShareLoader.loadFromAppGroup()
                    }
                }
        }
    }
}

struct ContentView: View {
    var body: some View {
        ComposeView()
            .ignoresSafeArea(.all)
            .onAppear {
                IosIncomingShareLoader.loadFromAppGroup()
            }
    }
}

struct ComposeView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        MainViewControllerKt.MainViewController { callback in
            IosFilePickerPresenter.present { picked in
                for item in picked {
                    IosSharedFilesBus.shared.pushIncomingFile(
                        name: item.name,
                        data: item.data,
                        mimeType: item.mimeType
                    )
                }
            }
        }
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

enum IosIncomingShareLoader {
    static let appGroupId = "group.ir.chapyar.shared"

    static func loadFromAppGroup() {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId) else { return }
        let inbox = container.appendingPathComponent("ShareInbox", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) else { return }
        for url in files {
            if let data = try? Data(contentsOf: url), !data.isEmpty {
                IosSharedFilesBus.shared.pushIncomingFile(
                    name: url.lastPathComponent,
                    data: data as NSData,
                    mimeType: "application/octet-stream"
                )
            }
            try? FileManager.default.removeItem(at: url)
        }
    }
}

final class IosFilePickerPresenter: NSObject, UIDocumentPickerDelegate {
    private static var current: IosFilePickerPresenter?
    private let onDone: ([(name: String, data: Data, mimeType: String)]) -> Void

    init(onDone: @escaping ([(name: String, data: Data, mimeType: String)]) -> Void) {
        self.onDone = onDone
    }

    static func present(onDone: @escaping ([(name: String, data: Data, mimeType: String)]) -> Void) {
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            let presenter = IosFilePickerPresenter(onDone: onDone)
            current = presenter
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
            picker.allowsMultipleSelection = true
            picker.delegate = presenter
            root.present(picker, animated: true)
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        var result: [(name: String, data: Data, mimeType: String)] = []
        for url in urls {
            if let data = try? Data(contentsOf: url), !data.isEmpty {
                result.append((name: url.lastPathComponent, data: data, mimeType: "application/octet-stream"))
            }
        }
        onDone(result)
        IosFilePickerPresenter.current = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        IosFilePickerPresenter.current = nil
    }
}
