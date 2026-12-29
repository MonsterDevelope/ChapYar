import SwiftUI

struct QueueScreenView: View {
    @EnvironmentObject private var store: ChapYarStore

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Text("تاریخچه و وضعیت زنده")
                        .font(.chapYar(14, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        ChapYarHaptics.light()
                        Task { await store.loadJobs() }
                    } label: {
                        Label("بروزرسانی", systemImage: "arrow.clockwise")
                            .font(.chapYar(12, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                if store.loadingJobs && store.jobs.isEmpty {
                    ProgressView().tint(ChapYarColors.orangePrimary).padding()
                } else if store.jobs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text("هیچ کار چاپی ثبت نشده است.")
                            .font(.chapYar(14))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 40)
                } else {
                    ForEach(store.jobs) { job in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(job.originalFileName)
                                    .font(.chapYar(14, weight: .bold))
                                    .lineLimit(1)
                                Spacer()
                                Text(persianStatus(job.status))
                                    .font(.chapYar(11, weight: .bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(statusColor(job.status).opacity(0.16), in: Capsule())
                                    .foregroundStyle(statusColor(job.status))
                            }

                            Text("\(job.printerDisplayName) • \(job.copies) نسخه • \(job.paperSize) • IP: \(job.submittedBy ?? "-")")
                                .font(.chapYar(12))
                                .foregroundStyle(.secondary)

                            if let err = job.errorMessage, !err.isEmpty {
                                Text(err)
                                    .font(.chapYar(12))
                                    .foregroundStyle(.red)
                            }

                            HStack(spacing: 8) {
                                Button {
                                    ChapYarHaptics.medium()
                                    Task { await store.reprintJob(job) }
                                } label: {
                                    Label("چاپ مجدد", systemImage: "arrow.counterclockwise")
                                        .font(.chapYar(12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .liquidGlassCapsule(interactive: true)
                                }
                                .buttonStyle(.plain)

                                if job.status == "Queued" || job.status == "Converting" {
                                    Button {
                                        ChapYarHaptics.warning()
                                        Task { await store.cancelJob(job) }
                                    } label: {
                                        Text("لغو")
                                            .font(.chapYar(12, weight: .semibold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.orange.opacity(0.15), in: Capsule())
                                            .foregroundStyle(ChapYarColors.orangePrimary)
                                    }
                                    .buttonStyle(.plain)
                                }

                                Spacer()

                                Button {
                                    ChapYarHaptics.warning()
                                    Task { await store.deleteJob(job) }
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
            await store.loadJobs()
        }
    }

    private func persianStatus(_ status: String) -> String {
        switch status {
        case "Queued": return "در صف"
        case "Converting": return "در حال تبدیل"
        case "Printing": return "در حال چاپ"
        case "Completed": return "تکمیل شد"
        case "Failed": return "خطا"
        case "Cancelled": return "لغو شده"
        default: return status
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "Completed": return .green
        case "Failed": return .red
        case "Printing", "Converting": return ChapYarColors.orangePrimary
        default: return .secondary
        }
    }
}
