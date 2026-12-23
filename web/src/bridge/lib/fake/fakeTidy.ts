// 假外框里的「整理备份」（备份整理第 04～07 张，照后台 app/Sources/Agent/Backup/Backups+Tidy.swift、Backups+Erase.swift 的样子回）。
// 检查经 window.__fakeShell.backup.tidy 摆布：items 是四类差异（后台的写法），记决定照后台的规矩挑（本机异常不能只留在备份、不能从备份删除；
// 仅在本机、本机已更新不用决定）。选了恢复的马上一条条取回（running 的 phase 是 restore），取回的那条不在了，restoreFail 里的记上原因；
// 选了从备份删除的记上 7 天后的期限，点了立即删除的先备份一回再删（phase 是 erase）。只有一个连着的备份位置时才做得了，没连着的等着。
// 和后台一样：整条恢复放不回去的（refuse 里的）记决定那一下就写上原因；删不掉的（eraseFail）不删，原因写在 erase_message，过一会儿再来。
import { TIDY_DECIDE_PATH, TIDY_ERASE_PATH, TIDY_KINDS, TIDY_PATH, TIDY_REGRET_DAYS, type TidyChoice, type TidyKind } from '../tidyProtocol';

/** 照后台回的样子写的一条（字段名带下划线，没有的不写） */
export interface FakeTidyItem {
  kind: TidyKind;
  folder: string;
  id?: number;
  source: string;
  title: string;
  images: number;
  videos: number;
  /** 不写是 0（检查里只有看「文件」时才写） */
  files?: number;
  whole: boolean;
  bytes?: number;
  at: string;
  lost: boolean;
  places: string[];
  choice?: TidyChoice;
  due?: string;
  problem?: string;
}

export interface FakeTidyControls {
  items: FakeTidyItem[];
  /** 取回一条、删一批要多久（毫秒） */
  restoreWait: number;
  eraseWait: number;
  /** 取回时没成的：文件夹 → 原因 */
  restoreFail: Record<string, string>;
  /** 记决定那一下就不让恢复的（整条收藏又收藏过、有同名文件夹）：文件夹 → 原因 */
  refuse: Record<string, string>;
  /** 从备份恢复停下的原因（备份页那一行写它） */
  message: string | null;
  /** 从备份删除时删不掉的原因（「「T7」：此位置不允许删除文件……」）；null 是删得掉 */
  eraseFail: string | null;
  /** 旧后台：备份的回话里不写 tidy，列一类回 404 */
  absent: boolean;
  /** 网页送来的记决定、立即删除，一回一条（检查看送的对不对） */
  sent: { path: string; body: Record<string, unknown> }[];
  /** 备份位置刚连上（后台每分钟看一回）：有定了的接着做 */
  kick(): void;
}

type Reply = { status: number; body: unknown };

/** 备份那边给的：现在在不在忙、改正在做什么、备份一回、等一步（检查停住了的等放开）、连着的备份位置 */
export interface FakeTidyHost {
  busy(): boolean;
  running(phase: 'restore' | 'erase' | null, destination?: string, fraction?: number): void;
  backup(): Promise<void>;
  pass(step: 'restore' | 'erase', ms: number): Promise<unknown>;
  reachable(): string | null;
  state(): unknown;
  /** 这几个文件夹的差异动了（定了、取回来了、没成）：详情里那几处跟着换（备份整理第 10 张，fakeDetailBackup.ts） */
  touched?(folders: readonly string[]): void;
}

export const TIDY_PATHS = [TIDY_PATH, TIDY_DECIDE_PATH, TIDY_ERASE_PATH];

const DAY = 86_400_000;

