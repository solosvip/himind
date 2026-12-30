// 打开了语义搜索没有（搜索第 05 张）：下好了、开着。搜到的那一页照它多一颗「搜什么」（文字、图片、视频、全部，含不含评论）。
// 开起来问一回；后台连上、窗口回到前台、换了一页（从设置里开关过回来）再问一回。问不到当没打开（只有关键词搜索）。
import { useEffect, useState } from 'react';
import type { WindowShell } from '../../bridge';
import { pageKey, useNav } from '../../nav';

export function useSemanticOn(shell: WindowShell): boolean {
  const [on, setOn] = useState(false);
  const here = pageKey(useNav().page);
  useEffect(() => {
    let live = true;
    const ask = () =>
      void shell.settings.local().then((result) => {
        if (live && result.ok) setOn(result.value.models.some((one) => one.key === 'semantic' && one.state === 'ready' && one.on));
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
