import { expect, test } from 'vitest';
import type { ProjectIntro } from '../../bridge';
import { introDiff } from './introDiff';

const old: ProjectIntro = {
  line: '一句命令开关台灯', about: '装好以后打一句命令。', abilities: ['开灯'], scenes: ['半夜写代码'], usage: null, aliases: ['台灯遥控器'], tags: ['开发工具'],
  tech: ['Swift'], edited: [],
};

test('只列不一样的几样，照点开看到的先后；早先没写「怎么用上」的也列出来（防：新旧一样的也摆着，看不出换了什么）', () => {
  expect(introDiff(old, old)).toEqual([]);
  const fresh = { ...old, abilities: ['开灯', '关灯'], usage: { forms: ['命令行'], selfHost: false, needsKey: true }, tags: ['生活兴趣'] };
  expect(introDiff(old, fresh)).toEqual([
    { name: '能做什么', old: ['开灯'], fresh: ['开灯', '关灯'] },
    { name: '怎么用上', old: [], fresh: ['形式：命令行', '部署：不需要', '密钥：需要填写'] },
    { name: '用途标签', old: '开发工具', fresh: '生活兴趣' },
  ]);
});
