# himind 和 Obsidian 切开，MD 用标准写法

himind 是独立的东西，不读、不写用户 Obsidian 里的库（原来的知识库、推特收藏、今日收集），也不拿 Obsidian 的写法当标准。himind 自己写出来的 MD——每条收藏的 `内容.md`、以后知识库的条目、导出时另存的 MD——一律用标准 Markdown（CommonMark，加上 GitHub 常用的表格、删除线、待办），不用 Obsidian 专有的写法（`[[双链]]`、`![[嵌入]]`、`> [!提示框]`）。导入旧推文从旧库的原始数据自己生成，不导旧服务写的 Obsidian 文件。2026-11-22 用户定：「一定要和 Obsidian 切割……我们是一个独立的东西，我们不要和它混在一起」「这个 MD 也是标准的 MD，不是 OB 的那个 MD」。

## Considered Options

- **直接读写 Obsidian 里原来的知识库**：否决。两边一个改了另一个就要跟，iCloud 同步还会出冲突副本；用户要的是 himind 自己一套。
- **照 Obsidian 的写法生成 MD，方便在 Obsidian 里看**：否决。标准 MD 在哪儿都能看，Obsidian 也认；专有写法换个地方就是一堆符号。

## Consequences

- 知识库（推特这条线第 18、19 张）照 himind 自己的一套定，不从 Obsidian 搬、不和它同步。
- 拖进 himind 的 MD 里 Obsidian 专有的写法不再另外排（界面原型第 08 张关掉）；排版模块现在已经认得的几样照旧，不特意拆掉，只是不再往这个方向加。
- `内容.md` 本来就是标准写法（图片写 `![](图片/1.webp)`），不用改。
