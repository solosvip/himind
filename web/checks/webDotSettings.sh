# 网页检查：设置「收集」里「从哪里存进来」最后几行的网页圆钮（browserCheck.sh 拼进来跑，网页这条线第 04 张）。
# 总开关、列出在网页上右键关掉了的网站、恢复一个、没存上说为什么。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
enter_settings 收集
ab wait --fn "!!$T.row('网页圆钮')" >/dev/null
W="window.__webDot"
ab eval --stdin >/dev/null <<'JS'
(() => {
  const S = window.__set;
  const group = () => S.$('.set-group[data-group="从哪里存进来"]');
  // 前四行是插件、iPhone、Telegram、GitHub 星标
  const rows = () => [...group().querySelectorAll('[data-row]')].map((row) => row.dataset.row).slice(4).join();
  const row = (name) => group()?.querySelector(`[data-row="${name}"]`);
  const all = () => row('网页圆钮')?.querySelector('[role=switch]');
  const desc = (name) => row(name)?.querySelector('.set-desc')?.textContent;
  window.__webDot = { group, rows, row, all, desc, settings: () => window.__fakeShell.settings };
})()
JS
expect "一个都没关过：只有总开关一行，开着，不多出一块空的" \
  "$W.rows() === '网页圆钮' && $W.all().getAttribute('aria-checked') === 'true' && $W.desc('网页圆钮') === '点圆钮保存当前网页'"
ab eval "$W.settings().webDotHidden = ['juejin.cn', 'sspai.com']" >/dev/null
expect "开着这一页时，网页上刚右键关掉的也列出来，后关的在上面，各一颗「恢复显示」" \
  "$W.rows() === '网页圆钮,juejin.cn,sspai.com' && $W.row('sspai.com').querySelector('button').textContent === '恢复显示'"
ab eval "$W.settings().rejectChange = '磁盘已满'; $W.row('sspai.com').querySelector('button').click()" >/dev/null
expect "没恢复成：那一行还在，说明写为什么（防：以为恢复了，网页上照旧没有）" \
  "$W.desc('sspai.com') === '保存失败：磁盘已满' && $W.desc('juejin.cn') === '不在此网站上显示'"
ab eval "$W.settings().rejectChange = null; $W.row('sspai.com').querySelector('button').click()" >/dev/null
expect "恢复一个：只去掉这一个，别的还关着" "$W.rows() === '网页圆钮,juejin.cn' && $W.settings().webDotHidden.join() === 'juejin.cn'"
ab eval "$W.all().click()" >/dev/null
expect "总开关关掉：后台记成关，说明换掉；关过的网站照样列着" \
  "$W.settings().webDot === false && $W.desc('网页圆钮') === '关闭时，不能保存普通网页' && $W.rows() === '网页圆钮,juejin.cn'"
no_page_errors "网页圆钮的设置"
