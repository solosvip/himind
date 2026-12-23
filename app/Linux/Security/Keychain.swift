// Security 的替身，钥匙串和程序签名那半边。程序的签名一律当成「对不上」。
// Linux 上没有钥匙串：记在这个进程的内存里，进程没了就没了；环境变量 HIMIND_LINUX_KEYCHAIN 写了一个文件的，存进那个文件，
// 后台重启还在（全链路检查用，文件放资料库外面，只有自己读得到）
import Foundation
import LinuxGaps

public let errSecSuccess: OSStatus = 0
public let errSecItemNotFound: OSStatus = -25300
public let errSecUnimplemented: OSStatus = -4

public let kSecClass: CFString = "class"
public let kSecClassGenericPassword: CFString = "genp"
public let kSecAttrService: CFString = "svce"
public let kSecAttrAccount: CFString = "acct"
public let kSecAttrLabel: CFString = "labl"
public let kSecValueData: CFString = "v_Data"
public let kSecReturnData: CFString = "r_Data"
public let kSecReturnAttributes: CFString = "r_Attributes"
public let kSecMatchLimit: CFString = "m_Limit"
public let kSecMatchLimitOne: CFString = "m_LimitOne"

private final class Kept: @unchecked Sendable {
    static let shared = Kept()
    private let lock = NSLock()
    private var all: [String: Data] = [:]
    private let file = ProcessInfo.processInfo.environment["HIMIND_LINUX_KEYCHAIN"].map { URL(filePath: $0) }

    init() {
        if let file, let data = try? Data(contentsOf: file) { all = (try? JSONDecoder().decode([String: Data].self, from: data)) ?? [:] }
    }

    static func place(_ query: CFDictionary) -> String { "\(query[kSecAttrService] ?? "")\n\(query[kSecAttrAccount] ?? "")" }

    func read(_ place: String) -> Data? { lock.withLock { all[place] } }

    /// 改一处；给了文件的马上写进去，只有自己读得到。回原来那把（没有是 nil）
    func change(_ place: String, to data: Data?, onlyIfThere: Bool = false) -> Data? {
        lock.withLock {
            let old = all[place]
            if onlyIfThere, old == nil { return nil }
            all[place] = data
            if let file, let text = try? JSONEncoder().encode(all) {
                try? text.write(to: file, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
            return old
        }
    }
}

public func SecItemCopyMatching(_ query: CFDictionary, _ found: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    guard let data = Kept.shared.read(Kept.place(query)) else { return errSecItemNotFound }
    found?.pointee = query[kSecReturnData] as? Bool == true ? data : query
    return errSecSuccess
}

public func SecItemUpdate(_ query: CFDictionary, _ changes: CFDictionary) -> OSStatus {
    guard let data = changes[kSecValueData] as? Data else { return errSecItemNotFound }
    return Kept.shared.change(Kept.place(query), to: data, onlyIfThere: true) == nil ? errSecItemNotFound : errSecSuccess
}

public func SecItemAdd(_ item: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    _ = Kept.shared.change(Kept.place(item), to: item[kSecValueData] as? Data ?? Data())
    return errSecSuccess
}

public func SecItemDelete(_ query: CFDictionary) -> OSStatus {
    Kept.shared.change(Kept.place(query), to: nil) == nil ? errSecItemNotFound : errSecSuccess
}

public func SecCopyErrorMessageString(_ status: OSStatus, _ reserved: UnsafeMutableRawPointer?) -> CFString? { nil }

public final class SecStaticCode: Sendable {}
public final class SecRequirement: Sendable {}

public struct SecCSFlags: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}
public let kSecCSCheckAllArchitectures: UInt32 = 1
public let kSecCSStrictValidate: UInt32 = 16

public func SecStaticCodeCreateWithPath(_ path: CFURL, _ flags: SecCSFlags, _ code: UnsafeMutablePointer<SecStaticCode?>) -> OSStatus { errSecUnimplemented }
public func SecRequirementCreateWithString(_ text: CFString, _ flags: SecCSFlags, _ requirement: UnsafeMutablePointer<SecRequirement?>) -> OSStatus {
    errSecUnimplemented
}
public func SecStaticCodeCheckValidityWithErrors(_ code: SecStaticCode, _ flags: SecCSFlags, _ requirement: SecRequirement?,
                                                 _ errors: UnsafeMutableRawPointer?) -> OSStatus { errSecUnimplemented }
