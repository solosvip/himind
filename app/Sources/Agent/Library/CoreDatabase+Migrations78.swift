import Foundation

// 核心库的结构第 78 步起（CoreDatabase+Migrations.swift 把几段接起来）：新步骤只加在这一段的末尾，已经发出去的不改、不删。
// 这个文件快到 300 行时另开一段（CoreDatabase+Migrations<下一步的号>.swift），接在 CoreDatabase+Migrations.swift 里 migrations 的最后。
extension CoreDatabase {
    static let steps78 = [
        // 知识库第 33 张（docs/adr/0030）：知识树记成三张表。东西照旧是 kb_nodes，添「是什么」（what：只写认它用的、不会变的）和别的叫法（kb_aliases）；
        // 说法 kb_claims 一行一件事；放在哪一页的哪一面挪到 kb_places，一条说法能放好几页；谁说的、哪句原话记在 kb_sources，直接连到收藏。
        // - kb_claims：holds 什么情况下算数；since、until 从哪天到哪天，dated 是哪种日子（happened 发生、published 发布）；
        //   state 还算不算数（current 算、unsure 说不准、ended 不算了、changed 改成别的、wrong 说错了），became 换成了哪一条，because 为什么；
        //   whole 是不是整份留着的（一首诗、一张表）。个人看法照旧是 kind 写 opinion
        // - kb_places：说法本身是单独拿出来也看得懂的整句；short 是在这一页上写的短句，label 是行首的小名字，event 是时间线上写的那一句（回头不想知道
        //   是哪天的空着），一条放两页各有各的；unused 是那一页的正文写没写进它（原来在说法上）；mine 里的 place 是用户放在这儿的
        // - kb_sources：saying 是从条目里来的那一句，直接从收藏读出来的没有；text 是他当时怎么说的，who 是谁说的，speaker 是那个人的一页，
        //   day 是哪天说的；relation、fault、note 照旧
        // - kb_aliases：key 是比名字用的那份（去掉空格、大小写）；said 是有没有哪份材料这么叫过它，没有的是 AI 自己知道的
        // 旧的两张原样另存一份（_before），不连着别的表，谁也不再读写。外键先关着跑（rebuildSteps）。
        // 最后一行：以前那些「一回」里记着的是旧表的样子，开资料库时换成新的（KnowledgeStore.retable），换完划掉
        """
        ALTER TABLE kb_nodes ADD COLUMN what TEXT;
        CREATE TABLE kb_aliases (
          id TEXT PRIMARY KEY,
          topic TEXT NOT NULL REFERENCES kb_nodes(id),
          name TEXT NOT NULL,
          key TEXT NOT NULL,
          item INTEGER REFERENCES kb_items(id),
          said INTEGER NOT NULL,
          gone_at TEXT
        );
        CREATE INDEX kb_aliases_by_topic ON kb_aliases(topic);
        CREATE INDEX kb_aliases_by_key ON kb_aliases(key) WHERE gone_at IS NULL;

        CREATE TABLE kb_claims_before AS SELECT * FROM kb_claims ORDER BY rowid;
        CREATE TABLE kb_supports_before AS SELECT * FROM kb_supports ORDER BY rowid;

        CREATE TABLE kb_places (
          id TEXT PRIMARY KEY,
          claim TEXT NOT NULL REFERENCES kb_claims(id),
          facet TEXT NOT NULL REFERENCES kb_nodes(id),
          position INTEGER NOT NULL,
          label TEXT,
          short TEXT,
          event TEXT,
          unused TEXT,
          mine TEXT,
          gone_at TEXT
        );
        INSERT INTO kb_places (id, claim, facet, position, unused, mine)
          SELECT 'k' || substr(id, 2), id, facet, position, unused,
            CASE WHEN json_extract(mine, '$.place') IS NOT NULL THEN json_object('place', json_extract(mine, '$.place')) END
          FROM kb_claims ORDER BY rowid;
        CREATE INDEX kb_places_by_facet ON kb_places(facet, position);
        CREATE INDEX kb_places_by_claim ON kb_places(claim);
        CREATE INDEX kb_places_unwritten ON kb_places(facet) WHERE unused IS NULL AND gone_at IS NULL;

        CREATE TABLE kb_sources (
          id TEXT PRIMARY KEY,
          claim TEXT NOT NULL REFERENCES kb_claims(id),
          item INTEGER NOT NULL REFERENCES kb_items(id),
          saying TEXT UNIQUE REFERENCES kb_sayings(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          text TEXT NOT NULL,
          quotes TEXT NOT NULL,
          origin TEXT,
          who TEXT,
          speaker TEXT REFERENCES kb_nodes(id),
          day TEXT,
          relation TEXT NOT NULL,
          fault TEXT,
          note TEXT,
          at TEXT NOT NULL
        );
        INSERT INTO kb_sources (id, claim, item, saying, position, text, quotes, origin, who, relation, fault, note, at)
          SELECT 'q' || substr(s.id, 2), u.claim, e.item, s.id,
            ROW_NUMBER() OVER (PARTITION BY u.claim ORDER BY u.at, e.made_at, s.position, s.id) - 1,
            s.text, s.quotes, s.origin, s.who, u.relation, u.fault, u.note, u.at
          FROM kb_supports u JOIN kb_sayings s ON s.id = u.saying JOIN kb_entries e ON e.id = s.entry ORDER BY u.rowid;
        CREATE INDEX kb_sources_by_claim ON kb_sources(claim, position);
        CREATE INDEX kb_sources_by_item ON kb_sources(item);
        CREATE INDEX kb_sources_by_speaker ON kb_sources(speaker) WHERE speaker IS NOT NULL;

        CREATE TABLE kb_claims_rebuilt (
          id TEXT PRIMARY KEY,
          text TEXT NOT NULL,
          kind TEXT NOT NULL,
          mark TEXT NOT NULL,
          why TEXT NOT NULL,
          checked TEXT NOT NULL,
          holds TEXT,
          since TEXT,
          until TEXT,
          dated TEXT,
          state TEXT NOT NULL DEFAULT 'current' CHECK (state IN ('current', 'unsure', 'ended', 'changed', 'wrong')),
          became TEXT REFERENCES kb_claims(id),
          because TEXT,
          whole INTEGER NOT NULL DEFAULT 0 CHECK (whole IN (0, 1)),
          mine TEXT,
          updated_at TEXT NOT NULL,
          gone_at TEXT
        );
        INSERT INTO kb_claims_rebuilt (id, text, kind, mark, why, checked, mine, updated_at, gone_at)
          SELECT id, text, kind, mark, why, checked, mine, updated_at, gone_at FROM kb_claims ORDER BY rowid;
        DROP TABLE kb_supports;
        DROP TABLE kb_claims;
        ALTER TABLE kb_claims_rebuilt RENAME TO kb_claims;
        CREATE INDEX kb_claims_became ON kb_claims(became) WHERE became IS NOT NULL;
        INSERT INTO settings (key, value) SELECT 'knowledge.tables', 'waiting'
          WHERE EXISTS (SELECT 1 FROM kb_changes WHERE tab IN ('kb_claims', 'kb_supports'));
        """,
        // 助手第 02 张（docs/adr/0029）：和助手说过的话。一段聊天（closed_at 空着的是现在这段，最多一段）、里面用户说的一句和它的答、每句问了 AI 几回。
        // gist 是更早那些话压成的要点，管到 gist_through 那一句；原话一直留着。place 是说的时候正看着哪一页、哪一条、选中了什么，写成一句话。
        // 一回里 line_id 空着的是压要点；said 是它回的单子原样，did 是交过去的材料怎么来的（JSON，AssistantHands.Did）；cost 是接口报的钱，一美元的百万分之几，没报的空着
        """
        CREATE TABLE assistant_talks (
          id INTEGER PRIMARY KEY,
          began_at TEXT NOT NULL,
          closed_at TEXT,
          gist TEXT,
          gist_through INTEGER NOT NULL DEFAULT 0
        );
        CREATE UNIQUE INDEX assistant_talks_current ON assistant_talks((closed_at IS NULL)) WHERE closed_at IS NULL;
        CREATE TABLE assistant_lines (
          id INTEGER PRIMARY KEY,
          talk_id INTEGER NOT NULL REFERENCES assistant_talks(id) ON DELETE CASCADE,
          said TEXT NOT NULL,
          place TEXT,
          asked_at TEXT NOT NULL,
          state TEXT NOT NULL CHECK (state IN ('running', 'done', 'stopped', 'failed')),
          answer TEXT NOT NULL DEFAULT '',
          problem TEXT,
          ended_at TEXT
        );
        CREATE INDEX assistant_lines_by_talk ON assistant_lines(talk_id, id);
        CREATE TABLE assistant_rounds (
          id INTEGER PRIMARY KEY,
          talk_id INTEGER NOT NULL REFERENCES assistant_talks(id) ON DELETE CASCADE,
          line_id INTEGER REFERENCES assistant_lines(id) ON DELETE CASCADE,
          model TEXT NOT NULL,
          asked_at TEXT NOT NULL,
          sent INTEGER NOT NULL,
          got INTEGER NOT NULL,
          milliseconds INTEGER NOT NULL,
          cost INTEGER,
          said TEXT,
          did TEXT,
          problem TEXT
        );
        CREATE INDEX assistant_rounds_by_line ON assistant_rounds(line_id);
        CREATE INDEX assistant_rounds_by_talk ON assistant_rounds(talk_id);
        """,
        // 知识库第 15 张：每存一条，自己读一遍，写进知识树（Library+Study）。
        // - kb_turns.item：这一回是读哪条收藏来的（归条目的那几回照旧写 entry）
        // - kb_nodes：wants 是 AI 说它归在哪下面（别的页的号，或者大类几个字），够三条了照它上树；maybe 是可能和哪一页是同一样（别的页的号）
        // - kb_studied：读过的收藏，一条一行。seen 是读的那一刻收藏是什么时候改的（items.updated_at），unheard 是那时候几段视频还没有文字：
        //   后来有了，再读一遍；outcome 是 read 写了、nothing 读了没有要记的、skipped 没有字可读，没问 AI；turn 是写进树的那一回；
        //   report 是丢了哪几条、问了几回花了多少（JSON，Library.StudyReport）
        """
        ALTER TABLE kb_turns ADD COLUMN item INTEGER REFERENCES kb_items(id);
        CREATE INDEX kb_turns_by_item ON kb_turns(item) WHERE item IS NOT NULL;
        ALTER TABLE kb_nodes ADD COLUMN wants TEXT;
        ALTER TABLE kb_nodes ADD COLUMN maybe TEXT;
        CREATE INDEX kb_nodes_by_wants ON kb_nodes(wants) WHERE wants IS NOT NULL;
        CREATE TABLE kb_studied (
          item INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          seen TEXT NOT NULL,
          unheard INTEGER NOT NULL DEFAULT 0,
          outcome TEXT NOT NULL CHECK (outcome IN ('read', 'nothing', 'skipped')),
          turn TEXT,
          at TEXT NOT NULL,
          report TEXT
        );
        """,
        // 知识库第 35 张：正文照表排，一行一件事，AI 只写最上面的「结论」这几样。
        // - kb_claims.turned_by：哪条收藏一来，这一句就不算数了、说不准了；用户自己定过的那句不动，记的是哪条收藏有了新的说法
        // - kb_rewords：用户在 topic 这一页上改过一行，等着 AI 把整句和别的页上的短句改成一样的意思
        // - kb_tops：哪一页什么时候写过最上面那几样。verdict 是写完以后有没有「结论」（用不着的不写），claims 是那时候有几句。
        //   kb_nodes_alive：接着写哪一页，从还在的主题里挑
        """
        ALTER TABLE kb_claims ADD COLUMN turned_by INTEGER REFERENCES kb_items(id);
        CREATE INDEX kb_claims_turned_by ON kb_claims(turned_by) WHERE turned_by IS NOT NULL;
        CREATE TABLE kb_rewords (
          claim TEXT PRIMARY KEY REFERENCES kb_claims(id) ON DELETE CASCADE,
          topic TEXT NOT NULL REFERENCES kb_nodes(id) ON DELETE CASCADE
        ) WITHOUT ROWID;
        CREATE TABLE kb_tops (
          topic TEXT PRIMARY KEY REFERENCES kb_nodes(id) ON DELETE CASCADE,
          at TEXT NOT NULL,
          verdict INTEGER NOT NULL CHECK (verdict IN (0, 1)),
          claims INTEGER NOT NULL
        ) WITHOUT ROWID;
        CREATE INDEX kb_nodes_alive ON kb_nodes(kind, updated_at) WHERE gone_at IS NULL;
        """,
        // 助手第 06 张：助手写的报告，一份一行。号给过人（聊天里写着 [[r12]]），删了也不再用。line_id 是为聊天里哪一句写的；
        // body 是 MD 样子的正文，每句凭哪条收藏的哪句原话写在里面（ReportText）；sources 是交给模型的那几条当时的样子（JSON，ReportRecords.Source）：
        // 后来收藏删了，照它说是哪一条；file 是另存的 MD 在「报告」文件夹里的名字；trashed_at 是什么时候移到废纸篓的
        """
        CREATE TABLE assistant_reports (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          line_id INTEGER REFERENCES assistant_lines(id) ON DELETE SET NULL,
          title TEXT NOT NULL,
          asked TEXT NOT NULL,
          state TEXT NOT NULL CHECK (state IN ('writing', 'done', 'stopped', 'failed')),
          body TEXT NOT NULL DEFAULT '',
          sources TEXT NOT NULL,
          file TEXT,
          model TEXT NOT NULL,
          began_at TEXT NOT NULL,
          ended_at TEXT,
          problem TEXT,
          trashed_at TEXT
        );
        CREATE INDEX assistant_reports_by_line ON assistant_reports(line_id) WHERE line_id IS NOT NULL;
        """,
        // 知识库第 38 张：待归类里「可能是同一样」的两页，写明凭什么（kb_nodes.maybe 那一页的理由，AI 写的一句）
        """
        ALTER TABLE kb_nodes ADD COLUMN maybe_why TEXT;
        """,
        // 知识库第 39 张：自己读收藏花了多少、用户点了要读哪几条（Library+StudyDesk）。
        // - kb_spent.worth：用订阅里的额度问的，照接口价折合多少（一美元的百万分之几）。没有真收钱，不和 cost 加在一起
        // - kb_study_asked：补读以前的、存到知识库的小窗里勾了的，读完一条去掉一条
        """
        ALTER TABLE kb_spent ADD COLUMN worth INTEGER;
        CREATE TABLE kb_study_asked (
          item INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          at TEXT NOT NULL
        );
        CREATE INDEX kb_studied_unheard ON kb_studied(item) WHERE unheard > 0;
        CREATE INDEX kb_studied_by_time ON kb_studied(at);
        """,
        // 助手第 06 张：用户叫它改了报告的一段（ReportRecords.revise）。body、sources 是改以前的整份，撤的时候换回去；撤了的那一行只留着是哪一句改的
        """
        CREATE TABLE assistant_report_edits (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          report_id INTEGER NOT NULL REFERENCES assistant_reports(id) ON DELETE CASCADE,
          line_id INTEGER REFERENCES assistant_lines(id) ON DELETE SET NULL,
          body TEXT NOT NULL,
          sources TEXT NOT NULL,
          at TEXT NOT NULL,
          undone_at TEXT
        );
        CREATE INDEX assistant_report_edits_by_report ON assistant_report_edits(report_id);
        CREATE INDEX assistant_report_edits_by_line ON assistant_report_edits(line_id) WHERE line_id IS NOT NULL;
        """,
        // 助手第 07 张（docs/adr/0028）：助手改过的。用户说一句，改的算一批；一批里一处一行，照着原来的样子撤得回去，过几天、重开以后也一样。
        // - assistant_batches：kind 是 sort 归一遍类、change 点名改；total、seen 是归类的一共几条、看了几条；was 是开始时还有几条没分类、
        //   每一类几条（JSON，EditRecords.Was）
        // - assistant_changes：change 是改了什么、原来什么样（JSON，Edit），和拿不准的像哪几类；item_id 空着的是改分类自己；
        //   state 是 done 改了、undone 撤了、unsure 拿不准没动
        """
        CREATE TABLE assistant_batches (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          line_id INTEGER REFERENCES assistant_lines(id) ON DELETE SET NULL,
          kind TEXT NOT NULL,
          title TEXT NOT NULL,
          model TEXT NOT NULL,
          state TEXT NOT NULL CHECK (state IN ('running', 'done', 'stopped', 'failed')),
          total INTEGER NOT NULL DEFAULT 0,
          seen INTEGER NOT NULL DEFAULT 0,
          was TEXT,
          problem TEXT,
          began_at TEXT NOT NULL,
          ended_at TEXT
        );
        CREATE INDEX assistant_batches_by_line ON assistant_batches(line_id) WHERE line_id IS NOT NULL;
        CREATE TABLE assistant_changes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          batch_id INTEGER NOT NULL REFERENCES assistant_batches(id) ON DELETE CASCADE,
          item_id INTEGER REFERENCES items(id) ON DELETE CASCADE,
          change TEXT NOT NULL,
          why TEXT,
          state TEXT NOT NULL CHECK (state IN ('done', 'undone', 'unsure')),
          changed_at TEXT NOT NULL
        );
        CREATE INDEX assistant_changes_by_batch ON assistant_changes(batch_id, id);
        CREATE INDEX assistant_changes_by_item ON assistant_changes(item_id) WHERE item_id IS NOT NULL;
        """,
        // 助手第 07 张：用户指着改过的几处各写一句，一起交回去重做（EditRecords.Redo）。改在原来那一处上，不另开一批。
        // - assistant_lines.notes：这一句带着哪几处标注（JSON，EditNote）
        // - assistant_redos：change_id 是改的哪一处，noted_id 是他指着的那一处（跟着新建的分类没有）；was 是改以前什么样（JSON，空的是这回新加的一处），
        //   became 是改完以后那一处的 state；撤了、后来他自己又换过的写上 undone_at
        """
        ALTER TABLE assistant_lines ADD COLUMN notes TEXT;
        CREATE TABLE assistant_redos (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          change_id INTEGER NOT NULL REFERENCES assistant_changes(id) ON DELETE CASCADE,
          noted_id INTEGER REFERENCES assistant_changes(id) ON DELETE CASCADE,
          line_id INTEGER REFERENCES assistant_lines(id) ON DELETE SET NULL,
          note TEXT,
          was TEXT,
          became TEXT NOT NULL CHECK (became IN ('done', 'undone', 'unsure')),
          at TEXT NOT NULL,
          undone_at TEXT
        );
        CREATE INDEX assistant_redos_by_change ON assistant_redos(change_id);
        CREATE INDEX assistant_redos_by_noted ON assistant_redos(noted_id) WHERE noted_id IS NOT NULL;
        CREATE INDEX assistant_redos_by_line ON assistant_redos(line_id) WHERE line_id IS NOT NULL;
        """,
        // 助手第 09 张：每日检查。列的单子也是一批改动（assistant_batches 的 kind 是 check，没有哪一句叫它做），等他点的一处 state 记 undone；
        // declined_at 是他点了「不改」的时间：留着这一行，以后不再为它提
        """
        ALTER TABLE assistant_changes ADD COLUMN declined_at TEXT;
        CREATE INDEX assistant_changes_declined ON assistant_changes(item_id) WHERE declined_at IS NOT NULL;
        """,
        // 助手第 12、13 张：替他点的几样（docs/adr/0031）。state：waiting 备好了等他点，doing 在做，done、failed、declined 他点了取消，undone 撤了；
        // said 是单子原样，calls、back 是照着走的路、退回去走的路（JSON）；picked_at 是他点「执行」「取消」「撤销」的时间；
        // going 是带窗口去哪（JSON），这种没有路要走
        """
        CREATE TABLE assistant_deeds (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          line_id INTEGER NOT NULL REFERENCES assistant_lines(id) ON DELETE CASCADE,
          name TEXT NOT NULL,
          title TEXT NOT NULL,
          detail TEXT,
          state TEXT NOT NULL,
          said TEXT NOT NULL,
          calls TEXT NOT NULL DEFAULT '[]',
          back TEXT NOT NULL DEFAULT '[]',
          going TEXT,
          problem TEXT,
          made_at TEXT NOT NULL,
          picked_at TEXT,
          ended_at TEXT
        );
        CREATE INDEX assistant_deeds_by_line ON assistant_deeds(line_id);
        """,
    ]
}
