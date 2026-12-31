import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var history: BackupHistoryStore
    @State private var pendingDelete: BackupRecord?
    @State private var showDeleteAlert: Bool = false

    var body: some View {
        NavigationStack {
            Group {
                if history.records.isEmpty {
                    emptyState
                } else {
                    listContent
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("تاریخچه")
            .navigationBarTitleDisplayMode(.large)
            .alert("حذف رکورد", isPresented: $showDeleteAlert, presenting: pendingDelete) { record in
                Button("حذف", role: .destructive) {
                    history.delete(record)
                }
                Button("انصراف", role: .cancel) {}
            } message: { record in
                Text("رکورد \(RelativeDateFormatter.string(from: record.date)) حذف شود؟")
            }
        }
    }

    // MARK: - List
    private var listContent: some View {
        List {
            ForEach(history.records) { record in
                recordRow(record)
                    .listRowBackground(Color(.secondarySystemGroupedBackground))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            pendingDelete = record
                            showDeleteAlert = true
                        } label: {
                            Label("حذف", systemImage: "trash")
                        }
                    }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func recordRow(_ record: BackupRecord) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill((record.isSuccessful ? Color.green : Color.orange).opacity(0.18))
                    .frame(width: 40, height: 40)
                Image(systemName: record.isSuccessful ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(record.isSuccessful ? Color.green : Color.orange)
                    .font(.title3)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(RelativeDateFormatter.string(from: record.date))
                    .font(.headline)
                    .monospacedDigit()

                HStack(spacing: 10) {
                    Label("\(record.successCount) موفق", systemImage: "checkmark")
                        .foregroundStyle(Color.green)
                    if record.failedCount > 0 {
                        Label("\(record.failedCount) خطا", systemImage: "xmark")
                            .foregroundStyle(Color.orange)
                    }
                }
                .font(.caption)

                Text("مدت: \(durationText(record.duration))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 6)
    }

    private func durationText(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let minutes = total / 60
        let secs = total % 60
        if minutes > 0 {
            return "\(minutes) دقیقه و \(secs) ثانیه"
        }
        return "\(secs) ثانیه"
    }

    // MARK: - Empty State
    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.12))
                    .frame(width: 96, height: 96)
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.blue)
            }

            Text("هنوز تاریخچه‌ای ندارید")
                .font(.title3.bold())

            Text("بعد از اولین بکاپ، گزارش آن اینجا نمایش داده می‌شود.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
