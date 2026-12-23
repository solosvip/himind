# 08 — ACP 那条路，加上 GitHub Copilot

Status: ready-for-agent（条款 2026-12-04 查过：允许；动手前有一处安全上的坑要先定怎么挡，见「条款和官方文档」）
Blocked by: 04
来源：规格 `.scratch/本机AI工具/spec.md`（2026-12-02 和用户定；Claude Code、Codex、Antigravity 的做法参考 histyle 客户端）

## 做什么（用户看得到的）
- 装了带官方 ACP 入口、条款允许的工具，打开设置就出现在列表里，能选来翻译、校对；第一家是 GitHub Copilot。

## 验收
- [x] 开工前核对 GitHub Copilot 的条款原文（桌面应用可以用它的登录那条），记进名单（2026-12-04，见下）
- [ ] himind 当客户端起它的 ACP 入口；握手时不声明能读写文件、能开终端；工作目录是空的临时文件夹；不给外接工具
- [ ] 它要任何权限一律拒绝；收它回的文字，收到这一轮结束为止
- [ ] 登录照握手时它报的说；没登录照它的说法提示
- [ ] 跟 -p 那条一样排队、超时、出错分类
- [ ] 检查用一个假的 ACP 助手：握手、回字、中途要权限（被拒）、卡住、没登录

## 说明
- 用户电脑上没装 Copilot，真程序这张只能用假的测；用户装上以后再真测。

## 条款和官方文档（2026-12-04 查，原文英文，照录）
**能不能接：能。**
- ACP 入口是官方给第三方接的：Copilot 命令行的更新说明写「This enables third-party tools, IDEs, and automation systems to integrate directly」
  （https://github.blog/changelog/2026-01-28-acp-support-in-copilot-cli-is-now-in-public-preview/ ）；
  ACP 说明页的用途里有「IDE integrations: Build Copilot support into any editor or development environment」「Custom frontends」
  （https://docs.github.com/en/copilot/reference/copilot-cli-reference/acp-server ）。还在公开预览：「ACP support in GitHub Copilot CLI is in public preview and subject to change.」
- 用用户自己在命令行里登录的账号：SDK 的登录说明里「signed-in user」那种（用 copilot 命令行登录时存下的凭据）适合
  「Desktop applications where users interact directly」，要 Copilot 订阅
  （https://docs.github.com/en/copilot/how-tos/copilot-sdk/auth/authenticate ）。himind 不读、不存它的凭据，由它自己的程序去用。
- 条款：「GitHub Terms for Additional Products and Features」里 Copilot 那一节没有自己的限制，个人用户照 GitHub 服务条款第 J 节
  （https://docs.github.com/en/site-policy/github-terms/github-terms-for-additional-products-and-features ）。
  服务条款和使用规范里相关的只有：一个登录只给一个人用；不许「excessive automated bulk activity」
  （https://docs.github.com/en/site-policy/acceptable-use-policies/github-acceptable-use-policies ）。
  himind 是用户自己点了翻译、校对才问，一次一条，不算批量自动；不接多人、不替别人登录。没有「不许经第三方软件用」的条款。

**动手前要先定怎么挡的坑**
- 有人报过：Copilot 命令行 0.0.372 在 ACP 模式下，读写文件、跑命令不来问 himind 要权限（不发 session/request_permission），自己就放行了
  （https://github.com/github/copilot-cli/issues/845 ，没核对后来修没修）。所以「它要权限一律拒绝」挡不住它。
- 官方给的办法是起它的时候限定工具：「--available-tools=TOOL ...」只许用列出来的、「--excluded-tools=TOOL ...」去掉列出来的，
  「A connecting client does not choose these values—whoever launches the server does.」（ACP 说明页）。还有 --disable-builtin-mcps、
  --no-custom-instructions、--model。能不能写成一个工具都不给、工具叫什么名字，说明页没列，要装上真程序看。
- 打算：照 Antigravity 那样两层都上——起它时用 --available-tools 只给空的（或 --excluded-tools 把读写文件、跑命令、上网的都去掉），外面再套沙箱
  （写一律挡、读只许它自己要的那几处）。这两样都得装上真的 Copilot 命令行才核对得了，用户电脑上没装，装不装要用户定。

