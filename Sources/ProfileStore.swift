import Foundation

struct PersistentProfile: Codable, Equatable {
    var bestScore: Int
    var unlockTier: Int
    var highScores: [Int]
    var archivedBlueprints: [String]
    var blueprintLevels: [String: Int]

    static let `default` = PersistentProfile(bestScore: 0, unlockTier: 1, highScores: [], archivedBlueprints: [], blueprintLevels: [:])

    private enum CodingKeys: String, CodingKey {
        case bestScore
        case unlockTier
        case highScores
        case archivedBlueprints
        case blueprintLevels
    }

    init(bestScore: Int, unlockTier: Int, highScores: [Int] = [], archivedBlueprints: [String] = [], blueprintLevels: [String: Int] = [:]) {
        self.bestScore = bestScore
        self.unlockTier = unlockTier
        self.highScores = highScores.sorted(by: >).prefix(10).map { max(0, $0) }
        self.archivedBlueprints = archivedBlueprints
        self.blueprintLevels = blueprintLevels
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        bestScore = try container.decode(Int.self, forKey: .bestScore)
        unlockTier = try container.decode(Int.self, forKey: .unlockTier)
        highScores = (try container.decodeIfPresent([Int].self, forKey: .highScores) ?? [])
            .map { max(0, $0) }
            .sorted(by: >)
            .prefix(10)
            .map { $0 }
        archivedBlueprints = try container.decodeIfPresent([String].self, forKey: .archivedBlueprints) ?? []
        blueprintLevels = try container.decodeIfPresent([String: Int].self, forKey: .blueprintLevels) ?? [:]
    }
}

protocol ProfileStoring {
    func loadProfile() throws -> PersistentProfile
    func saveProfile(_ profile: PersistentProfile) throws
}

final class ProfileStore: ProfileStoring {
    private let fileManager: FileManager
    private let profileURL: URL

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager

        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let gameDirectory = applicationSupport.appendingPathComponent("RetroAsteroidMiner", isDirectory: true)
        self.profileURL = gameDirectory.appendingPathComponent("profile.json", isDirectory: false)
    }

    func loadProfile() throws -> PersistentProfile {
        guard fileManager.fileExists(atPath: profileURL.path) else {
            return .default
        }

        let data = try Data(contentsOf: profileURL)
        return try JSONDecoder().decode(PersistentProfile.self, from: data)
    }

    func saveProfile(_ profile: PersistentProfile) throws {
        let directory = profileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let data = try JSONEncoder().encode(profile)
        try data.write(to: profileURL, options: .atomic)
    }
}
