// 没下到本机的哔哩哔哩视频，点封面马上在播放区里放（哔哩哔哩这条线第 07 张，2026-12-24 用户选「马上放，但只有 360P」）：
// 嵌哔哩哔哩官方的播放器（地址是后台给的 player，外框只放行这一种地址）。按钮、字幕是它自己的，放到哪、放没放完它不说。
// loading：框开着、还没载入好；ready：载入好了；offline：没联网，或者等了 LOAD_LIMIT 还没好（连不上时框不会说一声），换回封面，点了再试。
// open(第几秒)：从那一秒放；开着时再叫就重新载入。换一集就不算开着了。
import { useEffect, useState } from 'react';
import { LOAD_LIMIT } from './useYouTubeEmbed';

export type OnlinePhase = 'loading' | 'ready' | 'offline';

export interface OnlinePlayer {
  /** 没开是 null */
  phase: OnlinePhase | null;
  /** 框里放哪个地址；没开、换回封面了是 null */
  src: string | null;
  /** 第几回开：从别的一秒放、再试一回时框重新开 */
  round: number;
  open(at?: number): void;
  close(): void;
  onLoad(): void;
}

/** 从第几秒放写在地址后面 */
export const playerAt = (player: string, at: number) => (at > 0 ? `${player}&t=${Math.floor(at)}` : player);

export function useOnlinePlayer(player: string | null): OnlinePlayer {
  const [now, setNow] = useState<{ player: string; at: number; round: number; phase: OnlinePhase } | null>(null);
  const mine = now && now.player === player ? now : null;
  const round = mine?.round ?? 0;
  const loading = mine?.phase === 'loading';
  const settle = (phase: OnlinePhase) => setNow((one) => (one && one.phase === 'loading' ? { ...one, phase } : one));
  useEffect(() => {
    if (!loading) return;
    const late = window.setTimeout(() => settle('offline'), LOAD_LIMIT);
    return () => window.clearTimeout(late);
  }, [loading, round, player]);
  return {
    phase: mine?.phase ?? null,
    src: mine && mine.phase !== 'offline' ? playerAt(mine.player, mine.at) : null,
    round,
    open(at = 0) {
      if (player) setNow({ player, at, round: round + 1, phase: navigator.onLine ? 'loading' : 'offline' });
    },
    close: () => setNow(null),
    onLoad: () => settle('ready'),
  };
}
