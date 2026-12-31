import Foundation
import Photos
import UIKit

// آپلودر عکس‌ها: همه‌ی عکس‌های گالری را یکی‌یکی به سرور شخصی می‌فرستد
final class PhotoUploader: ObservableObject {
    @Published var status: String = "آماده"
    @Published var progress: Double = 0

    // شمارنده‌ی موفق و ناموفق
    @Published var uploadedSuccess: Int = 0
    @Published var uploadedFailed: Int = 0

    // 🔧 این دو مقدار را با سرور خودتان جایگزین کنید
    private let endpoint = "https://YOUR-DOMAIN/upload"
    private let apiKey = "YOUR-API-KEY"

    // کلید ذخیره‌ی شناسه‌ی عکس‌های آپلودشده در UserDefaults
    private let uploadedKey = "photobackup.uploaded"

    // جلوگیری از اجرای همزمان
    private var running = false

    // MARK: - شروع بکاپ
    @MainActor
    func start() async {
        // اگر همین حالا در حال اجراست، دوباره شروع نکن
        guard !running else { return }
        running = true
        defer { running = false }

        // ریست شمارنده‌ها برای این اجرا
        uploadedSuccess = 0
        uploadedFailed = 0
        progress = 0

        // ۱) درخواست اجازه‌ی دسترسی به گالری
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        var auth = current
        if current == .notDetermined {
            auth = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }

        // ۲) اگر اجازه داده نشد، متوقف شو
        guard auth == .authorized || auth == .limited else {
            status = "اجازه‌ی گالری داده نشد"
            return
        }

        // ۳) گرفتن همه‌ی عکس‌ها
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        let total = assets.count

        if total == 0 {
            status = "عکسی در گالری پیدا نشد"
            progress = 1
            return
        }

        // ۴) آپلود یکی‌یکی
        var processed = 0
        let session = makeBackgroundSession()
        let uploaded = uploadedIDs()

        for index in 0..<total {
            let asset = assets.object(at: index)
            let id = asset.localIdentifier

            // اگر قبلاً آپلود شده، رد کن
            if uploaded.contains(id) {
                processed += 1
                await updateProgress(processed: processed, total: total)
                continue
            }

            status = "موفق: \(uploadedSuccess)، ناموفق: \(uploadedFailed)، در حال آپلود \(processed + 1)/\(total)"

            // گرفتن داده‌ی عکس
            guard let data = await imageData(for: asset) else {
                // نتوانستیم داده را بگیریم → ناموفق
                uploadedFailed += 1
                processed += 1
                await updateProgress(processed: processed, total: total)
                continue
            }

            // تبدیل HEIC به JPEG (اگر ممکن نباشد داده‌ی اصلی می‌ماند)
            let (payload, contentType) = convertToJPEG(data)

            // آپلود به سرور
            do {
                try await upload(data: payload, contentType: contentType, assetId: id, session: session)
                addUploaded(id)
                uploadedSuccess += 1
            } catch {
                // خطای یک عکس نباید کل فرآیند را متوقف کند؛ ناموفق‌ها در UserDefaults ذخیره نمی‌شوند
                uploadedFailed += 1
            }

            processed += 1
            await updateProgress(processed: processed, total: total)

            // ۱ ثانیه تأخیر بین آپلودها
            if index < total - 1 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }

        // ۵) پایان
        status = "تمام شد ✅ — موفق: \(uploadedSuccess)، ناموفق: \(uploadedFailed)"
        progress = 1
    }

    // MARK: - تبدیل داده‌ی عکس به JPEG
    /// داده‌ی عکس را با کیفیت 0.85 به JPEG تبدیل می‌کند.
    /// اگر تبدیل ممکن نباشد، داده‌ی اصلی و Content-Type مناسب برمی‌گردد.
    private func convertToJPEG(_ data: Data) -> (Data, String) {
        if let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85) {
            return (jpeg, "application/jpeg")
        }
        // fallback: حدس Content-Type بر اساس امضای فایل
        return (data, guessContentType(data))
    }

    /// حدس Content-Type از روی چند بایت اول فایل
    private func guessContentType(_ data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 4, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 {
            return "image/png"
        }
        if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF {
            return "image/jpeg"
        }
        if bytes.count >= 12 {
            // HEIC/HEIF: در offset 4 کاراکترهای "ftyp" و سپس برند (heic/heix/mif1...)
            let brand = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
            if brand == "heic" || brand == "heix" || brand == "hevc" || brand == "mif1" || brand == "msf1" {
                return "image/heic"
            }
        }
        return "application/octet-stream"
    }

    // MARK: - ساخت سشن پس‌زمینه
    private func makeBackgroundSession() -> URLSession {
        let config = URLSessionConfiguration.background(withIdentifier: "photobackup.sync")
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 600
        return URLSession(configuration: config)
    }

    // MARK: - گرفتن داده‌ی عکس از گالری
    private func imageData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { continuation in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.isSynchronous = true
            opts.deliveryMode = .highQualityFormat
            opts.resizeMode = .none

            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
    }

    // MARK: - ارسال به سرور
    private func upload(data: Data, contentType: String, assetId: String, session: URLSession) async throws {
        guard let url = URL(string: endpoint) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        request.setValue(assetId, forHTTPHeaderField: "X-Asset-Id")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")

        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".bin")
        try data.write(to: tmp, options: .atomic)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let (body, response) = try await session.upload(for: request, fromFile: tmp)

        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        // سرور ممکن است با status 200 و بدنه‌ی {"ok": false, "err": "..."} خطا را گزارش کند
        if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
           let ok = obj["ok"] as? Bool, ok == false {
            throw URLError(.cannotParseResponse)
        }
    }

    // MARK: - مدیریت لیست آپلودشده‌ها
    private func uploadedIDs() -> Set<String> {
        let arr = UserDefaults.standard.stringArray(forKey: uploadedKey) ?? []
        return Set(arr)
    }

    private func addUploaded(_ id: String) {
        var arr = UserDefaults.standard.stringArray(forKey: uploadedKey) ?? []
        if !arr.contains(id) {
            arr.append(id)
            UserDefaults.standard.set(arr, forKey: uploadedKey)
        }
    }

    // MARK: - آپدیت پیشرفت
    @MainActor
    private func updateProgress(processed: Int, total: Int) async {
        progress = Double(processed) / Double(max(total, 1))
    }
}
