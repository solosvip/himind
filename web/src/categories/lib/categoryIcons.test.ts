import { describe, expect, it } from 'vitest';
import { CATEGORY_ICONS, categoryIcon, findIcons, iconsFor } from './categoryIcons';

const auto = (name: string) => categoryIcon({ name, icon: null });

describe('分类的图标', () => {
  it('照名字自动配：名字里有哪个词用哪个图标', () => {
    const want: Record<string, string> = {
      AI: 'cat-ai', 'AI 工具': 'cat-ai', 'Claude 技巧': 'cat-ai', 生图提示词: 'cat-sparkles', 写作方法: 'cat-pencil', 旅行攻略: 'cat-airplane', 健身计划: 'cat-run',
      美食探店: 'cat-fork', 读书笔记: 'cat-note', 投资理财: 'cat-wallet', 摄影教程: 'cat-camera', 产品设计: 'cat-paintbrush', 创业故事: 'cat-building',
      视频剪辑: 'cat-scissors', 英语学习: 'cat-translate', 心理学: 'cat-brain', 装修: 'cat-house', 猫咪: 'cat-cat', 电影推荐: 'cat-film', 播客: 'cat-headphones',
      副业赚钱: 'cat-yen', 开源项目: 'cat-branch', 编程: 'cat-code', 法律: 'cat-law', 稍后看: 'cat-clock', 公众号选题: 'cat-pencil', 教程: 'cat-bookClosed',
    };
    // 防：泛词（教程、工具、推荐）抢在真正说明内容的词前面；短词抢在长词前面
    expect(Object.fromEntries(Object.keys(want).map((name) => [name, auto(name)]))).toEqual(want);
  });

  it('一个词都对不上：标签', () => {
    expect([auto('新分类'), auto(''), auto('🐱'), categoryIcon(undefined)]).toEqual(['tag', 'tag', 'tag', 'tag']);
  });

  it('英文词要是完整的一个词（防：email 里配出 ai、happy 里配出 app）', () => {
    expect([auto('email'), auto('happy'), auto('我的ai笔记')]).toEqual(['tag', 'tag', 'cat-note']);
    expect(iconsFor('我的ai笔记').map((one) => one.icon)).toContain('cat-ai');
  });

  it('自己挑过的不管名字；挑的那个名单里没有了当作没挑过', () => {
    expect(categoryIcon({ name: '旅行', icon: 'pet' })).toBe('cat-pet');
    expect(categoryIcon({ name: '旅行', icon: '早就没有的' })).toBe('cat-airplane');
  });

  it('面板里搜：照关键词，开头就是的在前；空着列全部', () => {
    expect(findIcons('旅')[0]?.icon).toBe('cat-airplane');
    expect(findIcons(' ').length).toBe(CATEGORY_ICONS.length);
    expect(findIcons('没有这个词')).toEqual([]);
  });
});
