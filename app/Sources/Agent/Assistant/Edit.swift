import Foundation
import Shared

/// 助手改的一处（docs/adr/0028）：改了什么、原来什么样。照着它撤得回去，撤了也能再改一次。
/// 记着的分类照编号和建它的时间一起认（ItemCategories.Place）：过几天再撤，编号可能已经是别的分类的了。
enum Edit: Codable, Equatable, Sendable {
    typealias Place = ItemCategories.Place

    /// 收藏放在哪几类
    case filed(ItemCategories.Refiled)
    /// 标星、标读：改成了哪样，原来的就是反过来那样
    case starred(Bool)
    case read(Bool)
    case stowed(from: Stowed, to: Stowed)
    case reason(Reason)
    /// 新建的分类；删掉以后记着它的样子，再改一次照着放回来
    case made(Place, ItemCategories.Snapshot?)
    case renamed(Place, to: String)
    case noted(Place, from: String?, to: String?)
    case moved(ItemCategories.Moved)
    case merged(ItemCategories.Merged)
    case removed(Place, ItemCategories.Snapshot)
    /// 知识库的一处、提示词的一处
    case known(KnownEdit)
    case prompted(PromptEdit)

    /// 在不在废纸篓：核心库里那两栏原样
    struct Stowed: Codable, Equatable, Sendable {
        var at: String?
        var archived: String?

        init(_ state: ItemTrash.State) { (at, archived) = (state.trashedAt, state.archived) }
        var state: ItemTrash.State { .init(trashedAt: at, archived: archived) }
    }

    /// 收藏原因：记上还是去掉；at 是原来记上的时间，touched 是那以前用户动没动过这一条的原因
    struct Reason: Codable, Equatable, Sendable {
        var id: Int64
        var name: String
        var add: Bool
        var at: String?
        var touched: Bool
    }

    /// 动的是哪一类（改分类自己的那几种）
    var place: Place? {
        switch self {
        case .made(let place, _), .renamed(let place, _), .noted(let place, _, _), .removed(let place, _): place
        case .moved(let moved): moved.place
        case .merged(let merged):
            .init(id: merged.snapshot.id, name: merged.snapshot.name, up: nil, born: merged.snapshot.createdAt)
        case .filed, .starred, .read, .stowed, .reason, .known, .prompted: nil
        }
    }
}
