import Foundation
import Testing
@testable import Agent

// 共享出去的本地模型是哪一版（docs/adr/0018）：别的程序拿它判断存着的旧向量要不要重建，所以同一份权重、同样的算法要一样，换了任何一样要变。
@Suite struct ModelFingerprintTests {
    @Test("照下载清单里权重文件的 sha256 算：清单一样版本一样；换了权重、换了 himind 的算法号就变；清单里的配置文件变了不算")
    func fromListing() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Self.listing(folder, [("model-00001.safetensors", "AA11"), ("model-00002.safetensors", "bb22"), ("config.json", "cc33")])
        let first = ModelFingerprint.version(of: folder, revision: 1)
        #expect(first.hasSuffix("-r1") && first.count == 15, "\(first)")

        try Self.listing(folder, [("model-00002.safetensors", "BB22"), ("model-00001.safetensors", "aa11"), ("config.json", "changed")])
        #expect(ModelFingerprint.version(of: folder, revision: 1) == first, "顺序、大小写、配置文件不影响")
        #expect(ModelFingerprint.version(of: folder, revision: 2) != first, "himind 改了算法")

        try Self.listing(folder, [("model-00001.safetensors", "aa11"), ("model-00002.safetensors", "dd44")])
        #expect(ModelFingerprint.version(of: folder, revision: 1) != first, "换了权重")
    }

    @Test("没有清单（很早以前下的）：照权重文件的名字和大小算，前面写 size-，换了文件照样会变")
    func withoutListing() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(count: 10).write(to: folder.appending(path: "model.safetensors"))
        let first = ModelFingerprint.version(of: folder, revision: 1)
        #expect(first.hasPrefix("size-") && first == ModelFingerprint.version(of: folder, revision: 1))
        try Data(count: 11).write(to: folder.appending(path: "model.safetensors"))
        #expect(ModelFingerprint.version(of: folder, revision: 1) != first)
    }

    private static func folder() throws -> URL {
        let folder = TestTemp.root.appending(path: "himind-fingerprint-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func listing(_ folder: URL, _ files: [(String, String)]) throws {
        let entries = files.map { ModelSource.File(path: $0.0, size: 1, sha256: $0.1) }
        try JSONEncoder().encode(entries).write(to: folder.appending(path: ".清单.json"))
    }
}
