// 公众号详情问这一篇存下了什么（公众号这条线第 18 张；只在备份里的图，待定第 154 张）：和后台对着同一份样例。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseSavedArticle } from './articleProtocol';
import { parseCovers, parseRedraw } from './coversProtocol';
import { parseTranscript } from './transcribeProtocol';
import { createShell } from './shell';
import type { Transport } from './transport';

test('读后台说的这一篇存下了什么；有原版时不带正文也读得懂（防：字段对不上，试读的不标、没有原版的一块空白）', () => {
  expect(parseSavedArticle(samples.savedArticle)).toEqual({
    original: false,
    trial: true,
    text: '# 一篇文章\n\n正文。\n\n![](himind://files/item/7/2.webp?v=9)\n',
    backup: {
      folder: '收藏/公众号/虚构公众号/2026-12-01 一篇文章', kinds: ['broken', 'only'], images: ['3.webp', '4.webp'], videos: [], places: ['t7'],
      restoring: false, problem: null,
    },
    links: { '4.webp': 'https://mmbiz.qpic.cn/fake/body-4.jpg' },
    videos: [
      { video: 'wxv_3000000000000000001', file: '5.mp4', number: 1, transcript: parseTranscript(samples.savedArticle.videos[0]!.transcript) },
      { video: 'wxv_3000000000000000002', file: '6.mp4', number: 2, transcript: null },
    ],
    page: null,
    project: null,
  });
  expect(parseSavedArticle({ original: true, trial: false }))
    .toEqual({ original: true, trial: false, text: null, backup: null, links: {}, videos: [], page: null, project: null });
});

test('普通网页：开头写的作者、发布时间、认没认出正文，原版没存成是为什么（网页这条线第 02、03 张；防：没写的编一个，没认出正文的不说）', () => {
  expect(parseSavedArticle(samples.savedWebPage)).toEqual({
    original: false, trial: false, text: '# 笔记写短一点\n\n正文。\n', backup: null, links: {}, videos: [],
    page: { byline: '张三', published: new Date('2026-12-15T12:00:00Z'), recognized: true, problem: 'too_big', live: 'himind-live://a.com.i7/x' },
    project: null,
  });
  const page = (value: unknown) => parseSavedArticle({ ...samples.savedWebPage, page: value })?.page;
  expect(page({ recognized: false })).toEqual({ byline: null, published: null, recognized: false, problem: null, live: null });
  expect(page({ byline: '', published: '哪天', recognized: true })).toEqual({ byline: null, published: null, recognized: true, problem: null, live: null });
  // 会动的网页只从自己那个来源放（防：后台写错了，框里开了别处的网页）
  for (const live of ['https://a.com/', 'himind://app/index.html', 7]) expect(page({ recognized: true, live })?.live).toBeNull();
  expect(page({ byline: '张三' })).toBeNull();
});

