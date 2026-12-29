import Foundation
import Security

final class KeychainCloudSessionStorage: CloudSessionPersistence {
    private let service = "com.example.echotodo.cloud-session"
    private let account = "current-session"
    private let baseURLKey = "echotodo.cloud.apiBaseURL"
    private let defaults: UserDefaults
    private let lock = NSLock()
    private var cachedBaseURL: String
    private var cachedSession: CloudSession?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedURL = defaults.string(forKey: baseURLKey) ?? ""
        if let normalized = try? normalizeCloudAPIBaseURL(storedURL) {
            self.cachedBaseURL = normalized
        } else {
            self.cachedBaseURL = defaultCloudAPIBaseURL
        }
        self.cachedSession = Self.loadFromKeychain(service: service, account: account)
    }

    var baseURL: String {
        lock.lock()
        defer { lock.unlock() }
        return cachedBaseURL
    }

    func readSession() -> CloudSession? {
        lock.lock()
        defer { lock.unlock() }
        return cachedSession
    }

    func writeSession(_ session: CloudSession?) throws {
        lock.lock()
        defer { lock.unlock() }
        if let session {
            let validated = try session.validated()
            let data = try JSONEncoder().encode(validated)
            try Self.saveToKeychain(data: data, service: service, account: account)
            cachedSession = validated
        } else {
            Self.deleteFromKeychain(service: service, account: account)
            cachedSession = nil
        }
    }

    func writeBaseURL(_ baseURL: String) throws {
        let normalized = try normalizeCloudAPIBaseURL(baseURL)
        lock.lock()
        defer { lock.unlock() }
        if normalized == cachedBaseURL { return }
        defaults.set(normalized, forKey: baseURLKey)
        cachedBaseURL = normalized
        // Switching servers invalidates any session bound to the old endpoint.
        Self.deleteFromKeychain(service: service, account: account)
        cachedSession = nil
    }

    private static func loadFromKeychain(service: String, account: String) -> CloudSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        guard let decoded = try? JSONDecoder().decode(CloudSession.self, from: data),
              let valid = try? decoded.validated() else {
            return nil
        }
        return valid
    }

    private static func saveToKeychain(data: Data, service: String, account: String) throws {
        deleteFromKeychain(service: service, account: account)
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]
        #if os(iOS)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw WorkspaceError.invalid("无法在系统钥匙串中保存登录状态，本地任务未改变。")
        }
    }

    private static func deleteFromKeychain(service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
