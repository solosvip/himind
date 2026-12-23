// 第一次打开 himind 时资料库放哪（第 1 段第 36 张）：外框说 setup（还没定放哪，网页出第一屏），网页叫外框换一个位置、就放这里。
// 这几样是外框自己的事（弹面板、记位置、定了才登记后台），不经后台；消息的格式在 protocol.ts，和外框（app/Sources/Shell/BridgeMessage.swift）
// 照同一份样例（app/Tests/Samples/WindowMessages.json 的 setup、libraryOffer、pickLibrary、useLibrary）。
import { isFields, parseOffer, type LibraryOffer, type Outgoing } from './protocol';
import type { Result } from './shell';

type Reply = { status: number; body: unknown };

/** 第一屏要的：换一个位置（点了取消是 null）、就放这里（外框记下以后登记后台、连上，后台在了会说 agent online） */
export interface SetupApi {
  /** 外框说过还没定放哪、网页这边也还没定好：第一屏给的位置；不是第一次打开、已经定好了是 null */
  pending(): LibraryOffer | null;
  pick(): Promise<Result<LibraryOffer | null>>;
  use(path: string): Promise<Result<{ path: string }>>;
}

/** 桥给的：发一条要回话的消息；把回话读成结果（不是 200 的是没照办，原因在 error）。heard：外框说了 setup（桥收到时交过来） */
export function setupApi(shell: {
  ask(message: (id: number) => Outgoing): Promise<Reply>;
  read<T>(reply: Reply, parse: (body: unknown) => T | null, what: string): Result<T>;
}): SetupApi & { heard(offer: LibraryOffer): void } {
  let pending: LibraryOffer | null = null;
  return {
    pending: () => pending,
    heard(offer) {
      pending = offer;
    },
    async pick() {
      const reply = await shell.ask((id) => ({ type: 'library', id, action: 'pick' }));
      return reply.status === 200 && reply.body === null ? { ok: true, value: null } : shell.read(reply, parseOffer, '所选位置');
    },
    async use(path) {
      const reply = await shell.ask((id) => ({ type: 'library', id, action: 'use', path }));
      const used = shell.read(reply, (body) => (isFields(body) && typeof body.path === 'string' ? { path: body.path } : null), '资料库的位置');
      // 定好了（409 是别处已经定好了）：网页重新挂上时不再出第一屏
      if (used.ok || reply.status === 409) pending = null;
      return used;
    },
  };
}
