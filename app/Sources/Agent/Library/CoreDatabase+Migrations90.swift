import Foundation

// 核心库的结构第 90 步起（CoreDatabase+Migrations.swift 把几段接起来）：新步骤只加在这一段的末尾，已经发出去的不改、不删。
// 这个文件快到 300 行时另开一段（CoreDatabase+Migrations<下一步的号>.swift），接在 CoreDatabase+Migrations.swift 里 migrations 的最后。
extension CoreDatabase {
    static let steps90 = [
        // 助手第 15 张：上网搜到的、打开过的网页（docs/adr/0032），一个网址一个编号，答话和报告里写 w 加编号。搜到的只有标题，正文不存
        """
        CREATE TABLE assistant_pages (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          url TEXT NOT NULL UNIQUE,
          title TEXT NOT NULL,
          seen_at TEXT NOT NULL
        );
        """,
        // 知识库第 42 张（docs/adr/0033）：点「存到知识库」，助手想好了摆出来的一屏，和每一回整理的记录。
        // - assistant_forms：哪一句摆的、摆了什么（form）、想到了什么（plan）；filled_by 是哪一句把它交出来的，filled 是点了哪几样、写了什么；
        //   closed_at 有的不再等他点：交出来了，或者后来又来了一屏
        // - kb_keeps：整理过的一回，以后定整理的规矩只照它看。told 是什么内容，offered、passed 是给了哪几件、没选哪几件，picked 是记下的选择，said 是他写的原话，
        //   guides 是照了他自己写的哪几份整理办法，turn 是知识库的哪一回（没写的空着），edits 是改了哪几条收藏的原因和分类（KeepTurn.Relabel），seen 是给他看过哪几条；
        //   dropped_by 是在哪一回改动里删掉的这份记录：那一回撤了，它就回来
        // - kb_keep_pages：那一回写成的几页，各写成哪一种、没写进来的几条和为什么
        // - kb_nodes.shots：看中的是画面的，页上带着哪几条收藏的原图（kb_items 的编号）
        """
        CREATE TABLE assistant_forms (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          line_id INTEGER NOT NULL REFERENCES assistant_lines(id) ON DELETE CASCADE,
          form TEXT NOT NULL,
          plan TEXT NOT NULL,
          made_at TEXT NOT NULL,
          filled_by INTEGER REFERENCES assistant_lines(id) ON DELETE SET NULL,
          filled TEXT,
          closed_at TEXT
        );
        CREATE INDEX assistant_forms_by_line ON assistant_forms(line_id);
        CREATE INDEX assistant_forms_filled ON assistant_forms(filled_by) WHERE filled_by IS NOT NULL;
        CREATE TABLE kb_keeps (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          form_id INTEGER REFERENCES assistant_forms(id) ON DELETE SET NULL,
          line_id INTEGER REFERENCES assistant_lines(id) ON DELETE SET NULL,
          item INTEGER NOT NULL REFERENCES kb_items(id),
          at TEXT NOT NULL,
          told TEXT NOT NULL,
          offered TEXT NOT NULL,
          passed TEXT NOT NULL,
          picks TEXT NOT NULL,
          picked TEXT NOT NULL,
          said TEXT,
          guides TEXT NOT NULL,
          model TEXT NOT NULL,
          turn TEXT,
          edits TEXT NOT NULL,
          seen TEXT NOT NULL,
          undone_at TEXT,
          dropped_by TEXT
        );
        CREATE INDEX kb_keeps_by_line ON kb_keeps(line_id) WHERE line_id IS NOT NULL;
        CREATE INDEX kb_keeps_by_item ON kb_keeps(item);
        CREATE INDEX kb_keeps_dropped ON kb_keeps(dropped_by) WHERE dropped_by IS NOT NULL;
        CREATE TABLE kb_keep_pages (
          keep INTEGER NOT NULL REFERENCES kb_keeps(id) ON DELETE CASCADE,
          topic TEXT NOT NULL,
          makes TEXT NOT NULL,
          left TEXT NOT NULL,
          PRIMARY KEY (keep, topic)
        );
        CREATE INDEX kb_keep_pages_by_topic ON kb_keep_pages(topic);
        ALTER TABLE kb_nodes ADD COLUMN shots TEXT;
        """,
        // 图片文字第 01 张：等着认图里的字的收藏，一条一行（PictureJobs）。every 是新存的、没认过的都认；holds_until 以前它先不归类；
        // due 是什么时候接着认，只剩没认成的几张时空着；progress 是用户点的哪几张、没认成的和为什么（JSON）
        """
        CREATE TABLE picture_jobs (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          every INTEGER NOT NULL,
          holds_until TEXT,
          due TEXT,
          progress TEXT NOT NULL,
          queued_at TEXT NOT NULL
        );
        CREATE INDEX picture_jobs_due ON picture_jobs(due) WHERE due IS NOT NULL;
        """,
        // 知识库第 42 张（docs/adr/0034）：点「存到知识库」改成聊，不再摆一屏（assistant_forms 里只剩以前的）。
        // - keep_talks：一回聊的是哪几条收藏（items）、要补进或者已经写成的是哪一页（topic）；found 是头一回找到的沾边的几条、几页（KeepTalk.Found），后面不再找
        // - keep_talk_lines：聊天里哪几句属于它，各给了他哪几句可能回的话（replies）
        // - kb_claims.own：收藏里没有人这么说、AI 写这一页时自己补的一句是 1。它没有出处，收拾落单的说法时不算
        """
        CREATE TABLE keep_talks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          talk_id INTEGER NOT NULL REFERENCES assistant_talks(id) ON DELETE CASCADE,
          items TEXT NOT NULL,
          topic TEXT,
          found TEXT
        );
        CREATE TABLE keep_talk_lines (
          line_id INTEGER PRIMARY KEY REFERENCES assistant_lines(id) ON DELETE CASCADE,
          keep INTEGER NOT NULL REFERENCES keep_talks(id) ON DELETE CASCADE,
          replies TEXT NOT NULL
        );
        CREATE INDEX keep_talk_lines_by_keep ON keep_talk_lines(keep);
        ALTER TABLE kb_claims ADD COLUMN own INTEGER;
        """,
    ]
}
