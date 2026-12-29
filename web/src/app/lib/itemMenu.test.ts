import { expect, test, vi } from 'vitest';
import type { FileCounts, Item, MediaFiles } from '../../bridge';
import { itemMenu } from './itemMenu';

const item = (id: number, over: Partial<Item> = {}) => ({ id, source: 'x', media: [], read: false, starred: false, ...over }) as Item;
const labels = (entries: ReturnType<typeof itemMenu>) => entries.map((entry) => ('label' in entry ? entry.label : '—'));
const counts = (over: Partial<FileCounts> = {}): FileCounts => ({ done: 0, waiting: 0, failed: 0, remote: 0, gone: 0, exportOnly: 0, ...over });
/** 这几条的图片和视频怎样（默认一张都没有） */
const NO_FILES: MediaFiles = { images: counts(), videos: counts() };
const runner = (files: MediaFiles = NO_FILES) => ({
  open: vi.fn(), original: vi.fn(), reveal: vi.fn(), author: vi.fn(),
  toggleRead: vi.fn(), toggleStar: vi.fn(), toggleWithheld: vi.fn(), file: vi.fn(), copy: vi.fn(),
  trash: vi.fn(), archive: vi.fn(), purge: vi.fn(), redraw: vi.fn(),
  kb: vi.fn(), files, download: vi.fn(), removeFiles: vi.fn(), export: vi.fn(), transcribe: vi.fn(), intro: vi.fn(), editIntro: vi.fn(), prompts: vi.fn(),
});
const pick = (entries: ReturnType<typeof itemMenu>, label: string) => {
  const entry = entries.find((one) => 'label' in one && one.label === label);
  if (entry && 'onSelect' in entry) entry.onSelect?.();
  return entry;
};

test('一条：打开、原帖，分开一道，再是已读、星标、放进分类、存到知识库、整理提示词、复制路径、导出、不给其他 AI 看，再分开一道是移到废纸篓；字跟着它现在的样子写', () => {
  const run = runner();
  expect(labels(itemMenu([item(1)], run))).toEqual([
    '打开', '在浏览器打开原帖', '—', '标为已读', '标星', '放进分类', '存到知识库', '整理提示词', '复制路径给 AI', '导出', '不给其他 AI 看', '—', '移到废纸篓',
  ]);
  expect(labels(itemMenu([item(1, { read: true, starred: true })], run))).toEqual([
    '打开', '在浏览器打开原帖', '—', '标为未读', '取消标星', '放进分类', '存到知识库', '整理提示词', '复制路径给 AI', '导出', '不给其他 AI 看', '—', '移到废纸篓',
  ]);
});

test('知道是谁的那一条：原帖下面「打开作者页」，点了去他的作者页（第 14 张工单）', () => {
  // 防：只存了链接、还不知道作者的，点了去一个空的作者页
  const run = runner();
  const one = item(1, { authorId: '9001' });
  const entries = itemMenu([one], run);
  expect(labels(entries)).toEqual(['打开', '在浏览器打开原帖', '打开作者页', '—', '标为已读', '标星', '放进分类', '存到知识库', '整理提示词', '复制路径给 AI', '导出', '不给其他 AI 看', '—', '移到废纸篓']);
  const open = entries.find((entry) => 'label' in entry && entry.label === '打开作者页');
  if (open && 'onSelect' in open) open.onSelect?.();
  expect(run.author).toHaveBeenCalledWith(one);
  expect(labels(itemMenu([item(2, { authorId: '' })], run))).not.toContain('打开作者页');
});

