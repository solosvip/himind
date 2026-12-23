// 在访达里显示一条收藏（公众号这条线第 21 张）：网页发的和样例一样，外框照样例回的网页读得懂
// （app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell, type Transport } from './shell';

/** 一个记下发了什么、能照编号回话的假外框 */
function fakeTransport() {
  const sent: { type: string; id?: number }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = { post: (message) => sent.push(message as { type: string; id?: number }), listen: (listener) => void (receive = listener) };
  const answer = (reply: { status: number; body: unknown }) => receive({ ...reply, type: 'response', id: sent[sent.length - 1]?.id });
  return { transport, sent, answer };
}

describe('在访达里显示一条收藏', () => {
  test('网页发的和样例一样：只给编号、不给路径（防：网页给路径叫外框开；编号是发的第几条，不比）', () => {
    const { transport, sent } = fakeTransport();
    void createShell(transport).revealItem(7);
    expect({ ...sent[sent.length - 1], id: samples.webToShell.revealItem.id }).toEqual(samples.webToShell.revealItem);
  });

  test('用默认程序打开原件也只给编号', () => {
    const { transport, sent } = fakeTransport();
    void createShell(transport).openOriginal(7);
    expect({ ...sent[sent.length - 1], id: samples.webToShell.openOriginal.id }).toEqual(samples.webToShell.openOriginal);
  });

  test('外框回的读得懂：回 {path}；找不到时外框说的原因原样给人看（防：写成「后台返回错误」，不知道是挪走了）', async () => {
    const { transport, answer } = fakeTransport();
    const shell = createShell(transport);
    const shown = shell.revealItem(7);
    answer(samples.shellToWeb.itemFile);
    expect(await shown).toEqual({ ok: true, value: { path: samples.shellToWeb.itemFile.body.path } });
    const missing = shell.revealItem(7);
    answer({ status: 404, body: { error: '找不到这一条的文件，可能已被移动或删除' } });
    expect(await missing).toMatchObject({ ok: false, message: '找不到这一条的文件，可能已被移动或删除' });
  });
});
