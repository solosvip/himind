// 单字头像写什么、挑哪种底色（DESIGN.md「八、零件」头像）
import { expect, test } from 'vitest';
import { initials, tone } from './Avatar';

test('中文名取第一个字，英文名取头两个词的首字母（大写）；中英混着的只取英文那个', () => {
  expect(initials('工具箱阿木')).toBe('工');
  expect(initials('Amy Wong')).toBe('AW');
  expect(initials('leo')).toBe('L');
  expect(initials('Prompt 研究所')).toBe('P');
  expect(initials('AI 观察员')).toBe('A');
  // 防：表情、生僻字被拆成半个字，头像上画出一个方块
  expect(initials('🐱 喵')).toBe('🐱');
  expect(initials('  ')).toBe('?');
});

test('同一个人永远同一种底色，六种里挑', () => {
  expect(tone('amu_tools')).toBe(tone('amu_tools'));
  const tones = new Set(['amu_tools', 'promptlab', 'xiaolan_dev', 'nomad_k', 'design_meow', 'leo_eff', 'ai_watcher', 'skill_shop'].map(tone));
  // 防：所有人都落在同一种底色上，列表里一排一样的头像
  expect(tones.size).toBeGreaterThan(2);
  expect([...tones].every((n) => n >= 0 && n < 6)).toBe(true);
});
