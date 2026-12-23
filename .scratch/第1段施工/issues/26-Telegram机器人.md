# 26 — Telegram 机器人：发链接给机器人就存进 himind

Status: done
Blocked by: 21, 24

## 做什么

照施工地图「手机收集怎么拿到推文」：

- 设置「手机收集」里用图文加动画一步步教：找 BotFather 建机器人 → 把口令贴进 himind → 给机器人发一句话，从此只认这个账号。口令存钥匙串。
- 收到 X 链接回一句「已存进 himind」；别的回「这一版只能存 X 的链接」；连不上时提示「国内需要代理」；写明电脑关机超过 24 小时消息会丢。
- 检查用本地假的 Telegram 服务。
- 用户自己建机器人、真发一条，记进 `.scratch/推特这条线/issues/25` 的「要你测」。

## 验收

- [x] 假 Telegram 上：绑定的账号发 X 链接，存进来并回话；别的账号发的不理（后台小测试、全链路检查）
- [x] 发别的链接回「这一版只能存 X 的链接」（同上）
- [x] 口令在钥匙串里，资料库里搜不到（后台小测试看密钥簿和核心库；全链路检查看检查版那一组钥匙串和整个临时资料库）
- [x] 要用户真建机器人测的步骤写进第 25 张票（推特这条线）：「要你测的」第 30 条

## Comments

- 2026-11-19 v0.4.100：后台 `app/Sources/Agent/Phone/TelegramBot.swift`（长轮询等消息、认账号、收链接、回话）、`TelegramClient.swift`（和 Telegram 的机器人接口说话，口令在地址里，出错只交出「连不上」「口令不对」「原话」，不把地址写进日志）；本地接口 `/v1/phone/telegram`（Shared 的 `TelegramAPI`）和收件箱一起由 `PhoneRoutes` 管；从一段字里找 X 链接的抽成 `XLinkText`，收件箱和机器人共用。网页设置「手机收集」下面多了 `TelegramGroup`。
- 口令存钥匙串的另一组（`KeychainSecrets.telegram`：应用编号加 `.telegram-bot`，在「钥匙串访问」里叫「himind Telegram 机器人口令」）；机器人的名字、认的账号、读到哪一条记在核心库 settings 表的 `telegram` 一项。
- 贴口令时用 `deleteWebhook` 带 `drop_pending_updates` 清掉之前攒着的消息：防别人在用户贴口令之前给机器人发话、被认下。第一个发话的账号认下；别的账号、群里发的不理也不回（回了等于告诉陌生人这个机器人有人在用）。
- 「图文加动画一步步教」做成三步：每一步一个圆（第几步，做完了换成勾、打勾那一下跳一跳），该做的那一步亮着，按钮直接打开 BotFather、机器人的对话；没用 Telegram 的截图（截图跟着 Telegram 改版会过时）。
- 连不上时隔 30 秒再试。后台走这台 Mac 的系统代理：代理软件要打开「设置为系统代理」或增强模式（TUN）；只在浏览器里设的代理管不到后台。
- 全链路检查让检查版后台带 `--telegram` 连本机的假 Telegram（`工具/全链路检查/假Telegram服务.py`）；这个参数只许和 `--library` 一起写，用户的 himind 只连真的 Telegram。

