import Foundation
@testable import Agent

/// 编的 Chrome 整页打包（网页这条线第 03 张）：写法照 Chrome 150 打出来的——头里写网址，一份网页在最前，样式表在后面用 cid: 认，图照原地址认
enum FakeMHTML {
    struct Part {
        var type: String
        var location: String
        var id: String?
        var data: Data

        init(_ type: String, _ location: String, id: String? = nil, _ data: Data) {
            self.type = type
            self.location = location
            self.id = id
            self.data = data
        }

        init(_ type: String, _ location: String, id: String? = nil, _ text: String) { self.init(type, location, id: id, Data(text.utf8)) }
    }

    static let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!

    static func pack(at location: String = FakeWeb.url, _ parts: [Part]) -> Data {
        let boundary = "----MultipartBoundary--himindTest1234567890----"
        var out = "From: <Saved by Blink>\r\nSnapshot-Content-Location: \(location)\r\nSubject: =?utf-8?Q?test?=\r\nMIME-Version: 1.0\r\n"
        out += "Content-Type: multipart/related;\r\n\ttype=\"text/html\";\r\n\tboundary=\"\(boundary)\"\r\n\r\n\r\n"
        for part in parts {
            out += "--\(boundary)\r\nContent-Type: \(part.type)\r\n"
            if let id = part.id { out += "Content-ID: <\(id)>\r\n" }
            let text = part.type.hasPrefix("text/")
            out += "Content-Transfer-Encoding: \(text ? "quoted-printable" : "base64")\r\nContent-Location: \(part.location)\r\n\r\n"
            let lines: Data.Base64EncodingOptions = [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]
            out += (text ? quoted(part.data) : part.data.base64EncodedString(options: lines)) + "\r\n"
        }
        return Data((out + "--\(boundary)--\r\n").utf8)
    }

    /// quoted-printable：等号、不是 ASCII 的写成 =XX，一行最多 76 个字
    private static func quoted(_ data: Data) -> String {
        var out = "", line = 0
        for byte in data {
            let one = byte == 10 ? "\r\n" : byte == 61 || byte < 32 || byte > 126 ? String(format: "=%02X", byte) : String(UnicodeScalar(byte))
            if byte != 10, line + one.count > 75 { out += "=\r\n"; line = 0 }
            out += one
            line = byte == 10 ? 0 : line + one.count
        }
        return out
    }
}
