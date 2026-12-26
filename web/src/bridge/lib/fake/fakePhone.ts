// 假外框里手机收集那一条（第 1 段第 25 张工单，照后台 app/Sources/Agent/Phone/PhoneInbox.swift 的样子回）：开没开、收件箱怎样都记在内存里，刷新复原。
// 打开以后先是 checking，看完第一眼变成 state 摆的那样；关着时 state 是 off。
// 收件箱那一页的名单（公众号这条线第 09 张）是 waiting，移出去的记在 removed 里，撤销放回原来的位置；点「重试」的那条变成正在收，窗口里贴的加在最前、也是正在收。
// 检查经 window.__fakeShell.phone 摆布：看完第一眼是什么样、收过几条、有没有快捷指令的链接（null 是还没发布，不出二维码）、开关时回什么错。
import { ADD_WAITING_PATH, PHONE_INBOX_PATH, REMOVE_WAITING_PATH, RESTORE_WAITING_PATH, RETRY_WAITING_PATH, WAITING_PATH } from '../phoneProtocol';
import { later } from './pace';

export interface FakePhoneControls {
  on: boolean;
  /** 打开以后看完第一眼是什么样 */
  state: 'watching' | 'no_icloud' | 'denied' | 'failed';
  /** failed 时的原话 */
  message: string | null;
  collected: number;
  /** ISO 8601；还没收过是 null */
  collectedAt: string | null;
  shortcut: string | null;
  /** 开关时后台回这句错（null 是照常） */
  reject: string | null;
  /** 收件箱那一页的名单（后台回的样子）和移出去的那几条的地址；检查往里加、从里拿（存好了） */
  waiting: {
    source: string;
    url: string;
    received_at: string;
    via: 'inbox' | 'telegram' | 'stars' | 'window' | 'assistant';
    /** himind 自己去收的走到哪了（GitHub 的项目） */
    fetch?: { state: string; why?: string; until?: string; can_retry: boolean };
  }[];
  removed: string[];
}

type Reply = { status: number; body: unknown };

/** 照 shortcut 的样子画好的二维码（系统的二维码生成器画的，一格一个像素，网页放大） */
const QR = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACsAAAArCAYAAADhXXHAAAAAAXNSR0IArs4c6QAAADhlWElmTU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAAqACAAQAAAABAAAAK6ADAAQAAAABAAAAKwAAAABNFGXCAAADHklEQVRYCe2VgWpbQQwE69L//+XW4zBkUHQPUxKCIQe2pNWutL74xbe/9/PrRc7vF/H5sPlj9qv+Wi91s3+2W7jdbhv8wHge7ffZLEZensPE1Kmx3yin2GoWwkbucPsamxq55YmdNBqTZ208moVQkUvBydvrcvHy7RuZ0aMGrLpyyC/NTrJ1l84cjgtrwtwox5nPxP96wFjkUpY0rwlya+Mzpk6cy5t9dgG8GiYXI5pjgnyeDZsc6qPZLp/Caab15FLPvrW9TbNhq9lnP2lvjOGtMcSpsQeQt2f3KFm/s100c5cTzR0265ppTxzMY040t2dczdLcBHMJ9cZD3145zecee+6h33M0q6DRYQ6gti9GLEZuPfUTlzt5zl7NOgRSheKN9o0OJsqb+eSWV/3MV7MdxiBqXwxo34Hw5J445XbGKZdvvPxv4HKix8HtiZWjpj0xeOpnbk2cZzXbBQrEuoQeeDENle+MLcqfceOuZiU6QEMTt66x5vStyZnnLHFje3C3czS7GXWwg+RQ23Op2KzVGu2rF9/i+oBBVFxD5L4cJk8NdTXyJjZreGDoO1M9cb3ZOWgTy3GB9YkLLkcDaqnNJ0cucb1ZBru0SxjkC7E8F4F5qgcrpz1wTzlijevNQqiww+05pMvsybeWa1TTWI28GdebhaSYgR1qTp9cXjXk5cmRb22UT18O2DzrzXZRBQy3N3FqezPSm8Zam6MzRzPP7U54/9KkO0XSxB28RcfIpT7p5dq33uJ6syypCYXi1kQN2bOmNw2UUx5cjv236uP7+p11iVGZNUNdJkYUk08stzh8X/JOM9Qdb1bCjAzkGDHjEjH6NW5/4mrB1RrB5lnNQtpENQDHukvFNdhoj8jpDmcVe2O9vx/NQnEAeYc0t3fi0t9O+fSZCSY+d8C5NAthOw6k55LJgzN7U4dm481Z1usDZvMq+sldBndimpum4dKzXy1c54D3XJpVOMWtzYkuNyc2Z7FYTVQHbl3OA7+LP/wonMgIXN58jph6NeXJsec84ukcf8FOgu/EL78G32ls2/1jdruVz8Be6mb/AYGw136VxJn5AAAAAElFTkSuQmCC';

