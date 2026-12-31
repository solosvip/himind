// 打开了语义搜索没有（搜索第 05 张）。搜到的那一页照它多一颗「搜什么」（文字、图片、视频、全部，含不含评论）。
// 本机那个下好了、开着是 local；用着接口的向量模型是 online（待定第 303 张）：只认字，图片、视频搜不了；都没有是 null。
// 开起来问一回；后台连上、窗口回到前台、换了一页（从设置里开关过回来）再问一回。问不到当没打开（只有关键词搜索）。
import { useEffect, useState } from 'react';
import type { WindowShell } from '../../bridge';
import { pageKey, useNav } from '../../nav';

export type Meaning = 'local' | 'online' | null;

export function useSemanticOn(shell: WindowShell): Meaning {
  const [on, setOn] = useState<Meaning>(null);
  const here = pageKey(useNav().page);
  useEffect(() => {
    let live = true;
    const ask = () =>
      void shell.settings.local().then((result) => {
        if (!live || !result.ok) return;
        const { meaning } = result.value;
        setOn(!meaning ? null : meaning.online === undefined ? 'local' : 'online');
      });
    ask();
    const stop = shell.subscribe((event) => {
      if ((event.type === 'agent' && event.online) || (event.type === 'active' && event.active)) ask();
    });
    return () => {
      live = false;
      stop();
    };
  }, [shell, here]);
  return on;
}
