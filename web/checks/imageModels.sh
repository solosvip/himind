# 网页检查：设置「模型」里的图片生成模型（browserCheck.sh 拼进来跑，GitHub这条线第 09 张；用 lib/settingsPage.zsh 开页、它装的 $T，小工具是接口模型那份 aiModelsHelpers.js 的 $A）。
# 添加的窗口：官方接口替用户填价格、改过就照改的；「试画一张」要花钱，点一下只画一张；画着、画好、没画成都在同一格里，窗口不忽高忽矮；
# 存好以后这一行写一张多少钱、没有「测试」，翻译那些下拉框里没有它。算价格、比例的规则在 drawing.test.ts。每个 ✓ 后面写着它防什么问题。
A=window.__ai
images=".settings [data-group=\"图片生成模型\"]"
parallel=".sheet [data-field=parallel] .select"
draws="$A.posted('/v1/ai/test/image')"
# 试画那一格写着什么；它的左右两边、框的宽高比，和上面几个框、2:1 比
trial="document.querySelector('.sheet .set-draw')"
says="($trial?.querySelector('.set-draw-box').textContent ?? '')"
note="($trial?.querySelector('.set-draw-note').textContent ?? '')"
lined="(() => { const b = $A.box($A.\$('.set-draw-box')), f = $A.box($A.field('url').closest('.set-form-row').lastElementChild);
  return Math.abs(b.left - f.left) < 1 && Math.abs(b.right - f.right) < 1 && Math.abs(b.width / b.height - 2) < 0.02; })()"
open_drawer() {
  ab eval "$A.\$('$images .set-add').click()" >/dev/null
  expect "点「添加图片生成模型」：窗口开着、停稳了（检查自己的准备）" "$A.sheet()?.textContent.includes('添加图片生成模型') && $A.\$('.sheet').getAnimations().length === 0"
}
fill_official() {
  ab eval "$A.type('url', 'https://api.openai.com/v1'); 1" >/dev/null
  ab eval "$A.type('model', 'gpt-image-2.6-flare'); 1" >/dev/null
  ab eval "$A.type('key', 'made-up-draw-key'); 1" >/dev/null
}

if section 1 添加; then
ab set viewport 1440 900 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
enter_settings '模型'
expect "图片生成模型自己一组，排在决策模型和本地模型之间（防：和接口模型混在一起）" \
  "(() => { const at = $A.\$\$('.settings [data-group]').map((one) => one.dataset.group); const i = at.indexOf('图片生成模型');
    return i > 0 && at[i - 1] === '决策模型' && at[i + 1] === '本地模型'; })()"
open_drawer
check "什么都没填：两颗按钮都点不了，不写价钱" \
  "$A.button('添加').disabled && $A.button('试画一张').disabled && $A.field('price').value === '' && $A.status() === ''"
fill_official
expect "官方接口：价格替用户填上，下面写哪天的定价，按钮上写着大约多少（防：点了才知道要花钱）" \
  "$A.field('price').value === '0.24' && /^按 OpenAI \\d{4}-\\d{2}-\\d{2} 公布的定价折算/.test($A.status()) && !!$A.button('试画一张 · 约 0.24 元')"
ab eval "$A.type('url', 'https://relay.example.com/v1'); 1" >/dev/null
expect "换成中转服务：价格空出来，不写官方的价（防：写着的和真扣的不一样）" \
  "$A.field('price').value === '' && $A.status() === '' && !!$A.button('试画一张')"
ab eval "$A.type('price', '三毛'); 1" >/dev/null
expect "价格填的不是数字：说清楚，添加不了、也画不了" \
  "$A.status() === '每张价格应为 0 到 1000 之间的数字' && $A.button('添加').disabled && $A.button('试画一张').disabled"
ab eval "$A.type('price', '0.5'); 1" >/dev/null
ab eval "$A.type('url', 'https://api.openai.com/v1'); 1" >/dev/null
expect "自己填过的价格不再被换掉（防：换个地址，填好的被盖掉）" "$A.field('price').value === '0.5' && $A.status() === '' && !!$A.button('试画一张 · 约 0.5 元')"
ab eval "$A.\$('$parallel').click()" >/dev/null
expect "同时生成：没设过是 4 张，点开从 1 到 8（检查自己的准备）" \
  "$A.\$('$parallel').textContent === '4 张' && !!$A.menuItem('1 张') && !!$A.menuItem('8 张')"
ab eval "$A.menuItem('6 张').click()" >/dev/null
expect "改成 6 张" "$A.\$('$parallel').textContent === '6 张'"
ab eval "$A.button('添加').click()" >/dev/null
expect "添加好了：这一行写平台、一张多少钱、直接给「重做封面」用上了；没有「测试」（防：点一下测试就花掉一张的钱）" \
  "$A.last() === '已添加「gpt-image-2.6-flare」，并用于重做封面' && !$A.sheet()
    && $A.\$('$images .set-desc').textContent === 'OpenAI · 每张约 0.5 元 · 用于重做封面'
    && !$A.\$('$images .set-test')"