test('几条：没有「打开」「原帖」；都标过才写「取消」（防：有一条没标，点了却把标过的也取消了）', () => {
  const run = runner();
  const some = [item(1, { starred: true, read: true }), item(2)];
  expect(labels(itemMenu(some, run))).toEqual(['标为已读', '标星', '放进分类', '存到知识库', '整理提示词', '复制 2 条的路径给 AI', '导出 2 条', '不给其他 AI 看', '—', '将 2 条移到废纸篓']);
  // 防：选了几条，菜单里的「复制路径」只复制了右键的那一条
  pick(itemMenu(some, run), '复制 2 条的路径给 AI');
  expect(run.copy).toHaveBeenCalledWith(some);
  const star = itemMenu(some, run).find((entry) => 'label' in entry && entry.label === '标星');
  if (star && 'onSelect' in star) star.onSelect?.();
  expect(run.toggleStar).toHaveBeenCalledWith(some);
  // 放进分类对这几条一起
  const file = itemMenu(some, run).find((entry) => 'label' in entry && entry.label === '放进分类');
  if (file && 'onSelect' in file) file.onSelect?.();
  expect(run.file).toHaveBeenCalledWith(some);
  // 存到知识库也是这几条一起
  pick(itemMenu(some, run), '存到知识库');
  expect(run.kb).toHaveBeenCalledWith(some);
  expect(itemMenu([], run)).toEqual([]);
});

test('废纸篓里的（第 15 张工单）：最后是「从废纸篓放回」「彻底删除」；几条一起写几条', () => {
  const run = runner();
  const one = item(1, { trashed: true });
  const entries = itemMenu([one], run);
  expect(labels(entries).slice(-3)).toEqual(['—', '从废纸篓放回', '彻底删除']);
  pick(entries, '从废纸篓放回');
  expect(run.trash).toHaveBeenCalledWith([one], true);
  pick(entries, '彻底删除');
  expect(run.purge).toHaveBeenCalledWith([one]);
  const two = [one, item(2, { trashed: true })];
  expect(labels(itemMenu(two, run)).slice(-2)).toEqual(['从废纸篓放回', '彻底删除 2 条']);
  // 防：删掉的还能往知识库里存
  expect(labels(entries)).not.toContain('存到知识库');
  // 防：不在废纸篓里的点「移到废纸篓」变成放回
  pick(itemMenu([item(3)], run), '移到废纸篓');
  expect(run.trash).toHaveBeenLastCalledWith([item(3)], false);
});

test('不给其他 AI 看（知识库第 07 张）：都标过了才写「允许」；几条一起标；废纸篓里的没有', () => {
  const run = runner();
  const held = item(1, { withheld: true });
  pick(itemMenu([held], run), '允许其他 AI 看');
  expect(run.toggleWithheld).toHaveBeenCalledWith([held]);
  // 防：有一条没标，点了却把挡着的那条也放开了
  pick(itemMenu([held, item(2)], run), '不给其他 AI 看');
  expect(run.toggleWithheld).toHaveBeenLastCalledWith([held, item(2)]);
  expect(labels(itemMenu([item(3, { trashed: true })], run)).filter((label) => label.includes('其他 AI'))).toEqual([]);
});

test('整理提示词（提示词第 01 张）：排在存到知识库后面，几条一起也行；废纸篓里的、GitHub 的项目没有（防：点了才说不行）', () => {
  const run = runner();
  const some = [item(1), item(2)], names = labels(itemMenu(some, run));
  expect(names[names.indexOf('整理提示词') - 1]).toBe('存到知识库');
  pick(itemMenu(some, run), '整理提示词');
  expect(run.prompts).toHaveBeenCalledWith(some);
  const none = [itemMenu([item(3, { trashed: true })], run), itemMenu([item(4, { source: 'github' })], run)];
  for (const entries of none) expect(labels(entries)).not.toContain('整理提示词');
});

