# 网页检查：设置「备份」里添加服务器或 NAS、对象存储（browserCheck.sh 拼进来跑，第 1 段第 28 张工单；接在 backup.sh 后面：密码设好了、目的地都移除了，
# 用 backup.sh 的 $B、$add_button、$menu_item）。
# 看：每种只摆它要的几项，还差哪一项一直写着、按钮点不了；用密码登录才出密码框；换服务商地域跟着换、钥匙照那一家的叫法、别的家要填地址；
# 测试连接不通时红字说是哪一项、那一项标红、光标挪过去，改了就不算了；添加先连一次，不通不记下；通了多一行、写在哪；关上窗口填的钥匙不留。每个 ✓ 后面写着它防什么问题。
sheet_button="(label) => [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === label)"
field="(name) => document.querySelector('.sheet [data-field=' + name + ']')"
form_status="(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
form_tone="document.querySelector('.sheet .set-form-status')?.dataset.tone"
sheet_title="(document.querySelector('.sheet h2, .sheet .sheet-title')?.textContent ?? '')"
labels="[...document.querySelectorAll('.sheet .set-form-row > span')].map((s) => s.textContent).join('|')"
fill() { ab eval "(() => { const input = ($field)('$1').querySelector('input'); const set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set; set.call(input, '$2'); input.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null; }
open_remote() {
  ab eval "$add_button.click()" >/dev/null
  expect "点「添加备份位置」，菜单里有「$1」" "!!($menu_item)('$1')"
  ab eval "($menu_item)('$1').click()" >/dev/null
}
# 下拉选择（field 那一项）里挑写着 text 的那一个
choose() {
  # 换服务商以后地域那一项要重画（文字框和下拉换着来）：等它的下拉出来再点（防：CI 虚拟机慢，点到还没画出来的，2026-11-20 PR #107）
  expect "「$1」那一项有下拉" "!!($field)('$1')?.querySelector('button')"
  ab eval "($field)('$1').querySelector('button').click()" >/dev/null
  expect "点开「$1」的下拉，有「$2」" "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitemradio]')].some((m) => m.textContent.includes('$2'))"
  ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitemradio]')].find((m) => m.textContent.includes('$2')).click()" >/dev/null
}

# —— 服务器或 NAS
open_remote "服务器或 NAS"
expect "选服务器：弹出「添加服务器或 NAS」，只有地址、端口、用户名、登录方式、文件夹、名字，没有密码框（防：一张大表什么都摆着，不知道填哪几项）" "$sheet_title === '添加服务器或 NAS' && $labels === '地址|端口|用户名|登录方式|文件夹|名称' && ($field)('port').querySelector('input').value === '22' && ($field)('folder').querySelector('input').value === 'himind'"
check "还没填：灰字说填地址，测试连接、添加都点不了（防：点了才知道少填了）" "$form_status === '请填写服务器地址' && $form_tone === undefined && ($sheet_button)('测试连接').disabled && ($sheet_button)('添加').disabled"
fill host nas.local
expect "填了地址：接着说填用户名" "$form_status === '请填写登录服务器的用户名'"
fill user alice
expect "都填了：提示没了，两个按钮能点" "$form_status === '' && !($sheet_button)('测试连接').disabled && !($sheet_button)('添加').disabled"
ab eval "[...($field)('login').querySelectorAll('[role=radio]')].find((b) => b.textContent === '密码').click()" >/dev/null
expect "登录方式点「密码」：多一个密码框，灰字说填密码（防：用钥匙登录也要填密码）" "!!($field)('password')?.querySelector('input[type=password]') && $form_status === '请填写登录服务器的密码'"
fill password 'nas-pw-1'
ab eval "$B.tested = { ok: false, message: '用户名或密码错误', field: 'password' }; $B.hold('/v1/backup/destinations/test'); ($sheet_button)('测试连接').click()" >/dev/null
expect "测试连接：先说正在连" "$form_status === '正在连接'"
ab eval "$B.release('/v1/backup/destinations/test')" >/dev/null
expect "连不上：红字说用户名或密码错误，密码那一项标红、光标在密码框里（防：只说不行，不知道改哪一项）" "$form_status === '用户名或密码错误' && $form_tone === 'error' && ($field)('password').dataset.invalid !== undefined && ($field)('password').querySelector('input').getAttribute('aria-invalid') === 'true' && document.activeElement === ($field)('password').querySelector('input')"
check "送去后台的只有服务器那几项，带着密码（防：多送了别的、后台不收）" "JSON.stringify(Object.keys($B.remote)) === JSON.stringify(['kind', 'host', 'port', 'user', 'login', 'folder', 'password']) && $B.remote.password === 'nas-pw-1'"
fill password 'nas-pw-2'
expect "改了密码：刚才的红字、标红都没了（防：改对了还红着，以为还不行）" "$form_status === '' && ($field)('password').dataset.invalid === undefined"
ab eval "$B.tested = null; ($sheet_button)('添加').click()" >/dev/null
expect "添加：先连一次，通了窗口收起，多一行「nas.local」，写在哪，说一声点立即备份" "!document.querySelector('.sheet [data-field]') && $T.\$('.settings [data-kind=sftp] .set-label')?.textContent === 'nas.local' && $T.\$('.settings [data-kind=sftp] .set-desc')?.textContent === '尚未备份 · alice@nas.local:himind' && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已添加「nas.local」'))"
check "网页里没留着服务器密码（防：关上的窗口里还存着）" "[...document.querySelectorAll('input')].every((i) => !i.value.includes('nas-pw'))"

