import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parsePictures } from './promptPicturesProtocol';
import { parseIncoming } from './protocol';
import { parseGathering, parsePrompts, PROMPTS_PATHS } from './promptsProtocol';
import { createShell } from './shell';

/** 接着的外框：发出去的都在 sent 里，answer 回最后那一条 */
function shellWith() {
  const sent: Record<string, unknown>[] = [];
  let receive: (raw: unknown) => void = () => {};
  const shell = createShell({
    post: (message) => void sent.push(message as unknown as Record<string, unknown>),
    listen: (handler) => void (receive = handler),
  });
  const answer = (status: number, body: unknown) => receive({ type: 'response', id: sent.at(-1)!.id, status, body });
  const offline = () => receive({ type: 'agent', online: false });
  return { shell, sent, answer, offline };
}

describe('整理提示词（提示词第 01 张）', () => {
  test('整理到哪了：读得懂后台写的；没写的是 0、null；不认得的一步整个不认', () => {
    expect(parseGathering(samples.gathering)).toEqual({ phase: 'done', made: 3, missed: 1, none: null, problem: null });
    expect(parseGathering(samples.gatheringNone)).toEqual({ phase: 'done', made: 0, missed: 0, none: '只讲了思路，没有给出全文', problem: null });
    expect(parseGathering(samples.gatheringHeld)).toEqual({ phase: 'waiting', made: 0, missed: 0, none: null, problem: '模型繁忙，稍后自动继续' });
    for (const bad of [null, {}, { phase: 'later' }, { phase: 'done', made: -1 }]) expect(parseGathering(bad)).toBeNull();
  });

  test('发给外框的两条和样例一样', () => {
    const { shell, sent } = shellWith();
    void shell.prompts.gather(7);
    void shell.prompts.gathering(7);
    const mine = sent.filter((one) => PROMPTS_PATHS.includes(String(one.path).split('?')[0]!));
    (['gatherPrompts', 'requestGathering'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });

  test('没选模型是 unset（提示条才有「选择模型」）；收藏没有了是 gone', async () => {
    const { shell, answer } = shellWith();
    const unset = shell.prompts.gather(7);
    answer(428, { error: '未选择模型' });
    expect(await unset).toEqual({ ok: false, reason: 'unset', message: '未选择模型' });
    const gone = shell.prompts.gathering(7);
    answer(404, { error: '这条收藏没有整理过提示词' });
    expect(await gone).toMatchObject({ ok: false, reason: 'gone' });
  });
});

/** 发出去的里跟提示词有关的，照先后；编号换成样例里的好比 */
function sentLike(sent: Record<string, unknown>[], names: readonly (keyof typeof samples.webToShell)[]) {
  const mine = sent.filter((one) => one.what === 'prompt' || PROMPTS_PATHS.includes(String(one.path).split('?')[0]!));
  return names.map((name, index) => ({ ...mine[index], id: (samples.webToShell[name] as { id?: number }).id }));
}

describe('提示词那一页（提示词第 02 张）', () => {
  const read = (over: object = {}) => parsePrompts({ ...samples.prompts, ...over });

  test('整份名单：读得懂后台写的，没写的是 null、false；还没下下来的只有原网站的地址；拖进来的不是网址', () => {
    const list = read()!, [film, boat] = list.prompts, harbor = list.prompts.at(-1);
    expect(list.categories.map((one) => [one.id, one.kind, one.name, one.own, one.rest])).toEqual([
      [4, 'image', '插画', false, false], [31, 'image', '水彩', true, false], [10, 'image', '其他', false, true], [12, 'video', '剧情', false, false],
      [27, 'web', '三维', false, false],
    ]);
    expect(list).toMatchObject({ stopped: '密钥不正确', unset: true, manual: true });
    expect(read({ stopped: undefined, unset: undefined, manual: undefined })).toMatchObject({ stopped: null, unset: false, manual: false });
    expect(list.coming).toEqual([{ item: 9, phase: 'finding', problem: null }, { item: 7, phase: 'failed', problem: '密钥不正确' }]);
    expect(film).toMatchObject({ id: 5, kind: 'video', model: 'Seedance 2.5', item: 8, handle: 'tester', starred: true });
    expect(film).toMatchObject({ line: null, translation: null, heard: null, filed: false, collection: '十二段纸船的提示词', trashed: null });
    expect(boat).toMatchObject({ filed: true, collection: null, trashed: new Date('2026-11-12T01:00:00Z') });
    expect(film!.published).toEqual(new Date('2026-10-22T08:00:00Z'));
    expect(film!.segments.map((one) => film!.text.slice(one.at, one.at + one.length))).toEqual(['0-5s: 纸船漂出港口', '5-10s: 遇见一头纸鲸']);
    expect(film!.segments.map((one) => one.line)).toEqual(['纸船漂出港口', null]);
    expect(harbor).toMatchObject({ kind: 'web', line: '能拖着转的纸船港口。', steps: [] });
    expect(film!.steps).toEqual([3]);
    const [video, cover, later] = film!.media, written: { url: string; src?: string; frames?: object[] }[] = samples.prompts.prompts[0]!.media;
    expect(video).toMatchObject({ role: 'video', src: written[0]!.src, small: null, width: 1280, height: 720, seconds: 10.5, frames: written[0]!.frames });
    expect(video!.frames.map((one) => one.at)).toEqual([2.5, 7.75]);
    expect(later).toEqual({ role: 'video', src: null, url: written[2]!.url, small: null, width: null, height: null, seconds: null, frames: [], sheet: false });
    expect(cover).toMatchObject({ role: 'cover', src: 'himind://files/prompt/5/2?v=0f1e2d3c4b5a', width: 1280, height: 720 });
    expect(boat).toMatchObject({ references: -1, item: null, handle: null, published: null, starred: false, heard: 'picture', slots: [{ at: 2, length: 4 }] });
    expect(boat!.media[0]!.small).toEqual({ src: 'himind://files/prompt/3/1.webp?v=a1b2c3d4e5f6', width: 1160, height: 860 });
    expect(boat!.media.map((one) => one.sheet)).toEqual([false, true]);
    const dragged = { ...samples.prompts.prompts[1]!, media: [{ role: 'image', url: 'himind-local:1' }] };
    expect(read({ prompts: [dragged] })!.prompts[0]!.media[0]).toMatchObject({ url: null, src: null, small: null });
  });

  test('有一处读不懂就整个不认', () => {
    const [film] = samples.prompts.prompts;
    for (const bad of [{ kind: 'music' }, { text: null }, { saved: '昨天' }, { slots: [{ at: -1, length: 2 }] }, { media: [{ role: 'poster', url: 'x' }] },
      { media: [{ role: 'video', url: 'x', frames: [{ at: '第二秒', src: 'x' }] }] }]) {
      expect(read({ prompts: [{ ...film, ...bad }] }), JSON.stringify(bad)).toBeNull();
    }
    expect(read({ coming: [{ item: 9, phase: 'done' }] })).toBeNull();
    expect(parsePrompts({ prompts: [], coming: [] })).toBeNull();
  });

  test('发给外框的和样例一样；变了哪几条听得懂', () => {
    const { shell, sent, answer } = shellWith();
    void shell.prompts.list();
    answer(200, samples.prompts);
    void shell.prompts.list([3, 5]);
    void shell.prompts.star(3, true);
    void shell.prompts.retry();
    const names = ['requestPrompts', 'requestSomePrompts', 'starPrompt', 'retryPrompts'] as const;
    expect(sentLike(sent, names)).toEqual(names.map((name) => samples.webToShell[name]));
    expect(parseIncoming(samples.shellToWeb.prompts)).toEqual({ type: 'prompts', ids: [3, 5] });
    expect(parseIncoming({ type: 'prompts', ids: ['3'] })).toBeNull();
  });
});

describe('外文的看中文（提示词第 08 张）', () => {
  const [film, , bridge] = samples.prompts.prompts;
  const read = (chinese: unknown) => parsePrompts({ ...samples.prompts, prompts: [film, { ...bridge, chinese }] })?.prompts;

  test('中文的那份：可替换处写着是原文的第几处，时间段一段对一段；中文写的、还没翻的没有这一份', () => {
    const [plain, prompt] = read(bridge!.chinese)!, chinese = prompt!.chinese!;
    const cut = (some: readonly { at: number; length: number }[]) => some.map(({ at, length }) => chinese.text.slice(at, at + length));
    expect([prompt!.foreign, cut(chinese.slots), chinese.slots[0]!.of]).toEqual([true, ['[船]'], 0]);
    expect(cut(chinese.segments)).toEqual(['0–3 秒：一只[船]漂着', '3–6 秒：穿过桥下']);
    expect(chinese.segments.map((one) => [one.start, one.end])).toEqual([[0, 3], [3, 6]]);
    expect(plain).toMatchObject({ foreign: false, chinese: null });
    expect(read(undefined)![1]).toMatchObject({ foreign: true, chinese: null });
  });

  test('中文那份有一处读不懂就整个不认', () => {
    for (const bad of [null, '一只船', { text: null }, { slots: [{ at: 8, length: 3 }] }, { segments: [{ at: 0, length: 13 }] }]) {
      const chinese = bad && typeof bad === 'object' ? { ...bridge!.chinese, ...bad } : bad;
      expect(read(chinese), JSON.stringify(bad)).toBeUndefined();
    }
  });

  test('发给外框的和样例一样；没选模型说的是翻译那一句，没在翻的是 gone', async () => {
    const { shell: { prompts }, sent, answer } = shellWith();
    const unset = prompts.translate(6);
    answer(428, {});
    expect(await unset).toEqual({ ok: false, reason: 'unset', message: '未选择翻译模型' });
    const half = prompts.translating(6);
    answer(200, samples.promptTranslating);
    expect(await half).toEqual({ ok: true, value: 35 });
    const names = ['translatePrompt', 'requestPromptTranslating'] as const;
    expect(sentLike(sent, names)).toEqual(names.map((name) => samples.webToShell[name]));
    const over = prompts.translating(6);
    answer(404, { error: '没在翻译' });
    expect(await over).toMatchObject({ ok: false, reason: 'gone' });
    const done = prompts.translate(6);
    answer(200, { changed: [6] });
    expect(await done).toEqual({ ok: true, value: [6] });
  });
});

describe('更换图片（提示词第 13 张）', () => {
  const [tile, whole, film, bare] = samples.promptPictures.choices, no = { tile: null, film: false, bare: false, current: false };
  test('读得懂后台写的：是整张、拼图上的哪一格、视频，现在用着哪张，几张没下载', () => {
    expect(parsePictures(samples.promptPictures)).toEqual({
      choices: [{ ...no, ...tile }, { ...no, ...whole }, { ...no, ...film }, { ...no, ...bare }], missing: 2,
    });
    expect(parsePictures({ choices: [] })).toEqual({ choices: [], missing: 0 });
  });
  test('有一张读不懂就整个不认（防：裁出来的那一格是歪的，换上了才发现）', () => {
    for (const bad of [{ url: null }, { src: '' }, { width: 0 }, { tile: null }, { tile: { ...tile!.tile, x: -1 } }, { tile: { ...tile!.tile, height: 0 } }]) {
      expect(parsePictures({ choices: [whole, { ...tile, ...bad }] }), JSON.stringify(bad)).toBeNull();
    }
    expect([parsePictures({ choices: [whole], missing: -1 }), parsePictures({ missing: 2 })]).toEqual([null, null]);
  });
  test('发给外框的和样例一样；挑整张的不写是哪一格；原收藏删了的把后台那句话带回来', async () => {
    const { shell: { prompts }, sent, answer } = shellWith(), names = ['requestPromptPictures', 'swapPromptPicture'] as const, { url } = tile!;
    const asked = prompts.pictures(5);
    answer(409, { error: '原收藏已删除，没有可更换的图片' });
    expect(await asked).toMatchObject({ ok: false, message: '原收藏已删除，没有可更换的图片' });
    const swapped = prompts.swap(5, { url, tile: tile!.tile! });
    answer(200, { changed: [5], undo: 11 });
    expect(await swapped).toEqual({ ok: true, value: { value: [5], undo: 11 } });
    expect(sentLike(sent, names)).toEqual(names.map((name) => samples.webToShell[name]));
    void prompts.swap(5, { url, tile: null });
    expect(JSON.parse(String(sent.at(-1)!.body))).toEqual({ id: 5, url });
  });
});

describe('认错了能改，不要的能删（提示词第 06 张）', () => {
  test('发给外框的和样例一样；在访达中显示只给编号', () => {
    const { shell: { prompts }, sent } = shellWith();
    void prompts.gather(7, true);
    void prompts.retitle(3, '窗台上的纸船');
    void prompts.move(3, 12);
    void prompts.trash([3, 5], true);
    void prompts.purge([3]);
    void prompts.purge('all');
    void prompts.addCategory('image', '水彩');
    void prompts.renameCategory(4, '画出来的');
    void prompts.removeCategory(4);
    void prompts.reveal(3);
    const names = [
      'gatherPromptsBack', 'titlePrompt', 'movePrompt', 'trashPrompts', 'purgePrompts', 'emptyPromptTrash', 'addPromptCategory', 'renamePromptCategory',
      'removePromptCategory', 'revealPrompt',
    ] as const;
    expect(sentLike(sent, names)).toEqual(names.map((name) => samples.webToShell[name]));
  });

  test('改成了回撤销编号，和原来一样的没有；重名的说为什么；这条没有了是 gone', async () => {
    const { shell: { prompts }, answer } = shellWith();
    const moved = prompts.move(3, 12);
    answer(200, { changed: [3], undo: 8 });
    expect(await moved).toEqual({ ok: true, value: { value: [3], undo: 8 } });
    const same = prompts.retitle(3, '纸船');
    answer(200, { changed: [] });
    expect(await same).toEqual({ ok: true, value: { value: [], undo: null } });
    const made = prompts.addCategory('image', '水彩');
    answer(200, { ...samples.prompts.categories[1], undo: 9 });
    expect(await made).toEqual({ ok: true, value: { value: { id: 31, kind: 'image', name: '水彩', own: true, rest: false }, undo: 9 } });
    const taken = prompts.renameCategory(4, '水彩');
    answer(409, { error: '已有名为「水彩」的分类' });
    expect(await taken).toEqual({ ok: false, reason: 'failed', message: '已有名为「水彩」的分类' });
    const gone = prompts.star(3, true);
    answer(404, { error: '找不到这条提示词，可能已被删除' });
    expect(await gone).toMatchObject({ ok: false, reason: 'gone' });
    const emptied = prompts.purge('all');
    answer(200, { purged: [3, 5] });
    expect(await emptied).toEqual({ ok: true, value: [3, 5] });
  });
});
