import Foundation

// 本地模型要下的都从哪下、什么版本（搜索第 04 张起，视频转文字第 03 张起几个本地模型共用这个样子）。
// 版本和校验值写死：换版本是一次有意的改动，不是跟着网上走。每样排几个下载源，前一个下不动换下一个：国内的在前。
// 检查换成本机的假下载源（AgentTests 的 FakeModelServer），也把「先加载一遍」那几个库换成 Python 自带的。

/// 几个本地模型共用的运行环境从哪下：装 Python 用的 uv、哪个版本的 Python、装 Python 和装库的下载源
struct RuntimeSources: Sendable {
    struct Wheel: Sendable {
        var version: String
        var urls: [URL]
        var sha256: String
        var size: Int64
    }

    /// 装 Python 用的小工具 uv（PyPI 上的 wheel 就是 zip，里面 uv-版本.data/scripts/uv 是程序）
    var uv: Wheel
    var pythonVersion: String
    /// 装 Python 时 uv 从哪拿 python-build-standalone；nil 是 uv 自己的官方源（GitHub）
    var python: [String?]
    /// 装库用的 PyPI 镜像
    var pypi: [String]
    /// 版本单（docs/adr/0012）：所有本地模型装进环境的库，连同它们自己要的那些，每样一个版本（名字 → 版本）。
    /// 各模型只说要哪几样（ModelDownloads.packages）；装的时候这一整张交给 uv 当约束，带进来的那些也只能是这个版本，换哪天装都一样。
    /// 改它就是动所有本地模型：改完每个模型都要在检查版里真跑一回。
    var versions: [String: String]
    /// 装 Python、装库时多久没有进展（往里下的文件夹一点没变大）就算卡住、换下一个下载源（待定第 20 张）：
    /// 网络半断时 uv 连着却不给数据、也不超时，原来一直停在 0%。慢的网（几十 KB 一秒）隔十几二十秒也会长一截，两分钟够宽
    var stall: Duration = Self.stallLimit
    static let stallLimit: Duration = .seconds(120)
    /// 开头多慢就先换下一个源（SlowSources，待定第 137 张）
    var slow: Slow = .live

    static let live = RuntimeSources(
        uv: Wheel(
            version: "0.13.4",
            urls: ["https://pypi.tuna.tsinghua.edu.cn", "https://files.pythonhosted.org"].map {
                URL(string: "\($0)/packages/26/44/5a8733dd1b2e8d6f9cffd1ff6428a3e11dcc7e146a7657e32cfb8d9fb4a4/uv-0.13.4-py3-none-macosx_11_0_arm64.whl")!
            },
            sha256: "95f4eb2b991b53b50ec2b18ab612fca8ba1e7a75a47af0331fb8bcd21da3eb03",
            size: 14_433_723),
        pythonVersion: "3.12",
        python: ["https://registry.npmmirror.com/-/binary/python-build-standalone", nil],
        pypi: ["https://pypi.tuna.tsinghua.edu.cn/simple", "https://mirrors.aliyun.com/pypi/simple", "https://pypi.org/simple"],
        versions: PackageVersions.live)

    /// 交给 uv 当约束的那份：一行一个「名字==版本」，按名字排
    var constraints: String { versions.sorted { $0.key < $1.key }.map { "\($0.key)==\($0.value)\n" }.joined() }
}

