// 详情问后台这一篇存下了什么（公众号这条线第 18 张；普通网页的正文也从这里来，网页这条线第 02 张）。
import { useEffect, useState } from 'react';
import type { Item, Result, SavedArticle, Shell } from '../../bridge';

/** 后台的回话；还没回是 null。换一篇、这一篇变了（插件又存了一回，有原版了）重新问，前一回迟到的回话不算数 */
export function useSavedArticle(shell: Shell, item: Item): Result<SavedArticle> | null {
  const { id } = item;
  const [answer, setAnswer] = useState<{ id: number; result: Result<SavedArticle> } | null>(null);
  useEffect(() => {
    let live = true;
    // 再问没问成的，留着上一回问到的，不把正看着的换成一句报错
    void shell.savedArticle(id).then((result) => live && setAnswer((now) => (!result.ok && now?.id === id && now.result.ok ? now : { id, result })));
    return () => {
      live = false;
    };
  }, [shell, id, item]);
  return answer?.id === id ? answer.result : null;
}
