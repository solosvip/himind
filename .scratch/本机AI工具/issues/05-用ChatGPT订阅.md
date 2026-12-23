# 05 — 用 ChatGPT 订阅（Sign in with ChatGPT，原「接上 Codex」）

Status: ready-for-human（2026-12-04 用户定走 Sign in with ChatGPT，见 docs/adr/0017；后台 v0.4.358、设置里照第 11 张小样 v0.4.359 都做完；剩请有 ChatGPT 订阅的人用真账号登录一次、翻一条推文）
Blocked by: 04
来源：规格 `.scratch/本机AI工具/spec.md`「ChatGPT 订阅」（2026-12-04 由「Codex」改）

## 做什么（用户看得到的）
- 设置里点「登录 ChatGPT」，浏览器打开 OpenAI 的登录页，登录、同意以后回到 himind，就能在功能分配里选 ChatGPT 和它的哪个模型，
  翻译、整理视频文字用的是自己的 ChatGPT 订阅；不用装 Codex。
- 在 ChatGPT 的设置里看得到 himind 用了多少、随时断开它；断开了或者登录过期，himind 说清楚、请你重新登录。

## 验收
- [x] 开工前核对 OpenAI 的说明原文（2026-12-04，见 docs/adr/0017 和下面「条款和说明」）
- [x] 后台：开始登录（开 127.0.0.1 上的小服务、拼登录页地址）、等跳回来、核对 state、换凭证、核对身份凭证的签名和 nonce、看给没给用订阅额度的权限
- [x] 后台：新登记带 dynamic_agent_client 和名字「himind」；换凭证回 invalid_grant 时留下 OpenAI 发的编号，下回登录带它（OpenAI 说明这么办）
- [x] 后台：登录存进钥匙串（只存 himind 自己那一组）；快到期自己续，同一时间只续一次；续期凭证作废了算登出，说清楚要重新登录
- [x] 后台：读这个账号能用的模型；问的时候 store 关、stream 开，系统提示放 instructions；出错分清没登录、登录失效、没给权限、额度用完、没有所选模型、连不上
- [x] 后台：功能分配能分给 ChatGPT、选它的哪个模型，问的地方不用改（经问 AI 的入口）
- [x] 检查：用假的 OpenAI（登录服务、公钥、接口都是本机的）走完登录、续期、问、各种出错
- [x] 设置里登录、退出、功能分配里选它（照第 11 张小样，v0.4.359）
- [ ] 请有 ChatGPT 订阅的人用真账号登录一次、翻一条推文（到时候请有订阅的人来）

## 条款和说明（2026-12-04 读的原文，页面都没写日期）
- 给谁用：「These docs explain ChatGPT plan usage for open-source and locally hosted apps.」「ChatGPT plan usage is available to all
  open-source partners and selected private clients.」
- 不用申请：「This direct flow needs neither a client secret nor a partner API key.」（sign-in）
- 问的接口：「send the OAuth access token as `Authorization: Bearer <ACCESS_TOKEN>` to `POST https://api.openai.com/v1/responses`」
  「Set `store` to `false` and `stream` to `true` on each HTTP inference request in this flow.」（models-and-inference）
- 凭证：「Access tokens are valid for one hour」「Refresh tokens are valid for 30 days. Each successful refresh returns a replacement refresh token」
  「serialize refreshes for the same session so two processes do not race a rotating token」
- 用户能管：「The user can disconnect the app in ChatGPT Settings.」
- Codex 自带登录那条（没选）：「App-server authentication has never been permitted for commercial or hosted services.」
  「If you've built a local or open-source application using Codex app-server authentication, you can continue using it, though we recommend
  migrating to Sign in with ChatGPT」（https://learn.chatgpt.com/docs/app-server）

## 试登录（2026-12-04）
- 用户本人用临时小程序试：OpenAI 的登录页认了 himind，同意后跳回来带着发给 himind 的编号（oaiapp_ 开头）、code、scope、state、iss；
  用 code 换凭证两回都回 `{"error": "invalid_grant"}`，没有别的话。那个账号当时没有在用的订阅，可能是这个原因，没查实。
- 两个公开的软件（nxt_editor、siyuan-plugin-copilot）换凭证的写法和我们一样。

## 后台做法（2026-12-04，v0.4.358）
- 登录凭证、OpenAI 发的编号、这台 Mac 的主机编号都在钥匙串 himind 自己那一组（「himind ChatGPT 登录」）；退出登录删前两样，主机编号留着。
- 登录页跳回来以后：先核 state，有 error 就停；跳回的编号和上回发的不一样拒收；换凭证；身份凭证照 OpenAI 公布的公钥核签名，再核发证方、给谁、过期、nonce。
- 给没给用订阅额度的权限照换凭证回的 scope 看（OpenAI 说明这么办），没给的登录照存、状态里写 plan_off，问的时候说清楚。
- 凭证剩不到 2 分钟先续期；问的时候回 401 先续一次再问，还是 401 当成在 ChatGPT 里断开了 himind，删掉登录。
- 还没做：登录过的账号再登录时带 id_token_hint 跳过选账号（说明里是可选的）；真账号没试过。

## 说明（2026-12-03 从第 01、02 张转过来的，Codex 那条路的，现在用不上）
- Codex 断网时只会不停发 `Reconnecting...`；不走 Codex 以后不用处理。

## Comments

- 2026-12-13 照实际情况改状态（用户让把问答台的进度和真实进度对齐）：状态不变，问答台上的话改了：要请有订阅的人来试，不再写得像现在就能试。
