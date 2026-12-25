// 问后台的一句好几秒没回时，往日志里记一笔：等了几秒、这条连接两头各是什么样。
// 为什么：偶发的几回都是「一句没回、别的照常」（待定 234、251），只看得到窗口一直转圈，看不出卡在哪头：
//   后台那头有收到没读的 → 后台没去读；两头都空着 → 后台读了、还没答；这头有收到没读的，或后台那头已经关了 → 后台答了，没收到。
import { readFileSync } from 'node:fs';

const STATES = { '01': '连着', '04': '自己关了', '05': '自己关了', '08': '对面关了', '06': '都关了' };
/** 从 Linux 的连接表里挑出这条连接的两头；别的系统没有这张表，不写 */
export function twoEnds(port, table = readTable()) {
  if (!port || !table) return '';
  const mine = `:${port.toString(16).toUpperCase().padStart(4, '0')}`;
  const said = [];
  for (const line of table.split('\n')) {
    const [, local, remote, state, queues] = line.trim().split(/\s+/);
    const side = local?.endsWith(mine) ? '这头' : remote?.endsWith(mine) ? '后台那头' : null;
    if (!side) continue;
    const [unsent, unread] = queues.split(':').map((one) => parseInt(one, 16));
    said.push(`${side}${STATES[state] ?? `状态 ${state}`}，收到没读 ${unread} 字节、没送到 ${unsent} 字节`);
  }
  return said.length ? `：${said.join('；')}` : '：两头都不在了';
}
function readTable() {
  try { return readFileSync('/proc/net/tcp', 'utf8'); } catch { return ''; }
}

/** 包住一句问话：过 5 秒、20 秒还没回各记一笔，后来回了也记。`ask(watch)` 开问，把那个请求交给 watch */
export async function noticeSlow(name, log, ask) {
  const from = Date.now();
  const passed = () => `${((Date.now() - from) / 1000).toFixed(1)} 秒`;
  let request;
  const notes = [5, 20].map((after) => setTimeout(() => log(`后台还没回：${name}（${passed()}）${twoEnds(request?.socket?.localPort)}`), after * 1000));
  try {
    const reply = await ask((one) => { request = one; });
    if (Date.now() - from > 5000) log(`后台回了：${name}（${passed()}）`);
    return reply;
  } finally {
    notes.forEach(clearTimeout);
  }
}
