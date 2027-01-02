import Foundation
import Shared

/// 认图里的字，用设置「AI 功能」里给「识别图片文字」选的那一种：Mac 自带的、本机下载的小模型、看得懂图的模型。
/// 每认一张看一回，换了马上照新的认。选了本机的小模型、还没下好或者关着的，先用 Mac 自带的
struct ChosenPictures: PictureReading {
    struct Off: Error, CustomStringConvertible {
        var description: String { "「识别图片文字」未选择模型" }
    }

    let models: AIModelBook
    let local: PicturesSetup

    func read(_ file: URL) async throws -> String {
        let canvas = try PictureCanvas(file)
        switch try await models.pictureReader() {
        case .off: throw Off()
        case .mac: return try await MacPictureReader().read(canvas)
        case .local:
            guard let engine = await local.engine() else { return try await MacPictureReader().read(canvas) }
            return try await engine.read(canvas)
        case .asked(let asker): return try await AskedPictures(asker: asker).read(canvas)
        }
    }
}
