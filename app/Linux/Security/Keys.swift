// Security 的替身，算的那半边：随机数、RSA 签名和核对，真做（系统的 OpenSSL）
import CLinux
import Foundation
import LinuxGaps

public final class SecRandom: Sendable {}
public let kSecRandomDefault: SecRandom? = nil

public func SecRandomCopyBytes(_ source: SecRandom?, _ count: Int, _ bytes: UnsafeMutableRawPointer) -> Int32 {
    var random = SystemRandomNumberGenerator()
    for at in 0..<count { bytes.storeBytes(of: UInt8.random(in: 0...255, using: &random), toByteOffset: at, as: UInt8.self) }
    return errSecSuccess
}

public final class SecKey: @unchecked Sendable {
    let raw: UnsafeMutableRawPointer
    init(_ raw: UnsafeMutableRawPointer) { self.raw = raw }
    deinit { hm_rsa_free(raw) }
}

public enum SecKeyAlgorithm: Sendable { case rsaSignatureMessagePKCS1v15SHA256 }

public let kSecAttrKeyType: CFString = "type"
public let kSecAttrKeyTypeRSA: CFString = "42"
public let kSecAttrKeyClass: CFString = "kcls"
public let kSecAttrKeyClassPublic: CFString = "0"
public let kSecAttrKeySizeInBits: CFString = "bsiz"

public func SecKeyCreateRandomKey(_ attributes: CFDictionary, _ error: UnsafeMutableRawPointer?) -> SecKey? {
    hm_rsa_make(Int32(attributes[kSecAttrKeySizeInBits] as? Int ?? 2048)).map(SecKey.init)
}

/// 只读公钥（PKCS#1 DER）
public func SecKeyCreateWithData(_ der: CFData, _ attributes: CFDictionary, _ error: UnsafeMutableRawPointer?) -> SecKey? {
    der.withUnsafeBytes { hm_rsa_public($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }.map(SecKey.init)
}

public func SecKeyCopyExternalRepresentation(_ key: SecKey, _ error: UnsafeMutableRawPointer?) -> CFData? {
    var size = 0
    return taken(hm_rsa_public_der(key.raw, &size), size)
}

public func SecKeyCopyPublicKey(_ key: SecKey) -> SecKey? {
    SecKeyCopyExternalRepresentation(key, nil).flatMap { SecKeyCreateWithData($0, [:], nil) }
}

public func SecKeyCreateSignature(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ data: CFData, _ error: UnsafeMutableRawPointer?) -> CFData? {
    var size = 0
    return taken(data.withUnsafeBytes { hm_rsa_sign(key.raw, $0.bindMemory(to: UInt8.self).baseAddress, $0.count, &size) }, size)
}

public func SecKeyVerifySignature(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ data: CFData, _ signature: CFData, _ error: UnsafeMutableRawPointer?) -> Bool {
    let (data, signature) = ([UInt8](data), [UInt8](signature))
    return hm_rsa_verify(key.raw, data, data.count, signature, signature.count) == 1
}

private func taken(_ bytes: UnsafeMutablePointer<UInt8>?, _ size: Int) -> Data? {
    guard let bytes else { return nil }
    defer { hm_free(bytes) }
    return Data(bytes: bytes, count: size)
}
