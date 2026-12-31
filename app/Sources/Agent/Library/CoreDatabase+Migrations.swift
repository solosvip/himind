import Foundation

// 核心库的结构，一步一步加（CoreDatabase 的 migrate 照顺序走没走过的）：只在末尾加，已经发出去的不改、不删（CoreDatabaseTests 记着每一步的指纹）。
// 步骤按段放：这个文件是第 1～40 步，CoreDatabase+Migrations41.swift 是第 41～65 步、CoreDatabase+Migrations66.swift 是第 66～77 步
// （都已发出去，不再动），第 78 步起在 CoreDatabase+Migrations78.swift，新步骤加在那里的末尾；结构只会越加越多，分开放免得一个文件撞上行数线（待定第 160 张）。
extension CoreDatabase {
    static let migrations: [String] = steps01 + steps41 + steps66 + steps78 + steps90

    /// 第 1～40 步
    static let steps01 = [
        """
        CREATE TABLE items (
          id INTEGER PRIMARY KEY,
          source TEXT NOT NULL,          -- 来源，例如 x
          source_id TEXT NOT NULL,       -- 在平台上的编号（X 是对话第一条推文的编号）
          url TEXT NOT NULL,             -- 原文链接
          author_id TEXT NOT NULL,       -- 作者的账号编号（改名也不变，作者页按它合在一起）
          author_handle TEXT NOT NULL,   -- 保存时的 @名字（不带 @）
          published_at TEXT NOT NULL,    -- 发布时间，ISO 8601（UTC）
          saved_at TEXT NOT NULL,        -- 第一次保存的时间
          updated_at TEXT NOT NULL,      -- 原始数据最近一次变的时间（重新抓取）
          folder TEXT NOT NULL UNIQUE,   -- 文件夹相对资料库的路径，资料库挪到别处照样能用
          read_state TEXT NOT NULL DEFAULT 'unread',
          UNIQUE (source, source_id)
        );
        CREATE TABLE item_members (      -- 一条收藏里的每一份（X 是对话里每条推文），查「收过没有」时点哪条都算
          item_id INTEGER NOT NULL REFERENCES items(id),
          member_id TEXT NOT NULL,
          PRIMARY KEY (item_id, member_id)
        );
        CREATE INDEX item_members_by_member ON item_members(member_id);
        """,
        """
        CREATE TABLE files (               -- 每条收藏 图片/ 里的文件：从哪下载、存好没有（规格「收件与处理流水线」）
          item_id INTEGER NOT NULL REFERENCES items(id),
          name TEXT NOT NULL,              -- 图片/ 里的文件名，编号照 内容.md 里出现的顺序，例如 1.webp
          url TEXT NOT NULL,               -- 下载地址
          kind TEXT NOT NULL,              -- image 转成 WebP 存；clip 是 X 的动图（一小段 MP4），原样存
          listed INTEGER NOT NULL,         -- 1：列表里显示，要缩略图（缓存/缩略图/，丢了能重建）
          thumbnail INTEGER NOT NULL DEFAULT 0,  -- 1：缩略图做好了；缓存被清掉时全改回 0、重做
          state TEXT NOT NULL,             -- pending 待下载、done 存好了、failed 失败了
          error TEXT,                      -- 失败的原因，给人看的
          quality INTEGER,                 -- 存成 WebP 时用的质量：设置只影响之后新存的，旧的不重压
          updated_at TEXT NOT NULL,
          PRIMARY KEY (item_id, name)
        );
        CREATE INDEX files_by_state ON files(state);
        CREATE TABLE avatars (             -- 头像每人一份，存在 收藏/<来源>/.头像/<作者编号>.webp
          source TEXT NOT NULL,
          author_id TEXT NOT NULL,
          url TEXT NOT NULL,               -- 地址变了就是换了头像，重新下载、换掉旧的
          state TEXT NOT NULL,
          error TEXT,
          updated_at TEXT NOT NULL,
          PRIMARY KEY (source, author_id)
        );
        CREATE TABLE settings (            -- 设置，一项一行
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        );
        """,
        // 第 3 步不给以前存的补正文（补要照原始数据重算，SQL 做不了）：发出这一步时还没有哪个真资料库走过前两步，
        // 只有检查里的临时资料库（2026-11-10 核过用户的「文稿」里没有 himind资料库）。以后的步骤要动已有的行，就得照原始数据补
        """
        ALTER TABLE items ADD COLUMN lead TEXT NOT NULL DEFAULT '';  -- 列表里显示的正文（X 是第一条的全文，长文是标题），重新抓取时跟着更新
        CREATE INDEX items_by_saved ON items(saved_at);              -- 列表按保存时间排
        """,
        """
        ALTER TABLE items ADD COLUMN needs_completion INTEGER NOT NULL DEFAULT 0 CHECK (needs_completion IN (0, 1));
        """,
        """
        CREATE TABLE item_previews (          -- 适配器算好的作者显示名、配图编号和尺寸、互动数；开后台时补旧收藏
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          author_name TEXT NOT NULL,
          replies INTEGER, reposts INTEGER, likes INTEGER, views INTEGER
        );
        CREATE TABLE preview_media (          -- 第一条自己的配图，位置照 内容.md，最多四张
          item_id INTEGER NOT NULL REFERENCES item_previews(item_id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          kind TEXT NOT NULL,
          width INTEGER NOT NULL, height INTEGER NOT NULL,
          PRIMARY KEY (item_id, position)
        );
        CREATE INDEX items_by_author ON items(source, author_id);
        ALTER TABLE files ADD COLUMN thumbnail_version TEXT;  -- 每次重做缩略图换一个版本，列表地址随之变
        ALTER TABLE avatars ADD COLUMN version TEXT;          -- 头像换好以后才公开新版本
        """,
        """
        CREATE INDEX items_by_source_saved ON items(source, saved_at);
        """,
        // 第 12 张工单：阅读状态（第 1 步就有的 read_state：unread / read）和标星；按这两样筛、数未读用只收这一类的索引
        """
        ALTER TABLE items ADD COLUMN starred INTEGER NOT NULL DEFAULT 0 CHECK (starred IN (0, 1));
        CREATE INDEX items_unread ON items(source, saved_at) WHERE read_state = 'unread';
        CREATE INDEX items_starred ON items(source, saved_at) WHERE starred = 1;
        """,
        // 第 13 张工单：分类各来源共用一套、一个顺序（position 从 0 排），名字不重；一条可以在几个分类里。
        // 删分类、删收藏时它在哪些分类里跟着删（核心库开着 foreign_keys）
        """
        CREATE TABLE categories (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL UNIQUE,
          position INTEGER NOT NULL,
          created_at TEXT NOT NULL
        );
        CREATE TABLE item_categories (
          category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
          item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          added_at TEXT NOT NULL,
          PRIMARY KEY (category_id, item_id)
        ) WITHOUT ROWID;
        CREATE INDEX item_categories_by_item ON item_categories(item_id);
        """,
        // 第 14 张工单：作者按账号（author_id）记，名字跟着最近存的那条（不在这里另存）；现在只记置顶到侧栏的时间（没置顶是 NULL）。
        // 作者页按发布时间排，用来源＋作者＋发布时间的索引
        """
        CREATE TABLE authors (
          source TEXT NOT NULL,
          author_id TEXT NOT NULL,
          pinned_at TEXT,
          PRIMARY KEY (source, author_id)
        ) WITHOUT ROWID;
        CREATE INDEX items_by_author_published ON items(source, author_id, published_at);
        """,
        // 第 11 张工单：删除名单。删掉的评论只记哪个平台的哪条编号，不留内容；插件重新抓取时名单里的直接跳过
        """
        CREATE TABLE deleted_comments (
          source TEXT NOT NULL,
          comment_id TEXT NOT NULL,
          deleted_at TEXT NOT NULL,
          PRIMARY KEY (source, comment_id)
        ) WITHOUT ROWID;
        """,
        // 第 15 张工单：放进废纸篓的时间（不在废纸篓里是 NULL）；废纸篓里的另用一个只收它们的索引，按保存时间取一段。
        // 列表、时间轴、数第几条、侧栏的数字都不算废纸篓里的：原来那几个索引换成只收不在废纸篓里的，
        // 数的时候光看索引就够，不用一行行回表看在不在废纸篓里（十万条时数一次从三十多毫秒涨到一百六十多，ListScaleTests 拦下的）
        """
        ALTER TABLE items ADD COLUMN trashed_at TEXT;
        CREATE INDEX items_trashed ON items(source, saved_at) WHERE trashed_at IS NOT NULL;
        DROP INDEX items_by_saved;
        CREATE INDEX items_by_saved ON items(saved_at) WHERE trashed_at IS NULL;
        DROP INDEX items_by_source_saved;
        CREATE INDEX items_by_source_saved ON items(source, saved_at) WHERE trashed_at IS NULL;
        DROP INDEX items_unread;
        CREATE INDEX items_unread ON items(source, saved_at) WHERE read_state = 'unread' AND trashed_at IS NULL;
        DROP INDEX items_starred;
        CREATE INDEX items_starred ON items(source, saved_at) WHERE starred = 1 AND trashed_at IS NULL;
        DROP INDEX items_by_author_published;
        CREATE INDEX items_by_author_published ON items(source, author_id, published_at) WHERE trashed_at IS NULL;
        """,
        // 第 18 张工单：关键词搜索（ItemSearch）。每条收藏一段要搜的字，两份全文索引不另存原文；收藏删掉时要搜的字跟着删，两份索引也跟着删。
        // 以前存的开后台时照原始数据补（Library+Search）
        """
        CREATE TABLE item_search (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          body TEXT NOT NULL,             -- 要搜的字：适配器从原文里挑的
          version INTEGER NOT NULL        -- 照第几版的挑法算的（ItemSearch.version）
        );
        CREATE VIRTUAL TABLE search_tri USING fts5(body, content='', contentless_delete=1, tokenize='trigram case_sensitive 0');
        CREATE VIRTUAL TABLE search_uni USING fts5(body, content='', contentless_delete=1, tokenize='unicode61');
        CREATE VIRTUAL TABLE search_tri_vocab USING fts5vocab(search_tri, 'row');
        CREATE VIRTUAL TABLE search_uni_vocab USING fts5vocab(search_uni, 'row');
        CREATE TRIGGER item_search_gone AFTER DELETE ON item_search BEGIN
          DELETE FROM search_tri WHERE rowid = old.item_id;
          DELETE FROM search_uni WHERE rowid = old.item_id;
        END;
        """,
        // 第 23 张工单：翻译。第一条翻过了，列表显示它的译文（长文是标题的译文）；没翻过是 NULL。译文本身在收藏文件夹的 .译文.json 里
        """
        ALTER TABLE items ADD COLUMN lead_translated TEXT;
        """,
        // 第 27 张工单：备份目的地（BackupRecords）。备份密码、账号不在这里，在钥匙串里；这张表跟着数据库进备份，换新 Mac 还原以后目的地还在
        """
        CREATE TABLE backup_destinations (
          id TEXT PRIMARY KEY,             -- 随机编号
          kind TEXT NOT NULL,              -- folder 外接硬盘或本机文件夹（以后 sftp、s3）
          name TEXT NOT NULL,              -- 设置里怎么称呼它
          location TEXT NOT NULL UNIQUE,   -- 备份在哪：文件夹是那份备份的完整路径
          added_at TEXT NOT NULL,          -- 排在第几个照它
          last_at TEXT,                    -- 上次备份完（成没成都算）
          last_result TEXT,                -- ok、partial（有些文件读不到）、failed
          last_message TEXT,               -- 给人看的一句
          last_added INTEGER,              -- 上次传了多少字节、新增和变了的文件几个
          last_files INTEGER,
          last_ok_at TEXT                  -- 上次成功的时间（几天没成功要提醒，第 29 张）
        );
        """,
        // 第 28 张工单：服务器、对象存储的目的地在哪（BackupAPI.Server、BackupAPI.Bucket 的 JSON；文件夹的是 NULL）。服务器密码、对象存储的钥匙不在这里，在钥匙串里
        """
        ALTER TABLE backup_destinations ADD COLUMN config TEXT;
        """,
        // 第 29 张工单：自动备份要的。tried_at 上次真去备份了（外接硬盘没连上那回不算；没成的隔一会儿再试照它算），
        // pruned_at 上次清过期旧版本（每周一回），warned_at 上次通知「好久没备份成了」（一回只通知一次）
        """
        ALTER TABLE backup_destinations ADD COLUMN tried_at TEXT;
        ALTER TABLE backup_destinations ADD COLUMN pruned_at TEXT;
        ALTER TABLE backup_destinations ADD COLUMN warned_at TEXT;
        """,
        // 第 30 张工单：恢复演练（每月一回）。drilled_at 上回做完的时间，drill_ok 通过没有（1、0），drill_files 还原了几个文件来对，
        // drill_message 没通过时说为什么，drill_warned_at 上回通知「恢复演练没通过」（一回只通知一次）
        """
        ALTER TABLE backup_destinations ADD COLUMN drilled_at TEXT;
        ALTER TABLE backup_destinations ADD COLUMN drill_ok INTEGER;
        ALTER TABLE backup_destinations ADD COLUMN drill_files INTEGER;
        ALTER TABLE backup_destinations ADD COLUMN drill_message TEXT;
        ALTER TABLE backup_destinations ADD COLUMN drill_warned_at TEXT;
        """,
        // 媒体下载第 01 张：files.state 多两种——remote 不下载、只记原地址，gone 原网站已经拿不到了（avatars.state 多 remote：导入时先不下）。
        // preview 是不下载时列表里显示的原网站地址（图片小一档、动图的静态图），没有就用 url
        """
        ALTER TABLE files ADD COLUMN preview TEXT;
        """,
        // 媒体下载第 03 张：files.kind 多一种 video（存在 视频/）。variant 是视频存着（没下的是要下）的那一档、用户另挑过才有（url 照旧是自动下的那档、拿它认文件，
        // 重新抓取时不会把用户挑的那份当成不要了）；pick 是用户刚挑、还没下好的那一档，pick_error 是它没下成的原因（下好以前原来那份照旧放、内容.md 照旧，
        // 下好了 variant 换成它）；estimate 是视频按时长和码率估的大小，「要补多少」照它算
        """
        ALTER TABLE files ADD COLUMN variant TEXT;
        ALTER TABLE files ADD COLUMN estimate INTEGER;
        ALTER TABLE files ADD COLUMN pick TEXT;
        ALTER TABLE files ADD COLUMN pick_error TEXT;
        """,
        // 视频转文字第 01 张：排着（queued）、在转（running）、没转成（failed）的视频，照 rowid 的先后转；permille 转到千分之几，error 没转成的原因
        """
        CREATE TABLE transcriptions (item INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE, video TEXT NOT NULL,
          state TEXT NOT NULL, permille INTEGER NOT NULL DEFAULT 0, error TEXT, PRIMARY KEY (item, video));
        """,
        // 视频转文字第 05 张：这一行在做哪一步，speech 转文字、tidy 转好以后用 AI 模型整理（TranscribeRecords.Step）
        "ALTER TABLE transcriptions ADD COLUMN step TEXT NOT NULL DEFAULT 'speech';",
        // 第 1 段第 42 张：每个来源每 15 分钟存了几条（ItemSlots），不算废纸篓里的；slot 是保存时间从 1970 年起第几个 15 分钟（UTC，只看到秒）。
        // 以前存的这一步照收藏一次算出来；之后收藏表上的四个触发器在新存、放进移出废纸篓、彻底删除、合并时跟着改，不靠代码记得改
        """
        CREATE TABLE item_slots (
          slot INTEGER NOT NULL,
          source TEXT NOT NULL,
          count INTEGER NOT NULL,
          PRIMARY KEY (slot, source)
        ) WITHOUT ROWID;
        INSERT INTO item_slots (slot, source, count)
          SELECT CAST(strftime('%s', saved_at) AS INTEGER) / 900, source, COUNT(*) FROM items WHERE trashed_at IS NULL GROUP BY 1, 2;
        CREATE TRIGGER item_slots_add AFTER INSERT ON items WHEN new.trashed_at IS NULL BEGIN
          INSERT INTO item_slots (slot, source, count) VALUES (CAST(strftime('%s', new.saved_at) AS INTEGER) / 900, new.source, 1)
            ON CONFLICT (slot, source) DO UPDATE SET count = count + 1;
        END;
        CREATE TRIGGER item_slots_remove AFTER DELETE ON items WHEN old.trashed_at IS NULL BEGIN
          UPDATE item_slots SET count = count - 1 WHERE slot = CAST(strftime('%s', old.saved_at) AS INTEGER) / 900 AND source = old.source;
        END;
        CREATE TRIGGER item_slots_leave AFTER UPDATE OF saved_at, source, trashed_at ON items WHEN old.trashed_at IS NULL BEGIN
          UPDATE item_slots SET count = count - 1 WHERE slot = CAST(strftime('%s', old.saved_at) AS INTEGER) / 900 AND source = old.source;
        END;
        CREATE TRIGGER item_slots_enter AFTER UPDATE OF saved_at, source, trashed_at ON items WHEN new.trashed_at IS NULL BEGIN
          INSERT INTO item_slots (slot, source, count) VALUES (CAST(strftime('%s', new.saved_at) AS INTEGER) / 900, new.source, 1)
            ON CONFLICT (slot, source) DO UPDATE SET count = count + 1;
        END;
        """,
        // 本地模型统一管理第 03 张：在转的视频因为内存不够两个本地模型一起跑、排着等谁做完（内存统筹 MemoryGate；那个模型干活时叫什么，「建索引」）
        "ALTER TABLE transcriptions ADD COLUMN waiting TEXT;",
        // 本地模型统一管理第 02 张：在转的视频先等本机模型照新的版本单补装库（1 是在等）
        "ALTER TABLE transcriptions ADD COLUMN updating INTEGER NOT NULL DEFAULT 0;",
        // 备份整理第 01 张：备份打上资料库编号的标签以前，这个备份位置已经备份成过，那里没有编号的几份等着认领（1 是等着；新加的位置没有可认的）
        """
        ALTER TABLE backup_destinations ADD COLUMN unclaimed INTEGER NOT NULL DEFAULT 0;
        UPDATE backup_destinations SET unclaimed = 1 WHERE last_ok_at IS NOT NULL;
        """,
        // 下载与导出第 02 张：single 是用户单独下载的（1 是，设置里整批删时默认跳过），poster 是视频封面（不算进「几张图片」）。
        // 以前存的：另挑过清晰度的算单独下载；编号正好在视频前一个的图是它的封面（X 的封面一直记在视频前面）
        """
        ALTER TABLE files ADD COLUMN single INTEGER NOT NULL DEFAULT 0;
        ALTER TABLE files ADD COLUMN poster INTEGER NOT NULL DEFAULT 0;
        UPDATE files SET single = 1 WHERE pick IS NOT NULL OR (variant IS NOT NULL AND state = 'done');
        UPDATE files SET poster = 1 WHERE kind = 'image' AND EXISTS (
          SELECT 1 FROM files AS video WHERE video.item_id = files.item_id AND video.kind = 'video' AND CAST(video.name AS INTEGER) = CAST(files.name AS INTEGER) + 1);
        """,
        // 备份整理第 03 张：备份和本机哪里不一样（BackupDifferences）。一个文件一行，file 是收藏文件夹里的「图片/1.webp」，整条收藏的是空的；
        // 同一个名字重排编号后可能先后是两张图，所以连下载地址一起认。触发器：用户删掉已下载的（存好 → 只记地址）当场记一行，又存好了当场去掉。
        // backup_places 的 time 是那一份的时间、照 restic 写的原样（改标签、重写以后编号会变，时间不变）；compared 是上回比到哪一份
        """
        ALTER TABLE backup_destinations ADD COLUMN compared TEXT;
        ALTER TABLE backup_destinations ADD COLUMN compared_at TEXT;
        CREATE TABLE backup_differences (
          id INTEGER PRIMARY KEY,
          folder TEXT NOT NULL,
          file TEXT NOT NULL,
          url TEXT NOT NULL DEFAULT '',
          kind TEXT NOT NULL CHECK (kind IN ('gone', 'purged', 'missing', 'damaged')),
          bytes INTEGER,
          at TEXT NOT NULL,
          record TEXT,
          UNIQUE (folder, file, url)
        );
        CREATE TABLE backup_places (
          difference INTEGER NOT NULL REFERENCES backup_differences(id) ON DELETE CASCADE,
          destination TEXT NOT NULL REFERENCES backup_destinations(id) ON DELETE CASCADE,
          time TEXT NOT NULL,
          PRIMARY KEY (difference, destination)
        ) WITHOUT ROWID;
        CREATE INDEX backup_places_by_time ON backup_places(destination, time);
        CREATE TABLE backup_kept (
          destination TEXT NOT NULL REFERENCES backup_destinations(id) ON DELETE CASCADE,
          time TEXT NOT NULL,
          owned INTEGER NOT NULL,
          PRIMARY KEY (destination, time)
        ) WITHOUT ROWID;
        CREATE TRIGGER backup_differences_removed AFTER UPDATE OF state ON files
          WHEN old.state = 'done' AND new.state IN ('remote', 'gone', 'failed') AND EXISTS (SELECT 1 FROM backup_destinations) BEGIN
          INSERT INTO backup_differences (folder, file, url, kind, at)
            SELECT folder, CASE new.kind WHEN 'video' THEN '视频/' ELSE '图片/' END || new.name, new.url, 'gone', new.updated_at FROM items WHERE id = new.item_id
            ON CONFLICT (folder, file, url) DO UPDATE SET kind = 'gone', at = excluded.at;
        END;
        CREATE TRIGGER backup_differences_stored AFTER UPDATE OF state, variant ON files
          WHEN new.state = 'done' AND (old.state != 'done' OR old.variant IS NOT new.variant) BEGIN
          DELETE FROM backup_differences WHERE folder = (SELECT folder FROM items WHERE id = new.item_id) AND url = new.url
            AND substr(file, 1, 3) = CASE new.kind WHEN 'video' THEN '视频/' ELSE '图片/' END;
        END;
        """,
        // 备份整理第 05 张：每一处用户怎么定的（restore 恢复到本机、keep 只留在备份，空的是还没定）、没做成的原因。
        // 定好以后又在 himind 里删一回（异常的改成用户删的），以前定的不算数
        """
        ALTER TABLE backup_differences ADD COLUMN decision TEXT;
        ALTER TABLE backup_differences ADD COLUMN problem TEXT;
        CREATE INDEX backup_differences_by_decision ON backup_differences(decision);
        DROP TRIGGER backup_differences_removed;
        CREATE TRIGGER backup_differences_removed AFTER UPDATE OF state ON files
          WHEN old.state = 'done' AND new.state IN ('remote', 'gone', 'failed') AND EXISTS (SELECT 1 FROM backup_destinations) BEGIN
          INSERT INTO backup_differences (folder, file, url, kind, at)
            SELECT folder, CASE new.kind WHEN 'video' THEN '视频/' ELSE '图片/' END || new.name, new.url, 'gone', new.updated_at FROM items WHERE id = new.item_id
            ON CONFLICT (folder, file, url) DO UPDATE SET kind = 'gone', at = excluded.at, decision = NULL, problem = NULL;
        END;
        """,
        // 备份整理第 06 张：选了从备份删除的什么时候删；在哪个位置里已经删到一半（撤不了了）；上回从那里删除的结果
        """
        ALTER TABLE backup_differences ADD COLUMN due TEXT;
        ALTER TABLE backup_places ADD COLUMN erasing INTEGER NOT NULL DEFAULT 0;
        CREATE INDEX backup_places_erasing ON backup_places(erasing) WHERE erasing = 1;
        ALTER TABLE backup_destinations ADD COLUMN erased_at TEXT;
        ALTER TABLE backup_destinations ADD COLUMN erased_files INTEGER;
        ALTER TABLE backup_destinations ADD COLUMN erased_bytes INTEGER;
        """,
        // 公众号这条线第 02 张：文章的摘要（列表那一行标题下面那两行）；推文没有，空着
        """
        ALTER TABLE item_previews ADD COLUMN summary TEXT;
        """,
        // 公众号这条线第 09 张：还没存的公众号文章，手机发来的链接一篇一行，插件存下那一篇就划掉（WechatPendingRecords）
        """
        CREATE TABLE wechat_pending (
          url TEXT PRIMARY KEY,          -- 只留认文章那几项的地址（WechatLink.url），在 Chrome 里打开的就是它
          article TEXT,                  -- 文章编号：长链接自己带着；短链接要打开才知道，划掉时记上
          received_at TEXT NOT NULL,
          via TEXT NOT NULL CHECK (via IN ('inbox', 'telegram')),
          file TEXT,                     -- 收件箱里那个小文件的名字，存下以后删掉它；Telegram 发来的没有
          saved_at TEXT                  -- 存下的时间，空的是还没存。存了不删这一行：短链接再发来时照它认出存过了
        ) WITHOUT ROWID;
        CREATE INDEX wechat_pending_by_article ON wechat_pending(article) WHERE article IS NOT NULL;
        CREATE INDEX wechat_pending_by_file ON wechat_pending(file) WHERE file IS NOT NULL;
        """,
        // 待定第 32 张：分类自己挑的图标（工具/分类图标名单.tsv 里的名字）；空的是照名字自动配（网页现算，不存）
        """
        ALTER TABLE categories ADD COLUMN icon TEXT;
        """,
        // 备份整理第 08 张：本机异常哪天发过系统通知，空的是还没说（同一批只说一回）。记在每一处上，不记「说到第几行」：
        // 编号会重用（删掉最大那一行以后，下一行拿回同一个号），记编号会漏说
        """
        ALTER TABLE backup_differences ADD COLUMN told_at TEXT;
        """,
        // 快速决策和技能第 09 张：分类在哪个分类下面，空的是最上层；最多这一层（ItemCategories 守着）。
        // 上一层没有了，子分类升到最上层
        """
        ALTER TABLE categories ADD COLUMN parent_id INTEGER REFERENCES categories(id) ON DELETE SET NULL;
        """,
        // 公众号这条线第 09 张的收件箱：用户把哪条移出了收件箱（空的是没移出）；还不支持的网站的链接悄悄记着，哪天支持了再存（KeptLinkRecords）。
        // wechat_pending 的 file 从这一版起不再写：himind 读过的小文件当场就删（2026-12-14 用户定）
        """
        ALTER TABLE wechat_pending ADD COLUMN removed_at TEXT;
        CREATE TABLE kept_links (
          url TEXT PRIMARY KEY,
          received_at TEXT NOT NULL
        ) WITHOUT ROWID;
        """,
        // 快速决策和技能第 12 张：AI 自动放分类（FilingRecords）。item_categories 不动，谁放的另记：ai_filings 里有的是 AI 放的，没有的都是用户放的
        """
        CREATE TABLE ai_filings (
          category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
          item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          model TEXT NOT NULL,           -- 哪个模型放的
          filed_at TEXT NOT NULL,
          PRIMARY KEY (category_id, item_id)
        ) WITHOUT ROWID;
        CREATE INDEX ai_filings_by_item ON ai_filings(item_id);
        CREATE TABLE filing_refusals (
          category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
          item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          refused_at TEXT NOT NULL,      -- 用户把它从这个分类移出去的时间：AI 不再放回去
          PRIMARY KEY (category_id, item_id)
        ) WITHOUT ROWID;
        CREATE INDEX filing_refusals_by_item ON filing_refusals(item_id);
        CREATE TABLE filing_queue (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          due TEXT,                      -- 什么时候问；空的、写着 problem 的是一直没问通，等用户点重试；空的、没写的是还没有字可看
          attempts INTEGER NOT NULL DEFAULT 0,
          problem TEXT                   -- 上回没问通的原因
        );
        CREATE TABLE filing_judgements (
          id INTEGER PRIMARY KEY,
          item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          model TEXT NOT NULL,
          judged_at TEXT NOT NULL,
          material TEXT NOT NULL,        -- 给它看的文字的指纹：内容没变就不再问
          chances TEXT NOT NULL          -- 分类编号 → 「是」的概率，没答的是 null（JSON）
        );
        CREATE INDEX filing_judgements_by_item ON filing_judgements(item_id);
        """,
        // 快速决策和技能第 05 张：分类说明，收什么、不收什么，自动放分类时一起给 AI 看；空的是没写
        """
        ALTER TABLE categories ADD COLUMN note TEXT;
        """,
        // 快速决策和技能第 14 张：为什么收（ReasonRecords）。先放七个（2026-12-14 用户定），以后用户自己加、改、删。
        // 编号不重用（AUTOINCREMENT）：判断记录里记着问过哪几个编号，重用了新加的那个会被当成问过了
        """
        CREATE TABLE reasons (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE,
          position INTEGER NOT NULL
        );
        INSERT INTO reasons (name, position) VALUES
          ('写作参考', 1), ('照着做', 2), ('好工具', 3), ('长知识', 4), ('选题灵感', 5), ('好看', 6), ('有共鸣', 7);
        CREATE TABLE item_reasons (
          reason_id INTEGER NOT NULL REFERENCES reasons(id) ON DELETE CASCADE,
          item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          added_at TEXT NOT NULL,
          PRIMARY KEY (reason_id, item_id)
        ) WITHOUT ROWID;
        CREATE INDEX item_reasons_by_item ON item_reasons(item_id);
        CREATE TABLE reason_touches (
          item_id INTEGER PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
          touched_at TEXT NOT NULL       -- 用户加过、去掉过它的原因：AI 不再改
        );
        ALTER TABLE filing_judgements ADD COLUMN reasons TEXT;  -- 原因编号 → 「是」的概率（JSON）；这回没问原因的空着
        """,
        // 快速决策和技能第 15 张：新建分类以后在「尚未归类」里找一遍（FindRecords），用户点了「查找」才找。一个分类一行，分类删掉跟着没了
        """
        CREATE TABLE category_finds (
          category_id INTEGER PRIMARY KEY REFERENCES categories(id) ON DELETE CASCADE,
          state TEXT NOT NULL,              -- offered 等用户点；finding 在找；stopped 停下了；done 找完了；closed 用户点了 ×
          offered_at TEXT NOT NULL,
          until_item INTEGER,               -- 点「查找」那会儿最大的收藏编号：以后新存的归自动放分类问
          cursor INTEGER NOT NULL DEFAULT 0,  -- 问到哪一条（收藏编号）了：停下再找、后台重开都接着问
          asked INTEGER NOT NULL DEFAULT 0,   -- 这一轮看过几条（没字可看、跳过的也算）
          total INTEGER NOT NULL DEFAULT 0,   -- 这一轮一共要看几条
          problem TEXT                      -- 没问通停下的原因
        ) WITHOUT ROWID;
        """,
        // 公众号这条线第 17 张：拿不全的推文也进收件箱，名单记一列哪个来源（以前的都是公众号）。
        // 已有的「待补全」（只有链接的半截推文）搬过去：链接记进收件箱，那一条放进废纸篓（不删；以后存下整条时从废纸篓拿回来补全）
        """
        ALTER TABLE wechat_pending ADD COLUMN source TEXT NOT NULL DEFAULT 'wechat';
        INSERT OR IGNORE INTO wechat_pending (url, article, received_at, via, source)
          SELECT url, source_id, saved_at, 'inbox', 'x' FROM items WHERE source = 'x' AND needs_completion = 1 AND trashed_at IS NULL;
        UPDATE items SET trashed_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
          WHERE source = 'x' AND needs_completion = 1 AND trashed_at IS NULL;
        """,
    ]

    /// 要先关外键才能跑的几步（照 migrations 的下标）：重建一张别的表连着的表，外键开着时删旧表会连带删掉连着它的行。
    /// 跑完核对一遍外键（foreign_key_check），对不上就整步撤回
    static let rebuildSteps: Set<Int> = [40, 74, 77]
}
