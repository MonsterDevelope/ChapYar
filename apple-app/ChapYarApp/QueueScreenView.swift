import SwiftUI
import Charts

struct QueueScreenView: View {
    @EnvironmentObject private var store: ChapYarStore

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // 1. Two-Column Bento KPI Cards (inspired by reference dashboard)
                HStack(spacing: 12) {
                    bentoKpiCard(
                        title: "چاپ‌های امروز",
                        value: "\(store.totalJobsToday)",
                        subtitle: "از مجموع \(store.jobs.count) چاپ",
                        accent: ChapYarColors.orangePrimary,
                        icon: "printer.fill"
                    )
                    bentoKpiCard(
                        title: "صف فعال",
                        value: "\(store.activeJobsCount)",
                        subtitle: "\(store.enabledPrinters.count) پرینتر آماده",
                        accent: store.activeJobsCount > 0 ? ChapYarColors.orangePrimary : .green,
                        icon: store.activeJobsCount > 0 ? "clock.fill" : "checkmark.circle.fill"
                    )
                }

                // 2. Native Swift Charts 7-Day Orange Bar Chart
                if !store.jobs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("آمار ۷ روز اخیر")
                                .font(.chapYar(14, weight: .bold))
                            Spacer()
                            Text("\(store.jobs.count) سند")
                                .font(.chapYar(12, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(ChapYarColors.orangePrimary.opacity(0.14), in: Capsule())
                                .foregroundStyle(ChapYarColors.orangePrimary)
                        }

                        Chart(store.last7DaysPoints) { point in
                            BarMark(
                                x: .value("روز", point.label),
                                y: .value("تعداد", point.count)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [ChapYarColors.orangeLight, ChapYarColors.orangeDark],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .cornerRadius(6)
                        }
                        .chartYAxis {
                            AxisMarks(position: .trailing) { _ in
                                AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                                AxisValueLabel().font(.chapYar(10))
                            }
                        }
                        .chartXAxis {
                            AxisMarks { _ in
                                AxisValueLabel().font(.chapYar(10))
                            }
                        }
                        .frame(height: 150)
                    }
                    .padding(16)
                    .standardAppleCard(cornerRadius: 20)
                }

                // 3. Horizontal Category Comparison Bars
                if !store.categoryStats.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ترکیب فرمت‌های چاپ‌شده")
                            .font(.chapYar(14, weight: .bold))

                        ForEach(store.categoryStats) { stat in
                            HStack(spacing: 10) {
                                Text(stat.label)
                                    .font(.chapYar(12, weight: .semibold))
                                    .frame(width: 56, alignment: .leading)

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(Color.primary.opacity(0.07))
                                        Capsule()
                                            .fill(
                                                LinearGradient(
                                                    colors: [ChapYarColors.orangeLight, ChapYarColors.orangePrimary],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                            .frame(width: max(10, geo.size.width * stat.ratio))
                                    }
                                }
                                .frame(height: 10)

                                Text("\(stat.count)")
                                    .font(.chapYar(12, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28, alignment: .trailing)
                            }
                        }
                    }
                    .padding(16)
                    .standardAppleCard(cornerRadius: 20)
                }

                // 4. Jobs Header & Refresh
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
                .padding(.top, 2)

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

    private func bentoKpiCard(title: String, value: String, subtitle: String, accent: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.chapYar(12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(accent)
            }
            Text(value)
                .font(.chapYar(28, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.chapYar(11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .standardAppleCard(cornerRadius: 18)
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
