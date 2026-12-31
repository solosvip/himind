// 功能分配里的「思考深度」（本机 AI 工具第 12 张，2026-12-25 用户要的）：选了渠道和模型以后，再选答以前想多深；没选用默认。
// 各家认的档不一样：Claude Code 五档都收（模型不支持的它自己降一档，https://code.claude.com/docs/en/model-config）；ChatGPT、接口模型看具体哪个模型，
// 不一定收的那几档右边写「部分模型不支持」，真不收时后台照实报错；Antigravity 把深浅写在模型名里（gemini-4-neon-high），这里拆成模型和深浅两个框，
// 存的还是它原来的编号。决策模型、图片生成模型、向量模型没有这一项，不出框。
import { CHATGPT_ID, type AIEffort, type AIFeature, type AILocalTool, type AIModelChoice, type AIModels } from '../../bridge';
import type { SelectOption } from '../../parts';
import { toolFor } from './localTools';

/** 从浅到深（和后台 AIModelAPI.Effort.name 一样的叫法） */
const NAMES: Readonly<Record<AIEffort, string>> = { minimal: '极低', low: '低', medium: '中', high: '高', xhigh: '超高', max: '最高' };
const LEVELS = Object.keys(NAMES) as AIEffort[];
/** 差不多的模型都收的三档 */
const COMMON: readonly AIEffort[] = ['low', 'medium', 'high'];
const UNSURE = '部分模型不支持';

export interface EffortPick {
  /** 现在选的（空的是默认） */
  value: string;
  options: SelectOption<string>[];
  /** 选了一档以后怎么存：另写思考深度，还是换成工具里的另一个模型 */
  choose(value: string): { toolModel?: string; effort?: AIEffort };
}

const levels = (listed: readonly AIEffort[], sure: readonly AIEffort[] = listed): SelectOption<string>[] =>
  listed.map((one) => ({ value: one, label: NAMES[one], ...(sure.includes(one) ? {} : { note: UNSURE }) }));

/** 一个模型名里写着的深浅：gemini-4-neon-high → gemini-4-neon、high；没写的回 null */
function split(id: string): { base: string; effort: AIEffort } | null {
  const at = id.lastIndexOf('-');
  const effort = LEVELS.find((one) => one === id.slice(at + 1));
  return at > 0 && effort ? { base: id.slice(0, at), effort } : null;
}

/** Antigravity 这样把深浅写在模型名里的工具：同一个模型的几档并成一项，名字去掉末尾的「(High)」 */
export function families(models: readonly AIModelChoice[]) {
  const found: { id: string; name: string; efforts: { effort: AIEffort; id: string }[] }[] = [];
  for (const model of models) {
    const parts = split(model.id);
    const known = parts && found.find((one) => one.id === parts.base && one.efforts.length > 0);
    if (known) known.efforts.push({ effort: parts.effort, id: model.id });
    else if (parts) found.push({ id: parts.base, name: model.name.replace(/\s*\([^()]*\)$/, ''), efforts: [{ effort: parts.effort, id: model.id }] });
    else found.push({ id: model.id, name: model.name, efforts: [] });
  }
  for (const one of found) one.efforts.sort((a, b) => LEVELS.indexOf(a.effort) - LEVELS.indexOf(b.effort));
  return found;
}

/** 深浅写在模型名里的工具 */
const inName = (tool: AILocalTool) => tool.id === 'agy';

/** 选模型的那个框：现在选的、列哪几个、选了以后存哪个编号。深浅写在模型名里的，换模型时照原来那一档，没有那一档用中间的 */
export function familyModels(tool: AILocalTool, chosen: string | undefined) {
  if (!inName(tool)) return null;
  const all = families(tool.models);
  const now = all.find((one) => one.id === chosen || one.efforts.some((level) => level.id === chosen));
  const effort = now?.efforts.find((level) => level.id === chosen)?.effort;
  return {
    value: now?.id ?? chosen ?? '',
    options: [
      { value: '', label: '默认模型' },
      ...(chosen && !now ? [{ value: chosen, label: chosen }] : []),
      ...all.map((one) => ({ value: one.id, label: one.name })),
    ],
    choose(id: string) {
      const next = all.find((one) => one.id === id);
      const level = next?.efforts.find((one) => one.effort === effort) ?? next?.efforts.find((one) => one.effort === 'medium') ?? next?.efforts[0];
      return level?.id ?? id;
    },
  };
}

/** 这样功能的「思考深度」框；没分模型、选的这一个没有这一项的回 null（不出框） */
export function effortPick(ai: AIModels, feature: AIFeature): EffortPick | null {
  const id = ai.uses[feature];
  if (!id) return null;
  const toolModel = ai.toolModels[feature];
  const chosen = ai.efforts[feature];
  const own = (options: SelectOption<string>[], usual?: string): EffortPick => ({
    value: chosen ?? '',
    options: [{ value: '', label: '默认', ...(usual && { note: usual }) }, ...options],
    choose: (value) => ({ toolModel, effort: LEVELS.find((one) => one === value) }),
  });
  const online = ai.models.find((one) => one.id === id);
  if (online) return online.format || online.image || online.embedding ? null : own(levels(LEVELS, COMMON));
  if (id === CHATGPT_ID) return own(levels(LEVELS.slice(1), COMMON));
  const tool = toolFor(ai, id);
  if (!tool) return null;
  // Claude Code 没选时用低：翻译、归类这些不用多想，又快又省额度（后台的 ClaudePrint）
  if (!inName(tool)) return own(levels(LEVELS.slice(1)), NAMES.low);
  const now = families(tool.models).find((one) => one.efforts.some((level) => level.id === toolModel));
  if (!now) return { value: '', options: [{ value: '', label: '默认' }], choose: () => ({ toolModel }) };
  return {
    value: toolModel ?? '',
    options: now.efforts.map((level) => ({ value: level.id, label: NAMES[level.effort] })),
    choose: (value) => ({ toolModel: value }),
  };
}
