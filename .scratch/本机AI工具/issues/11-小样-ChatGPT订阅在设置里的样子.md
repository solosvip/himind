# 11 — 小样：ChatGPT 订阅在设置里的样子

Status: done（2026-12-05 用户看过：过关，只要两处改——拿掉「管理用量」，那一行和 Claude Code 一样只留「测试」）
Blocked by: 05（后台）
来源：第 05 张、docs/adr/0017

## 做什么
- 设置「AI 模型」里放 ChatGPT 订阅的那一块：没登录、正在等浏览器那边登录、登录好了（哪个账号）、登录了但没给用订阅额度的权限、登录失效了，各是什么样。
- 它不是本机 AI 工具（不用装程序）也不是接口模型（不填地址和密钥），用户 2026-12-03 说过各层级要分清，小样里给出放哪的做法让用户挑。
- 按钮照 OpenAI 的 UI/UX 规定（https://developers.openai.com/siwc/ui-ux-guidelines，按钮写「Continue with ChatGPT」一类，用他们认可的标识），出小样前先读原文。
- 功能分配里选了 ChatGPT 以后，第二个框选它的哪个模型（和本机 AI 工具一样）。

## OpenAI 的 UI/UX 规定（2026-12-04 读的原文 https://developers.openai.com/siwc/ui-ux-guidelines、/siwc/website）
- 按钮：推荐写「Continue with ChatGPT」或「Sign in with ChatGPT」，带 ChatGPT 标识，黑底或白底；标识用他们文档里按钮用的那个
  （developers.openai.com/assets/siwc/sign-in-buttons/chatgpt-logo-black.svg、-white.svg）。
- 设置里：说清楚能用 ChatGPT 订阅，和 himind 自己收不收费分开说（himind 不收费）；「Continue with ChatGPT」开始登录。
- 第一次登录成了以后弹一次「You're using your ChatGPT plan」，说明符合条件的请求用订阅额度、可以在 ChatGPT 设置里管，按钮「Got it」；以后再登录不弹。
- 用着订阅的地方（模型选择旁边）写「Using ChatGPT plan」，带「Manage usage」链接到 https://chatgpt.com/settings/usage 。
- 额度用完：「Manage usage」是主要按钮，打开 ChatGPT 的用量设置。

## 做法备忘（出小样时）
- 网页读 AI 模型名单时，uses 里认不得的编号会把整份名单当成读不懂：功能分给 chatgpt 以后要能认它，模型跟着功能走的 tool_models 也要留下 ChatGPT 的。

## 验收
- [x] 小样在 Safari 里打开，几种状态做成入口页按钮，用户点着看（还没登录、等浏览器、已登录、没给额度权限、登录过期、额度用完了）
- [x] 用户看定以后照它做进设置（第 05 张最后几项；2026-12-05 照用户的两处意见改完）

## 出小样时定的（2026-12-04，v0.4.359）
- ChatGPT 放进「本机 AI 工具」那一组，排在最前面（用户看小样时定：都是用自己已有的订阅，不另起一组）；功能分配的下拉框里也排在「本机 AI 工具」那一段最前面。这一组的说明改成「使用你已有的 AI 订阅，不用填写接口地址和密钥。ChatGPT 在这里登录，装好并登录的命令行工具会自动找到。」
- 按钮字「使用 ChatGPT 登录」，黑底白字、带 OpenAI 认可的标识（图标库里的 chatgpt，原样挪到 24 格正中）。
- 头一回登上弹一次「正在使用你的 ChatGPT 订阅」，记在本机网页里（换了 Mac 或清了网页数据会再弹一次）。
- 没登录、登录过期时，分给 ChatGPT 的功能那一行收起选模型的框（读不到能用哪些；选过的记着，登回来照旧）。
- 测出额度用完了不说「连接失败」，只说额度，带一个蓝色「管理用量」。

## 用户看过以后改的（2026-12-05）
- 不要「管理用量」：开 ChatGPT 套餐不是只为 himind，用量用户自己去 ChatGPT 里管。那一行「更多」里的、功能分配那一行下面的、头一回登上的说明框里的都拿掉；
  额度用完时只说额度，不带按钮。OpenAI 的 UI/UX 页写的是「显示…」「放一个管理用量链接」这种建议，没写必须、也没写不照做会怎样。
- 那一行和 Claude Code 一样只有「测试」：不要「更多」，也不要「退出登录」。没登录、没给额度权限时照旧是「使用 ChatGPT 登录」。
