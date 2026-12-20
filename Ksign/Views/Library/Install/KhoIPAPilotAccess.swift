import Foundation
import Security

struct KhoIPAPilotAccess: Codable {
    let version: Int
    let origin: String
    let expiresAt: Int
    let uploadCode: String

    static let installOrigin = "https://khoipa-ota-free-pilot.brindle-flight.workers.dev"
    static let b2Origin = "https://khoipa-ota-b2-pilot.brindle-flight.workers.dev"
    var usesB2: Bool { origin == Self.b2Origin }
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrAccount as String: "free-https-pilot",
        kSecAttrService as String: "ua.pp.khoipa.sign.test",
    ]

    var isCurrent: Bool {
        let now = Int(Date().timeIntervalSince1970)
        return version == 1 && [Self.installOrigin, Self.b2Origin].contains(origin) &&
            expiresAt > now && expiresAt <= now + 48 * 3600 &&
            uploadCode.count == 64 &&
            uploadCode.unicodeScalars.allSatisfy { (48...57).contains($0.value) || (97...102).contains($0.value) }
    }

    static func importFile(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: 4097), !data.isEmpty, data.count <= 4096 else {
            throw PilotError.invalid
        }
        let ticket = try JSONDecoder().decode(Self.self, from: data)
        guard ticket.isCurrent else { throw PilotError.invalid }
        let attrs: [String:Any] = [
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: try JSONEncoder().encode(ticket),
        ]
        let updated = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if updated == errSecItemNotFound {
            let input = query.merging(attrs) { _, new in new }
            guard SecItemAdd(input as CFDictionary,nil) == errSecSuccess else { throw PilotError.keychain }
        } else if updated != errSecSuccess {
            throw PilotError.keychain
        }
    }

    private static var embeddedURL: URL? {
        Bundle.main.url(forResource: "KhoIPAPrivatePilot", withExtension: "json")
    }

    static var hasEmbeddedProfile: Bool {
        embeddedURL != nil
    }

    private static func embeddedAccess() -> Self? {
        guard let url = embeddedURL, let data = try? Data(contentsOf: url),
              data.count <= 4096, let ticket = try? JSONDecoder().decode(Self.self, from: data),
              ticket.isCurrent else { return nil }
        return ticket
    }

    static func load() -> Self? {
        if let ticket = embeddedAccess() { return ticket }
        var attrs = query
        attrs[kSecReturnData as String] = true
        attrs[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        guard SecItemCopyMatching(attrs as CFDictionary,&value) == errSecSuccess,
              let data = value as? Data,
              let ticket = try? JSONDecoder().decode(Self.self,from:data),
              ticket.isCurrent else { return nil }
        return ticket
    }

    static func remove() {
        SecItemDelete(query as CFDictionary)
    }

    private enum PilotError: Error {
        case invalid, keychain
    }
}
