// 视频没下到本机、又没有能在线放的地址时（哔哩哔哩，哔哩哔哩这条线第 06 张），信息行下面说为什么：没下成的写原因、能重试；原视频没有了的只写一句。
// 没下的（设置里没开、还没点过）、正在下的不出这一块。
import { Button } from '../../parts';
import type { FileState } from '../../media-files';

export function MissingVideo({ state, reason, onRetry }: { state: FileState; reason: string | null; onRetry(): void }) {
  if (state !== 'failed' && state !== 'gone') return null;
  return (
    <div className="vd-callout vd-missing" data-missing={state}>
      <div className="vd-missing-text">
        <div className="vd-callout-t">{state === 'gone' ? '原视频已不可访问' : '视频未能下载'}</div>
        <div className="vd-callout-s">{state === 'gone' ? '已保存的封面和简介不受影响。' : (reason ?? '请重试。')}</div>
      </div>
      {state === 'failed' && (
        <Button size="sm" onClick={onRetry}>
          重试
        </Button>
      )}
    </div>
  );
}
