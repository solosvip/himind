// 窗口和后台一起起来时（装好新版、开机后头一回打开），网页一打开就问的那一串，后台还答不了。
// 这时外框在等后台起来，不说「断了」，等到了直接说「在」（app/Sources/Shell/AgentWatch.swift）：各处照「断过又回来才再要一遍」写的，
// 就再也不问了（2026-12-22 用户拖 PDF 进窗口没反应：「现在能收哪几种」没问到，拖进来的一律不理）。
// 所以在这一层兜住：问的那会儿后台还没起来，等外框说它在了，原样再问一回；外框说不在，照旧回「没连上」。
interface Reply {
  status: number;
  body: unknown;
}

export interface FirstAsk {
  /** 外框说了一回后台在不在 */
  heard(online: boolean): void;
  /** 问一句（只给「读」用，改东西的不重发）。没连上（status 0）、之后外框又说了「在」的，原样再问一回 */
  ask(once: () => Promise<Reply>): Promise<Reply>;
}

export function firstAsk(): FirstAsk {
  let said = false;
  /** 外框说过几回「在」 */
  let ups = 0;
  let waiting: (() => void)[] = [];
  return {
    heard(online) {
      said = true;
      if (online) ups += 1;
      const now = waiting;
      waiting = [];
      for (const wake of now) wake();
    },
    async ask(once) {
      const before = ups;
      const reply = await once();
      if (reply.status !== 0) return reply;
      // 还没说过在不在：等它说了再定
      if (!said) await new Promise<void>((resolve) => waiting.push(resolve));
      return ups > before ? once() : reply;
    },
  };
}
