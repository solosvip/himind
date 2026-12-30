import Foundation
import Testing
@testable import Agent

// 知识库里照一个号找东西的几句：得从那个号找起，不能把整张表翻一遍（系统自带的数据库会挑错索引）。
// 防：几万条时点开一个条目、一个主题要等好几秒
@Suite struct KnowledgeIndexTests {
    static let queries = [
        KnowledgeStore.uncheckedSQL(Library.entrySources),
        KnowledgeStore.uncheckedSQL(Library.topicSources),
        KnowledgeStore.uncheckedSQL(Library.itemSources),
        // 一条收藏的原文：长到树上的几句、先看哪一份；它拆出的每一句
        KnowledgeStore.grownSayings,
        KnowledgeStore.rankedEntries,
        KnowledgeStore.saidOfItem,
        KnowledgeStore.readOfItem,
        "SELECT id FROM kb_entries WHERE item = ? AND direction = ? ORDER BY aside_at IS NOT NULL, position, id",
        "SELECT id, text, quotes, state FROM kb_sayings WHERE entry = ? ORDER BY position, id",
        "SELECT id, text, kind, origin, who, quotes FROM kb_sayings WHERE entry = ? AND state = 'pending' ORDER BY position",
        "SELECT s.id FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry WHERE e.item = ? ORDER BY s.entry, s.position, s.id",
        "SELECT id FROM kb_items WHERE item_id = ?",
        // 树上还空着时，整个收藏头一条、末一条是哪天存的
        KnowledgeRiver.firstSaved,
        KnowledgeRiver.lastSaved,
        // 照主题、面、说法找，再看状态
        "SELECT id FROM kb_nodes WHERE parent = ? AND gone_at IS NULL ORDER BY position",
        """
        SELECT c.id FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
        WHERE p.facet = ? AND p.gone_at IS NULL ORDER BY p.position, c.id
        """,
        "SELECT id FROM kb_places WHERE claim = ? AND gone_at IS NULL ORDER BY rowid",
        "SELECT saying FROM kb_sources WHERE claim = ? ORDER BY position, id",
        "SELECT id FROM kb_sources WHERE saying = ?",
        "SELECT claim FROM kb_sources WHERE item = ?",
        "SELECT id FROM kb_aliases WHERE topic = ? ORDER BY rowid",
        "SELECT topic FROM kb_aliases WHERE key = ? AND gone_at IS NULL",
        "SELECT id FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL ORDER BY position, id",
        "SELECT id FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL",
        "SELECT id FROM kb_gaps WHERE topic = ? ORDER BY position, id",
        "SELECT a, b FROM kb_related WHERE a = ?1 OR b = ?1",
        // 找旧页：说法在哪几页、一页上有哪几条、各有哪几处出处
        KnowledgeStore.homes(2),
        KnowledgeStore.onPage,
        KnowledgeStore.voices(2),
        // 每存一条自己读一遍：接着读哪一条、别的活还排没排着它；一条说法是谁说的；想归在这一页下面的
        Library.studyAgain,
        Library.studyQueue,
        Library.studyAskedQueue,
        Library.studyLocal,
        Library.studyNew,
        Library.studyOthers,
        KnowledgeStore.voicesOfClaim,
        // 读收藏读到哪了：等着的、点了名的、没读成的几条，这个月读了几条
        Library.studyFresh,
        Library.studyAsked,
        Library.studyFailed,
        "SELECT COUNT(*) FROM kb_studied WHERE at >= ? AND outcome != 'skipped'",
        // 一页最上面的什么时候写、老页换排法
        Library.topQueue,
        Library.layOutQueue,
        KnowledgeLoose.readyPages,
        KnowledgeLoose.standing,
        KnowledgeTurn.followed,
        KnowledgeStore.maybes,
        "SELECT 1 FROM kb_sources WHERE claim = ? AND item = ?",
        "SELECT id FROM kb_turns WHERE item = ?",
        // 选题只列未写的、各几个
        """
        SELECT id FROM kb_entries e WHERE direction = ? AND e.aside_at IS NULL AND e.removed_at IS NULL AND e.status IS NULL
        ORDER BY e.made_at DESC, e.id LIMIT 50
        """,
        "SELECT direction, status, COUNT(*) FROM kb_entries WHERE direction IN (?, ?) AND aside_at IS NULL AND removed_at IS NULL GROUP BY direction, status",
        // 主题的相关资源：几个方向拆出来的全部条目；条目没了，移除过的记录跟着没
        KnowledgeStore.usefulEntries(3),
        "SELECT topic, entry FROM kb_dropped WHERE topic = ?1",
        "SELECT topic, entry FROM kb_dropped WHERE entry = ?1",
        "SELECT id FROM kb_sayings WHERE waiting = ?",
        "SELECT i.folder FROM kb_items k JOIN items i ON i.id = k.item_id WHERE k.filed IS NULL AND k.item_id IS NOT NULL",
        // 等着写的主题、主题里等着写的几面；退一回时跟着退的几回正文
        KnowledgeStore.unwrittenTopics,
        KnowledgeStore.unwrittenFacets,
        KnowledgeStore.laterTurns,
        "SELECT id FROM kb_turns WHERE id = ? OR undone_by = ?",
        "SELECT p.facet FROM kb_sources o JOIN kb_places p ON p.claim = o.claim AND p.gone_at IS NULL WHERE o.id = ? AND o.relation != 'same'",
        """
        SELECT 1 FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
        WHERE f.parent = ? AND f.gone_at IS NULL LIMIT 1
        """,
        "SELECT id, gone_at FROM kb_nodes WHERE parent = ? AND kind = 'facet' AND name = ? ORDER BY gone_at IS NOT NULL LIMIT 1",
        // 沉淀的队伍：接着写哪一页；一条收藏的几份、归进去的几个主题；进度窗口要的那几样
        KnowledgeStore.nextTopics,
        KnowledgeStore.settlingOfItems,
        Library.entryItem,
        Library.topicItem,
        Library.grownTopics,
        Library.settledTurns,
        Library.waitingSayings,
        Library.lastWriting,
    ]

    /// 只问打算怎么找，不往里写：几十句共用一个，不用一句开一个资料库
    private static let library = Result { try KnowledgeLibraryTests.library() }

    @Test("一句句问数据库打算怎么找：都照索引找，没有一句从头翻", arguments: queries) func byKey(sql: String) async throws {
        let plan = try await Self.library.get().withKnowledge { store in
            let asked = sql.contains("?1") ? 1 : sql.filter { $0 == "?" }.count
            return try store.database.rows("EXPLAIN QUERY PLAN " + sql, Array(repeating: .text("x"), count: asked)).compactMap { $0.last?.text }
        }
        // 「SCAN … USING INDEX」是照一个只装着要找的那几行的索引走（还没写进文件夹的那几条），「VIRTUAL TABLE」是把给它的那几个号拆开，都可以
        #expect(!plan.isEmpty && plan.allSatisfy { !$0.hasPrefix("SCAN") || $0.contains("USING") || $0.contains("VIRTUAL TABLE") }, "\(sql)：\(plan)")
    }
}