/// 一个本地模型要下的：共用的运行环境、它自己的库、它的模型
struct ModelDownloads: Sendable {
    var runtime: RuntimeSources
    /// 要装哪几样（只写名字，版本照版本单）
    var packages: [String]
    /// 交给 uv 装的那一串：名字==版本。版本单上没有的名字是写错了（PackageVersionsTests 拦着，到不了用户手上）；
    /// 万一漏过去，装库那一步说清没成在哪（不让整个后台停掉）
    var pinned: [String] {
        get throws {
            try packages.map { name in
                guard let version = runtime.versions[name] else { throw ModelRuntime.Failure(description: "版本单中没有 \(name)（himind 内部错误）") }
                return "\(name)==\(version)"
            }
        }
    }
    /// 装好以后先加载一遍的库（刚装好的头一回加载特别慢，实测 85 秒，第二回 4 秒：这段等待算进「安装」）
    var warm: [String]
    /// 模型从哪几个地方下（前一个下不动换下一个）
    var model: [ModelSource]
    var modelID: String
    /// 模型分在几处放着的（认图的找字、认字各一处）：各放进哪个文件夹、编号是什么；不写就是 modelID 那一处
    var parts: [Part]? = nil
    /// 资料库「模型」里的文件夹名
    var modelFolder: String { String(modelID.split(separator: "/").last ?? "") }
    /// 各样大概多大（实测，按 1000 进位）：算总的百分之几用，下好的实际大小以磁盘为准
    var sizes: Sizes

    struct Part: Sendable {
        var folder: String
        var id: String

        /// 在模型文件夹里的哪儿
        func path(_ file: String) -> String { folder.isEmpty ? file : folder + "/" + file }
    }

    var places: [Part] { parts ?? [.init(folder: "", id: modelID)] }

    /// 清单里的一个文件去哪下：是哪一处的、在那里叫什么
    func place(of path: String) -> (id: String, file: String) {
        guard let part = parts?.first(where: { path.hasPrefix($0.folder + "/") }) else { return (modelID, path) }
        return (part.id, String(path.dropFirst(part.folder.count + 1)))
    }

    struct Sizes: Sendable {
        var python: Int64
        var packages: Int64
        var model: Int64
    }
}

/// 模型从哪下：魔搭（ModelScope，国内快，每个文件都给 sha256），或者 Hugging Face 那一路（hf-mirror.com 国内镜像；大文件给 sha256，小文件只核对大小）
enum ModelSource: Sendable {
    case modelScope(URL)
    case huggingFace(URL)

    struct File: Sendable, Equatable, Codable {
        var path: String
        var size: Int64?
        var sha256: String?
    }

    func listing(_ id: String) -> URL {
        switch self {
        case .modelScope(let base): URL(string: "\(base.absoluteString)/api/v1/models/\(id)/repo/files?Revision=master&Recursive=true")!
        case .huggingFace(let base): URL(string: "\(base.absoluteString)/api/models/\(id)/tree/main?recursive=true")!
        }
    }

    func file(_ id: String, _ path: String) -> URL {
        let escaped = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        switch self {
        case .modelScope(let base): return URL(string: "\(base.absoluteString)/models/\(id)/resolve/master/\(escaped)")!
        case .huggingFace(let base): return URL(string: "\(base.absoluteString)/\(id)/resolve/main/\(escaped)")!
        }
    }

    /// 清单里要下的文件（说明文档、git 的配置不下）
    func files(_ data: Data) throws -> [File] {
        let skipped: Set<String> = ["README.md", ".gitattributes"]
        let all: [File]
        switch self {
        case .modelScope:
            all = try JSONDecoder().decode(ScopeListing.self, from: data).data.files.filter { $0.type == "blob" }
                .map { File(path: $0.path, size: $0.size, sha256: $0.sha256) }
        case .huggingFace:
            all = try JSONDecoder().decode([HubEntry].self, from: data).filter { $0.type == "file" }
                .map { File(path: $0.path, size: $0.size, sha256: $0.lfs?.oid) }
        }
        return all.filter { !skipped.contains($0.path) && !$0.path.split(separator: "/").contains("..") }
    }
}

private struct ScopeListing: Decodable {
    struct Payload: Decodable {
        let files: [Entry]
        enum CodingKeys: String, CodingKey { case files = "Files" }
    }

    struct Entry: Decodable {
        let path: String, type: String, size: Int64?, sha256: String?
        enum CodingKeys: String, CodingKey { case path = "Path", type = "Type", size = "Size", sha256 = "Sha256" }
    }

    let data: Payload
    enum CodingKeys: String, CodingKey { case data = "Data" }
}

private struct HubEntry: Decodable {
    struct LFS: Decodable { let oid: String }
    let type: String, path: String, size: Int64?, lfs: LFS?
}
