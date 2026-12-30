import Foundation

// 核心库的结构第 66 步起（CoreDatabase+Migrations.swift 把几段接起来）：新步骤只加在这一段的末尾，已经发出去的不改、不删。
// 这个文件快到 300 行时另开一段（CoreDatabase+Migrations<下一步的号>.swift），接在 CoreDatabase+Migrations.swift 里 migrations 的最后。
extension CoreDatabase {
    static let steps66 = [
        // 提示词第 01 张（docs/adr/0027）：从收藏里圈出来的提示词，一条自己存全，收藏彻底删掉时只断开连线。
        // - prompt_categories 三类各有一套分类，rest 是「其他」：都放不下的归它，改不了名、删不掉。note 是给模型看的，说明什么样的放这里
        // - prompts：slots、segments 是 JSON（PromptAPI 的 Span、Segment）；heard 是字从图里认、从视频里听来的；folder 是「提示词/」底下的文件夹名；
        //   source_id 是收藏在平台上的编号，删了又收进来的照它接回去；made_at 是圈出来的时间，「最近」照它算；edited 是用户改过哪几样（JSON），重来时不盖
        // - prompt_media：file 是在文件夹里的名字，还没下到电脑上的是空的，下好了补上；milliseconds 是视频多长
        // - prompt_jobs：要整理的收藏，一条一行，做完留着（它整理过了）。media_until 是等图片下好等到几点，progress 是长文问到哪了（PromptRun.Progress）
        """
        CREATE TABLE prompt_categories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL CHECK (kind IN ('image', 'video', 'text')),
          name TEXT NOT NULL,
          note TEXT,
          position INTEGER NOT NULL,
          rest INTEGER NOT NULL DEFAULT 0 CHECK (rest IN (0, 1)),
          UNIQUE (kind, name)
        );
        CREATE TABLE prompts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL CHECK (kind IN ('image', 'video', 'text')),
          category_id INTEGER NOT NULL REFERENCES prompt_categories(id),
          title TEXT NOT NULL,
          line TEXT,
          text TEXT NOT NULL,
          translation TEXT,
          model TEXT,
          refs INTEGER NOT NULL DEFAULT 0,
          slots TEXT NOT NULL,
          segments TEXT NOT NULL,
          heard TEXT CHECK (heard IN ('picture', 'video')),
          folder TEXT NOT NULL UNIQUE,
          item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
          position INTEGER NOT NULL,
          source TEXT NOT NULL,
          source_id TEXT NOT NULL,
          author TEXT NOT NULL,
          handle TEXT,
          url TEXT NOT NULL,
          published_at TEXT,
          made_at TEXT NOT NULL,
          made_by TEXT NOT NULL,
          starred_at TEXT,
          edited TEXT,
          withheld INTEGER NOT NULL DEFAULT 0 CHECK (withheld IN (0, 1))
        );
        CREATE INDEX prompts_by_item ON prompts(item_id);
        CREATE INDEX prompts_by_category ON prompts(category_id);
        CREATE INDEX prompts_left ON prompts(source, source_id) WHERE item_id IS NULL;
        CREATE TABLE prompt_media (
          prompt_id INTEGER NOT NULL REFERENCES prompts(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          role TEXT NOT NULL CHECK (role IN ('image', 'video', 'cover', 'reference')),
          url TEXT NOT NULL,
          file TEXT,
          width INTEGER,
          height INTEGER,
          milliseconds INTEGER,
          PRIMARY KEY (prompt_id, position)
        ) WITHOUT ROWID;
        CREATE INDEX prompt_media_waiting ON prompt_media(url) WHERE file IS NULL;
        CREATE TABLE prompt_jobs (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          rank INTEGER NOT NULL,
          state TEXT NOT NULL CHECK (state IN ('queued', 'done', 'failed')),
          asked_at TEXT NOT NULL,
          media_until TEXT,
          tries INTEGER NOT NULL DEFAULT 0,
          again_at TEXT,
          problem TEXT,
          progress TEXT,
          made INTEGER,
          missed INTEGER,
          none TEXT
        );
        CREATE INDEX prompt_jobs_waiting ON prompt_jobs(rank, asked_at) WHERE state = 'queued';
        -- 不给其他 AI 看：跟着收藏记一份，收藏删了照样挡，同一条再收进来也照原来的挡（和 kb_items 一样）
        CREATE TRIGGER items_withheld_prompts AFTER UPDATE OF withheld ON items BEGIN
          UPDATE prompts SET withheld = new.withheld WHERE item_id = new.id;
        END;
        CREATE TRIGGER prompts_enrolled AFTER INSERT ON prompts WHEN new.item_id IS NOT NULL BEGIN
          UPDATE prompts SET withheld = (SELECT withheld FROM items WHERE id = new.item_id) WHERE id = new.id;
        END;
        CREATE TRIGGER prompts_withheld_back AFTER UPDATE OF item_id ON prompts WHEN new.item_id IS NOT NULL AND new.withheld = 1 BEGIN
          UPDATE items SET withheld = 1 WHERE id = new.item_id;
        END;
        -- 彻底删掉了又收进来的同一条：提示词接回去，再整理时认得出是原来那几条
        CREATE TRIGGER items_prompts_left BEFORE DELETE ON items BEGIN
          UPDATE prompts SET source = old.source, source_id = old.source_id WHERE item_id = old.id;
        END;
        CREATE TRIGGER items_prompts_back AFTER INSERT ON items BEGIN
          UPDATE prompts SET item_id = new.id WHERE item_id IS NULL AND source = new.source AND source_id = new.source_id;
        END;
        INSERT INTO prompt_categories (kind, name, note, position, rest) VALUES
          ('image', '产品', '拍一样东西给人看：商品图、包装、拆开来的零件图', 1, 0),
          ('image', '食物', '吃的喝的', 2, 0),
          ('image', '微缩', '小人、小房子、盆景、沙盘一样的小世界', 3, 0),
          ('image', '插画', '画出来的：卡通、漫画、水彩、线稿', 4, 0),
          ('image', '创意', '妙在点子上：换了材质、合成一个、看着不可能的画面', 5, 0),
          ('image', '电影画面', '像从电影里截下来的一帧', 6, 0),
          ('image', '海报', '带着标题文字的宣传画、封面、菜单、贺卡', 7, 0),
          ('image', '信息图', '拿图讲清一件事：图解、流程、对比、地图', 8, 0),
          ('image', '人像', '主要拍一个人', 9, 0),
          ('image', '其他', NULL, 100, 1),
          ('video', '动作', '打斗、追逐、运动', 1, 0),
          ('video', '剧情', '有人物、有情节的一小段故事', 2, 0),
          ('video', '动画', '卡通、三维动画、黏土、定格', 3, 0),
          ('video', '灾难', '爆炸、坍塌、怪兽、末日', 4, 0),
          ('video', '运镜', '妙在镜头怎么走：一镜到底、穿越、环绕', 5, 0),
          ('video', '风景', '自然、城市，没有主角', 6, 0),
          ('video', '产品', '给一样东西拍的广告', 7, 0),
          ('video', '微缩', '小人国、盆景一样的小世界', 8, 0),
          ('video', '人群拼图', '很多人、很多格同时在一个画面里', 9, 0),
          ('video', '其他', NULL, 100, 1),
          ('text', '写作', '写文章、改文章、起标题、写文案', 1, 0),
          ('text', '翻译与阅读', '翻译、总结、拆解读到的东西', 2, 0),
          ('text', '思考', '帮人想清楚、做决定、学东西', 3, 0),
          ('text', '编程与设计', '写代码、做网页、画界面、给写代码的 AI 定规矩', 4, 0),
          ('text', '其他', NULL, 100, 1);
        """,
        // 提示词第 02 张：crop 是裁掉图自己带的整圈白边以后剩下的那一块，「左,上,宽,高」，照转正以后的原图数；没有白边的是空的
        "ALTER TABLE prompt_media ADD COLUMN crop TEXT;",
        // 提示词第 05 张：判断分类时多问的那一道，里面有没有能直接复制的提示词：「是」的概率。问了没答的写 null，这回没问的空着
        "ALTER TABLE filing_judgements ADD COLUMN prompt TEXT;",
        // 提示词第 06 张：用户什么时候把它移到废纸篓的；不在里面的空着。不自动清
        "ALTER TABLE prompts ADD COLUMN trashed_at TEXT;",
        // 知识库第 22 张：用户从一个主题的「相关资源」里移除的条目。条目还在知识库里，别的主题照旧列
        """
        CREATE TABLE kb_dropped (
          topic TEXT NOT NULL REFERENCES kb_nodes(id),
          entry TEXT NOT NULL REFERENCES kb_entries(id),
          at TEXT NOT NULL,
          PRIMARY KEY (topic, entry)
        ) WITHOUT ROWID;
        CREATE INDEX kb_dropped_by_entry ON kb_dropped(entry);
        """,
        // 提示词第 07 张：它在哪个合集里（一条收藏同一类有十条以上的收成一格），写合集的名字；不在的空着
        "ALTER TABLE prompts ADD COLUMN collection TEXT;",
        // 知识库第 25 张：选题写没写过，只由用户标。status 空着是未写，written 是已写，passed 是已过时；status_at 哪天标的，status_url 发出去的网址
        """
        ALTER TABLE kb_entries ADD COLUMN status TEXT;
        ALTER TABLE kb_entries ADD COLUMN status_at TEXT;
        ALTER TABLE kb_entries ADD COLUMN status_url TEXT;
        CREATE INDEX kb_entries_by_status ON kb_entries(direction, status, made_at DESC, id) WHERE aside_at IS NULL AND removed_at IS NULL;
        """,
        // 提示词第 08 张：中文的那份（PromptAPI.Chinese）：作者自己给的，或者翻好的；没有的空着
        "ALTER TABLE prompts ADD COLUMN chinese TEXT;",
        // 提示词第 12 张：said 是整理时模型说的那几样（JSON，PromptRecords.Said），这一步以前存的空着，那时放着的就是它说的；
        // tile 是从拼图里切出来的一格，「左,上,宽,高」，照转正以后的原图数，整张的空着；matched 是照第几版配法配过图，0 是还没有看图模型、只照先后配的，没配过的空着
        """
        ALTER TABLE prompts ADD COLUMN said TEXT;
        ALTER TABLE prompt_media ADD COLUMN tile TEXT;
        ALTER TABLE prompt_jobs ADD COLUMN matched INTEGER;
        """,
        // 提示词第 15 张：多一类「前端」（web）。kind 只许哪几类写在表上，改不了，只能照 SQLite 说的办法重建这两张表：编号照旧，连着它们的表不动。
        // 外键先关着跑（rebuildSteps）：开着时删旧表会连带删掉图和分类。收藏那边的三个触发器提到 prompts，先拿掉再照原样建；
        // 编号只增不重用，用到几号了（sqlite_sequence）也搬过来。「编程与设计」的说明没改过的，去掉「做网页、画界面」：那是前端的
        """
        DROP TRIGGER items_withheld_prompts;
        DROP TRIGGER items_prompts_left;
        DROP TRIGGER items_prompts_back;
        CREATE TABLE prompt_categories_rebuilt (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL CHECK (kind IN ('image', 'video', 'web', 'text')),
          name TEXT NOT NULL,
          note TEXT,
          position INTEGER NOT NULL,
          rest INTEGER NOT NULL DEFAULT 0 CHECK (rest IN (0, 1)),
          UNIQUE (kind, name)
        );
        INSERT INTO prompt_categories_rebuilt (id, kind, name, note, position, rest)
          SELECT id, kind, name, note, position, rest FROM prompt_categories;
        DELETE FROM sqlite_sequence WHERE name = 'prompt_categories_rebuilt';
        INSERT INTO sqlite_sequence (name, seq) SELECT 'prompt_categories_rebuilt', seq FROM sqlite_sequence WHERE name = 'prompt_categories';
        DROP TABLE prompt_categories;
        ALTER TABLE prompt_categories_rebuilt RENAME TO prompt_categories;
        CREATE TABLE prompts_rebuilt (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL CHECK (kind IN ('image', 'video', 'web', 'text')),
          category_id INTEGER NOT NULL REFERENCES prompt_categories(id),
          title TEXT NOT NULL,
          line TEXT,
          text TEXT NOT NULL,
          translation TEXT,
          model TEXT,
          refs INTEGER NOT NULL DEFAULT 0,
          slots TEXT NOT NULL,
          segments TEXT NOT NULL,
          heard TEXT CHECK (heard IN ('picture', 'video')),
          folder TEXT NOT NULL UNIQUE,
          item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
          position INTEGER NOT NULL,
          source TEXT NOT NULL,
          source_id TEXT NOT NULL,
          author TEXT NOT NULL,
          handle TEXT,
          url TEXT NOT NULL,
          published_at TEXT,
          made_at TEXT NOT NULL,
          made_by TEXT NOT NULL,
          starred_at TEXT,
          edited TEXT,
          withheld INTEGER NOT NULL DEFAULT 0 CHECK (withheld IN (0, 1)),
          trashed_at TEXT,
          collection TEXT,
          chinese TEXT,
          said TEXT
        );
        INSERT INTO prompts_rebuilt (id, kind, category_id, title, line, text, translation, model, refs, slots, segments, heard, folder, item_id, position,
            source, source_id, author, handle, url, published_at, made_at, made_by, starred_at, edited, withheld, trashed_at, collection, chinese, said)
          SELECT id, kind, category_id, title, line, text, translation, model, refs, slots, segments, heard, folder, item_id, position,
            source, source_id, author, handle, url, published_at, made_at, made_by, starred_at, edited, withheld, trashed_at, collection, chinese, said
          FROM prompts;
        DELETE FROM sqlite_sequence WHERE name = 'prompts_rebuilt';
        INSERT INTO sqlite_sequence (name, seq) SELECT 'prompts_rebuilt', seq FROM sqlite_sequence WHERE name = 'prompts';
        DROP TABLE prompts;
        ALTER TABLE prompts_rebuilt RENAME TO prompts;
        CREATE INDEX prompts_by_item ON prompts(item_id);
        CREATE INDEX prompts_by_category ON prompts(category_id);
        CREATE INDEX prompts_left ON prompts(source, source_id) WHERE item_id IS NULL;
        CREATE TRIGGER items_withheld_prompts AFTER UPDATE OF withheld ON items BEGIN
          UPDATE prompts SET withheld = new.withheld WHERE item_id = new.id;
        END;
        CREATE TRIGGER prompts_enrolled AFTER INSERT ON prompts WHEN new.item_id IS NOT NULL BEGIN
          UPDATE prompts SET withheld = (SELECT withheld FROM items WHERE id = new.item_id) WHERE id = new.id;
        END;
        CREATE TRIGGER prompts_withheld_back AFTER UPDATE OF item_id ON prompts WHEN new.item_id IS NOT NULL AND new.withheld = 1 BEGIN
          UPDATE items SET withheld = 1 WHERE id = new.item_id;
        END;
        CREATE TRIGGER items_prompts_left BEFORE DELETE ON items BEGIN
          UPDATE prompts SET source = old.source, source_id = old.source_id WHERE item_id = old.id;
        END;
        CREATE TRIGGER items_prompts_back AFTER INSERT ON items BEGIN
          UPDATE prompts SET item_id = new.id WHERE item_id IS NULL AND source = new.source AND source_id = new.source_id;
        END;
        INSERT INTO prompt_categories (kind, name, note, position, rest) VALUES
          ('web', '网页', '一整页给人看的：官网、落地页、作品集、个人主页', 1, 0),
          ('web', '三维', '能转着看、能走进去的三维场景、三维模型', 2, 0),
          ('web', '动效', '会动的画面、背景、转场，重在怎么动', 3, 0),
          ('web', '游戏', '能玩的小游戏', 4, 0),
          ('web', '界面', '应用的界面、后台、一个组件', 5, 0),
          ('web', '其他', NULL, 100, 1);
        UPDATE prompt_categories SET note = '写代码、改代码、审代码、写测试，给写代码的 AI、做设计的 AI 定规矩'
          WHERE kind = 'text' AND name = '编程与设计' AND note = '写代码、做网页、画界面、给写代码的 AI 定规矩';
        """,
        // 提示词第 16 张：做 prompt_id 这一条以前，要先用哪几条把图做出来，照先后；前几步自己还要更前面的，也排在里面。哪一头没了，这一行跟着没
        """
        CREATE TABLE prompt_steps (
          prompt_id INTEGER NOT NULL REFERENCES prompts(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          step_id INTEGER NOT NULL REFERENCES prompts(id) ON DELETE CASCADE,
          PRIMARY KEY (prompt_id, position)
        ) WITHOUT ROWID;
        CREATE INDEX prompt_steps_by_step ON prompt_steps(step_id);
        """,
        // 待定第 274 张、提示词第 19 张：有外文的收藏和提示词，后台自己翻到哪了（AutoTranslate/TranslateJobs）。一行是一条收藏或一条提示词；
        // idle 有外文没翻、也没排上（以前存的，关着时存的）。letters 是还有多少个字母没翻；touched 每重新抓取一回加一，翻的那会儿又来了新的认得出来
        """
        CREATE TABLE translate_jobs (
          id INTEGER PRIMARY KEY,
          item_id INTEGER UNIQUE REFERENCES items(id) ON DELETE CASCADE,
          prompt_id INTEGER UNIQUE REFERENCES prompts(id) ON DELETE CASCADE,
          state TEXT NOT NULL CHECK (state IN ('idle', 'queued', 'done', 'failed')),
          rank INTEGER NOT NULL DEFAULT 0,
          letters INTEGER NOT NULL,
          touched INTEGER NOT NULL DEFAULT 0,
          asked_at TEXT NOT NULL,
          tries INTEGER NOT NULL DEFAULT 0,
          again_at TEXT,
          problem TEXT,
          CHECK ((item_id IS NULL) <> (prompt_id IS NULL))
        );
        CREATE INDEX translate_jobs_by_state ON translate_jobs(state, rank, asked_at);
        """,
    ]
}
