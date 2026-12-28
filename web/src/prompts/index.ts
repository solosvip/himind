// 提示词模块（提示词第 01、02 张）：窗口里画不画提示词、把收藏里的提示词整理出来、整理完说一声；
// 「提示词」那一页的底子：整份名单（promptData）、现在看哪一类搜什么（promptView）、怎么分组、怎么找字、可替换的地方填了什么。
// 那一页怎么画在 prompt-page。对外只有这一个入口。
export { canGather, gatherPrompts } from './lib/gather';
export { KIND_ICONS, KIND_NAMES } from './lib/kinds';
export { promptsShown, usePromptsShown } from './lib/shown';
export { filledText, slotName, slotNames, type Fills } from './lib/fill';
export { hasAll, hitsIn, leadIn, termsOf, type Stretch } from './lib/match';
export { promptData, type ComingItem, type PromptData, type PromptsState } from './lib/promptData';
export { modelsOf, RECENT, shelfName, shelvesOf, type Shelf, type ShelfKey } from './lib/shelves';
export { usePrompts, type Found, type Prompts } from './lib/usePrompts';
export { narrowed, promptView, type Aim, type PromptView, type ViewStore } from './lib/view';
