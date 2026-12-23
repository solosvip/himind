import Foundation
@testable import Agent

/// 检查里看后台叫访达打开了什么、往废纸篓里扔了什么（排版样式）：不真开编辑器；扔进废纸篓就是删掉，记下扔了哪个。
/// trashFails 打开以后扔不进去（像外置盘上没有废纸篓那样）。TestAgent 默认就用一个。
final class FakeFinder: @unchecked Sendable {
    private let lock = NSLock()
    private var openedNames: [String] = []
    private var trashedNames: [String] = []
    private var failing = false

    /// 叫打开过的文件名，照先后
    var opened: [String] { lock.withLock { openedNames } }
    /// 扔进废纸篓的文件名，照先后
    var trashed: [String] { lock.withLock { trashedNames } }
    var trashFails: Bool {
        get { lock.withLock { failing } }
        set { lock.withLock { failing = newValue } }
    }

    var actions: FinderActions {
        FinderActions(open: { url in self.lock.withLock { self.openedNames.append(url.lastPathComponent) } },
                      trash: { url in
                          if self.trashFails { throw CocoaError(.fileWriteNoPermission) }
                          try FileManager.default.removeItem(at: url)
                          self.lock.withLock { self.trashedNames.append(url.lastPathComponent) }
                      })
    }
}
