import CryptoKit
import Foundation

// 一个下好的本地模型是哪一版（共享给本机其他程序时每回都带，docs/adr/0018）：照模型文件夹里那份下载清单（.清单.json，ModelSetup 存的）
// 里权重文件（.safetensors）的 sha256 算一个指纹，取前 12 位，后面接 himind 自己算法的号（revision：改了怎么算，比如归一化、精度，就加一）。
// 魔搭和 Hugging Face 给的权重文件 sha256 是同一个（都是文件内容的），从哪下的都一样；同一份权重、同样的算法，两台 Mac 上一样。
// 清单里没有权重的 sha256（很早以前下的、清单丢了）：照文件夹里权重文件的名字和大小算，前面写 size-，换了文件照样会变。
enum ModelFingerprint {
    static func version(of folder: URL, revision: Int) -> String {
        "\(fingerprint(folder))-r\(revision)"
    }

    static func fingerprint(_ folder: URL) -> String {
        if let data = try? Data(contentsOf: folder.appending(path: ".清单.json")),
           let files = try? JSONDecoder().decode([ModelSource.File].self, from: data) {
            let weights = files.filter { $0.path.hasSuffix(".safetensors") }.compactMap { file in file.sha256.map { "\(file.path)\t\($0.lowercased())" } }
            if !weights.isEmpty { return digest(weights.sorted().joined(separator: "\n")) }
        }
        let names = (try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []
        let sized = names.filter { $0.hasSuffix(".safetensors") }.sorted().map { name in
            let size = (try? FileManager.default.attributesOfItem(atPath: folder.appending(path: name).path)[.size] as? Int64) ?? 0
            return "\(name)\t\(size ?? 0)"
        }
        return "size-" + digest(sized.joined(separator: "\n"))
    }

    /// 下好的时候（秒）：清单写下的时候，没有清单就是模型文件夹的
    static func created(_ folder: URL) -> Int {
        let file = FileManager.default.fileExists(atPath: folder.appending(path: ".清单.json").path) ? folder.appending(path: ".清单.json") : folder
        let date = (try? FileManager.default.attributesOfItem(atPath: file.path)[.creationDate] as? Date) ?? nil
        return Int(date?.timeIntervalSince1970 ?? 0)
    }

    private static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}
