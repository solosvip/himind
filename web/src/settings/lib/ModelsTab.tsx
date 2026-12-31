// 设置的「模型」页（第 1 段第 22 张工单；本机 AI 工具第 10 张改成三组，2026-12-04 用户定：怎么来、怎么加、怎么管不一样的分开；
// 界面整理第 07 张把本地模型并进来，每样功能用哪个挪去「AI 功能」页）：
// - 本机 AI 工具：用自己已有的订阅的（LocalToolsGroup），只看接没接通、能不能用。最前面是 ChatGPT（ChatGPTRow，本机 AI 工具第 05、11 张），
//   在浏览器里登录，头一回登上弹一次说明（ChatGPTWelcome）；后面是 himind 自己找到的命令行工具，打开这一页就找一遍。
// - 接口模型、决策模型、向量模型（待定第 303 张，按含义搜索用）：填地址和密钥接入的，各一组（ModelGroup），添加和编辑共用一个窗口（ModelSheet）。
//   加第一个接口模型时翻译还空着，就直接让它用这个（不用再去上面选一回）；加第一个决策模型时快速决策空着、加第一个向量模型时语义搜索空着，也接着选上它。
//   选给快速决策、语义搜索以前先问一句同意不同意发给这一家（同意过的不再问，内容不出这台电脑的不问）；改成了另一家，存好以后接着问。
// - 图片生成模型（GitHub这条线第 09 张）：也是填地址和密钥接入的，画封面用；多填一格每张多少钱，添加和编辑是另一个窗口（ImageModelSheet）。
// - 本地模型：在这台 Mac 上跑的（LocalModelsGroup）。
// 密钥只送给后台、存进钥匙串，网页这边从不拿回来（只知道有没有）。
import { useState } from 'react';
import { AI_MAX_NAME, type AIFeature, type AIModel, type AIModels, type WindowShell } from '../../bridge';
import { askConfirm, openMenu, showToast } from '../../parts';
import { usedBy } from './aiFeatures';
import './aiModels.css';
import { ChatGPTRow } from './ChatGPTRow';
import { ChatGPTWelcome } from './ChatGPTWelcome';
import { ImageModelSheet, type ImageSheetFor } from './ImageModelSheet';
import { LocalModelsGroup } from './LocalModelsGroup';
import { LocalToolsGroup } from './LocalToolsGroup';
import { ModelGroup } from './ModelGroup';
import { kindOf, ModelSheet, type ModelKind, type SheetFor } from './ModelSheet';
import { useAIModels } from './useAIModels';
import { useChatGPT } from './useChatGPT';

// 写成一行放得下（2026-12-04：两行时折在「密钥储｜存」中间）；支持哪些接口写在添加窗口里
const MODELS_NOTE = '填写接口地址和密钥接入，支持 OpenAI 兼容接口，按用量付费。密钥储存在本机钥匙串中，不会存入资料库和备份。';
const DECISIONS_NOTE = '专门做判断的模型，供自动归类使用，按用量付费。密钥储存在本机钥匙串中，不会存入资料库和备份。';
const VECTORS_NOTE = '供语义搜索使用，无需下载本地模型，按用量付费。密钥储存在本机钥匙串中，不会存入资料库和备份。';
/** 第一个加进来的给哪个功能用（那个功能还空着才给）；改成了别的模型、那个功能空了出来的，存好以后也接着选上 */
const FIRST: Record<ModelKind, readonly [AIFeature, string]> = {
  chat: ['translate', '翻译'],
  decision: ['quickDecide', '自动归类'],
  vector: ['semanticSearch', '语义搜索'],
};
const IMAGES_NOTE = '用于生成 GitHub 项目的封面，按张付费。密钥储存在本机钥匙串中，不会存入资料库和备份。';

