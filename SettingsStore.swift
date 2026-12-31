import Foundation
import Combine

extension UserDefaults {
    static let uploadQualityKey = "photobackup.quality"
    static let serverURLKey = "photobackup.endpoint"
    static let apiKeyKey = "photobackup.apiKey"
    static let totalUploadedBytesKey = "photobackup.totalUploadedBytes"
}

enum UploadQuality: String, CaseIterable, Identifiable {
    case low = "0.5"
    case medium = "0.75"
    case high = "0.9"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: return "کم"
        case .medium: return "متوسط"
        case .high: return "بالا"
        }
    }

    var compression: CGFloat {
        switch self {
        case .low: return 0.5
        case .medium: return 0.75
        case .high: return 0.9
        }
    }
}

final class SettingsStore: ObservableObject {
    @Published var autoBackupEnabled: Bool {
        didSet { defaults.set(autoBackupEnabled, forKey: Self.autoBackupKey) }
    }

    @Published var wifiOnly: Bool {
        didSet { defaults.set(wifiOnly, forKey: Self.wifiOnlyKey) }
    }

    @Published var uploadQuality: String {
        didSet { defaults.set(uploadQuality, forKey: UserDefaults.uploadQualityKey) }
    }

    @Published var serverURL: String {
        didSet { defaults.set(serverURL, forKey: UserDefaults.serverURLKey) }
    }

    @Published var apiKey: String {
        didSet { defaults.set(apiKey, forKey: UserDefaults.apiKeyKey) }
    }

    private static let autoBackupKey = "photobackup.autoBackup"
    private static let wifiOnlyKey = "photobackup.wifiOnly"
    private static let defaultEndpoint = "https://YOUR-DOMAIN/upload"
    private static let defaultApiKey = "YOUR-API-KEY"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.autoBackupEnabled = defaults.object(forKey: Self.autoBackupKey) as? Bool ?? false
        self.wifiOnly = defaults.object(forKey: Self.wifiOnlyKey) as? Bool ?? true
        self.uploadQuality = defaults.string(forKey: UserDefaults.uploadQualityKey) ?? UploadQuality.medium.rawValue
        self.serverURL = defaults.string(forKey: UserDefaults.serverURLKey) ?? Self.defaultEndpoint
        self.apiKey = defaults.string(forKey: UserDefaults.apiKeyKey) ?? Self.defaultApiKey
    }

    var quality: UploadQuality {
        UploadQuality(rawValue: uploadQuality) ?? .medium
    }

    var totalUploadedBytes: Int64 {
        get { Int64(defaults.double(forKey: UserDefaults.totalUploadedBytesKey)) }
        set { defaults.set(Double(newValue), forKey: UserDefaults.totalUploadedBytesKey) }
    }

    func addUploadedBytes(_ bytes: Int64) {
        totalUploadedBytes = totalUploadedBytes + bytes
    }

    func resetUploadedBytes() {
        totalUploadedBytes = 0
    }

    var endpointDisplay: String {
        guard let url = URL(string: serverURL) else { return serverURL }
        return url.host ?? serverURL
    }

    var isConfigured: Bool {
        let trimmedURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !trimmedKey.isEmpty else { return false }
        if trimmedURL.contains("YOUR-DOMAIN") || trimmedKey.contains("YOUR-API-KEY") { return false }
        return URL(string: trimmedURL) != nil
    }

    func clearCache() {
        defaults.removeObject(forKey: UserDefaults.totalUploadedBytesKey)
    }
}
