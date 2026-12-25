import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseHomeFacts, parseProjectTags, PROJECT_HOME_PATHS } from './projectHomeProtocol';
import { createShell } from './shell';

describe('GitHub 首页要的几样（GitHub这条线第 11 张）', () => {
  test('读得懂后台写的；没写的是 null；有一个读不懂，整份不认', () => {
    const facts = parseHomeFacts(samples.projectHome)!;
    expect(facts.map((one) => one.id)).toEqual([8, 7]);
    expect(facts[0]).toMatchObject({ description: 'A lamp for your terminal', topics: ['lamp', 'command-line'], license: 'MIT', state: null, fresh: false });
    expect(facts[0]!.intro).toMatchObject({ line: '在终端里开关台灯的小工具', usage: { forms: ['命令行'], selfHost: false, needsKey: true }, aliases: ['台灯遥控器'] });
    expect(facts[1]).toMatchObject({ description: null, topics: [], license: null, intro: null, state: { phase: 'failed', problem: '密钥不对' }, fresh: true });
    const [good] = samples.projectHome.projects;
    for (const bad of [null, {}, { projects: 3 }, { projects: [good, { ...good, id: '8' }] }, { projects: [{ ...good, fresh: undefined }] }]) {
      expect(parseHomeFacts(bad)).toBeNull();
    }
  });

  test('能挑的标签：读得懂后台写的；读不懂的那一个丢掉', () => {
    expect(parseProjectTags(samples.projectTags)).toEqual(samples.projectTags);
    expect(parseProjectTags({ usage: [{ name: 3, count: 1 }, { name: '台灯', count: 1 }], tech: [] })).toEqual({ usage: [{ name: '台灯', count: 1 }], tech: [] });
    expect(parseProjectTags({ usage: [] })).toBeNull();
  });

  test('发给外框的几条和样例一样', () => {
    const sent: Record<string, unknown>[] = [];
    const shell = createShell({ post: (message) => void sent.push(message as unknown as Record<string, unknown>), listen: () => () => {} });
    void shell.projectHome.read();
    void shell.projectHome.read([7, 8]);
    void shell.projectHome.shelve();
    void shell.projectHome.tags();
    const mine = sent.filter((one) => PROJECT_HOME_PATHS.includes(String(one.path).split('?')[0]!));
    (['requestProjects', 'requestSomeProjects', 'shelveProjects', 'requestProjectTags'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });
});
