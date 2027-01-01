// 知识树还一个主题都没有时那一页的接线：助手的模型选了没有、在拆几条、待归类几项，照这些写现在该做什么（knowledge-tree 的 firstWords；开着自动读取的是 readingWords）；点了去哪。
import { useEffect, useMemo, useState } from 'react';
import { STUDY_SIGN, type AIFeature, type AIModels, type KnowledgeTree, type StudyState, type WindowShell } from '../../bridge';
import { FirstTree, firstWords, readingWords, type FirstGo } from '../../knowledge-tree';
import { kbPage, navGo } from '../../nav';
import { openProgress, useSplitSummary } from '../../save-to-library';
import { recipientOf, settingsTab } from '../../settings';

/** 上回问到的：走回来先照它画，不空一下 */
let asked: AIModels | null | undefined;
let studied: StudyState | null | undefined;

/** 每样功能分给哪个模型：走进这一页时问一回（选模型要去设置，回来就是重新走进来）；没要到是 null */
function useModels(shell: WindowShell): AIModels | null | undefined {
  const [ai, setAI] = useState(asked);
  useEffect(() => {
    let left = false;
    void shell.ai.list().then((got) => {
      asked = got.ok ? got.value : null;
      if (!left) setAI(asked);
    });
    return () => {
      left = true;
    };
  }, [shell]);
  return ai;
}

/** 自动读到哪了，读着跟着变；关着、没问到是 null，还在问是 undefined */
function useReading(shell: WindowShell): StudyState | null | undefined {
  const [state, setState] = useState(studied);
  useEffect(() => {
    let left = false;
    const ask = () =>
      void shell.study.state().then((got) => {
        studied = got.ok && got.value.on ? got.value : null;
        if (!left) setState(studied);
      });
    ask();
    const stop = shell.subscribe((event) => void (event.type === 'kb' && event.ids?.includes(STUDY_SIGN) && ask()));
    return () => {
      left = true;
      stop();
    };
  }, [shell]);
  return state;
}

/** 发给谁：没选是 null，没问到是 undefined */
const chosen = (ai: AIModels | null, feature: AIFeature) => {
  const id = ai?.uses[feature];
  return ai ? (id === undefined ? null : recipientOf(ai, id)) : undefined;
};

export function BlankTree({ shell, tree, items }: {
  shell: WindowShell;
  tree: KnowledgeTree;
  /** 收藏的列表：头一个收过东西的来源 */
  items: string;
}) {
  const ai = useModels(shell), study = useReading(shell);
  const { splitting, settling: placing, paused, failed, unplaced } = useSplitSummary(shell);
  const words = useMemo(() => {
    if (ai === undefined || study === undefined) return null;
    const trunks = tree.trunks.map((one) => one.name), { waiting } = tree;
    if (study) {
      const settle = chosen(ai, 'knowledgeSettle');
      return readingWords({ settle, waiting, trunks, reading: { left: study.waiting, read: study.month.items, older: study.older, stopped: study.stopped } });
    }
    return firstWords({
      saved: tree.river.heaps.reduce((sum, heap) => sum + heap.items, 0), model: chosen(ai, 'assistant'), waiting, trunks,
      splitting, settling: placing, paused: paused?.why ?? null, failed: failed.length + unplaced.length,
    });
  }, [ai, study, tree, splitting, placing, paused?.why, failed.length, unplaced.length]);
  if (!words) return null;
  const go: Record<FirstGo, () => void> = {
    models: () => navGo(settingsTab('AI 功能'), { root: true }),
    directions: () => navGo(settingsTab('知识库'), { root: true }),
    items: () => navGo({ source: items, path: [] }, { root: true }),
    waiting: () => navGo(kbPage(['waiting'])),
    progress: openProgress,
  };
  return <FirstTree tree={tree} words={words} onGo={(where) => go[where]()} />;
}