export function fakePhone() {
  const controls: FakePhoneControls = {
    on: false,
    state: 'watching',
    message: null,
    collected: 0,
    collectedAt: null,
    shortcut: 'https://www.icloud.com/shortcuts/0123456789abcdef0123456789abcdef',
    reject: null,
    waiting: [],
    removed: [],
  };
  /** 刚打开，还在看第一眼 */
  let looking = false;
  const state = () => (!controls.on ? 'off' : looking ? 'checking' : controls.state);
  const inbox = () => ({
    on: controls.on,
    state: state(),
    ...(state() === 'failed' && controls.message ? { message: controls.message } : {}),
    collected: controls.collected,
    ...(controls.collectedAt ? { collected_at: controls.collectedAt } : {}),
    ...(controls.shortcut ? { shortcut: controls.shortcut, qr: QR } : {}),
  });

  const list = (): Reply => ({ status: 200, body: { links: controls.waiting.filter((one) => !controls.removed.includes(one.url)) } });

  function waiting(method: string, path: string, body: string | undefined): Reply {
    if (method !== (path === WAITING_PATH ? 'GET' : 'POST')) return { status: 405, body: { error: `${path} 不收 ${method}` } };
    if (path === WAITING_PATH) return list();
    if (controls.reject) return { status: 500, body: { error: controls.reject } };
    const { url } = JSON.parse(body ?? '') as { url: string };
    if (path === RETRY_WAITING_PATH) {
      controls.waiting = controls.waiting.map((one) => (one.url === url ? { ...one, fetch: { state: 'running', can_retry: false } } : one));
      return list();
    }
    if (path === ADD_WAITING_PATH) {
      const added = { source: 'github', url, received_at: new Date().toISOString(), via: 'window' as const, fetch: { state: 'running', can_retry: false } };
      controls.waiting = [added, ...controls.waiting.filter((one) => one.url.toLowerCase() !== url.toLowerCase())];
      return list();
    }
    controls.removed = controls.removed.filter((one) => one !== url).concat(path === REMOVE_WAITING_PATH ? [url] : []);
    return list();
  }

  function answer(method: string, path: string, body: string | undefined): Reply | null {
    if ([WAITING_PATH, REMOVE_WAITING_PATH, RESTORE_WAITING_PATH, RETRY_WAITING_PATH, ADD_WAITING_PATH].includes(path)) return waiting(method, path, body);
    if (path !== PHONE_INBOX_PATH) return null;
    if (method === 'GET') return { status: 200, body: inbox() };
    if (method !== 'PUT') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    let on: unknown;
    try {
      on = (JSON.parse(body ?? '') as { on?: unknown }).on;
    } catch {
      return { status: 400, body: { error: '正文不是合法的 JSON' } };
    }
    if (typeof on !== 'boolean') return { status: 400, body: { error: 'on 要写 true 或 false' } };
    if (controls.reject) return { status: 500, body: { error: controls.reject } };
    if (on && !controls.on) {
      looking = true;
      later('phone', () => void (looking = false));
    }
    controls.on = on;
    return { status: 200, body: inbox() };
  }

  return { controls, answer };
}
