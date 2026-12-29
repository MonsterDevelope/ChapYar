import SwiftUI

struct PrintersScreenView: View {
    @EnvironmentObject private var store: ChapYarStore

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Text("مدیریت پرینترها")
                        .font(.system(size: 18, weight: .heavy))
                    Spacer()
                    Button {
                        Task { await store.syncPrinters() }
                    } label: {
                        Label("همگام‌سازی", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(ChapYarColors.orangePrimary, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }

                if store.loadingPrinters {
                    ProgressView().tint(ChapYarColors.orangePrimary).padding()
                } else if store.printers.isEmpty {
                    Text("هیچ پرینتری یافت نشد.")
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 32)
                } else {
                    ForEach(store.printers) { printer in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(printer.displayName)
                                    .font(.system(size: 15, weight: .bold))
                                Spacer()
                                Text(printer.liveStatus)
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background((printer.isOffline ? Color.red : Color.green).opacity(0.16), in: Capsule())
                                    .foregroundStyle(printer.isOffline ? .red : .green)
                            }

                            Text(printer.systemName)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)

                            HStack(spacing: 6) {
                                pillBadge(printer.supportsColor ? "رنگی" : "سیاه‌وسفید")
                                pillBadge(printer.supportsDuplex ? "دورو" : "یک‌رو")
                                pillBadge("کاغذ: \(printer.defaultPaperSize)")
                            }

                            HStack(spacing: 8) {
                                Button {
                                    Task { await store.testPrinter(printer) }
                                } label: {
                                    Label("تست پرینت", systemImage: "checkmark.seal")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                Button {
                                    Task { await store.deletePrinter(printer) }
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .standardAppleCard(cornerRadius: 18)
                    }
                }
            }
            .padding(16)
        }
        .refreshable {
            await store.loadPrinters()
        }
    }

    private func pillBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .foregroundStyle(.secondary)
    }
}
