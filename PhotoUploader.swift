import Foundation
import SwiftUI
import Photos
import UIKit
import Network
import UserNotifications
import Combine

final class PhotoUploader: ObservableObject {
    @Published var status: String = "آماده"
    @Published var progress: Double = 0
    @Published var uploadedSuccess: Int = 0
    @Published var uploadedFailed: Int = 0
    @Published var isRunning: Bool = false

    private let uploadedKey = "photobackup.uploaded"
    private var running = false

    // MARK: - Start Backup
    @MainActor
    func start(settings: SettingsStore, history: BackupHistoryStore) async {
        guard !running else { return }
        running = true
        isRunning = true
        defer {
            running = false
            isRunning = false
        }

        uploadedSuccess = 0
        uploadedFailed = 0
        progress = 0

        let startDate = Date()
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()

        if settings.wifiOnly {
            let onWifi = await isOnWiFi()
            if !onWifi {
                status = "Wi-Fi وصل نیست"
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                return
            }
        }

        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        var auth = current
        if current == .notDetermined {
            auth = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }

        guard auth == .authorized || auth == .limited else {
            status = "اجازه‌ی گالری داده نشد"
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        let total = assets.count

        if total == 0 {
            status = "عکسی در گالری پیدا نشد"
            progress = 1
            return
        }

        var processed = 0
        let session = makeBackgroundSession()
        let uploaded = uploadedIDs()
        let endpoint = settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let compression = settings.quality.compression
        var uploadedBytes: Int64 = 0

        for index in 0..<total {
            let asset = assets.object(at: index)
            let id = asset.localIdentifier

            if uploaded.contains(id) {
                processed += 1
                await updateProgress(processed: processed, total: total)
                continue
            }

            status = "موفق: \(uploadedSuccess)، ناموفق: \(uploadedFailed)، در حال آپلود \(processed + 1)/\(total)"

            guard let data = await imageData(for: asset) else {
                uploadedFailed += 1
                processed += 1
                await updateProgress(processed: processed, total: total)
                continue
            }

            let (payload, contentType) = convertToJPEG(data, quality: compression)

            do {
                try await upload(data: payload, contentType: contentType, assetId: id, session: session, endpoint: endpoint, apiKey: apiKey)
                addUploaded(id)
                uploadedSuccess += 1
                uploadedBytes += Int64(payload.count)
            } catch {
                uploadedFailed += 1
            }

            processed += 1
            await updateProgress(processed: processed, total: total)

            if index < total - 1 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }

        status = "تمام شد ✅ — موفق: \(uploadedSuccess)، ناموفق: \(uploadedFailed)"
        withAnimation(.easeInOut(duration: 0.35)) {
            progress = 1
        }

        let duration = Date().timeIntervalSince(startDate)
        let record = BackupRecord(
            date: Date(),
            successCount: uploadedSuccess,
            failedCount: uploadedFailed,
            duration: duration,
            totalBytes: uploadedBytes
        )
        history.add(record)

        if uploadedBytes > 0 {
            settings.addUploadedBytes(uploadedBytes)
        }

        let feedback = UINotificationFeedbackGenerator()
        feedback.notificationOccurred(uploadedFailed > 0 ? .error : .success)

        await notifyFinished(success: uploadedSuccess, failed: uploadedFailed)
    }

    // MARK: - Wi-Fi Check
    private func isOnWiFi() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
            var resumed = false
            monitor.pathUpdateHandler = { path in
                guard !resumed else { return }
                resumed = true
                monitor.cancel()
                continuation.resume(returning: path.status == .satisfied)
            }
            monitor.start(queue: DispatchQueue.global(qos: .utility))
        }
    }

    // MARK: - Notification
    private func notifyFinished(success: Int, failed: Int) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()

        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }

        let content = UNMutableNotificationContent()
        content.title = "بکاپ تمام شد ✅"
        content.body = "موفق: \(success) — خطا: \(failed)"
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await center.add(request)
    }

    // MARK: - JPEG Conversion
    private func convertToJPEG(_ data: Data, quality: CGFloat) -> (Data, String) {
        if let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: quality) {
            return (jpeg, "image/jpeg")
        }
        return (data, guessContentType(data))
    }

    private func guessContentType(_ data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 4, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 {
            return "image/png"
        }
        if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF {
            return "image/jpeg"
        }
        if bytes.count >= 12 {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
            if brand == "heic" || brand == "heix" || brand == "hevc" || brand == "mif1" || brand == "msf1" {
                return "image/heic"
            }
        }
        return "application/octet-stream"
    }

    // MARK: - Background Session
    private func makeBackgroundSession() -> URLSession {
        let config = URLSessionConfiguration.background(withIdentifier: "photobackup.sync")
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 600
        return URLSession(configuration: config)
    }

    // MARK: - Image Data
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

    // MARK: - Upload
    private func upload(data: Data, contentType: String, assetId: String, session: URLSession, endpoint: String, apiKey: String) async throws {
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

        if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
           let ok = obj["ok"] as? Bool, ok == false {
            throw URLError(.cannotParseResponse)
        }
    }

    // MARK: - Uploaded IDs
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

    // MARK: - Progress
    @MainActor
    private func updateProgress(processed: Int, total: Int) async {
        withAnimation(.easeInOut(duration: 0.35)) {
            progress = Double(processed) / Double(max(total, 1))
        }
    }
}
