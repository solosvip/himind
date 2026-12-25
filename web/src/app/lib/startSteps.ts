// 「开始使用」清单上每一件叫什么、去哪一页（设置的一页，GitHub 是它自己的首页）、没做时下面那一行小字（第 1 段第 36 张第二件）。
// 页名写错一个字会悄悄跳到设置第一页，startSteps.test.ts 守着。插件、手机是「收集」里点进去的两页（entrances.ts），直接到它们自己那一页。
// 图标各写各的：两件会到同一页（插件和手机都在「收集」），照那一页的图标画就分不开了。
// 导入旧推文只给少数人用，挪进了平常藏着的「高级」（待定第 37 张）：「高级」露着时清单才列这一件（StartFoot）。
import type { StartKey } from '../../bridge';
import type { IconName } from '../../icons';
import type { Page } from '../../nav';
import { ADVANCED, settingsTab } from '../../settings';

/** to 点的时候才算：「高级」露着没有会变，早早算好就停在藏着时的那一页（设置第一页） */
export const START_STEPS: Record<StartKey, { label: string; icon: IconName; to: () => Page; why: string }> = {
  plugin: { label: '安装浏览器插件', icon: 'globe', to: () => settingsTab('浏览器插件'), why: '在 Chrome 中一键保存看到的内容' },
  phone: { label: '手机收集', icon: 'phone', to: () => settingsTab('手机收集'), why: '在 iPhone 上分享给 himind，或发送给 Telegram 机器人' },
  // 首页上就能填用户名（GitHub这条线第 19 张），不用去设置
  github: { label: '收藏 GitHub 星标', icon: 'github', to: () => ({ source: 'github', path: [] }), why: '将标过星的项目存到本机，之后标星的自动收藏' },
  backup: { label: '设置备份', icon: 'cloud', to: () => settingsTab('备份'), why: '备份到硬盘、服务器或对象存储' },
  ai: { label: '添加 AI 模型', icon: 'spark', to: () => settingsTab('模型'), why: '用于翻译等 AI 功能' },
  old_tweets: { label: '导入旧推文', icon: 'sliders', to: () => settingsTab(ADVANCED), why: '导入旧推文数据库中保存的推文' },
  semantic: { label: '打开语义搜索', icon: 'chip', to: () => settingsTab('模型'), why: '按含义搜索，无需记住原文' },
};
