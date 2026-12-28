// 设置的「AI 功能」页（界面整理第 07 张）：存下以后 AI 替你做的几件事各怎么做——每样功能选用哪个模型（FeatureGroup）、
// 归类时挑的收藏原因（ReasonsGroup）、视频转文字（TranscribeGroup）、本机上慢慢算的那些什么时候算（LocalQueueTab）。
// 模型从哪来、接没接通在「模型」页。
import type { WindowShell } from '../../bridge';
import { usePromptsShown } from '../../prompts';
import './aiModels.css';
import { CoverPromptButton } from './CoverPromptButton';
import { FeatureGroup } from './FeatureGroup';
import { IntroRows } from './IntroRows';
import { LocalQueueTab } from './LocalQueueTab';
import { PhotoFilingRow } from './PhotoFilingRow';
import { ReasonsGroup } from './ReasonsGroup';
import { TranscribeGroup } from './TranscribeGroup';
import { useAIModels } from './useAIModels';
import { useChatGPT } from './useChatGPT';

export function AIFeaturesTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { ai, use, usedName, off } = useAIModels(shell, online);
  const login = useChatGPT(shell, online);
  const prompts = usePromptsShown(shell);
  return (
    <>
      <FeatureGroup
        ai={ai}
        chatgpt={login.state}
        disabled={off}
        prompts={prompts}
        photos={<PhotoFilingRow shell={shell} online={online} />}
        intros={(subscribed) => <IntroRows shell={shell} online={online} subscribed={subscribed} />}
        prompt={<CoverPromptButton shell={shell} disabled={off} />}
        onUse={(feature, id, options) => void use(feature, id, options)}
      />
      <ReasonsGroup shell={shell} online={online} />
      <TranscribeGroup shell={shell} online={online} tidyModel={usedName('tidyTranscript')} translateModel={usedName('translate')} />
      <LocalQueueTab shell={shell} online={online} />
    </>
  );
}
