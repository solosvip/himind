// 窗口常常一开好几天：照「今天」算出来的东西，过了零点要重新算。
// 不照离零点还有多久定一个钟：电脑睡着时钟不走，睡了一夜就晚一夜。隔一会儿看一眼换没换日子，醒来最多晚这么一会儿。
const EVERY = 60_000;

const listeners = new Set<() => void>();
const today = () => new Date().toDateString();
let seen = '';
let timer: ReturnType<typeof setInterval> | undefined;

function look() {
  if (seen === today()) return;
  seen = today();
  for (const one of [...listeners]) one();
}

/** 换了一天就叫一声；回的是不再叫 */
export function onNewDay(listener: () => void): () => void {
  if (listeners.size === 0) {
    seen = today();
    timer = setInterval(look, EVERY);
  }
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
    if (listeners.size === 0) clearInterval(timer);
  };
}
