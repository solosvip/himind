// 正文下面那一行（第 1 段第 23 张工单，照 X 的「翻译帖子」）：外文、还没翻的是「翻译」，点了「正在翻译」；
// 翻好了是「译」小标加「显示原文」，切回原文后是「显示译文」；没翻成是「重试翻译」。不能翻、也没译文的不画。
// 翻好一段换一段：第一条下面这一行写「正在翻译 35%」，后面一条细进度条（照字数算；一两段的不写）；滚出去了工具栏上留一个小的（TranslateBadge）。
// 翻到一半停下的，翻好的留着，写「已翻译 60%」和「继续翻译」。
// 后台自己翻的（待定第 274 张）：排着写「等待翻译」和「立即翻译」；没翻成写「自动翻译失败：」和原因，后面是「重试翻译」；
// 放在标题条里的（GitHub 的说明书）没地方写整句，原因放进悬停说明（brief）。
// 按钮是推文里写成一段字的那一颗（tweet 的 TextButton，和视频下面的「转写」同一颗），在翻时前面一颗呼吸的点。
import { useRef } from 'react';
import { translatedPercent, type Post } from '../../bridge';
import { Progress } from '../../parts';
import { SteadyReading, useTranslateWatch } from '../../translate-flow';
import { TextButton, TranslatedMark } from '../../tweet';
import { useTranslating, type LineState } from './useTranslate';

const LABEL: Record<LineState, string> = {
  idle: '翻译',
  waiting: '立即翻译',
  running: '正在翻译',
  paused: '继续翻译',
  failed: '重试翻译',
  translated: '显示原文',
  original: '显示译文',
};

export function TranslateLine({ post, brief = false }: { post: Post; brief?: boolean }) {
  const translating = useTranslating();
  const state = translating?.line(post);
  const progress = translating?.progress(post) ?? null;
  const percent = translatedPercent(progress);
  const running = state === 'running';
  const problem = state === 'failed' || state === 'paused' ? translating?.problem(post) : null;
  const line = useRef<HTMLDivElement>(null);
  useTranslateWatch(line, running ? percent : null);
  if (!translating) return null;
  // 整页只要第一条这里管一处：它自己不能翻的，评论换上中文时也要稳住
  const steady = translating.leads(post) && <SteadyReading at={translating.reached} />;
  if (!state) return steady || null;
  return (
    <div ref={line} className="td-translate" data-translate={state} data-percent={percent ?? undefined}>
      {steady}
      {state === 'translated' && <TranslatedMark />}
      {state === 'waiting' && <span className="td-translate-note">等待翻译</span>}
      {state === 'paused' && percent !== null && !problem && <span className="td-translate-note translate-percent">已翻译 {percent}%</span>}
      {problem && (
        <span className="td-translate-note" data-tip={brief ? problem : undefined}>
          {brief ? '自动翻译失败' : `自动翻译失败：${problem}`}
        </span>
      )}
      <TextButton className="td-translate-button" busy={running} onClick={() => translating.act(post)}>
        {LABEL[state]}
        {running && percent !== null && <span className="translate-percent">{percent}%</span>}
      </TextButton>
      {running && percent !== null && <Progress value={percent} moving label="翻译进度" />}
    </div>
  );
}