test('下载、导出（下载与导出第 03 张）：复制路径下面是下载、删除已下载的、导出 ▸ 图片和视频 / MD 文档 / HTML 网页，几条一起时对这几条', () => {
  const run = runner({ images: counts({ remote: 2, done: 1 }), videos: counts({ remote: 1 }) });
  const some = [item(1), item(2)];
  const entries = itemMenu(some, run);
  expect(labels(entries).slice(5, 9)).toEqual(['复制 2 条的路径给 AI', '下载 2 条的图片和视频', '删除 2 条已下载的图片', '导出 2 条']);
  pick(entries, '下载 2 条的图片和视频');
  expect(run.download).toHaveBeenCalledWith(some);
  pick(entries, '删除 2 条已下载的图片');
  expect(run.removeFiles).toHaveBeenCalledWith(some);
  const entry = entries.find((one) => 'label' in one && one.label === '导出 2 条');
  const submenu = entry && 'submenu' in entry ? (entry.submenu ?? []) : [];
  expect(labels([...submenu])).toEqual(['图片和视频', 'MD 文档', 'HTML 网页']);
  pick([...submenu], 'MD 文档');
  expect(run.export).toHaveBeenCalledWith(some, 'markdown', undefined);
  pick([...submenu], '图片和视频');
  expect(run.export).toHaveBeenLastCalledWith(some, 'media', undefined);
  pick([...submenu], 'HTML 网页');
  expect(run.export).toHaveBeenLastCalledWith(some, 'html', undefined);
  // 防：废纸篓里的还能往资料库里下、删（只留导出）
  const binned = labels(itemMenu([item(3, { trashed: true })], run));
  expect(binned.filter((label) => label.startsWith('下载') || label.startsWith('删除'))).toEqual([]);
  expect(binned).toContain('导出');
});

test('转文字（视频转文字第 04 张）：选着的里有带视频的推文才有这一项，排在导出后面，几条一起排；废纸篓里的没有', () => {
  const run = runner();
  const video = { kind: 'video', width: 1280, height: 720, thumb: null } as const;
  const talking = item(1, { media: [video] });
  const some = [talking, item(2)];
  expect(labels(itemMenu(some, run)).slice(-5)).toEqual(['导出 2 条', '转写', '不给其他 AI 看', '—', '将 2 条移到废纸篓']);
  pick(itemMenu(some, run), '转写');
  expect(run.transcribe).toHaveBeenCalledWith(some);
  // 防：没有视频的、别的来源的（后台还转不了）也冒出一项点了没用的
  expect(labels(itemMenu([item(2), item(3, { media: [{ ...video, kind: 'image' }] })], run))).not.toContain('转写');
  expect(labels(itemMenu([item(4, { source: 'youtube', media: [video] })], run))).not.toContain('转写');
  expect(labels(itemMenu([item(5, { media: [video], trashed: true })], run))).not.toContain('转写');
});

test('抖音、小红书视频笔记也能几条一起转（抖音第 07 张、小红书第 08 张，后台认得各来源的视频了）：选着的有「转写」，交出去的就是选着的这几条', () => {
  const run = runner();
  const video = { kind: 'video', width: 1080, height: 1920, thumb: null } as const;
  const douyin = [item(1, { source: 'douyin', media: [video] }), item(2, { source: 'douyin', media: [video] })];
  pick(itemMenu(douyin, run), '转写');
  expect(run.transcribe).toHaveBeenCalledWith(douyin);
  // 小红书的视频笔记（小红书这条线第 08 张）也有；图文笔记没有
  expect(labels(itemMenu([item(3, { source: 'xhs', media: [video] })], run))).toContain('转写');
  expect(labels(itemMenu([item(4, { source: 'xhs', media: [{ ...video, kind: 'image' }] })], run))).not.toContain('转写');
  // Reddit 的视频帖（Reddit这条线第 04 张）也有；只有图的帖子没有
  expect(labels(itemMenu([item(5, { source: 'reddit', media: [video] })], run))).toContain('转写');
  expect(labels(itemMenu([item(6, { source: 'reddit', media: [{ ...video, kind: 'image' }] })], run))).not.toContain('转写');
  // Instagram 的短视频（Instagram这条线第 07 张）也有；第一张是图的没有
  expect(labels(itemMenu([item(8, { source: 'ins', media: [video] })], run))).toContain('转写');
  expect(labels(itemMenu([item(9, { source: 'ins', media: [{ ...video, kind: 'image' }] })], run))).not.toContain('转写');
  // 哔哩哔哩的视频（哔哩哔哩这条线第 08 张）也有；动态、专栏没有
  expect(labels(itemMenu([item(7, { source: 'bili', media: [video] })], run))).toContain('转写');
  expect(labels(itemMenu([item(8, { source: 'bili', media: [{ ...video, kind: 'image' }] })], run))).not.toContain('转写');
});

