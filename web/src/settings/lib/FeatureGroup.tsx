// 设置「AI 功能」的「功能分配」一组（第 1 段第 22 张；本机 AI 工具第 07、10 张）：每样功能一行，先选用哪个——下拉框分两段，本机 AI 工具、接口模型；
// 快速决策（快速决策和技能第 10 张）多一段决策模型排在最前面，选的不是决策模型时写一句准确度不如它。
// 选的是本机 AI 工具时，右边多一个框选用它的哪个模型（2026-12-04 用户定：模型跟着功能走，翻译用 haiku、校对用 opus 各选各的）；
// 换了工具，模型和思考深度回到默认；只换模型，思考深度照旧。最右边一个框选思考深度（effort.ts；第 12 张，2026-12-25 用户要的），
// 决策模型、图片生成模型没有这一项。接口模型用哪个模型是添加时填好的，没有第二个框。分到的本机工具眼下用不了，这一行下面红字说为什么。
// ChatGPT（本机 AI 工具第 05、11 张）排在本机 AI 工具那一段的最前面，选了它也多一个框选模型；能用时下面写「使用 ChatGPT 订阅中的额度」
//（OpenAI 的 UI/UX 建议写在选模型的地方；不带「管理用量」，2026-12-05 用户定），用不了（没登录、登录过期）红字说去「本机 AI 工具」里登录，选模型的框先收起来（没登录读不到能用哪些；
// 选过的记着，登回来照旧）。
import { Fragment, type ReactNode } from 'react';
import { CHATGPT_ID, type AIFeature, type AIModels, type AIUseOptions, type ChatGPTState, type LocalModel } from '../../bridge';
import { Select } from '../../parts';
import { chosenDesc, FEATURES } from './aiFeatures';
import { chatgptModels, chatgptOption, chatgptProblem, PLAN_NOTE } from './chatgpt';
import './chatgpt.css';
import { effortPick, familyModels } from './effort';
import { Group, Row } from './Group';
import { MODEL_COPY } from './localModels';
import { featureOptions, featureProblem, modelOptions, SEARCHING, toolFor } from './localTools';

const NONE = '还没有可用的模型：登录或装好本机 AI 工具，或添加接口模型';
/** 「PP-OCRv6」那一项后面的短话；下好了不写 */
const PICTURES_SIZE = (model: LocalModel | undefined) => (model && model.state !== 'ready' ? `需下载 ${MODEL_COPY.pictures.size}` : undefined);
const NO_IMAGE_MODEL = '还没有图片生成模型，请先在「模型」中添加';