test('GitHub 项目：话题、官网、许可证、归没归档（GitHub这条线第 04 张；防：没写的编一个，归了档不说）', () => {
  expect(parseSavedArticle(samples.savedProject)?.project).toEqual({
    topics: ['lamp', 'command-line'], website: 'https://lamp.example.com', license: 'MIT', archived: true,
    intro: {
      line: '在终端里开关台灯的小工具', about: '装好以后打一句命令，桌上的台灯就开了。', abilities: ['一句命令开灯、关灯'], scenes: ['半夜写代码，不想起身'],
      usage: { forms: ['命令行'], selfHost: false, needsKey: true }, aliases: ['台灯遥控器'], tags: ['智能家居'], tech: ['Swift'],
      edited: [],
    },
    readme: { problem: '项目不存在，或已设为私密' }, introState: { phase: 'failed', problem: '密钥不对' },
    draft: {
      line: '在终端里开关台灯的小工具', about: '一句命令开关台灯。', abilities: [], scenes: [], usage: null, aliases: [], tags: [], tech: [], edited: ['line'],
    },
    covers: parseCovers(samples.savedProject.project.covers), redraw: parseRedraw(samples.savedProject.project.redraw),
  });
  const project = (value: unknown) => parseSavedArticle({ ...samples.savedProject, project: value })?.project;
  expect(project({ topics: [], archived: false }))
    .toEqual({ topics: [], website: null, license: null, archived: false, intro: null, readme: null, introState: null, draft: null,
      covers: [], redraw: null });
  expect(project({ topics: [], archived: false, readme: {} })?.readme).toEqual({ problem: null });
  expect(project({ topics: ['a', 3, ''], archived: false, website: '' }))
    .toEqual({ topics: ['a'], website: null, license: null, archived: false, intro: null, readme: null, introState: null, draft: null,
      covers: [], redraw: null });
  expect(project({ topics: [], archived: false, intro_state: { phase: 'waiting' } })?.introState).toEqual({ phase: 'waiting', problem: null });
  expect(project({ topics: [], archived: false, intro_state: { phase: 'other' } })?.introState).toBeNull();
  expect(project({ archived: false })).toBeNull();
  // 早先写的介绍少几样；读不懂的当没有，别的几样照旧（防：介绍缺一样，整个项目点开是空的）
  const intro = (value: unknown) => project({ topics: [], archived: false, intro: value })?.intro;
  expect(intro({ line: '一盏灯', about: '桌上的灯', abilities: ['开灯', 3, ''], usage: { forms: ['网页'] } })).toEqual({
    line: '一盏灯', about: '桌上的灯', abilities: ['开灯'], scenes: [], usage: null, aliases: [], tags: [], tech: [], edited: [],
  });
  for (const bad of [3, null, {}, { line: 3 }]) expect(intro(bad)).toBeNull();
});

test('备份那份、原地址那份读不懂：当没有，原版照旧画（防：后台多写了一样，整篇打不开）', () => {
  expect(parseSavedArticle({ original: true, trial: false, backup: { folder: 3 } }))
    .toEqual({ original: true, trial: false, text: null, backup: null, links: {}, videos: [], page: null, project: null });
  const backup = samples.savedArticle.backup;
  for (const links of [3, { '4.webp': 3 }, Object.fromEntries(Array.from({ length: 1001 }, (_, n) => [`${n}.webp`, 'x']))]) {
    expect(parseSavedArticle({ original: true, trial: false, backup, links })?.links).toEqual({});
  }
});

test('视频那份有一段读不懂：整份当没有，原版照旧画（防：几段里漏一段、编号对不上；后台多写了一样，整篇打不开）', () => {
  const [done, fresh] = samples.savedArticle.videos;
  expect(parseSavedArticle({ original: true, trial: false, videos: [fresh] })?.videos).toEqual([{ ...fresh, transcript: null }]);
  const wrong = [3, [{ ...fresh, video: '../x' }], [done, { ...fresh, file: '' }], [{ ...fresh, number: 0 }], [{ ...fresh, transcript: { state: 'gone' } }]];
  for (const bad of wrong) {
    expect(parseSavedArticle({ original: true, trial: false, videos: bad })?.videos).toEqual([]);
  }
  expect(parseSavedArticle({ original: true, trial: false, videos: [done, fresh] })?.videos.map((one) => one.number)).toEqual([1, 2]);
});

test('写错的不认', () => {
  for (const bad of [null, {}, { original: true }, { original: 'yes', trial: false }, { original: false, trial: false, text: 3 }]) {
    expect(parseSavedArticle(bad)).toBeNull();
  }
});

test('网页问的和样例一样（防：外框转不过去，详情等不到回话）', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  void createShell(transport).savedArticle(7);
  // 第一条是外框一接上就说的 ready；编号是这一个外框里第几回问的
  const [, asked] = sent as { id?: number }[];
  expect({ ...asked, id: 909 }).toEqual(samples.webToShell.requestArticle);
});
