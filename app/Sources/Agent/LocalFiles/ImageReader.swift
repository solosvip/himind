import Foundation
import ImageIO

/// 图片的读法（电脑上的文件第 02 张）：只看文件头取宽高，不把像素读进内存；照片里记着方向的（手机竖着拍的）报转正以后的。
/// 原图一个字节不改，里面没有要搜的字（画面另按图算向量）
struct ImageReader: LocalFileReader {
    let extensions: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "heic", "avif"]

    func read(_ file: URL) async throws -> LocalFileReading {
        let size = try ImageCoder.uprightSize(try ImageCoder.source(file))
        return LocalFileReading(width: size.width, height: size.height)
    }
}