check "密钥、价格、同时几张都交给后台了，接口模型那一组没有多出它" \
  "(() => { const sent = $A.posted('/v1/ai/models').at(-1); return sent.key === 'made-up-draw-key'
    && sent.image.price === 0.5 && sent.image.parallel === 6; })() && $A.rows().length === 3"
ab eval "$A.\$('$images [aria-label^=\"管理\"]').click()" >/dev/null
expect "点「管理」（检查自己的准备）" "!!$A.menuItem('编辑')"
ab eval "$A.menuItem('编辑').click()" >/dev/null
expect "编辑：开的是同一个窗口，价格是存着的那个，密钥留空不动" \
  "$A.sheet()?.textContent.includes('编辑「gpt-image-2.6-flare」') && $A.field('price').value === '0.5' && $A.\$('$parallel').textContent === '6 张'
    && $A.field('key').placeholder === '已储存在钥匙串中，留空则不更改'"
ab eval "$A.type('price', ''); 1" >/dev/null
ab eval "$A.button('保存').click()" >/dev/null
expect "清掉价格也能存：这一行不再写价钱" "$A.\$('$images .set-desc').textContent === 'OpenAI · 用于重做封面'"
to_tab 'AI 功能'
expect "到「AI 功能」（检查自己的准备）" "!!$A.pick()"
ab eval "$A.pick().click()" >/dev/null
expect "翻译的下拉框里没有它（防：选了它，一句话也翻不出来）" "!!$A.menuItem('Claude 强') && !$A.menuItem('gpt-image')"
no_page_errors "图片生成模型 · 添加"
fi

if section 2 试画; then
ab set viewport 1440 900 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
enter_settings '模型'
open_drawer
fill_official
expect "填好了（检查自己的准备）" "!!$A.button('试画一张 · 约 0.24 元') && !$trial"
ab eval "$pace.hold('aiDraw'); $A.button('试画一张 · 约 0.24 元').click()" >/dev/null
expect "点「试画一张」：下面多一格，写着正在生成、等了几秒（防：等一两分钟，不知道动没动）" "/^正在生成，通常需要 1 至 2 分钟 · \\d+ 秒\$/.test($says)"
check "这一格和上面几个框左右对齐，是封面的 2:1" "$lined"
expect "秒数在走" "Number($says.match(/(\\d+) 秒\$/)?.[1]) >= 1"
ab eval "window.__tall = $A.box($A.\$('.sheet')).height; $A.\$('.sheet [data-act=draw]').click(); 1" >/dev/null
check "画着的时候再点不重画（防：连点两下花两份钱）" "$draws.length === 1 && ${draws}[0].key === 'made-up-draw-key'"
ab eval "$pace.release('aiDraw')" >/dev/null
expect "画好了：图放在这一格里，写用时；窗口一样高（防：一会儿高一会儿矮）" \
  "$trial.dataset.state === 'drawn' && $trial.querySelector('img').naturalWidth > 0 && $note === '用时 23 秒'
    && $A.box($A.\$('.sheet')).height === window.__tall && $lined"
ab eval "Object.assign($A.fake().drawing, { width: 1376, height: 768 }); $A.\$('.sheet [data-act=draw]').click()" >/dev/null
expect "接口画不出 2:1：图照这一格裁，下面写清会裁掉哪边" "$note === '用时 23 秒，画面比例为 16:9，用作封面时会裁去上下边缘' && $lined"
ab eval "$A.fake().drawing.problem = '账户余额不足（402）。接口返回：Insufficient credits'; $A.\$('.sheet [data-act=draw]').click()" >/dev/null
expect "没画成：原因写在这一格里、是红的，窗口还是一样高" \
  "$says === '账户余额不足（402）。接口返回：Insufficient credits' && $A.box($A.\$('.sheet')).height === window.__tall
    && $T.css($A.\$('.set-draw-box [data-tone=error]'), 'color') === $T.color('--c-danger-text')"
ab eval "$A.type('model', 'gpt-image-2'); 1" >/dev/null
expect "换了模型名：刚才那句原因收走，价格跟着换（防：旧的错挂在新的模型底下）" "!$trial && $A.field('price').value === '0.29'"
check "一共只画了点的那三回" "$draws.length === 3"
ab eval "$A.button('取消').click()" >/dev/null
expect "取消：什么都没存" "!$A.sheet() && !$A.\$('$images [data-model]')"

# —— 窗口最矮的时候
ab set viewport 520 400 >/dev/null
open_drawer
fill_official
ab eval "$A.\$('.sheet [data-act=draw]').click()" >/dev/null
expect "窗口最矮时点「试画一张」：自己滚到那一格（防：图在下面看不见，像没反应）" \
  "(() => { const b = $A.box($A.\$('.set-draw-box')), foot = $A.box($A.\$('.sheet [data-act=draw]')); return b.top >= 54 && b.bottom < foot.top; })()"
no_page_errors "图片生成模型 · 试画"
fi