export function ModelsTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { ai, set, use, failed, findDeep, off, waiting } = useAIModels(shell, online);
  const [sheet, setSheet] = useState<SheetFor | null>(null);
  const [imageSheet, setImageSheet] = useState<ImageSheetFor | null>(null);
  const login = useChatGPT(shell, online);

  const copy = async (model: AIModel) => {
    const name = [...`${model.name} 副本`].slice(0, AI_MAX_NAME).join('');
    const { url, format, image, embedding } = model;
    const result = await shell.ai.add({ name, url, model: model.model, keyFrom: model.id, format, image, embedding });
    if (!result.ok) return failed(result.message, result.reason === 'offline');
    set(result.value);
    showToast(`已创建副本「${result.value.models.at(-1)?.name ?? model.name}」`);
  };
  const remove = async (model: AIModel, models: AIModels) => {
    const uses = usedBy(models, model.id);
    const yes = await askConfirm({
      title: `删除「${model.name}」？`,
      detail: uses.length ? `密钥将从钥匙串中删除，${uses.join('、')}需重新选择模型。` : '密钥将从钥匙串中删除。',
      confirmLabel: '删除',
    });
    if (!yes) return;
    const result = await shell.ai.remove(model.id);
    if (!result.ok) return failed(result.message, result.reason === 'offline');
    set(result.value);
    showToast(`已删除「${model.name}」`, { icon: 'trash' });
  };
  const more = (model: AIModel, models: AIModels, at: HTMLElement) =>
    openMenu(
      at,
      [
        { label: '编辑', onSelect: () => (model.image ? setImageSheet({ model }) : setSheet({ model, kind: kindOf(model) })) },
        { label: '创建副本', onSelect: () => void copy(model) },
        { kind: 'separator' },
        { label: '删除', danger: true, onSelect: () => void remove(model, models) },
      ],
      { align: 'end' },
    );

  const saved = async (models: AIModels, added: AIModel | null) => {
    setSheet(null);
    setImageSheet(null);
    set(models);
    // 第一个图片生成模型后台直接给「重做封面」用
    if (added?.image) return showToast(`已添加「${added.name}」${models.uses.projectCover === added.id ? '，并用于重做封面' : ''}`);
    if (added) {
      const [feature, name] = FIRST[kindOf(added)];
      const used = !models.uses[feature] && (await use(feature, added.id, {}, models));
      return showToast(used ? `已添加「${added.name}」，并用于${name}` : `已添加「${added.name}」`);
    }
    // 编辑的正用来快速决策、语义搜索，这回改成了另一家、另一个模型：后台先空了出来，接着问一句再选上
    const lost = Object.values(FIRST).find(([feature]) => ai?.uses[feature] && !models.uses[feature]);
    const back = !lost || (await use(lost[0], ai!.uses[lost[0]]!, {}, models));
    showToast(back ? '已保存' : `已保存，${lost[1]}需重新选择模型`);
  };
  const group = { ai, waiting, shell, disabled: off, onMore: more };

  return (
    <>
      <LocalToolsGroup
        ai={ai}
        account={<ChatGPTRow ai={ai} login={login} shell={shell} disabled={online === false || login.state === undefined} />}
        shell={shell}
        disabled={off}
        onFind={findDeep}
      />
      <ModelGroup
        title="接口模型"
        note={MODELS_NOTE}
        addLabel="添加接口模型"
        models={ai?.models.filter((model) => !model.format && !model.image && !model.embedding) ?? []}
        onAdd={() => setSheet({ model: null, kind: 'chat' })}
        {...group}
      />
      <ModelGroup
        title="决策模型"
        note={DECISIONS_NOTE}
        addLabel="添加决策模型"
        models={ai?.models.filter((model) => model.format) ?? []}
        onAdd={() => setSheet({ model: null, kind: 'decision' })}
        {...group}
      />
      <ModelGroup
        title="图片生成模型"
        note={IMAGES_NOTE}
        addLabel="添加图片生成模型"
        models={ai?.models.filter((model) => model.image) ?? []}
        onAdd={() => setImageSheet({ model: null })}
        {...group}
      />
      <ModelGroup
        title="向量模型"
        note={VECTORS_NOTE}
        addLabel="添加向量模型"
        models={ai?.models.filter((model) => model.embedding) ?? []}
        onAdd={() => setSheet({ model: null, kind: 'vector' })}
        {...group}
      />
      <ChatGPTWelcome open={login.welcome} email={login.state?.email ?? null} onClose={login.closeWelcome} />
      <LocalModelsGroup shell={shell} online={online} />
      <ModelSheet for={sheet} shell={shell} onClose={() => setSheet(null)} onSaved={(models, added) => void saved(models, added)} />
      <ImageModelSheet for={imageSheet} shell={shell} onClose={() => setImageSheet(null)} onSaved={(models, added) => void saved(models, added)} />
    </>
  );
}
