// 悬停说明写在按钮上的样子：data-tip 是说明，data-tip-key 是跟在后面、更淡的快捷键（「标星　S」）。
// 只有图标的按钮靠它和 aria-label 说清楚自己是干什么的；悬停说明那一层照这两个属性出（第 07 张工单第二段）。
export function tipProps(label: string | undefined, shortcut?: string) {
  return { 'data-tip': label, 'data-tip-key': label ? shortcut : undefined };
}
