// 评论区标题那一行的「全部翻译」（Reddit这条线第 09 张，几条一组在 translateGroups.ts）：推特、Reddit 的评论区一样（同一个 CommentsSection）。
// 还有外文评论没翻是「全部翻译」，点了写「翻译中 3/12」、前面一颗呼吸的点，再点一下停下（悬停说「停止翻译」）；
// 翻完是「全部显示原文」，切回原文后是「全部显示译文」；上回没翻成是「重试全部翻译」。评论都不能翻、也没翻过的不画。
// 后台自己正翻着这一条的（待定第 274 张）写「正在翻译」，点了不算；后台没翻成的写「重试全部翻译」，悬停说为什么。
import { Button, StatusDot } from '../../parts';
import type { AllState } from './translateGroups';
import { useTranslating } from './useTranslate';

const LABEL: Record<Exclude<AllState, 'running'>, string> = {
  idle: '全部翻译',
  auto: '正在翻译',
  failed: '重试全部翻译',
  translated: '全部显示原文',
  original: '全部显示译文',
};

export function TranslateAll() {
  const translating = useTranslating();
  const line = translating?.all();
  if (!translating || !line) return null;
  if (line.state === 'running') {
    return (
      <Button variant="plain" className="replies-translate" data-translate="running" data-tip="停止翻译" onClick={() => translating.actAll()}>
        <StatusDot state="running" />
        翻译中 {line.done}/{line.total}
      </Button>
    );
  }
  return (
    <Button
      variant="plain"
      className="replies-translate"
      data-translate={line.state}
      data-tip={line.problem && `自动翻译失败：${line.problem}`}
      busy={line.state === 'auto'}
      onClick={() => translating.actAll()}
    >
      {LABEL[line.state]}
    </Button>
  );
}
