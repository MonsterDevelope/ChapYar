import SwiftUI

struct PrintersScreenView: View {
    @EnvironmentObject private var store: ChapYarStore

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Text("\(store.printers.count) پرینتر ثبت‌شده")
                        .font(.chapYar(14, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        ChapYarHaptics.medium()
                        Task { await store.syncPrinters() }
                    } label: {
                        Label("همگام‌سازی", systemImage: "arrow.triangle.2.circlepath")
                            .font(.chapYar(12, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .liquidGlassProminent(tint: ChapYarColors.orangePrimary)
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }

                if store.loadingPrinters && store.printers.isEmpty {
                    ProgressView().tint(ChapYarColors.orangePrimary).padding()
                } else if store.printers.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "printer.dotmatrix")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text("هیچ پرینتری یافت نشد.")
                            .font(.chapYar(14))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 40)
                } else {
                    ForEach(store.printers) { printer in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(printer.displayName)
                                    .font(.chapYar(15, weight: .bold))
                                Spacer()
                                Text(printer.liveStatus)
                                    .font(.chapYar(11, weight: .bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background((printer.isOffline ? Color.red : Color.green).opacity(0.16), in: Capsule())
                                    .foregroundStyle(printer.isOffline ? .red : .green)
                            }

                            Text(printer.systemName)
                                .font(.chapYar(12))
                                .foregroundStyle(.secondary)

                            HStack(spacing: 6) {
                                pillBadge(printer.supportsColor ? "رنگی" : "سیاه‌وسفید")
                                pillBadge(printer.supportsDuplex ? "دورو" : "یک‌رو")
                                pillBadge("کاغذ: \(printer.defaultPaperSize)")
                            }

                            HStack(spacing: 8) {
                                Button {
                                    ChapYarHaptics.medium()
                                    Task { await store.testPrinter(printer) }
                                } label: {
                                    Label("تست پرینت", systemImage: "checkmark.seal")
                                        .font(.chapYar(12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .liquidGlassCapsule(interactive: true)
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                Button {
                                    ChapYarHaptics.warning()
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
            .font(.chapYar(11, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .foregroundStyle(.secondary)
    }
}
