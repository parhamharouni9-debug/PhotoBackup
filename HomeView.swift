import SwiftUI
import Photos

struct HomeView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var uploader = PhotoUploader()
    @StateObject private var history = BackupHistoryStore()

    @State private var photoCount: Int = 0
    @State private var backedUpCount: Int = 0
    @State private var isStarting: Bool = false
    @State private var showHistoryButton: Bool = false
    @State private var selectedTab: MainTab = .home

    private var remainingCount: Int {
        max(photoCount - backedUpCount, 0)
    }

    private var estimatedSizeText: String {
        let bytes = Int64(remainingCount) * 500 * 1024
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private var lastBackupText: String {
        guard let last = history.lastRecord else { return "هنوز بکاپی انجام نشده" }
        return "آخرین بکاپ: \(RelativeDateFormatter.string(from: last.date))"
    }

    private var isConnected: Bool {
        settings.isConfigured && uploader.status != "اجازه‌ی گالری داده نشد"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    statusCard
                    statsCard
                    backupButton
                    progressSection
                    if showHistoryButton {
                        historyButton
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarHidden(true)
            .refreshable {
                await refresh()
            }
            .task {
                await refresh()
            }
        }
    }

    // MARK: - Header
    private var header: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 76, height: 76)
                    .shadow(color: .blue.opacity(0.25), radius: 10, x: 0, y: 6)
                Image(systemName: "icloud.and.arrow.up")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
            }

            Text("PhotoBackup")
                .font(.largeTitle.bold())

            Text("عکس‌های شما به‌صورت امن در سرور شخصی‌تان پشتیبان می‌شوند.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    // MARK: - Status Card
    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(isConnected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(isConnected ? "متصل به سرور ✅" : "در انتظار اتصال ⏳")
                    .font(.headline)
                Spacer()
            }

            Text(settings.endpointDisplay)
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Text(lastBackupText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
    }

    // MARK: - Stats Card
    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("آمار گالری")
                .font(.headline)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                statCell(title: "کل عکس‌ها", value: "\(photoCount)", icon: "photo.on.rectangle")
                statCell(title: "بکاپ‌شده", value: "\(backedUpCount)", icon: "checkmark.circle")
                statCell(title: "باقی‌مانده", value: "\(remainingCount)", icon: "hourglass")
            }

            HStack(spacing: 6) {
                Image(systemName: "internaldrive")
                    .font(.caption)
                Text("حجم تقریبی باقی‌مانده: \(estimatedSizeText)")
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
    }

    private func statCell(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.blue)
            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Backup Button
    private var backupButton: some View {
        Button {
            Task { await startBackup() }
        } label: {
            HStack(spacing: 10) {
                if uploader.isRunning {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                } else {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title3)
                }
                Text(uploader.isRunning ? "در حال بکاپ..." : "شروع بکاپ")
                    .font(.headline)
                    .monospacedDigit()
                if uploader.isRunning {
                    Text("\(Int(uploader.progress * 100))٪")
                        .font(.subheadline.bold())
                        .monospacedDigit()
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)
                    .opacity(uploader.isRunning ? 0.7 : 1.0)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .blue.opacity(0.3), radius: 10, x: 0, y: 6)
        }
        .disabled(uploader.isRunning || isStarting)
        .buttonStyle(.plain)
    }

    // MARK: - Progress Section
    private var progressSection: some View {
        VStack(spacing: 10) {
            ProgressView(value: uploader.progress)
                .progressViewStyle(.linear)
                .tint(.blue)
                .animation(.easeInOut(duration: 0.35), value: uploader.progress)

            HStack {
                Text("\(backedUpCount) از \(photoCount) عکس")
                    .font(.footnote)
                    .monospacedDigit()
                Spacer()
                Text("موفق: \(uploader.uploadedSuccess)، خطا: \(uploader.uploadedFailed)")
                    .font(.footnote)
                    .monospacedDigit()
            }
            .foregroundStyle(.secondary)

            if !uploader.status.isEmpty {
                Text(uploader.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
    }

    // MARK: - History Button
    private var historyButton: some View {
        NavigationLink {
            HistoryView()
                .environmentObject(history)
        } label: {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                Text("مشاهده‌ی تاریخچه")
                    .fontWeight(.semibold)
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    // MARK: - Empty / Refresh Logic
    @MainActor
    private func refresh() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited {
            photoCount = PHAsset.fetchAssets(with: .image, options: nil).count
            let uploaded = Set(UserDefaults.standard.stringArray(forKey: "photobackup.uploaded") ?? [])
            backedUpCount = uploaded.count
            if photoCount == 0 {
                uploader.status = "عکسی در گالری پیدا نشد"
            }
        } else {
            photoCount = 0
            backedUpCount = 0
        }
        history.load()
    }

    @MainActor
    private func startBackup() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        guard status == .authorized || status == .limited else {
            uploader.status = "اجازه‌ی گالری داده نشد"
            return
        }

        photoCount = PHAsset.fetchAssets(with: .image, options: nil).count

        await uploader.start(settings: settings, history: history)

        let uploaded = Set(UserDefaults.standard.stringArray(forKey: "photobackup.uploaded") ?? [])
        backedUpCount = uploaded.count

        withAnimation(.easeInOut(duration: 0.3)) {
            showHistoryButton = uploader.uploadedSuccess > 0 || uploader.uploadedFailed > 0
        }
    }
}

enum RelativeDateFormatter {
    static func string(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.locale = Locale(identifier: "fa_IR")
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
