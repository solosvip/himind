import Foundation

// 旧的一条变了，靠着它才成立的当场一起改（知识库第 20 张）：它在的那几页整页，加上全库最像的几条，再问一回；改到的照样往下查。
// 改过的不再改，最多查三层：几条互相靠着的，不会来回转。和这一份直接说到的算同一回，一起撤。
extension Student {
    private static let rounds = 3
    /// 一条变了的，全库再找几条像的；几条一起变的，加起来最多这么多
    private static let alike = 20, alikeMost = 80

    /// 要它看的：草稿里第几条、第几页
    private struct Around {
        var claims: [Int]
        var pages: [Int]
    }

    func follow(_ source: Library.StudySource, _ quotes: QuoteFinder, _ read: inout Read) async throws {
        var seen: Set<Int> = []
        for _ in 0..<Self.rounds {
            let struck = read.draft.struck.filter { seen.insert($0).inserted }
            guard !struck.isEmpty else { return }
            let around = try await around(struck, &read.draft), draft = read.draft
            let heads = around.pages.map { "\(StudyDraft.pageCode($0)) \(SettleText.line(draft.pages[$0].name))：\(SettleText.line(draft.pages[$0].what))" }
            guard !around.claims.isEmpty || !around.pages.isEmpty else { return }
            let material = """
                # 刚变的
                \(Self.lines(struck.map(draft.turnedLine)))

                # 这次新写的
                \(Self.lines(draft.claims.indices.filter { draft.claims[$0].isNew && draft.claims[$0].isLive }.map(draft.line)))

                # 其他说法
                \(Self.lines(around.claims.map(draft.placedLine)))

                # 这几页最上面那句「是什么」
                \(Self.lines(heads))
                """
            let round = StudyCheck.Round.follow(claims: Set(around.claims), pages: Set(around.pages))
            guard let check = try await look(round, material, source, draft, quotes) else {
                return read.dropped.append("靠着变了的几条才成立的，这一回没有查成")
            }
            read.draft.take(check.kept, quotes, saved: source.saved, follows: true)
            read.dropped += check.dropped
        }
    }

    /// 这几条在的那几页整页，加上全库最像它们的。这三样不在里面：这次新写的、这一份刚说过照旧的，用户自己定过的
    private func around(_ struck: [Int], _ draft: inout StudyDraft) async throws -> Around {
        func home(_ at: Int) -> Int { draft.page(StudyDraft.pageCode(at)) ?? at }
        let on = Set(struck.flatMap { draft.claims[$0].spots }.compactMap { draft.page($0.page) })
        let ids = draft.pages.indices.filter { on.contains(home($0)) }.compactMap { draft.pages[$0].id }
        let gone = Set(draft.claims.filter { !$0.isLive }.map(\.said.id))
        let near = try await finder.claims(like: struck.map { draft.claims[$0].said.text }, each: Self.alike * 3, except: gone).ids
        let found = try await library.studyClaims(Array(near.prefix(min(Self.alike * struck.count, Self.alikeMost))))
        draft.show(try await library.knowledgeWhole(pages: ids, best: near))
        let rows = Set(draft.show(found.claims, names: found.pages))
        func isOn(_ at: Int) -> Bool { draft.claims[at].spots.contains { draft.page($0.page).map(on.contains) == true } }
        let free = draft.claims.indices.filter { draft.claims[$0].isLive && !draft.claims[$0].isNew && !draft.claims[$0].isKept && !draft.claims[$0].said.own }
        return Around(claims: free.filter(isOn) + free.filter { !isOn($0) && rows.contains($0) },
                      pages: on.sorted().filter { draft.pages[$0].id != nil && !draft.pages[$0].what.isEmpty })
    }
}
