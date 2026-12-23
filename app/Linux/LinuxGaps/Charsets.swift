// 网页写的编码名换成 Foundation 认的那种（gb18030、big5……）。Linux 的 Foundation 里有这张表，只是没露出来，
// 这里照 himind 会碰到的几种列；号码是苹果公布的，两边一样。
import Foundation

public typealias CFStringEncoding = UInt32
public let kCFStringEncodingInvalidId: CFStringEncoding = 0xFFFF_FFFF
public enum CFStringEncodings: Int { case GB_18030_2000 = 0x0632 }

private let charsets: [String: CFStringEncoding] = [
    "utf-8": 0x0800_0100, "utf8": 0x0800_0100, "utf-16": 0x0100, "utf-16le": 0x1400_0100, "utf-16be": 0x1000_0100, "us-ascii": 0x0600, "ascii": 0x0600,
    "iso-8859-1": 0x0201, "latin1": 0x0201, "windows-1252": 0x0500, "gb18030": 0x0632, "gbk": 0x0631, "gb2312": 0x0930, "big5": 0x0A03,
    "shift_jis": 0x0A01, "euc-jp": 0x0920, "euc-kr": 0x0940,
]

public func CFStringConvertIANACharSetNameToEncoding(_ name: CFString) -> CFStringEncoding { charsets[name.lowercased()] ?? kCFStringEncodingInvalidId }

/// Foundation 自己有名字的几种回它的号，别的加上「这是 CF 的号」那个标记
public func CFStringConvertEncodingToNSStringEncoding(_ encoding: CFStringEncoding) -> UInt {
    let own: [CFStringEncoding: String.Encoding] = [
        0x0800_0100: .utf8, 0x0100: .utf16, 0x1400_0100: .utf16LittleEndian, 0x1000_0100: .utf16BigEndian, 0x0600: .ascii,
        0x0201: .isoLatin1, 0x0500: .windowsCP1252, 0x0A01: .shiftJIS, 0x0920: .japaneseEUC,
    ]
    return own[encoding]?.rawValue ?? UInt(0x8000_0000 | encoding)
}
