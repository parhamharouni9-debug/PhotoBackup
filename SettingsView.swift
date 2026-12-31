import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var isTesting: Bool = false
    @State private var testResult: String?
    @State private var testSucceeded: Bool = false
    @State private var showClearCacheAlert: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                backupSection
                qualitySection
                serverSection
                statsSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("تنظیمات")
            .navigationBarTitleDisplayMode(.large)
            .alert("پاک‌کردن کش", isPresented: $showClearCacheAlert) {
                Button("پاک کن", role: .destructive) {
                    settings.clearCache()
                }
                Button("انصراف", role: .cancel) {}
            } message: {
                Text("حجم مصرف‌شده صفر می‌شود. عکس‌های آپلودشده حذف نمی‌شوند.")
            }
        }
    }

    // MARK: - Backup Section
    private var backupSection: some View {
        Section {
            Toggle(isOn: $settings.autoBackupEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("بکاپ خودکار")
                    Text("در زمان خالی بودن اپ، عکس‌های جدید به‌صورت خودکار آپلود می‌شوند.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Toggle(isOn: $settings.wifiOnly) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("فقط با Wi-Fi")
                    Text("در صورت قطع بودن Wi-Fi، بکاپ شروع نمی‌شود.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("بکاپ")
        }
    }

    // MARK: - Quality Section
    private var qualitySection: some View {
        Section {
            Picker("کیفیت آپلود", selection: $settings.uploadQuality) {
                ForEach(UploadQuality.allCases) { quality in
                    Text(quality.title).tag(quality.rawValue)
                }
            }
        } header: {
            Text("کیفیت آپلود")
        } footer: {
            Text("کیفیت فشرده‌سازی JPEG قبل از ارسال به سرور.")
        }
    }

    // MARK: - Server Section
    private var serverSection: some View {
        Section {
            TextField("https://example.com/upload", text: $settings.serverURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)

            SecureField("API Key", text: $settings.apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Button {
                Task { await testConnection() }
            } label: {
                HStack {
                    if isTesting {
                        ProgressView()
                            .progressViewStyle(.circular)
                    } else {
                        Image(systemName: "bolt.horizontal.circle")
                    }
                    Text(isTesting ? "در حال تست..." : "تست اتصال")
                }
            }
            .disabled(isTesting)

            if let result = testResult {
                HStack(spacing: 6) {
                    Image(systemName: testSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(testSucceeded ? Color.green : Color.orange)
                    Text(result)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("سرور")
        }
    }

    // MARK: - Stats Section
    private var statsSection: some View {
        Section {
            HStack {
                Label("حجم مصرف‌شده", systemImage: "internaldrive")
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount: settings.totalUploadedBytes, countStyle: .file))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Button(role: .destructive) {
                showClearCacheAlert = true
            } label: {
                Label("پاک‌کردن کش", systemImage: "trash")
            }
        } header: {
            Text("آمار")
        }
    }

    // MARK: - About Section
    private var aboutSection: some View {
        Section {
            HStack {
                Label("نسخه", systemImage: "info.circle")
                Spacer()
                Text("1.0")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Label("دسترسی‌ها", systemImage: "lock.shield")
                Spacer()
                Text("فقط Photos")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("درباره")
        }
    }

    // MARK: - Connection Test
    @MainActor
    private func testConnection() async {
        isTesting = true
        testResult = nil
        defer { isTesting = false }

        guard let url = URL(string: settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            testSucceeded = false
            testResult = "آدرس سرور نامعتبر است"
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 15
        request.setValue(settings.apiKey, forHTTPHeaderField: "X-API-Key")

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                testSucceeded = false
                testResult = "پاسخ نامعتبر از سرور"
                return
            }
            if (200...299).contains(http.statusCode) || http.statusCode == 405 {
                testSucceeded = true
                testResult = "اتصال برقرار است (کد \(http.statusCode))"
            } else {
                testSucceeded = false
                testResult = "سرور پاسخ داد: کد \(http.statusCode)"
            }
        } catch {
            testSucceeded = false
            testResult = "اتصال برقرار نشد: \(error.localizedDescription)"
        }
    }
}