export function FeatureGroup({ ai, chatgpt, own, pictures, disabled, automatic, photos, translating, intros, prompt, onUse }: {
  ai: AIModels | undefined;
  /** ChatGPT 的登录状态（还没读到是 undefined） */
  chatgpt: ChatGPTState | undefined;
  /** 「语义搜索」里本地模型那一项后面的短话：「未下载」；下好了没有 */
  own: string | undefined;
  /** 识别图片文字用的那个本机小模型：下到哪了 */
  pictures: LocalModel | undefined;
  disabled: boolean;
  /** 选了模型就接在下面的那一行开关（AutomaticRow）：助手、每日检查、自动归类、整理提示词、GitHub 项目介绍才有 */
  automatic(feature: AIFeature, subscribed: boolean): ReactNode;
  /** 接在「自动归类」下面的：看不看图里的字（PictureWordsRow），图片照画面归、不用选模型（PhotoFilingRow） */
  photos: ReactNode;
  // 下面两样没选模型时不画，但一直挂着：等知道选了哪个再去要数据，晚一拍，这一页露出来以后才冒出来几行（待定第 276 张）
  /** 接在「翻译」下面的几行（AutoTranslateRows）；subscribed：用的是订阅里的额度 */
  translating(chosen: boolean, subscribed: boolean): ReactNode;
  /** 接在「GitHub 项目介绍」下面的几行（IntroRows） */
  intros(chosen: boolean, subscribed: boolean): ReactNode;
  /** 「重做封面」选了模型以后，那一行里多的一颗按钮：改提示词（CoverPromptButton） */
  prompt: ReactNode;
  /** id 是 null：这个功能先不用；options 是另选的模型、思考深度（没写的回默认） */
  onUse(feature: AIFeature, id: string | null, options?: Pick<AIUseOptions, 'toolModel' | 'effort'>): void;
}) {
  // 头一次打开，本机的 AI 工具要找几秒：没找完先不说没有
  const noTools = ai?.searching ? SEARCHING : NONE;
  return (
    <Group title="功能分配" note="为各项功能选择使用的模型或本机 AI 工具。" data-group="功能分配">
      {FEATURES.map((feature) => {
        const chosen = ai?.uses[feature.key] ?? '';
        const options = ai ? featureOptions(ai, feature.key, chosen, chatgptOption(chatgpt, chosen),
            feature.key === 'readPictures' ? PICTURES_SIZE(pictures) : own) : [];
        const onPlan = chosen === CHATGPT_ID;
        const problem = !ai ? null : onPlan ? chatgptProblem(chatgpt) : featureProblem(ai, chosen);
        const tool = ai ? toolFor(ai, chosen) : undefined;
        const toolModel = ai?.toolModels[feature.key];
        const effort = ai?.efforts[feature.key];
        const family = tool && familyModels(tool, toolModel);
        const depth = ai && !(onPlan && problem) ? effortPick(ai, feature.key) : null;
        const none = feature.key === 'projectCover' ? NO_IMAGE_MODEL : noTools;
        const idle = options.length <= 1 ? none : ai && chosen ? chosenDesc(feature, ai, pictures) : feature.unset;
        const desc = problem ? <span data-tone="error">{problem}</span> : onPlan ? PLAN_NOTE : idle;
        return (
          <Fragment key={feature.key}>
            <Row label={feature.name} desc={desc} data-row={feature.name}>
              {feature.key === 'projectCover' && chosen && prompt}
              <Select
                value={chosen}
                options={options}
                label={`${feature.name}使用的模型`}
                disabled={disabled || options.length <= 1}
                className="set-pick"
                onChange={(id) => onUse(feature.key, id || null)}
              />
              {tool && (
                <Select
                  value={family?.value ?? toolModel ?? ''}
                  options={family?.options ?? modelOptions(tool, toolModel)}
                  label={`${feature.name}使用的 ${tool.name} 模型`}
                  disabled={disabled}
                  className="set-pick"
                  onChange={(model) => onUse(feature.key, tool.id, { toolModel: family?.choose(model) ?? model, effort })}
                />
              )}
              {onPlan && !problem && (
                <Select
                  value={toolModel ?? ''}
                  options={chatgptModels(chatgpt, toolModel)}
                  label={`${feature.name}使用的 ChatGPT 模型`}
                  disabled={disabled}
                  className="set-pick"
                  onChange={(model) => onUse(feature.key, CHATGPT_ID, { toolModel: model, effort })}
                />
              )}
              {depth && (
                <Select
                  value={depth.value}
                  options={depth.options}
                  prefix="思考深度"
                  label={`${feature.name}的思考深度`}
                  disabled={disabled || depth.options.length <= 1}
                  className="set-pick"
                  onChange={(level) => onUse(feature.key, chosen, depth.choose(level))}
                />
              )}
            </Row>
            {chosen && automatic(feature.key, onPlan || !!tool)}
            {feature.key === 'translate' && translating(!!chosen, onPlan || !!tool)}
            {feature.key === 'quickDecide' && photos}
            {feature.key === 'projectIntro' && intros(!!chosen, onPlan || !!tool)}
          </Fragment>
        );
      })}
    </Group>
  );
}
