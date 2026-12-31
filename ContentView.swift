import SwiftUI
import Photos

// صفحه‌ی اصلی اپ: نمایش وضعیت و شروع بکاپ
struct ContentView: View {
    @StateObject private var uploader = PhotoUploader()
    @State private var photoCount: Int = 0
    @State private var authorized: Bool = false
    @State private var isStarting: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 0)

                // آیکون بزرگ
                Image(systemName: "icloud.and.arrow.up")
                    .font(.system(size: 72, weight: .regular))
                    .foregroundStyle(.tint)

                // عنوان
                Text("PhotoBackup")
                    .font(.largeTitle.bold())

                // توضیح
                Text("عکس‌های شما به‌صورت خودکار در سرور شخصی‌تان پشتیبان می‌شوند.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)

                // تعداد عکس‌ها (اگر اجازه داده شده باشد)
                if authorized {
                    Text("تعداد عکس‌های گالری: \(photoCount)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                // دکمه‌ی شروع بکاپ
                Button {
                    Task { await startBackup() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("شروع بکاپ")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isStarting)
                .padding(.horizontal, 8)

                // نوار پیشرفت
                ProgressView(value: uploader.progress)
                    .progressViewStyle(.linear)
                    .padding(.horizontal, 8)

                // متن وضعیت
                Text(uploader.status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 0)
            }
            .padding(24)
            .navigationTitle("PhotoBackup")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                // بررسی وضعیت اجازه در شروع
                let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
                authorized = (status == .authorized || status == .limited)
                if authorized {
                    photoCount = PHAsset.fetchAssets(with: .image, options: nil).count
                }
            }
        }
    }

    // MARK: - شروع بکاپ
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
            authorized = false
            uploader.status = "اجازه‌ی گالری داده نشد"
            return
        }

        authorized = true
        photoCount = PHAsset.fetchAssets(with: .image, options: nil).count

        await uploader.start()
    }
}

#Preview {
    ContentView()
}
