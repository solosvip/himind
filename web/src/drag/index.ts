// 拖放（第 1 段第 13 张工单，新原型 拖放.js）：按住列表里的一条拖到侧栏的落点上（分类、新建分类；废纸篓跟第 15 张加）。对外只有这一个入口。
// useItemDrag 管按住、拖起来的小卡片、认落点、松手和取消；放下去以后做什么（放进分类……）由用的地方给 onDrop。
export { useItemDrag } from './lib/useItemDrag';
export type { DragCard, ItemDragOptions } from './lib/useItemDrag';
