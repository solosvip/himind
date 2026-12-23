import Foundation

// 知识库在核心库里的表（第 48 步，v0.4.677；为什么分三堆、树为什么放数据库、条目和说法为什么是两样，见 docs/adr/0021）。
// 已经发出去就不能改：要改结构，在 CoreDatabase+Migrations41.swift 末尾另加一步。
//
// 条目、说法、树上的每一行都经 KnowledgeTurn 写（KnowledgeTurn.swift）：一回一回记着改前的样子，整回能退。
// 有 mine 一栏的表：别的几栏一律是 AI 写的那份，用户改的只放 mine（{"title":"…"}），显示时有用户的用用户的。
// 两份分开放，AI 再写多少回也盖不到用户的；「换回 AI 写的」就是把 mine 里那一样拿掉。
enum KnowledgeTables {
    static let step = """
        -- 拆过的收藏。收藏还在时照 item_id 看它现在的样子；彻底删掉时下面的触发器把来历留在这里，条目和树照样说得出从哪来。
        -- views、saves：多少人看过、存了，拆的那一刻记的。checked：原话照哪一版全文对过；空的是原文动过，下回有人看到它时再对一遍。
        -- filed：拆出来的在收藏文件夹里也存了一份（.拆解.json，SplitFile），空的是又动过、还没重写
        CREATE TABLE kb_items (
          id INTEGER PRIMARY KEY,
          item_id INTEGER UNIQUE REFERENCES items(id) ON DELETE SET NULL,
          source TEXT NOT NULL,
          source_id TEXT NOT NULL,
          author TEXT NOT NULL,
          title TEXT NOT NULL,
          url TEXT NOT NULL,
          saved_at TEXT NOT NULL,
          views INTEGER,
          saves INTEGER,
          deleted_at TEXT,
          checked TEXT,
          filed INTEGER
        );
        CREATE INDEX kb_items_unfiled ON kb_items(id) WHERE filed IS NULL AND item_id IS NOT NULL;
        CREATE INDEX kb_items_identity ON kb_items(source, source_id);
        CREATE TRIGGER kb_items_leave BEFORE DELETE ON items BEGIN
          UPDATE kb_items SET item_id = NULL, source = old.source, source_id = old.source_id, url = old.url, saved_at = old.saved_at,
            title = COALESCE(old.lead_translated, old.lead),
            author = COALESCE((SELECT NULLIF(author_name, '') FROM item_previews WHERE item_id = old.id), old.author_handle),
            deleted_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now') WHERE item_id = old.id;
        END;
        CREATE TRIGGER kb_items_return AFTER INSERT ON items BEGIN
          UPDATE kb_items SET item_id = new.id, deleted_at = NULL, checked = NULL, filed = NULL
            WHERE id = (SELECT MIN(id) FROM kb_items WHERE item_id IS NULL AND source = new.source AND source_id = new.source_id);
        END;
        CREATE TRIGGER kb_items_changed AFTER UPDATE OF updated_at ON items BEGIN
          UPDATE kb_items SET checked = NULL WHERE item_id = new.id;
        END;

        -- 一条收藏照一个方向拆过一回；再拆就换成新的。none 是没有可拆的，一句为什么
        CREATE TABLE kb_splits (
          item INTEGER NOT NULL REFERENCES kb_items(id) ON DELETE CASCADE,
          direction TEXT NOT NULL,
          direction_version TEXT NOT NULL,
          text_version TEXT NOT NULL,
          model TEXT NOT NULL,
          at TEXT NOT NULL,
          none TEXT,
          PRIMARY KEY (item, direction)
        );

        -- 条目：拆出来的一份。aside_at：重拆以后没再出现、又没人用的收起来；removed_at：用户移出去的
        CREATE TABLE kb_entries (
          id TEXT PRIMARY KEY,
          item INTEGER NOT NULL REFERENCES kb_items(id),
          direction TEXT NOT NULL,
          position INTEGER NOT NULL,
          title TEXT NOT NULL,
          summary TEXT NOT NULL,
          stake TEXT,
          fields TEXT NOT NULL,
          body TEXT NOT NULL,
          media TEXT,
          quotes TEXT NOT NULL,
          direction_version TEXT NOT NULL,
          model TEXT NOT NULL,
          made_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          starred INTEGER NOT NULL DEFAULT 0,
          mine TEXT,
          aside_at TEXT,
          removed_at TEXT
        );
        CREATE INDEX kb_entries_by_direction ON kb_entries(direction, made_at DESC, id, direction_version) WHERE aside_at IS NULL AND removed_at IS NULL;
        CREATE INDEX kb_entries_by_item ON kb_entries(item);
        -- 条目照方向定的那一栏分在哪几组（「用途」写着「视频、图片」的两组都在）；移出去、收起来的不在这里
        CREATE TABLE kb_entry_groups (
          direction TEXT NOT NULL,
          name TEXT NOT NULL,
          entry TEXT NOT NULL REFERENCES kb_entries(id) ON DELETE CASCADE,
          PRIMARY KEY (direction, name, entry)
        ) WITHOUT ROWID;
        CREATE INDEX kb_entry_groups_by_entry ON kb_entry_groups(entry);

        -- 条目附带的说法：他说了什么，不判对错，永远留着。
        -- state：pending 等着沉淀、settled 长到树上了、waiting 在待归类、skipped 不上树（AI 定的写着 why）、aside 收起来了
        CREATE TABLE kb_sayings (
          id TEXT PRIMARY KEY,
          entry TEXT NOT NULL REFERENCES kb_entries(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          text TEXT NOT NULL,
          kind TEXT NOT NULL,
          origin TEXT,
          who TEXT,
          quotes TEXT NOT NULL,
          state TEXT NOT NULL,
          waiting TEXT,
          why TEXT
        );
        CREATE INDEX kb_sayings_by_entry ON kb_sayings(entry, position);
        CREATE INDEX kb_sayings_pending ON kb_sayings(entry) WHERE state = 'pending';
        CREATE INDEX kb_sayings_by_waiting ON kb_sayings(waiting) WHERE waiting IS NOT NULL;

        -- 树：主干 trunk、分支 branch、下级分支 twig、主题 topic、方面 facet。gone_at：不在树上了；gone_to：并进了哪一处（旧的号照它找过去）
        CREATE TABLE kb_nodes (
          id TEXT PRIMARY KEY,
          kind TEXT NOT NULL,
          parent TEXT REFERENCES kb_nodes(id),
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          line TEXT,
          takes TEXT,
          excludes TEXT,
          starred INTEGER NOT NULL DEFAULT 0,
          mine TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          gone_at TEXT,
          gone_to TEXT
        );
        CREATE INDEX kb_nodes_by_parent ON kb_nodes(parent, position);
        CREATE INDEX kb_nodes_gone_to ON kb_nodes(gone_to) WHERE gone_to IS NOT NULL;

        -- 树上的说法：所以是怎么回事。落在一面里，有标记，查证时翻过哪几处记在 checked
        CREATE TABLE kb_claims (
          id TEXT PRIMARY KEY,
          facet TEXT NOT NULL REFERENCES kb_nodes(id),
          position INTEGER NOT NULL,
          text TEXT NOT NULL,
          kind TEXT NOT NULL,
          mark TEXT NOT NULL,
          why TEXT NOT NULL,
          checked TEXT NOT NULL,
          mine TEXT,
          updated_at TEXT NOT NULL,
          gone_at TEXT
        );
        CREATE INDEX kb_claims_by_facet ON kb_claims(facet, position);
        -- 条目里的哪一句撑着树上的哪一句：一句只长在一处
        CREATE TABLE kb_supports (
          saying TEXT PRIMARY KEY REFERENCES kb_sayings(id) ON DELETE CASCADE,
          claim TEXT NOT NULL REFERENCES kb_claims(id),
          relation TEXT NOT NULL,
          at TEXT NOT NULL
        );
        CREATE INDEX kb_supports_by_claim ON kb_supports(claim);

        -- 主题的一页，一段一行：来了新的只重写动到的那几段。引了哪几句说法只写在字里（[^s…]），不另存一份
        CREATE TABLE kb_paragraphs (
          id TEXT PRIMARY KEY,
          topic TEXT NOT NULL REFERENCES kb_nodes(id),
          facet TEXT REFERENCES kb_nodes(id),
          position INTEGER NOT NULL,
          text TEXT NOT NULL,
          mine TEXT,
          stale INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL,
          gone_at TEXT
        );
        CREATE INDEX kb_paragraphs_by_topic ON kb_paragraphs(topic, position);
        CREATE INDEX kb_paragraphs_by_facet ON kb_paragraphs(facet) WHERE facet IS NOT NULL;
        CREATE INDEX kb_paragraphs_stale ON kb_paragraphs(topic) WHERE stale = 1;
        CREATE TABLE kb_gaps (
          id TEXT PRIMARY KEY,
          topic TEXT NOT NULL REFERENCES kb_nodes(id),
          position INTEGER NOT NULL,
          text TEXT NOT NULL,
          why TEXT NOT NULL,
          filled_at TEXT
        );
        CREATE INDEX kb_gaps_by_topic ON kb_gaps(topic, position);
        -- 两个主题有关：a 的号比 b 小，一对只记一行
        CREATE TABLE kb_related (
          a TEXT NOT NULL REFERENCES kb_nodes(id),
          b TEXT NOT NULL REFERENCES kb_nodes(id),
          why TEXT NOT NULL,
          hand TEXT NOT NULL,
          PRIMARY KEY (a, b)
        ) WITHOUT ROWID;
        CREATE INDEX kb_related_back ON kb_related(b);

        -- 待归类：讲同一件事、放不准的几句一格（claims），格子里是哪几句看 kb_sayings.waiting；AI 想添的主干另算一行（trunk），
        -- 等着它的几格用 trunk 指着它。done_at：处理过了，空了的也自己收掉；declined：用户说不添这根主干，以后不再提
        CREATE TABLE kb_waiting (
          id TEXT PRIMARY KEY,
          kind TEXT NOT NULL,
          name TEXT NOT NULL,
          why TEXT NOT NULL,
          near TEXT NOT NULL,
          takes TEXT,
          excludes TEXT,
          trunk TEXT REFERENCES kb_waiting(id),
          added_at TEXT NOT NULL,
          done_at TEXT,
          declined INTEGER NOT NULL DEFAULT 0
        );
        CREATE INDEX kb_waiting_for ON kb_waiting(trunk) WHERE trunk IS NOT NULL;
        CREATE INDEX kb_waiting_open ON kb_waiting(added_at DESC, id) WHERE done_at IS NULL;

        -- 一回一回：AI 沉淀一次、用户改一次各算一回，只添不改（退掉的记 undone_at）。
        -- kind：tree 动了树，写进「最近更新」；other 别的；undo 退回，undoes 是退了哪一回
        CREATE TABLE kb_turns (
          seq INTEGER PRIMARY KEY,
          id TEXT NOT NULL UNIQUE,
          at TEXT NOT NULL,
          hand TEXT NOT NULL,
          kind TEXT NOT NULL,
          entry TEXT,
          model TEXT,
          undoes TEXT,
          undone_at TEXT
        );
        CREATE INDEX kb_turns_shown ON kb_turns(seq DESC) WHERE kind = 'tree';
        -- 这一回动了哪一行：新添的 before 是空，拿掉的 after 是空；改了的只记改了的几栏。after 只记指纹，用来看后来又动过没有
        CREATE TABLE kb_changes (
          turn INTEGER NOT NULL REFERENCES kb_turns(seq) ON DELETE CASCADE,
          n INTEGER NOT NULL,
          tab TEXT NOT NULL,
          key TEXT NOT NULL,
          before TEXT,
          after TEXT,
          PRIMARY KEY (turn, n)
        ) WITHOUT ROWID;
        -- 这一回对哪个主题做了什么，更新记录照它写
        CREATE TABLE kb_did (
          turn INTEGER NOT NULL REFERENCES kb_turns(seq) ON DELETE CASCADE,
          n INTEGER NOT NULL,
          topic TEXT NOT NULL,
          what TEXT NOT NULL,
          text TEXT NOT NULL,
          PRIMARY KEY (turn, n)
        ) WITHOUT ROWID;
        CREATE INDEX kb_did_by_topic ON kb_did(topic, turn);
        """
}