test('立即处理（搜索第 06 张）：打开了语义搜索才有，排在导出、转文字后面，几条一起排；废纸篓里的没有', () => {
  const run = { ...runner(), process: vi.fn() };
  const some = [item(1), item(2)];
  expect(labels(itemMenu(some, run)).slice(-5)).toEqual(['导出 2 条', '立即处理', '不给其他 AI 看', '—', '将 2 条移到废纸篓']);
  pick(itemMenu(some, run), '立即处理');
  expect(run.process).toHaveBeenCalledWith(some);
  // 防：没打开语义搜索也冒出一项，点了后台说不行
  expect(labels(itemMenu(some, runner()))).not.toContain('立即处理');
  expect(labels(itemMenu([item(3, { trashed: true })], run))).not.toContain('立即处理');
});

test('电脑上的视频也能几条一起转（列表里没有配图那一项，照来源认）', () => {
  const run = runner();
  expect(labels(itemMenu([item(1, { source: 'video' }), item(2, { source: 'video' })], run))).toContain('转写');
  expect(labels(itemMenu([item(3, { source: 'file' })], run))).not.toContain('转写');
});

test('电脑上拖进来的：打开原件那一项叫「用默认程序打开」，下面另有「在访达中显示」（防：改叫法以后访达的入口没了）', () => {
  for (const source of ['video', 'image', 'file']) {
    const run = runner();
    const one = item(1, { source });
    const entries = itemMenu([one], run);
    expect(labels(entries).slice(0, 4)).toEqual(['打开', '用默认程序打开', '在访达中显示', '—']);
    pick(entries, '用默认程序打开');
    pick(entries, '在访达中显示');
    expect([run.original.mock.calls, run.reveal.mock.calls]).toEqual([[[one]], [[one]]]);
  }
});

test('一个 GitHub 项目能编辑、生成中文介绍；几个一起、废纸篓里的、别的来源没有（GitHub这条线第 08 张；防：推文上也冒出这一项）', () => {
  const run = runner();
  const one = item(1, { source: 'github' });
  pick(itemMenu([one], run), '生成中文介绍');
  expect(run.intro).toHaveBeenCalledWith(one);
  pick(itemMenu([one], run), '编辑介绍');
  expect(run.editIntro).toHaveBeenCalledWith(one);
  // 重做封面（第 18 张）：几个一起也行，混着别的来源、废纸篓里的没有
  pick(itemMenu([one], run), '重做封面');
  pick(itemMenu([one, item(2, { source: 'github' })], run), '重做 2 个封面');
  expect(run.redraw.mock.calls.map(([items]) => items.length)).toEqual([1, 2]);
  for (const none of [[one, item(5)], [item(3, { source: 'github', trashed: true })]]) {
    expect(labels(itemMenu(none, run)).filter((label) => label.startsWith('重做'))).toEqual([]);
  }
  // 归档（第 14 张）：只有 GitHub 项目能归，几个一起也行；归档着的是「恢复」「彻底删除」
  const two = [one, item(2, { source: 'github' })];
  pick(itemMenu([one], run), '归档');
  pick(itemMenu(two, run), '归档 2 个项目');
  expect(run.archive.mock.calls).toEqual([[[one]], [two]]);
  expect(labels(itemMenu([one, item(5)], run)).filter((label) => label.startsWith('归档'))).toEqual([]);
  expect(labels(itemMenu([item(6, { source: 'github', trashed: true, archived: 'user' })], run)).slice(-2)).toEqual(['恢复', '彻底删除']);
  for (const none of [[one, item(2, { source: 'github' })], [item(3, { source: 'github', trashed: true })], [item(4)]]) {
    for (const label of ['编辑介绍', '生成中文介绍']) expect(labels(itemMenu(none, run))).not.toContain(label);
  }
});
