// 设置的「AI 功能」页（界面整理第 07 张）：存下以后 AI 替你做的几件事各怎么做——每样功能选用哪个模型（FeatureGroup）、
// 归类时挑的收藏原因（ReasonsGroup）、视频转文字（TranscribeGroup）、本机上慢慢算的那些什么时候算（LocalQueueTab）。
// 模型从哪来、接没接通在「模型」页。
import { LOCAL_PICTURES_ID, LOCAL_VECTORS_ID, MAC_PICTURES_ID,
  type AIFeature, type AIUseOptions, type Automatic, type LocalModel, type WindowShell } from '../../bridge';
import { navGo, SETTINGS } from '../../nav';
import { showToast } from '../../parts';
import './aiModels.css';
import { AutomaticRow } from './AutomaticRow';
import { AutoTranslateRows } from './AutoTranslateRows';
import { CoverPromptButton } from './CoverPromptButton';
import { FeatureGroup } from './FeatureGroup';
import { IntroRows } from './IntroRows';
import { LocalQueueTab } from './LocalQueueTab';
import { PhotoFilingRow } from './PhotoFilingRow';
import { PictureWordsRow } from './PictureWordsRow';
import { ReasonsGroup } from './ReasonsGroup';
import { TranscribeGroup } from './TranscribeGroup';
import { paidBy } from './paidBy';
import { useAIModels } from './useAIModels';
import { n } from './queueState';
import { useChatGPT } from './useChatGPT';
import { useRemote, valueOf } from './useRemote';

/** 本地处理的进度后台不推，这一页开着时隔一会儿再要一次 */
const POLL = 800;
/** 「语义搜索」里本地模型那一项后面写什么；下好了不写 */
const OWN: Record<LocalModel['state'], string | undefined> = { none: '未下载', failed: '未下载', paused: '未下载', downloading: '正在下载', ready: undefined };

/** 哪样功能有自动做的那一半、叫什么、开着关着各写哪一句（待定第 302 张）。paid：花的是谁的钱 */
const AUTOMATIC: Partial<Record<AIFeature, { which: Automatic; name: string; desc(on: boolean, paid: string): string }>> = {
  assistant: {
    which: 'web', name: '上网查找',
    desc: (on) => (on ? '需要时搜索并打开网页，搜索词会发送给 DuckDuckGo 或 360 搜索' : '已关闭，只使用收藏和模型已有的知识回答'),
  },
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
  readPictures: {
    which: 'pictures', name: '保存后自动识别图片文字',
    desc: (on, paid) => (on ? `新收藏的图片自动识别，${paid}` : '已关闭，可在收藏的详情中识别'),
  },
  projectIntro: {
    which: 'intros', name: '保存后自动生成介绍',
    desc: (on, paid) => (on ? `新收藏的项目自动生成，${paid}` : '已关闭，可在项目中点「生成」'),
  },
};

export function AIFeaturesTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { ai, set, use, usedName, off } = useAIModels(shell, online);
  const login = useChatGPT(shell, online);
  const models = useRemote('本地模型和处理', () => shell.settings.local(), { online, every: POLL });
  const local = valueOf(models.remote);
  const semantic = local?.models.find((one) => one.key === 'semantic'), own = semantic && OWN[semantic.state];
  const pictures = local?.models.find((one) => one.key === 'pictures');
  /** 在这台电脑上认的：不花钱 */
  const atHome = (feature: AIFeature) => [MAC_PICTURES_ID, LOCAL_PICTURES_ID].includes(ai?.uses[feature] ?? '');
  const pick = async (feature: AIFeature, id: string | null, options?: Pick<AIUseOptions, 'toolModel' | 'effort'>) => {
    if (id === LOCAL_VECTORS_ID && own) {
      const onSelect = () => navGo({ source: SETTINGS, path: ['模型', '本地模型'] }, { root: true });
      return void showToast(`本地模型${own === '未下载' ? '尚未下载' : '正在下载，完成后自动启用'}`, { icon: 'info', actions: [{ label: '查看', onClick: onSelect }] });
    }
    if (!(await use(feature, id, options))) return;
    // 认字的小模型只有几十 MB：选了它就下，下好以前后台先用 Mac 自带的
    if (id === LOCAL_PICTURES_ID && pictures && pictures.state !== 'ready' && pictures.state !== 'downloading') {
      const result = await shell.settings.model('pictures', pictures.state === 'none' ? 'download' : 'resume');
      if (!result.ok) return void showToast(`无法下载：${result.message}`, { icon: 'alert' });
      models.set(result.value);
    }
    if (feature !== 'semanticSearch') return;
    // 换了谁算，以前算的作废：照后台这会儿的说还差几条。本机算的照「处理方式」定的时候算，不一定现在
    const result = await shell.settings.local();
    if (!result.ok) return;
    models.set(result.value);
    const { queue, meaning } = result.value;
    if (meaning && queue && queue.done < queue.total) {
      const left = `剩余 ${n(queue.total - queue.done)} 条`;
      const when = meaning.online || queue.running ? `正在建立索引，${left}` : `${left}将在设定的处理时间内建立索引`;
      showToast(`${when}，完成前可能搜索不到部分内容`, { icon: 'info' });
    }
  };
  return (
    <>
      <FeatureGroup
        ai={ai}
        chatgpt={login.state}
        own={own}
        pictures={pictures}
        disabled={off}
        automatic={(feature, subscribed) => {
          const one = AUTOMATIC[feature];
          return one && <AutomaticRow {...{ shell, online }} which={one.which} name={one.name}
              desc={(on) => one.desc(on, atHome(feature) ? '在本机进行' : paidBy(subscribed))} />;
        }}
        photos={(
          <>
            {ai && <PictureWordsRow shell={shell} ai={ai} off={off} onAgreed={set} />}
            <PhotoFilingRow shell={shell} online={online} meaning={local ? local.meaning : 'unknown'} />
          </>
        )}
        translating={(chosen, subscribed) => <AutoTranslateRows shell={shell} online={online} chosen={chosen} subscribed={subscribed} />}
        intros={(chosen, subscribed) => <IntroRows shell={shell} online={online} chosen={chosen} subscribed={subscribed} />}
        prompt={<CoverPromptButton shell={shell} disabled={off} />}
        onUse={(feature, id, options) => void pick(feature, id, options)}
      />
      <ReasonsGroup shell={shell} online={online} />
      <TranscribeGroup shell={shell} online={online} tidyModel={usedName('tidyTranscript')} translateModel={usedName('translate')} />
      <LocalQueueTab shell={shell} models={models} />
    </>
  );
}
