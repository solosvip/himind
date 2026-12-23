import Foundation

// 跑外部程序时交给它的话（本机 AI 工具第 06 张：ACP 一问一答要边听边写；ProgramRun 照它写标准输入）
extension ProgramRun {
    /// 交给它的话：一开始就给齐的（问 Claude Code），也可以边听边给（ACP 一问一答，听到它回了才知道下一句）。
    /// 写在自己的队列上，不卡听的那一路：它不读、管道满了，写的那一下会一直等到它退出。
    /// 它起来之前给的先攒着，起来了才写；没起来就都扔掉（没起来时写，就永远等着）
    final class Feed: @unchecked Sendable {
        private let lock = NSLock()
        private let queue = DispatchQueue(label: "himind.program-feed")
        private var handle: FileHandle?
        private var pending: [Data] = []
        private var closed = false

        init() {}

        /// 一开始就给齐、给完关上
        convenience init(_ data: Data) {
            self.init()
            send(data)
            close()
        }

        func send(_ data: Data) {
            lock.withLock {
                guard !closed else { return }
                guard let handle else { return pending.append(data) }
                queue.async { try? handle.write(contentsOf: data) }
            }
        }

        /// 不再给了：它读到头就知道没有下一句
        func close() {
            lock.withLock {
                guard !closed else { return }
                closed = true
                guard let handle else { return }
                queue.async { try? handle.close() }
            }
        }

        /// 它起来了：攒着的写出去
        /// 只给 ProgramRun 用
        func start(_ handle: FileHandle) {
            lock.withLock {
                self.handle = handle
                let (waiting, closed) = (pending, closed)
                pending = []
                queue.async {
                    for one in waiting { try? handle.write(contentsOf: one) }
                    if closed { try? handle.close() }
                }
            }
        }
    }
}
