# 06 — 接上 Antigravity

Status: done（后台接好了 v0.4.351；功能分配里能选 Antigravity、选它的哪个模型 v0.4.355）
Blocked by: 04
来源：规格 `.scratch/本机AI工具/spec.md`（2026-12-02 和用户定；Claude Code、Codex、Antigravity 的做法参考 histyle 客户端）

## 做什么（用户看得到的）
- 功能分配里能选 Antigravity，用的是用户自己的 Google 订阅；用法和出错的说法跟 Claude Code 一样。

## 验收
- [x] 开工前再核对一遍 Antigravity 条款原文（第三方界面、无界面模式那一条还在）（2026-12-03，见最后一节）
- [x] 照 01 实测定下的路线：无界面模式或 ACP 入口二选一；关斜杠命令、计划模式、只对这一次生效的设置；工具清单为空的代理
  - 走 ACP（第 01 张定的）。几样在 ACP 里各换成了这样（v0.4.351，见下面「开工前实测」和「做到哪了」）：
    - 关斜杠命令：agy acp 没有这个开关，它会认问的那段字里任何地方的 /goal 这类命令；要处理的内容改成附带的文本，问的那段字只有一行固定的话。
    - 计划模式：不用，它要先写计划文件、等人确认，不回译文；用默认模式。
    - 只对这一次生效的设置：ACP 的会话设置本来就只管这一个会话；沙箱挡住了写，什么也存不下。
    - 工具清单为空的代理：读不出来（第 01 张）；换成一动用工具就停掉这一回（实测它跑命令前先报 tool_call、再要权限，停在这里命令没跑）。
- [x] 交出问的话之前确认代理真的生效了，没生效就不发、报错——**换了一种核对**：ACP 这条路没有能核对的「代理」。原来怕的是代理悄悄没生效、带着全套工具跑；
  现在挡工具的是沙箱（sandbox-exec 套不上规则就直接报错、不跑 agy，不会悄悄失效）和「一动用工具就停」。发之前核对的是 himind 自己要靠的两样：
  握手时它得说接得了 himind 的系统提示、收得了附带的文本，缺一样就不开会话、不发问的话，报「接不上 himind 的要求」。
- [x] 外面套系统沙箱：禁止写文件；挡住钩子、外接工具、技能、插件、规则那些位置；跑完会话记录里没有这次的内容（沙箱的漏洞 v0.4.350 补了；v0.4.352 改成读一律挡、只许 agy 要的，见待定第 108 张）
- [x] 不加「自动批准所有权限」（它要权限一律回取消；检查核对参数里没有）
- [x] 检查用假的 agy 核对参数、沙箱、代理没生效时不发（AgyAskTests）
- [x] AI 在本机用真的 agy 翻一小段公开的英文，确认走通，会话记录里没留下（2026-12-03，经 himind 的代码跑了四回，每回的暗号在 agy 的目录里都搜不到，见「做到哪了」）

## 开工前实测（2026-12-03，agy 1.5.23，全程在 LocalToolSandbox 一样的沙箱里跑）
- 条款（https://antigravity.google/terms 附加条款第 6 条、https://antigravity.google/docs/faq，都没写日期）和第 01 张记的一样：原版经支持的入口用（第三方界面经 ACP、当工具或子代理、无界面模式）允许；不许把它改成给别的代理循环、推理后端用的「原始模型代理」，不许把它的登录令牌拿到它自己以外的软件里用，不许多人共用。himind 每回问的是一件具体的活（翻这段、整理这段），不碰令牌，只给本人用。
- **找到一个漏洞，v0.4.350 补上**：沙箱原来许列主目录里的文件夹。agy 照 `~/.agents/skills`、`~/.claude/skills`、`~/.codex/skills`、`~/.gemini/skills` 找技能，列出来的链接指到主目录外的（试的那台上有两个，一个指到 /opt/homebrew，一个指到 /Applications 里的应用），它照样读进去：新会话报的斜杠命令里有这两个，带着技能的全文说明。不许列文件夹以后：握手、新会话、问一句、`--version`、`models` 都照常，斜杠命令只剩它自带的（goal、compact、schedule、browser、plan、grill-me、teamwork、learn、boost，这几个名字都在程序本身里）。
- ACP 的样子（问一句翻译，约 7 秒，输入约 8.5k、输出约 135 个 token）：
  - 握手 `initialize`（protocolVersion 1，声明不读写文件、不开终端）：回它的能力、`authMethods`（Google 登录、Gemini 企业版、Gemini 密钥、Agent Platform），`_meta.antigravity.systemPrompt.append` 为真。
  - `session/new`（cwd 是空的工作目录，mcpServers 为空）：约 2.5～3 秒，回 sessionId、models（默认 gemini-4-neon-high，共 20 个）、modes（default、accept-edits、auto、plan，默认 default）、configOptions（model、thought_level）；接着推 `available_commands_update`、`usage_update`。
  - `session/prompt`：回字是一段段 `session/update` 的 `agent_message_chunk`（content.type 为 text），想的过程是 `agent_thought_chunk`，最后是这次请求的回话 `{"stopReason":"end_turn","usage":{…}}`。关掉标准输入它就退出（退出码 0）。
  - 跑完在 `~/.gemini`、`~/.agents` 里搜暗号没有，半小时内这两处没有新改的文件。
