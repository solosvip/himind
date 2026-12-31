// 各模块都要用的纯工具（不碰页面、不碰外框）。对外只有这一个入口。
export { agoText, dateText, dayDate, daysFrom, dayText, fullTimeText, hourText, nextTimeText } from './lib/dateText';
export { onNewDay } from './lib/newDay';
export { countText } from './lib/countText';
export { clockText } from './lib/clockText';
export { sizeText } from './lib/sizeText';
export { priceTail } from './lib/priceTail';
export { newest } from './lib/newest';
export { oneSwipe } from './lib/oneSwipe';
export { flipSwipe } from './lib/flipSwipe';
export { PENDING_NOTE, pendingTitle } from './lib/pendingText';
export { pangu, spaced } from './lib/pangu';
export { blanks } from './lib/blanks';
export { bareText, CITE, citedBits, replaceCites, type Bit } from './lib/citedText';
export { markParts } from './lib/markParts';
export { amounts, ENDS_IN_AMOUNT } from './lib/amounts';
export { wordChunks } from './lib/wordChunks';
export { wordCount } from './lib/wordCount';
export { memoryQueuedText, memorySize, memoryWaitText, memoryYieldText, SEARCH_WORK, UPDATE_ONCE } from './lib/memoryText';
export type { MarkPart } from './lib/markParts';
// 多选里选了哪几条（列表和评论共用，待定第 41 张）：picking.pickOne、picking.toggle、picking.range……
export * as picking from './lib/picking';
export type { Picked } from './lib/picking';
