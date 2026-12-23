#!/bin/zsh
# npm run check：网页的全套检查（工具/跑检查.sh 的「网页」跑的也是它）。
# 先打包（约 0.5 秒），再让类型检查、模块边界、工具小测试、小测试和后台浏览器那几路同时跑（2026-12-02 用户要求极致优化 CI）：
# 原来一样做完才做下一样，浏览器要干等前面那几样约 16 秒；网页这一路是整次 CI 里最长的，省下的就省在总时间上。
# 浏览器只用打包好的网页，不用前面那几样的结果。前面那几样的记录等它们跑完一次印出来，不和浏览器那几路的混在一起；
# 两边都跑完再说过没过（前面那几样没过也不停浏览器：叫停时浏览器那几路会当成没过、单独再跑一回，白费更久）。
set -u
cd ${0:A:h}/..
npm run -s build || exit 1
# 放 /tmp（和网页检查别的临时文件一处），不放系统临时文件夹：「应用」跑完要查那里有没有 himind 开头的残留
log=$(mktemp /tmp/himind-web-static.XXXXXX) || exit 1
trap 'rm -f -- $log' EXIT
{ npm run typecheck && npm run lint:boundaries && npm run test:tools && npm test; } >$log 2>&1 &
static=$!
zsh checks/browserCheck.sh &
browser=$!
wait $static && static_code=0 || static_code=$?
cat $log
(( static_code == 0 )) || print -r -- "✗ 网页的类型检查、模块边界、小测试没过（见上面）；浏览器那几路接着跑完"
wait $browser && browser_code=0 || browser_code=$?
(( static_code == 0 && browser_code == 0 ))
