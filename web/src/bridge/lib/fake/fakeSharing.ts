// 假外框里设置「给其他 AI 用」里「本地模型」那几条（本地模型共享第 03 张，照后台 app/Sources/Agent/Sharing/ModelSharing.swift、Window/SharingRoutes.swift 的样子回）：
// 开没开、有哪些程序、密钥记在内存里，刷新复原；用得上的模型照 fakeLocal 里语义搜索开没开。
// 检查和小样经 window.__fakeShell.local.sharing 摆布；小样也能在地址后面写 ?sharing=<样子> 一上来就是那个样子（SHARING_SCENES 那几种）。
import { SHARING_CHANGE_PATH, SHARING_KEY_PATH, SHARING_PATH, SHARING_PATHS } from '../sharingProtocol';

type Reply = { status: number; body: unknown };

export interface FakeProgram {
  id: string;
  name: string;
  key: string;
  added: string;
  lastUsed: string | null;
  today: { requests: number; texts: number; seconds: number };
}

export interface FakeSharingControls {
  on: boolean;
  address: string;
  programs: FakeProgram[];
  /** 端口被别的程序占着时后台说的那句；null 是开着 */
  error: string | null;
  /** 小样、检查要看好几个模型时往这里加（语音识别还没共享出去时，先拿它看列出来的样子） */
  extraModels: { name: string; kind: string }[];
}

/** 小样一上来的样子：没打开、打开了还没有程序、有两个程序、端口被别的程序占着 */
export const SHARING_SCENES = ['off', 'empty', 'two', 'taken'] as const;
export type SharingScene = (typeof SHARING_SCENES)[number];

/** 地址后面的 ?sharing=<样子>（小样用）；没写、写错是 null */
export function sharingScene(search: string): SharingScene | null {
  const asked = new URLSearchParams(search).get('sharing');
  return SHARING_SCENES.find((one) => one === asked) ?? null;
}

const pad = (value: number) => String(value).padStart(2, '0');
/** 照后台的写法：「2026-12-04 21:05」 */
const minute = (date: Date) => `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
const ago = (hours: number) => minute(new Date(Date.now() - hours * 3_600_000));

function newKey(): string {
  const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  const bytes = crypto.getRandomValues(new Uint8Array(40));
  return `hm-${Array.from(bytes, (one) => letters[one % letters.length]).join('')}`;
}

function program(id: string, name: string, added: number, lastUsed: number | null, requests: number, texts: number): FakeProgram {
  return { id, name, key: newKey(), added: ago(added), lastUsed: lastUsed === null ? null : ago(lastUsed), today: { requests, texts, seconds: 0 } };
}

/** usable：现在别的程序用得上的模型（照 fakeLocal 里开没开） */
export function fakeSharing(scene: SharingScene | null, usable: () => { name: string; kind: string }[]) {
  const controls: FakeSharingControls = {
    on: scene !== null && scene !== 'off',
    address: 'http://127.0.0.1:17862/v1',
    programs: scene === 'two' || scene === 'taken' ? [program('p1', '记忆系统', 30, 0.2, 128, 3412), program('p2', 'Obsidian 插件', 70, 26, 0, 0)] : [],
    error: scene === 'taken' ? '端口 17862 被别的程序占着，别的程序暂时用不了 himind 的本地模型' : null,
    extraModels: [],
  };
  let next = 3;

  const state = (added: { id: string; key: string } | null = null) => ({
    on: controls.on,
    address: controls.address,
    programs: controls.programs.map(({ key: _key, lastUsed, ...one }) => ({ ...one, last_used: lastUsed })),
    models: [...usable(), ...controls.extraModels],
    error: controls.error,
    added,
  });
  const bad = (error: string, status = 400): Reply => ({ status, body: { error } });

  function change(asked: Record<string, unknown>): Reply {
    const given = ['on', 'add', 'remove'].filter((field) => asked[field] !== undefined);
    if (given.length !== 1) return bad('正文要写 {"on": true}、{"add": "程序的名字"}、{"remove": "程序的编号"} 里的一样');
    if (typeof asked.on === 'boolean') {
      controls.on = asked.on;
      return { status: 200, body: state() };
    }
    if (typeof asked.add === 'string') {
      const name = asked.add.trim();
      if (!name || [...name].length > 40) return bad('程序的名字要写 1～40 个字');
      const added = { id: `p${next++}`, name, key: newKey(), added: minute(new Date()), lastUsed: null, today: { requests: 0, texts: 0, seconds: 0 } };
      controls.programs.push(added);
      return { status: 200, body: state({ id: added.id, key: added.key }) };
    }
    controls.programs = controls.programs.filter((one) => one.id !== asked.remove);
    return { status: 200, body: state() };
  }

  return {
    controls,
    paths: SHARING_PATHS,
    answer(method: string, path: string, raw: string | undefined): Reply {
      if (path === SHARING_PATH) return method === 'GET' ? { status: 200, body: state() } : bad(`${path} 不收 ${method}`, 405);
      if (method !== 'POST') return bad(`${path} 不收 ${method}`, 405);
      let asked: Record<string, unknown>;
      try {
        asked = JSON.parse(raw ?? '') as Record<string, unknown>;
      } catch {
        return bad('正文读不懂');
      }
      if (path === SHARING_CHANGE_PATH) return change(asked);
      if (path !== SHARING_KEY_PATH) return bad(`没有这个接口：${path}`, 404);
      const one = controls.programs.find((each) => each.id === asked.id);
      return one ? { status: 200, body: { id: one.id, key: one.key } } : bad('没有这个程序，可能已经删掉了', 404);
    },
  };
}