export function fakeTidy(host: FakeTidyHost) {
  const controls: FakeTidyControls = {
    items: [],
    restoreWait: 120,
    eraseWait: 600,
    restoreFail: {},
    refuse: {},
    message: null,
    eraseFail: null,
    absent: false,
    sent: [],
    kick: () => void work(),
  };
  let working = false;
  let eraseAsked = false;
  /** 上回没删成的原因（后台的 erasePauses） */
  let erasePause: string | null = null;

  const counts = () => {
    const { items } = controls;
    const count = (pick: (one: FakeTidyItem) => boolean) => items.filter(pick).length;
    const dues = items.filter((one) => one.choice === 'delete' && one.due).map((one) => one.due!).sort();
    return {
      only: count((one) => one.kind === 'only' && !one.choice),
      broken: count((one) => one.kind === 'broken' && !one.choice),
      kept: count((one) => one.choice === 'keep'),
      restoring: count((one) => one.choice === 'restore' && !one.problem),
      failed: count((one) => one.choice === 'restore' && !!one.problem),
      deleting: count((one) => one.choice === 'delete'),
      ...(dues[0] ? { due: dues[0] } : {}),
      ...(controls.message ? { message: controls.message } : {}),
      ...(erasePause && items.some((one) => one.choice === 'delete') ? { erase_message: erasePause } : {}),
    };
  };

  /** 先取回定了恢复的；没有要取回的、点过立即删除的，备份一回再删到了期限的 */
  async function work() {
    if (working) return;
    working = true;
    try {
      while (!host.busy()) {
        const place = host.reachable();
        if (!place) return;
        const next = controls.items.filter((one) => one.choice === 'restore' && !one.problem);
        if (next.length) {
          for (const [index, one] of next.entries()) {
            host.running('restore', place, index / next.length);
            await host.pass('restore', controls.restoreWait);
            const why = controls.restoreFail[one.folder];
            if (why) one.problem = why;
            else controls.items = controls.items.filter((each) => each !== one);
            host.touched?.([one.folder]);
          }
          host.running(null);
          continue;
        }
        const due = controls.items.filter((one) => one.choice === 'delete' && one.due && Date.parse(one.due) <= Date.now());
        if (!due.length || !eraseAsked) return;
        eraseAsked = false;
        await host.backup();
        host.running('erase', place, 0);
        await host.pass('erase', controls.eraseWait);
        erasePause = controls.eraseFail;
        if (!erasePause) controls.items = controls.items.filter((one) => !due.includes(one));
        host.running(null);
        if (erasePause) return;
      }
    } finally {
      working = false;
    }
  }

  function decide(body: Record<string, unknown>): Reply {
    const rows = Array.isArray(body.decisions) ? (body.decisions as Record<string, unknown>[]) : null;
    if (!rows) return { status: 400, body: { error: 'decisions 要写成一列' } };
    for (const row of rows) {
      if (row.kind === 'local' || row.kind === 'updated') return { status: 400, body: { error: `${row.kind as string} 这一类不用决定` } };
      if (row.kind === 'broken' && row.choice === 'keep') return { status: 400, body: { error: '本机异常不能只留在备份' } };
      if (row.kind === 'broken' && row.choice === 'delete') return { status: 400, body: { error: '本机异常不能从备份删除' } };
    }
    const due = new Date(Date.now() + TIDY_REGRET_DAYS * DAY).toISOString();
    for (const row of rows) {
      for (const one of controls.items.filter((each) => each.kind === row.kind && each.folder === row.folder)) {
        const choice = row.choice as TidyChoice | null;
        if (choice) one.choice = choice;
        else delete one.choice;
        delete one.problem;
        if (choice === 'delete') one.due = due;
        else delete one.due;
        const refused = controls.refuse[one.folder];
        if (choice === 'restore' && refused) one.problem = refused;
      }
    }
    host.touched?.(rows.map((row) => String(row.folder)));
    void work();
    return { status: 200, body: host.state() };
  }

  async function answer(method: string, path: string, raw: string | undefined, query: URLSearchParams): Promise<Reply> {
    if (controls.absent) return { status: 404, body: { error: `没有这个接口：${path}` } };
    if (path === TIDY_PATH) {
      if (method !== 'GET') return { status: 405, body: { error: `${path} 不收 ${method}` } };
      const kind = TIDY_KINDS.find((one) => one === query.get('kind'));
      if (!kind) return { status: 400, body: { error: 'kind 要是 only、broken、local 或者 updated' } };
      const items = controls.items.filter((one) => one.kind === kind).sort((a, b) => b.at.localeCompare(a.at));
      return { status: 200, body: { items: items.map((one) => ({ files: 0, ...one })) } };
    }
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    let body: Record<string, unknown> = {};
    try {
      body = JSON.parse(raw ?? '{}') as Record<string, unknown>;
    } catch {
      return { status: 400, body: { error: '正文读不懂' } };
    }
    controls.sent.push({ path, body });
    if (path === TIDY_DECIDE_PATH) return decide(body);
    const folders = Array.isArray(body.folders) ? (body.folders as string[]) : null;
    if (!folders) return { status: 400, body: { error: 'folders 要写成一列' } };
    const now = new Date().toISOString();
    for (const one of controls.items.filter((each) => each.choice === 'delete' && folders.includes(each.folder))) one.due = now;
    eraseAsked = true;
    erasePause = null;
    void work();
    return { status: 200, body: host.state() };
  }

  return { controls, counts, answer, work };
}
