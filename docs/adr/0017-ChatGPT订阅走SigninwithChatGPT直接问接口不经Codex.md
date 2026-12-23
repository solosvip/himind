# 用 ChatGPT 订阅走 OpenAI 的 Sign in with ChatGPT：himind 自己登录、直接问 OpenAI 的接口，不经 Codex

用户想让翻译、整理视频文字这些功能用自己的 ChatGPT 订阅（本机 AI 工具规格）。2026-12-04 用户定走 OpenAI 给「开源和装在本机的软件」开的
Sign in with ChatGPT（https://developers.openai.com/siwc/token-sharing-open-source）：himind 在浏览器里打开 OpenAI 的登录页，第一次登录时
OpenAI 把 himind 登记成用户账号下的一个软件、用户同意，跳回本机 127.0.0.1 上 himind 开的小服务；himind 用 PKCE 换回凭证，核对身份凭证的签名，
整套存进钥匙串（只有 himind 自己读）。凭证一小时到期，快到期时拿续期凭证换新的一套。问模型直接发到 OpenAI 的正式接口 `/v1/responses`，
不经 Codex。用户在 ChatGPT 的设置里看得到 himind 用了多少、随时断开它。

## Considered Options

- **Codex 的无界面模式用用户终端里的登录**：否决。用户的全局说明（`~/AGENTS.md`）每次整份带进去，没有开关能关（本机 AI 工具第 01 张实测）。
- **每次拷一份用户的 Codex 登录文件进临时目录（histyle「本机 Codex」）**：否决。拷登录凭据违反规格；Codex 续期会换掉凭证，用户终端里那份可能跟着失效。
- **Codex 自带的 ChatGPT 登录（`codex app-server` 的 `account/login/start`，histyle「ChatGPT 授权登录」）**：没选。histyle 上线用过，
  但 OpenAI 在 app-server 的说明里写「从来不许用于商业或托管服务」「已经做好的本机或开源软件可以继续用，但建议换成 Sign in with ChatGPT」，
  himind 是新做的，合规把握只有中等。
- **Sign in with ChatGPT，但经 Codex app-server 问（OpenAI 也给了这种配置）**：否决。Codex 带一整套工具（跑命令、改文件、外接工具），
  要一样样关掉、外面再套沙箱；himind 只要问一句回一句，直接问接口没有这些，也不用装 Codex。
- **协议里的 `chatgptAuthTokens`（软件自己把凭证递给 Codex）**：否决。Codex 的协议里标着只给 OpenAI 内部用。

## Consequences

- 设置里它不是「本机 AI 工具」（不用装任何程序），是一种用订阅账号登录的来源；功能分配里能选它和它的哪个模型。
- 资格没核实：OpenAI 写的是「开源合作方和选定的私有软件」，当时 himind 是私有的。2026-12-04 试登录，OpenAI 给 himind 发了软件编号
  （登记这一步过了），用 code 换凭证回 invalid_grant；当时那个账号没有在用的订阅，原因没查实。真用之前要请有订阅的人登录一次核实。
- 预览阶段的规定：问的时候 `store` 关、`stream` 开，`temperature`、`max_output_tokens` 这些都不能带，系统提示放 `instructions`；OpenAI 改了跟着改。
- 续期凭证 30 天有效，每续一次换新的一张、旧的作废：续期必须排队，同一时间只续一次，不然后到的那次拿着作废的旧凭证，会被判重复使用、要重新登录。
- 退出登录只删凭证和 OpenAI 发的软件编号，这台 Mac 的主机编号（`ext_agent_host_id`，不是凭证）留着，下回登录照用。
- 以后发给别人用（规格「以后发给别人用」）要重新核对：付费或远程托管的软件要另填 OpenAI 的申请表。
