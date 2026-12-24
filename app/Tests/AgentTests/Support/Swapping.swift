import Foundation

extension String {
    /// 换掉一截。一张表里挤着十几个 `replacingOccurrences(of:with:)` 时，编译器光认这一个式子就要两三秒
    /// （它收好几种类型，得挨个试），每台编到那个文件的机器都等着；只收字的一眼就认得（2026-12-23 量的）。
    func swapping(_ old: String, _ new: String) -> String { replacingOccurrences(of: old, with: new) }
}
