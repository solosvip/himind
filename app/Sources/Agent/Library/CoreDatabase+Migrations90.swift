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
    ]
}
