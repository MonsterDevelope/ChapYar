import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        processSharedItems()
    }

    private func processSharedItems() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            finishExtension(openHostApp: false)
            return
        }

        let group = DispatchGroup()

        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    group.enter()
                    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { raw, _ in
                        defer { group.leave() }
                        guard let url = raw as? URL else { return }
                        let accessed = url.startAccessingSecurityScopedResource()
                        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                        var fileData = try? Data(contentsOf: url)
                        if fileData == nil || fileData?.isEmpty == true {
                            var coordError: NSError?
                            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordError) { coordURL in
                                fileData = try? Data(contentsOf: coordURL)
                            }
                        }
                        if let data = fileData, !data.isEmpty {
                            AppGroupConfig.saveFileToInbox(name: url.lastPathComponent, data: data)
                        }
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    group.enter()
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                        defer { group.leave() }
                        if let data, !data.isEmpty {
                            let name = "image-\(Int(Date().timeIntervalSince1970)).jpg"
                            AppGroupConfig.saveFileToInbox(name: name, data: data)
                        }
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.data.identifier) {
                    group.enter()
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.data.identifier) { data, _ in
                        defer { group.leave() }
                        if let data, !data.isEmpty {
                            let name = provider.suggestedName ?? "shared-\(Int(Date().timeIntervalSince1970))"
                            AppGroupConfig.saveFileToInbox(name: name, data: data)
                        }
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    group.enter()
                    provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { raw, _ in
                        defer { group.leave() }
                        if let text = raw as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           let data = text.data(using: .utf8) {
                            let name = "shared-text-\(Int(Date().timeIntervalSince1970)).txt"
                            AppGroupConfig.saveFileToInbox(name: name, data: data)
                        }
                    }
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            self?.finishExtension(openHostApp: true)
        }
    }

    private func finishExtension(openHostApp: Bool) {
        if openHostApp, let url = URL(string: "chapyar://share") {
            var responder: UIResponder? = self
            while let current = responder {
                if let app = current as? UIApplication {
                    app.open(url, options: [:], completionHandler: nil)
                    break
                }
                responder = current.next
            }
        }
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
