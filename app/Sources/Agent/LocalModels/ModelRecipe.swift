import Foundation
import Shared

/// 一个本地模型是什么（视频转文字第 03 张起）：设置「模型」里的哪一行、叫什么、要下什么、装在资料库的哪、没成时怎么说。
/// 下载那套（ModelSetup）、运行环境（ModelRuntime）都照它办；加一个本地模型就是多写一份它，再写好用它的那一层（ModelUser）。
struct ModelRecipe: Sendable {
    var key: LocalModelAPI.Key
    /// 设置页、日志、没下成时说的名字（「语义搜索」）
    var name: String
    /// 干活时约占多少内存（字节，实验量的最高值；内存统筹 MemoryGate 照它算，设置页照它写）
    var memory: Int64
    var downloads: ModelDownloads
    /// 「运行环境」里它自己的 venv 叫什么（「向量服务」）
    var venv: String
    /// 「缓存/下载」里它下 uv 时的中转文件夹名（几个模型各用各的，一个装好删它不碍着另一个正在下）
    var staging: String
    /// v0.4.156 以前它自己那份 uv 缓存在「缓存」里叫什么（装到一半停下时还留着，装好时删掉）；那时就叫 uv 的（语义搜索）现在是共用的那份，不写
    var oldCache: String? = nil
    /// 装库没成时说「没能……」的那件事（「装 PyTorch 和模型要用的库」）
    var installPackages: String
    /// 下模型没成时说「没能……」的那件事（「下载向量模型」）
    var fetchModel: String
    /// 服务的日志文件名（放在资料库的 缓存/日志 里）
    var log: String
    /// 准备期间不让电脑睡时，系统里记的原因（英文，「活动监视器」里看得到）
    var awake: String
}
