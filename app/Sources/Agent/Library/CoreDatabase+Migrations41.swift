import Foundation

// 核心库的结构第 41 步起（CoreDatabase+Migrations.swift 把几段接起来）：新步骤只加在这一段的末尾，已经发出去的不改、不删。
// 这个文件快到 300 行时另开一段（CoreDatabase+Migrations<下一步的号>.swift），接在 CoreDatabase+Migrations.swift 里 migrations 的最后。
extension CoreDatabase {
    static let steps41 = [
        // 待定第 150 张（2026-12-15 用户定）：不同的上一层下面可以有同名的子分类（「提示词 › 写作」「Skill › 写作」），同一层里照旧不重名。
        // 原来整张表名字不重（name 上的 UNIQUE），去不掉，只能照 SQLite 说的办法重建这张表：栏和先后照旧，编号照旧，连着它的几张表不动。
        // 这一步外键先关着跑（rebuildSteps）：开着时删旧表会连带删掉放进分类的记录。名字不重改由唯一索引管：同一个上一层（最上层算 0）里不重
        """
        CREATE TABLE categories_rebuilt (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          position INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          icon TEXT,
          parent_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
          note TEXT
        );
        INSERT INTO categories_rebuilt (id, name, position, created_at, icon, parent_id, note)
          SELECT id, name, position, created_at, icon, parent_id, note FROM categories;
        DROP TABLE categories;
        ALTER TABLE categories_rebuilt RENAME TO categories;
        CREATE UNIQUE INDEX categories_name_in_level ON categories(COALESCE(parent_id, 0), name);
        """,
        // 备份整理第 02 张：两台 Mac 往同一个位置写同一个资料库时分得清。每个备份位置记着看到哪一刻为止（seen_at，比它新、别的 Mac 写的就是另一台在写）、
        // 另一台叫什么、最新一份什么时候（other_name、other_at，有就停着清理等用户答）、这台换了新编号还没把自己写的几份改标过去（moving）
        """
        ALTER TABLE backup_destinations ADD COLUMN seen_at TEXT;
        ALTER TABLE backup_destinations ADD COLUMN other_name TEXT;
        ALTER TABLE backup_destinations ADD COLUMN other_at TEXT;
        ALTER TABLE backup_destinations ADD COLUMN moving INTEGER NOT NULL DEFAULT 0;
        """,
        // 公众号这条线第 08 张：图文（小绿书）有几张图，列表照它告诉窗口这一条照图文画；别的是空的。旧收藏开后台补列表信息时照样写
        """
        ALTER TABLE item_previews ADD COLUMN note_count INTEGER;
        """,
        // 小红书这条线第 06 张：视频笔记多长（秒），卡片右下角写；别的是空的
        """
        ALTER TABLE item_previews ADD COLUMN duration INTEGER;
        """,
        // Reddit这条线第 02 张：帖子在哪个版块（r/…），文章那一行作者后面写；别的是空的
        """
        ALTER TABLE item_previews ADD COLUMN place TEXT;
        """,
        // 电脑上的文件第 01 张：拖进来的文件原样拷在那一条收藏的文件夹里，这里记它叫什么、多大（认重复先比大小，一样大的才算校验值）。
        // PDF 几页列表要写，一起记着
        """
        CREATE TABLE local_files (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          name TEXT NOT NULL,
          bytes INTEGER NOT NULL,
          sha256 TEXT,
          pages INTEGER
        );
        CREATE INDEX local_files_by_bytes ON local_files(bytes);
        """,
        // 备份整理第 12 张：broken_at 哪天发现坏的（之后在应用里删了、改记成用户删的也还记着），老库里已有的本机异常照记下的时间补上；
        // 备份位置那一行里 time 是从哪一份取回，last_time 是最后在哪一份（从备份删除删到这儿），bad 是这个位置里存的都是坏了以后的（不从这儿取、删时一起删）
        """
        ALTER TABLE backup_differences ADD COLUMN broken_at TEXT;
        UPDATE backup_differences SET broken_at = at WHERE kind IN ('missing', 'damaged');
        ALTER TABLE backup_places ADD COLUMN last_time TEXT;
        ALTER TABLE backup_places ADD COLUMN bad INTEGER NOT NULL DEFAULT 0;
        """,
        // 知识库（v0.4.719，docs/adr/0022）：拆出来的条目、知识树、一回一回的改动。表多，另放一个文件；一样只加不改
        KnowledgeTables.step,
        // 知识库第 02 张（v0.4.722）：拆的队伍，一条收藏一行。todo 是还没拆的方向（照先后），report 是做成了什么、花了多少；
        // position 是排队先后（重来的排到最后）；why 是没成的原因，waits、until 是在等什么、知道的话等到几点
        """
        CREATE TABLE kb_jobs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          item INTEGER NOT NULL UNIQUE REFERENCES items(id) ON DELETE CASCADE,
          state TEXT NOT NULL,
          todo TEXT NOT NULL,
          stage TEXT,
          report TEXT NOT NULL,
          why TEXT,
          waits TEXT,
          until TEXT,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE INDEX kb_jobs_queue ON kb_jobs(state, position);
        """,
        // 知识库第 05 张（v0.4.724）：写成一页。一句说法写没写进正文：空着是还没轮到写，空字是写进去了，有字的是没写进去、写着为什么。
        // 照树上的说法写正文算另一种回（kb_turns.kind 是 write），不进「最近更新」。退回一回时，照着它写的正文一起退：
        // undone_by 是被哪一回退掉的，再退那一回，它们一起回来
        """
        ALTER TABLE kb_claims ADD COLUMN unused TEXT;
        CREATE INDEX kb_claims_unwritten ON kb_claims(facet) WHERE unused IS NULL AND gone_at IS NULL;
        ALTER TABLE kb_turns ADD COLUMN undone_by TEXT;
        CREATE INDEX kb_turns_undone_by ON kb_turns(undone_by) WHERE undone_by IS NOT NULL;
        """,
        // 知识库第 05 张（v0.4.727）：没归进知识树的条目、没写成正文的主题先放着，到时候自己再来一回（SettleStuck）。
        // what 是条目 e… 或主题 n…；seen 是没成时那一行的 updated_at，后来又变过的不算没成；tries 是连着几回没成，0 是用户自己停的；
        // again_at 空着的等用户点重试。一条收藏归进了哪几个主题，照它的条目从 kb_turns 里找
        """
        CREATE TABLE kb_stuck (
          what TEXT PRIMARY KEY,
          seen TEXT NOT NULL,
          tries INTEGER NOT NULL,
          again_at TEXT,
          why TEXT NOT NULL,
          at TEXT NOT NULL
        ) WITHOUT ROWID;
        CREATE INDEX kb_turns_by_entry ON kb_turns(entry) WHERE entry IS NOT NULL;
        """,
        // 知识库第 08 张（v0.4.745）：问 AI 花了多少的账本（KnowledgeSpending）。一天（资料库的时区）、哪种活（split 拆、settle 归进知识树）、哪个模型一行，
        // 问几回、发出去和收回来各多少字往上加；cost 是接口报的钱，一美元的百万分之几，没报过的空着
        """
        CREATE TABLE kb_spent (
          day TEXT NOT NULL,
          work TEXT NOT NULL,
          model TEXT NOT NULL,
          asks INTEGER NOT NULL,
          sent INTEGER NOT NULL,
          got INTEGER NOT NULL,
          cost INTEGER,
          PRIMARY KEY (day, work, model)
        ) WITHOUT ROWID;
        """,
        // 图片页第 02 张（v0.4.758）：图片、GitHub 各有自己的一套分类。source 写是哪个来源那一套，原来的都是共用的，空着。
        // 不重名改成同一套、同一层里不重名：两套里可以同名
        """
        ALTER TABLE categories ADD COLUMN source TEXT;
        DROP INDEX categories_name_in_level;
        CREATE UNIQUE INDEX categories_name_in_level ON categories(COALESCE(source, ''), COALESCE(parent_id, 0), name);
        """,
        // GitHub这条线第 05 张（v0.4.766）：手机发来的 GitHub 项目 himind 自己去收，没收成的写着为什么，等用户点「重试」；空着的是还排着
        """
        ALTER TABLE wechat_pending ADD COLUMN problem TEXT;
        """,
        // GitHub这条线第 07 张（v0.4.768）：点过星的项目（GitHubStars/StarRecords，几种 state 写在那里），看见过就一直记着；
        // 名字不分大小写。item_previews 的 likes_now 是后来问到的星数、likes_at 是哪回问的：likes 是存下那会儿的，照原始数据重写时跟着回去
        """
        CREATE TABLE github_stars (
          name TEXT PRIMARY KEY COLLATE NOCASE,
          repo_id TEXT,
          starred_at TEXT,
          seen_at TEXT NOT NULL,
          state TEXT NOT NULL,
          old INTEGER NOT NULL DEFAULT 0,
          again INTEGER NOT NULL DEFAULT 0,
          problem TEXT,
          failed_at TEXT
        ) WITHOUT ROWID;
        CREATE INDEX github_stars_by_repo ON github_stars(repo_id) WHERE repo_id IS NOT NULL;
        CREATE INDEX github_stars_by_state ON github_stars(state);
        ALTER TABLE item_previews ADD COLUMN likes_now INTEGER;
        ALTER TABLE item_previews ADD COLUMN likes_at TEXT;
        """,
        // GitHub这条线第 06 张（v0.4.771）：从 HiGitHub 搬来、还没有说明书的项目，取到划掉；problem 是为什么取不到
        """
        CREATE TABLE github_readmes (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          problem TEXT
        );
        """,
        // GitHub这条线第 08 张（v0.4.772）：等着 AI 写介绍的项目（GitHubIntros/IntroRecords），写好划掉。rank 小的先写；
        // problem 是上回为什么没写成，again_at 是什么时候自己再来，没写的等用户点重试
        """
        CREATE TABLE github_intros (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          rank INTEGER NOT NULL,
          tries INTEGER NOT NULL,
          again_at TEXT,
          problem TEXT
        );
        """,
        // GitHub这条线第 09 张（v0.4.777）：正在重做的封面（GitHubCovers/CoverRecords），画好划掉。sent_at、model、task 是发出去的时间、
        // 发给哪个模型、接口给的任务号，后台重开照它接着等；problem 是为什么没画成
        """
        CREATE TABLE github_covers (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          asked_at TEXT NOT NULL,
          sent_at TEXT,
          model TEXT,
          task TEXT,
          problem TEXT
        );
        """,
        // GitHub这条线第 12 张（v0.4.803）：在窗口里贴的网址也进收件箱的名单。via 那一列建表时写死了只认 inbox、telegram，
        // 别的来路写在 came_from 里（via 照旧写 inbox），没写的照 via（WaitingRecords）
        """
        ALTER TABLE wechat_pending ADD COLUMN came_from TEXT;
        """,
        // GitHub这条线第 14 张（v0.4.805）：归档的项目。收法借废纸篓的（trashed_at 照写，到处都当它不在墙上），archived 另记它是归档的、
        // 为什么（user 用户归的，unstarred 在 GitHub 上取消了星标），不是归档的是 NULL。starred_by 是上回在谁的星标名单里看到它
        """
        ALTER TABLE items ADD COLUMN archived TEXT;
        ALTER TABLE github_stars ADD COLUMN starred_by TEXT;
        """,
        // GitHub这条线第 15 张（v0.4.806）：用途标签表，和 AI 另提的标签、分类（GitHubTags/TagRecords）。key 是认同一个用的写法
        // （不分大小写、全角半角，不管空格）；ignored 是用户忽略了的，留着，再提也不列
        """
        CREATE TABLE usage_tags (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          key TEXT NOT NULL UNIQUE,
          note TEXT NOT NULL,
          position INTEGER NOT NULL
        );
        CREATE TABLE github_proposals (
          id INTEGER PRIMARY KEY,
          kind TEXT NOT NULL,
          name TEXT NOT NULL,
          key TEXT NOT NULL,
          ignored INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          UNIQUE (kind, key)
        );
        CREATE TABLE github_proposal_items (
          proposal_id INTEGER NOT NULL REFERENCES github_proposals(id) ON DELETE CASCADE,
          item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          PRIMARY KEY (proposal_id, item_id)
        ) WITHOUT ROWID;
        """,
        // GitHub这条线第 16 张（v0.4.813）：正在重新整理的 GitHub 项目（GitHubRework/ReworkRecords，几种 state 写在那里），收起来时整份删掉。
        // position 是先后，sample 是先给用户看的那几个；answer 是整理好、还没换上的那一份，problem 是为什么没整理成
        """
        CREATE TABLE github_reworks (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          sample INTEGER NOT NULL,
          state TEXT NOT NULL,
          answer TEXT,
          problem TEXT
        );
        """,
        // GitHub这条线第 17 张（v0.4.814）：停用的分类，snapshot 是它原来的样子（ItemCategories.Snapshot，JSON），里面有谁不记
        """
        CREATE TABLE shelved_categories (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          shelved_at TEXT NOT NULL,
          snapshot TEXT NOT NULL
        );
        -- 跟着星标收的：什么时候收好的（同步记录照它写）；以前收的照头一回看见的时间
        ALTER TABLE github_stars ADD COLUMN settled_at TEXT;
        UPDATE github_stars SET settled_at = seen_at WHERE state = 'got';
        """,
        // 知识库第 07 张（v0.4.823）：用户标了「不给其他 AI 看」的收藏（ReaderGate 照它挡）。kb_items 跟着记一份：
        // 收藏彻底删掉以后，知识库里引自它的照样挡；同一条再收进来，也照原来的挡
        """
        ALTER TABLE items ADD COLUMN withheld INTEGER NOT NULL DEFAULT 0 CHECK (withheld IN (0, 1));
        CREATE INDEX items_withheld ON items(id) WHERE withheld = 1;
        ALTER TABLE kb_items ADD COLUMN withheld INTEGER NOT NULL DEFAULT 0 CHECK (withheld IN (0, 1));
        CREATE INDEX kb_items_withheld ON kb_items(id) WHERE withheld = 1;
        CREATE TRIGGER items_withheld_changed AFTER UPDATE OF withheld ON items BEGIN
          UPDATE kb_items SET withheld = new.withheld WHERE item_id = new.id;
        END;
        CREATE TRIGGER kb_items_enrolled AFTER INSERT ON kb_items WHEN new.item_id IS NOT NULL BEGIN
          UPDATE kb_items SET withheld = (SELECT withheld FROM items WHERE id = new.item_id) WHERE id = new.id;
        END;
        CREATE TRIGGER kb_items_withheld_back AFTER UPDATE OF item_id ON kb_items WHEN new.item_id IS NOT NULL AND new.withheld = 1 BEGIN
          UPDATE items SET withheld = 1 WHERE id = new.item_id;
        END;
        """,
        // 知识库第 11 张（v0.4.829）：查证下来，收藏里原来那句差在哪（fault：missing 有遗漏、wrong 有误、outdated 已过时，note 是一句话）；
        // 整个条目能信多少（verdict 短短一句、verdict_why 一两句话）。最后一行是给以前归过的记一笔：开资料库时有几句的标记要改
        // （KnowledgeStore.unproveOwnWord），改完划掉
        """
        ALTER TABLE kb_supports ADD COLUMN fault TEXT;
        ALTER TABLE kb_supports ADD COLUMN note TEXT;
        ALTER TABLE kb_entries ADD COLUMN verdict TEXT;
        ALTER TABLE kb_entries ADD COLUMN verdict_why TEXT;
        INSERT INTO settings (key, value) SELECT 'knowledge.own_word', 'waiting' WHERE EXISTS (SELECT 1 FROM kb_claims);
        """,
    ]
}
