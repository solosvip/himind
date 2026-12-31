import { describe, expect, it } from 'vitest';
import pages from '../../../../app/Tests/Samples/AssistantPages.json';
import { markAdvanced } from './advanced';
import { settingsInner, settingsSpot, settingsTab } from './settingsHome';
import { findTabs, groupedTabs, tabByName, TABS } from './tabs';

const names = (query: string) => findTabs(query).map((tab) => tab.name);

describe('设置有哪几页', () => {
  it('按想干什么分（界面整理第 07 张）：收进来、沉淀、发出去、himind', () => {
    expect(groupedTabs().map(({ group, tabs }) => [group, tabs.map((tab) => tab.name)])).toEqual([
      ['收进来', ['收集']],
      ['沉淀', ['AI 功能', '知识库', 'GitHub', '模型', '资料库', '备份', '统计']],
      ['发出去', ['给其他 AI 用']],
      ['himind', ['外观', '快捷键', '关于']],
    ]);
  });

  it('搜设置：名字、一句话、搜索词里有的都算，不分大小写；没写字是全部', () => {
    // 统计页的「媒体」也写图片（统计页第 02 张），图片自动归类的开关在「AI 功能」（图片页第 02 张）：三页都列，照侧栏的顺序
    expect(names('图片')).toEqual(['收集', 'AI 功能', '模型', '统计']);
    // 画图的接口在「模型」里加，画封面用哪个、对它说什么在「AI 功能」（GitHub这条线第 09 张）
    expect(names('画图')).toEqual(['AI 功能', '模型']);
    expect(names('重做封面')).toEqual(['AI 功能']);
    expect(names('画面')).toEqual(['AI 功能']);
    expect(names('清晰度')).toEqual(['收集']);
    expect(names('  CHROME ')).toEqual(['收集']);
    expect(names('iPhone')).toEqual(['收集']);
    expect(names('BotFather')).toEqual(['收集']);
    expect(names('夜里')).toEqual(['AI 功能']);
    expect(names('下载工具')).toEqual(['AI 功能']);
    expect(names('收藏原因')).toEqual(['AI 功能']);
    // GitHub 星标也有一把只读密钥（GitHub这条线第 07 张）
    expect(names('密钥')).toEqual(['收集', '模型']);
    expect(names('星标')).toEqual(['收集']);
    expect(names('star')).toEqual(['收集']);
    expect(names('同步记录')).toEqual(['收集']);
    expect(names('停用')).toEqual(['GitHub']);
    expect(names('openrouter')).toEqual(['模型']);
    expect(names('导出')).toEqual(['资料库']);
    expect(names('移动硬盘')).toEqual(['备份']);
    expect(names('restic')).toEqual(['备份', '关于']);
    expect(names('其他程序')).toEqual(['给其他 AI 用']);
    expect(names('透明')).toEqual(['外观']);
    expect(names('找不到的设置')).toEqual([]);
    // 知识库的拆解方向在它自己那一页，用哪个模型在「AI 功能」（防：搜到一页，另一样还得自己找）
    expect(names('拆解')).toEqual(['AI 功能', '知识库']);
    // 「高级」平常藏着，不算在里面
    expect(names('')).toHaveLength(TABS.filter((tab) => !tab.advanced).length);
  });

  it.each([
    ['AI 模型', '模型'], ['本地模型', '模型'], ['本地处理', 'AI 功能'], ['浏览器插件', '收集'], ['手机收集', '收集'],
  ])('以前的「%s」：搜旧名字找得到、照旧名字打开到「%s」（防：记着旧名字的人找不到，别处跳来悄悄落到第一页）', (old, now) => {
    expect(names(old)).toContain(now);
    expect(tabByName(old).name).toBe(now);
  });

  it('插件、手机直接到「收集」里它们自己那一页；别的旧名字不带下一层', () => {
    expect(settingsTab('浏览器插件').path).toEqual(['收集', '浏览器插件']);
    expect(settingsTab('手机收集').path).toEqual(['收集', 'iPhone']);
    expect(settingsTab('AI 模型').path).toEqual(['模型']);
    expect(settingsSpot(settingsTab('AI 模型'))).toBeNull();
    // 防：点任务条里的「本地处理设置」停在「AI 功能」最上面，处理进度在页尾，得自己往下找
    expect(settingsSpot(settingsTab('本地处理'))).toBe('处理进度');
    expect(settingsSpot(settingsTab('本地模型'))).toBe('本地模型');
    expect(settingsSpot(settingsTab('手机收集'))).toBeNull();
    expect(settingsInner(settingsTab('Telegram'))).toBe('Telegram');
    expect(settingsInner(settingsTab('GitHub 星标'))).toBe('GitHub 星标');
    expect(settingsInner(settingsTab('收集'))).toBeNull();
    expect(settingsInner(settingsTab('备份'))).toBeNull();
  });

  it('平常列着的每一页，跟助手说「打开设置的某一页」都去得了（防：以后多了一页，它说没有这一页）', () => {
    const said = pages.flatMap(({ going }) => (going.page[0] === '设置' ? going.page.slice(1) : []));
    expect(TABS.filter((tab) => !tab.advanced).map((tab) => tab.name)).toEqual(said);
  });

  it('地址里写错了页名到第一页（收集：第一次打开设置也先到它）', () => {
    expect(tabByName('外观').name).toBe('外观');
    expect(tabByName('同步').name).toBe('收集');
    expect(tabByName(undefined).name).toBe('收集');
  });

  it('「高级」（待定第 37 张）：平常藏着，侧栏不列、搜不到、地址去不了；露出来以后排在最下面，收回去又没了', () => {
    // 防：按 ⌥⌘, 之前就看得到只给少数人用的导入旧推文
    expect(groupedTabs().at(-1)?.tabs.map((tab) => tab.name)).toEqual(['外观', '快捷键', '关于']);
    expect(names('旧推文')).toEqual([]);
    expect(tabByName('高级').name).toBe('收集');
    markAdvanced(true);
    expect(groupedTabs().at(-1)?.tabs.map((tab) => tab.name)).toEqual(['外观', '快捷键', '关于', '高级']);
    expect(names('旧推文')).toEqual(['高级']);
    expect(names('HiGitHub')).toEqual(['高级']);
    expect(tabByName('高级').name).toBe('高级');
    markAdvanced(false);
    expect(tabByName('高级').name).toBe('收集');
  });

  it('名字不重复，旧名字也不和现在的撞（地址、侧栏都按名字找）', () => {
    const all = TABS.flatMap((tab) => [tab.name, ...(tab.was ?? [])]);
    expect(new Set(all).size).toBe(all.length);
  });
});
