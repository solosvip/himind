// 「已用空间」（第 1 段第 46 张）：资料库页和统计页（统计页第 02 张的「媒体」）共用一份——useRemote 照名字记着，换页不再从头要。
// 大的资料库数一遍要几分钟，后台先给上回数的、在后台重数；这时隔两秒再要一回，数完换成新的。
import { useEffect, useState } from 'react';
import type { Storage, WindowShell } from '../../bridge';
import { useRemote, valueOf, type RemoteHandle } from './useRemote';

/** 后台在重数时隔多久再要一回 */
const COUNTING_POLL = 2000;

export function useStorage(shell: WindowShell, online: boolean | null): RemoteHandle<Storage> {
  const [every, setEvery] = useState<number | undefined>(undefined);
  const storage = useRemote('已用空间', () => shell.settings.storage(), { online, every });
  const counting = valueOf(storage.remote)?.measuring === true;
  useEffect(() => setEvery(counting ? COUNTING_POLL : undefined), [counting]);
  return storage;
}