- **它用工具不来要权限**：叫它在工作目录写个文件，它直接调 write_file（`tool_call`，status in_progress），被沙箱挡住（operation not permitted）以后自己回一段说明，整轮约 22 秒，一次也没发 `session/request_permission`。所以拒绝权限挡不住它动用工具，真正挡住的是沙箱；第 06 张接的时候，见到 `tool_call` 就停掉这一回、说「想动用工具，himind 不允许」（翻译、整理用不着工具，有人在要翻的字里写了让它干别的，也就到此为止）。这比规格写的「它要任何权限一律拒绝」严一点，是照这张验收里「工具清单为空的代理」来的：空工具清单的代理读不出来（第 01 张），见到动用工具就停是最接近的做法。
- 没登录的样子没录到：给它一个空的主目录，它连自己的 `.gemini` 都建不了（`session/new` 回 -32603「language server failed to start: mkdir …: operation not permitted」，`models` 也一样）；先建好它的文件夹，又因为没有 installation_id 这些状态文件起不来。不动用户的登录录不到真的没登录，所以照旧由找的时候在沙箱里列模型判断（第 01 张），问的时候照它回的错说。
- **计划模式用不了**：切到 plan（`session/set_mode`，回 `{}`，接着推 `current_mode_update`）以后叫它翻一句，它先要写一个计划文件、被沙箱挡住，最后回一份「执行计划」等人确认，没有译文，约 41 秒。用默认模式。
- **himind 的要求放得进它的系统提示**：`session/new` 的参数里带 `_meta.antigravity.systemPrompt.append`（握手时它说的那一项），实测照着做了（要求它每回结尾写一个暗号，它写了）。

## 做到哪了（v0.4.351）
- 后台接好了：功能分给 agy 的，问的时候在沙箱里起 `agy acp`，握手（不说能读写文件、开终端）→ 它说接得了系统提示、收得了附带的文本才开会话（空的工作目录、不给外接工具，himind 的要求进它的系统提示）→ 问（问的那段字只有一行固定的话，要处理的内容是附带的文本）→ 收字到这一轮结束就停掉它。只认正在等的那一步的回话。它要权限选它给的「拒绝」那一项，别的反向请求回不支持；一动用工具就停、报错。排队、核对签名、超时、取消和 Claude Code 是同一套（LocalAsk）；只认出了字才算有进展，和 Claude Code 一样。
- **斜杠命令**：先试过在问的那段字前面垫一行，推文开头的 /goal 挪到第二行，它照样进了 goal 模式（回的译文后面带着 `<!-- GOAL_COMPLETE -->`，29 秒）。改成附带的文本以后，同一句只被当成要翻的字（13.7 秒）。功能自己的要求里带着 /goal（整理视频文字会把推文放进要求里，要求进的是它的系统提示）也没触发（14.7 秒）。每种只试了一回。
- **动用工具**（实验脚本，不经 himind 的代码，叫它取 example.com 的标题）：它先报 tool_call（跑 curl，状态 in_progress），接着改成 pending、来要权限，给的两项是 allow（allow_once）和 deny（reject_once）；回取消以后这一步失败、这一轮马上结束。himind 见到第一个 tool_call 就停，命令没跑；沙箱也不许跑别的程序。它反过来问的编号是字串 "1"，和这边的数字编号不会混。
- 经 himind 的代码用真的 agy 跑了四回公开的英文（普通的一回、/goal 在问的话里两回、/goal 在要求里一回），每回的随机暗号在 `~/.gemini`、`~/.agents` 里都搜不到；沙箱不许 agy 写文件。那段时间 `~/.gemini` 里有新改的文件，按「谁开着这些文件」判断是用户自己另一个窗口开着的 agy 会话（12-01 起一直开着）写的，没有逐个进程追踪；系统替它写的（钥匙串、偏好设置这类）没查。
- 出错的说法照 Claude Code 的：没登录（ACP 规定的 -32000、它的原话 Authentication required）、用量到上限、内容太长、连不上网、它报的错、回错不带编号、拒绝回答、太长、没回内容、没起来就退了。用量、内容太长、网络的原话没录到，照 Google 接口常见的写法认，认不出来的照原话第一句说。
- 留给以后：
  - 设置里的下拉框选 Antigravity（第 04 张剩下的，等第 10 张小样）。
  - 接别的 ACP 工具（第 08 张）时，把通用的那部分从 AgyAcp 里拆出来；那几家没有 Antigravity 这个系统提示扩展，要换成放进问的话里，斜杠命令也要重新核对。
  - 沙箱不挡联网（agy 要连 Google），一动用工具就停是在它报 tool_call 的那一刻，实测跑命令会先要权限，联网类的工具（它自己的网页工具）有没有要权限没测到。
