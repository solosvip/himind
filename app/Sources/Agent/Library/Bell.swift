import Foundation

// 一个门铃：资料库这边有活了按一下，听着的那件活（比如转文字的 Transcriber）醒过来去看队伍（视频转文字第 04 张：视频下好、选了马上转，
// 资料库排上以后按它）。资料库不认识听的是谁（转文字那件活建在资料库之后、反过来用着资料库），后台启动时接上；没人听时按了也没事。
final class Bell: @unchecked Sendable {
    private let lock = NSLock()
    private var listener: (@Sendable () -> Void)?

    func listen(_ listener: @escaping @Sendable () -> Void) {
        lock.withLock { self.listener = listener }
    }

    func ring() {
        lock.withLock { listener }?()
    }
}