# —— 对象存储
open_remote "对象存储"
expect "选对象存储：弹出「添加对象存储」，先选阿里云杭州，钥匙叫 AccessKey（防：用户不知道地域、钥匙填哪）" "$sheet_title === '添加对象存储' && $labels === '服务商|地域|存储桶|文件夹|AccessKey ID|AccessKey Secret|名称' && ($field)('provider').textContent.includes('阿里云 OSS') && ($field)('region').textContent.includes('华东1（杭州）')"
choose provider '腾讯云 COS'
expect "换成腾讯云：地域换成腾讯云的、钥匙照腾讯云叫 SecretId、SecretKey（防：照着阿里云的叫法在腾讯云控制台里找不到）" "$labels === '服务商|地域|存储桶|文件夹|SecretId|SecretKey|名称' && ($field)('region').textContent.includes('北京') && ($field)('bucket').querySelector('input').placeholder.includes('APPID')"
choose provider '其他兼容 S3 的服务'
expect "换成别的家：多一个地址框，地域自己填（防：别的家没地方填 Endpoint）" "$labels === '服务商|地址|地域|存储桶|文件夹|AccessKey ID|AccessKey Secret|名称' && !!($field)('region').querySelector('input') && $form_status === '请填写服务商提供的地址（Endpoint）'"
choose provider '阿里云 OSS'
choose region '华东2（上海）'
fill bucket my-bucket
fill key_id LTAI5tFake
fill secret 'wrong-secret'
ab eval "$B.tested = { ok: false, message: 'AccessKey Secret 无效：与 AccessKey ID 不匹配', field: 'secret' }; ($sheet_button)('添加').click()" >/dev/null
expect "添加时钥匙不对：窗口不关，红字说 Secret 不对、那一项标红，也没记下（防：填错了也加进去，备份时才失败）" "$form_status === 'AccessKey Secret 无效：与 AccessKey ID 不匹配' && ($field)('secret').dataset.invalid !== undefined && $B.destinations.length === 1"
check "送去后台的是对象存储那几项，阿里云不送地址" "JSON.stringify(Object.keys($B.remote)) === JSON.stringify(['kind', 'provider', 'region', 'bucket', 'folder', 'key_id', 'secret']) && $B.remote.region === 'cn-shanghai'"
fill secret 'right-secret'
ab eval "$B.tested = null; ($sheet_button)('添加').click()" >/dev/null
expect "改对再添加：多一行「阿里云 OSS」，写着地域、存储桶和文件夹" "$T.\$('.settings [data-kind=s3] .set-label')?.textContent === '阿里云 OSS' && $T.\$('.settings [data-kind=s3] .set-desc')?.textContent === '尚未备份 · 阿里云 OSS · cn-shanghai · my-bucket/himind'"
check "网页里没留着 Secret" "[...document.querySelectorAll('input')].every((i) => !i.value.includes('secret'))"

# —— 移除对象存储：说钥匙串里的账号一起删
ab eval "$T.\$('.settings [data-kind=s3] [aria-label^=管理]').click()" >/dev/null
expect "点「管理」：菜单里有「移除」" "!!($menu_item)('移除')"
ab eval "($menu_item)('移除').click()" >/dev/null
expect "先问一句：那里的备份留着，钥匙串里的账号一起删（防：以为账号还留着）" "/钥匙串中的账号将被删除/.test(document.querySelector('.confirm')?.textContent ?? '')"
ab eval "document.querySelector('.confirm [data-answer=yes]').click()" >/dev/null
expect "确认：对象存储那一行没了，服务器那一行还在" "!$T.\$('.settings [data-kind=s3]') && !!$T.\$('.settings [data-kind=sftp]')"
no_page_errors "备份到服务器、对象存储"
