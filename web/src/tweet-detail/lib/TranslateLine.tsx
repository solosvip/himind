// 正文下面那一行（第 1 段第 23 张工单，照 X 的「翻译帖子」）：外文、还没翻的是「翻译」，点了「正在翻译」；
// 翻好了是「译」小标加「显示原文」，切回原文后是「显示译文」；没翻成是「重试翻译」。不能翻、也没译文的不画。
// 按钮是推文里写成一段字的那一颗（tweet 的 TextButton，和视频下面的「转写」同一颗），在翻时前面一颗呼吸的点。
import type { Post } from '../../bridge';
import { TextButton, TranslatedMark } from '../../tweet';
import { useTranslating, type LineState } from './useTranslate';

const LABEL: Record<LineState, string> = {
  idle: '翻译',
  running: '正在翻译',
  failed: '重试翻译',
  translated: '显示原文',
  original: '显示译文',
};

export function TranslateLine({ post }: { post: Post }) {
  const translating = useTranslating();
  const state = translating?.line(post);
  if (!translating || !state) return null;
  return (
    <div className="td-translate" data-translate={state}>
      {state === 'translated' && <TranslatedMark />}
      <TextButton className="td-translate-button" busy={state === 'running'} onClick={() => translating.act(post)}>
        {LABEL[state]}
      </TextButton>
    </div>
  );
}
