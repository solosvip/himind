import Foundation

/// 还没上树的页：哪几页够得上树、都在等哪一处。上树（KnowledgeTurn.climb）和待归类里的一摞（KnowledgeStore.stacks）照这一份算。
struct KnowledgeLoose {
    /// 一页上有几条还算数的，才上树
    static let grown = 3

    let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 一页写的「归在哪下面」指着哪：还没上树的一页，树上的一处，或者只有几个字
    enum Aim: Equatable {
        case page(String), tree(String), words(String)
    }

    /// 等着放的一页，和要跟着它走的几页（归在它下面的）
    struct Heap {
        var top: String
        /// 够得上树的几页，top 够的也在里面
        var pages: [String]
        var aim: Aim?
        /// 里面最晚开的一页排第几：有新页的一摞排在前头
        var latest: Int
    }

    /// 并进别处的跟过去；删掉了的，照它原来在哪、想放哪
    func aim(_ wants: String?) throws -> Aim? {
        var wants = wants
        for _ in 0..<50 {
            guard let asked = wants, !asked.isEmpty else { return nil }
            guard let row = try database.rows(Self.standing, [.text(asked)]).first else { return .words(asked) }
            if row[2] == .null { return row[0].text == Knowledge.Level.topic.rawValue && row[1] == .null ? .page(asked) : .tree(asked) }
            wants = row[3].text ?? row[1].text ?? row[4].text
        }
        return nil
    }

    static let standing = "SELECT kind, parent, gone_at, gone_to, wants FROM kb_nodes WHERE id = ?"

    /// 够条数的几页，和下面已经挂着别的页的，照开的先后；读一条时一起开的几页时刻一样，照它们排着的先后
    func ready() throws -> [String] {
        try database.rows(Self.readyPages, [.integer(Int64(Self.grown))]).compactMap { $0[0].text }
    }

    static let readyPages = """
        SELECT n.id FROM kb_nodes n WHERE n.kind = 'topic' AND n.parent IS NULL AND n.gone_at IS NULL AND (
          (SELECT COUNT(*) FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim
           WHERE f.parent = n.id AND f.gone_at IS NULL AND \(KnowledgeStore.live)) >= ?
          OR EXISTS (SELECT 1 FROM kb_nodes t WHERE t.parent = n.id AND t.kind = 'topic' AND t.gone_at IS NULL))
        ORDER BY n.created_at, n.position, n.id
        """

    /// 够得上树、又没地方放的几页，照最上面那一页收在一起
    func heaps() throws -> [Heap] {
        var found: [Heap] = [], places: [String: Int] = [:]
        for (index, page) in try ready().enumerated() {
            let end = try climb(from: page)
            if let at = places[end.top] { (found[at].latest, found[at].pages) = (index, found[at].pages + [page]) } else {
                places[end.top] = found.count
                found.append(.init(top: end.top, pages: [page], aim: end.aim, latest: index))
            }
        }
        return found
    }

    /// 从一页一层层往上走，到想放的地方不再是没上树的一页为止。绕成一圈的，照号最小的那一页算头
    private func climb(from page: String) throws -> (top: String, aim: Aim?) {
        var way = [page]
        while let at = way.last {
            let aim = try aim(try database.rows("SELECT wants FROM kb_nodes WHERE id = ?", [.text(at)]).first?[0].text)
            guard case .page(let next)? = aim else { return (at, aim) }
            if let from = way.firstIndex(of: next) { return (way[from...].min() ?? at, nil) }
            way.append(next)
        }
        return (page, nil)
    }
}
