import Foundation

struct BackupRecord: Codable, Identifiable {
    let id: UUID
    let date: Date
    let successCount: Int
    let failedCount: Int
    let duration: TimeInterval
    let totalBytes: Int64

    init(id: UUID = UUID(),
         date: Date = Date(),
         successCount: Int,
         failedCount: Int,
         duration: TimeInterval,
         totalBytes: Int64) {
        self.id = id
        self.date = date
        self.successCount = successCount
        self.failedCount = failedCount
        self.duration = duration
        self.totalBytes = totalBytes
    }

    var isSuccessful: Bool { failedCount == 0 }
}

final class BackupHistoryStore: ObservableObject {
    @Published private(set) var records: [BackupRecord] = []

    private let fileURL: URL
    private let maxRecords = 50
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = documents.appendingPathComponent("backup_history.json")

        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            records = []
            return
        }
        records = (try? decoder.decode([BackupRecord].self, from: data)) ?? []
    }

    func add(_ record: BackupRecord) {
        records.insert(record, at: 0)
        if records.count > maxRecords {
            records = Array(records.prefix(maxRecords))
        }
        save()
    }

    func delete(at offsets: IndexSet) {
        records.remove(atOffsets: offsets)
        save()
    }

    func delete(_ record: BackupRecord) {
        records.removeAll { $0.id == record.id }
        save()
    }

    func clearAll() {
        records = []
        save()
    }

    var lastRecord: BackupRecord? { records.first }

    private func save() {
        guard let data = try? encoder.encode(records) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
