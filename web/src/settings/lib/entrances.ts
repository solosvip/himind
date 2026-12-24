// 「收集」页能点进去的几条入口：地址里写它们的名字。以前「手机收集」一页的两样各成一页。
export const ENTRANCES = ['浏览器插件', 'iPhone', 'Telegram', 'GitHub 星标'] as const;
export type Entrance = (typeof ENTRANCES)[number];

/** 那一行、那一页的标题怎么写 */
export const ENTRANCE_TITLES: Partial<Record<string, string>> = {
  浏览器插件: 'Chrome 插件「保存一切」', iPhone: 'iPhone 快捷指令', Telegram: 'Telegram 机器人',
  'GitHub 星标': 'GitHub 星标',
};
