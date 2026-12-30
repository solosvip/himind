// 提示词模块（提示词第 01、02、07、08 张）：把收藏里的提示词整理出来、整理完说一声；
// 「提示词」那一页的底子：整份名单（promptData）、现在看哪一类搜什么（promptView）、怎么分组、哪几条收成一个合集、怎么找字（别处也能来找，findPrompts）、可替换的地方填了什么、
// 怎么改（promptChanges）、外文的看原文还是中文、还没有中文的怎么翻（promptTranslating）。
// 那一页怎么画在 prompt-page。对外只有这一个入口。
export { bundleOf, isBundle, type Bundle, type Shelved } from './lib/bundles';
export { promptChanges, type PromptChanges } from './lib/change';
export { findPrompts } from './lib/finding';
export { faceOf, fillIn, fillsIn, hasFaces, inFace, laidBy } from './lib/face';
export { canGather, gatherAgain, gatherPrompts } from './lib/gather';
export { KIND_ICONS, KIND_NAMES } from './lib/kinds';
export { filledText, slotName, slotNames, type Fills } from './lib/fill';
export { hasAll, hitsIn, leadIn, termsOf, type Stretch } from './lib/match';
export { promptData, type ComingItem, type PromptData, type PromptsState } from './lib/promptData';
export { stepsOf, tucked } from './lib/steps';
export { modelsOf, RECENT, shelfName, shelvesOf, type Shelf, type ShelfKey } from './lib/shelves';
export { promptTranslating, type Translating } from './lib/translating';
export { inView, usePrompts, type Found, type Prompts } from './lib/usePrompts';
export { narrowed, promptView, type Aim, type Face, type PromptView, type ViewStore } from './lib/view';
