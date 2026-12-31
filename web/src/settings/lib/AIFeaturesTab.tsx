// 设置的「AI 功能」页（界面整理第 07 张）：存下以后 AI 替你做的几件事各怎么做——每样功能选用哪个模型（FeatureGroup）、
// 归类时挑的收藏原因（ReasonsGroup）、视频转文字（TranscribeGroup）、本机上慢慢算的那些什么时候算（LocalQueueTab）。
// 模型从哪来、接没接通在「模型」页。
import type { AIFeature, Automatic, WindowShell } from '../../bridge';
import './aiModels.css';
import { AutomaticRow } from './AutomaticRow';
import { AutoTranslateRows } from './AutoTranslateRows';
import { CoverPromptButton } from './CoverPromptButton';
import { FeatureGroup } from './FeatureGroup';
import { IntroRows } from './IntroRows';
import { LocalQueueTab } from './LocalQueueTab';
import { PhotoFilingRow } from './PhotoFilingRow';
import { ReasonsGroup } from './ReasonsGroup';
import { TranscribeGroup } from './TranscribeGroup';
import { paidBy } from './paidBy';
import { useAIModels } from './useAIModels';
import { useChatGPT } from './useChatGPT';

/** 哪样功能有自动做的那一半、叫什么、开着关着各写哪一句（待定第 302 张）。paid：花的是谁的钱 */
const AUTOMATIC: Partial<Record<AIFeature, { which: Automatic; name: string; desc(on: boolean, paid: string): string }>> = {
  dailyCheck: {
    which: 'check', name: '每天自动检查',
    desc: (on, paid) => (on ? `每天晚上 9 点检查，${paid}` : '已关闭，可在「助手」中点「立即检查」'),
  },
  quickDecide: {
    which: 'filing', name: '保存后自动归类',
    desc: (on, paid) => (on ? `有把握的才放进分类，${paid}` : '已关闭，新建分类时仍可查找适合的收藏'),
  },
  promptGather: {
    which: 'prompts', name: '保存后自动识别提示词',
    desc: (on, paid) => (on ? `有提示词的自动整理，${paid}` : '已关闭，可在收藏的右键菜单中选择「整理提示词」'),
  },
  projectIntro: {
    which: 'intros', name: '保存后自动生成介绍',
    desc: (on, paid) => (on ? `新收藏的项目自动生成，${paid}` : '已关闭，可在项目中点「生成」'),
  },
};

export function AIFeaturesTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { ai, use, usedName, off } = useAIModels(shell, online);
  const login = useChatGPT(shell, online);
  return (
    <>
      <FeatureGroup
        ai={ai}
        chatgpt={login.state}
        disabled={off}
        automatic={(feature, subscribed) => {
          const one = AUTOMATIC[feature];
          return one && <AutomaticRow {...{ shell, online }} which={one.which} name={one.name} desc={(on) => one.desc(on, paidBy(subscribed))} />;
        }}
        photos={<PhotoFilingRow shell={shell} online={online} />}
        translating={(chosen, subscribed) => <AutoTranslateRows shell={shell} online={online} chosen={chosen} subscribed={subscribed} />}
        intros={(chosen, subscribed) => <IntroRows shell={shell} online={online} chosen={chosen} subscribed={subscribed} />}
        prompt={<CoverPromptButton shell={shell} disabled={off} />}
        onUse={(feature, id, options) => void use(feature, id, options)}
      />
      <ReasonsGroup shell={shell} online={online} />
      <TranscribeGroup shell={shell} online={online} tidyModel={usedName('tidyTranscript')} translateModel={usedName('translate')} />
      <LocalQueueTab shell={shell} online={online} />
    </>
  );
}
