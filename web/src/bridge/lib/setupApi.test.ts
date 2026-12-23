// 第一次打开问资料库放哪那几条的格式（第 1 段第 36 张）：外框照样例说的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseIncoming, parseOffer } from './protocol';
import { createShell, type Transport } from './shell';

/** 一个记下发了什么、能照编号回话的假外框 */
function fakeTransport() {
  const sent: { type: string; id?: number }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = { post: (message) => sent.push(message as { type: string; id?: number }), listen: (listener) => void (receive = listener) };
  const answer = (status: number, body: unknown) => receive({ type: 'response', id: sent[sent.length - 1]?.id, status, body });
  return { transport, sent, receive: (raw: unknown) => receive(raw), answer };
}

describe('第一次打开问资料库放哪', () => {
  test('外框说的 setup、换一个位置回的读得懂；路径不完整、没有给人看的写法、网盘名字不是字的整个不认', () => {
    expect(parseIncoming(samples.shellToWeb.setup)).toEqual({
      type: 'setup',
      library: { path: '/Users/someone/Documents/himind资料库', shown: '文稿 › himind资料库', cloud: null },
    });
    expect(parseOffer(samples.libraryOffer)).toEqual({ path: '/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/himind资料库', shown: 'iCloud 云盘 › himind资料库', cloud: 'iCloud 云盘' });
    expect(parseOffer({ ...samples.libraryOffer, path: 'Documents/himind资料库' })).toBeNull();
    expect(parseOffer({ ...samples.libraryOffer, shown: '' })).toBeNull();
    expect(parseOffer({ ...samples.libraryOffer, cloud: 3 })).toBeNull();
    expect(parseOffer({ ...samples.libraryOffer, cloud: undefined })).toBeNull();
    expect(parseIncoming({ type: 'setup', library: null })).toBeNull();
  });

  test('网页发的和样例一样；记着外框说的位置，定好了（或外框说已经定好了）就不再记；点了取消是 null，不照办的说原因', async () => {
    const fake = fakeTransport();
    const shell = createShell(fake.transport);
    expect(shell.setup.pending()).toBeNull();
    fake.receive(samples.shellToWeb.setup);
    expect(shell.setup.pending()?.shown).toBe('文稿 › himind资料库');

    const picking = shell.setup.pick();
    expect({ ...fake.sent[fake.sent.length - 1], id: samples.webToShell.pickLibrary.id }).toEqual(samples.webToShell.pickLibrary);
    fake.answer(200, samples.libraryOffer);
    expect(await picking).toEqual({ ok: true, value: parseOffer(samples.libraryOffer) });
    const canceled = shell.setup.pick();
    fake.answer(200, null);
    expect(await canceled).toEqual({ ok: true, value: null });

    const refused = shell.setup.use('/Users/别人/himind资料库');
    fake.answer(400, { error: '所选位置与刚才显示的位置不一致，请重新选择' });
    expect(await refused).toEqual({ ok: false, reason: 'failed', message: '所选位置与刚才显示的位置不一致，请重新选择' });
    expect(shell.setup.pending()).not.toBeNull();

    const using = shell.setup.use('/Users/someone/Documents/himind资料库');
    expect({ ...fake.sent[fake.sent.length - 1], id: samples.webToShell.useLibrary.id }).toEqual(samples.webToShell.useLibrary);
    fake.answer(200, { path: '/Users/someone/Documents/himind资料库' });
    expect(await using).toEqual({ ok: true, value: { path: '/Users/someone/Documents/himind资料库' } });
    expect(shell.setup.pending()).toBeNull();

    fake.receive(samples.shellToWeb.setup);
    const late = shell.setup.use('/Users/someone/Documents/himind资料库');
    fake.answer(409, { error: '资料库的位置已设置' });
    expect(await late).toEqual({ ok: false, reason: 'failed', message: '资料库的位置已设置' });
    expect(shell.setup.pending()).toBeNull();
  });
});
