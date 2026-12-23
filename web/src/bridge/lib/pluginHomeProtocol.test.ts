// 装浏览器插件的引导要外框做的两样（插件跟着himind走第 01 张）：在访达里选中插件的固定文件夹、让 Chrome 打开扩展程序页。
// 网页发的和样例一样，外框照样例回的网页读得懂（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell, type Transport } from './shell';

/** 一个记下发了什么、能照编号回话的假外框 */
function fakeTransport() {
  const sent: { type: string; id?: number }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = { post: (message) => sent.push(message as { type: string; id?: number }), listen: (listener) => void (receive = listener) };
  // 样例里带着它自己的编号：换成刚发的那一条的
  const answer = (reply: { status: number; body: unknown }) => receive({ ...reply, type: 'response', id: sent[sent.length - 1]?.id });
  return { transport, sent, answer };
}

describe('插件的固定文件夹、Chrome 的扩展程序页', () => {
  test('网页发的和样例一样：在访达里显示只说是插件，打开的是一字不差的 chrome://extensions（编号是发的第几条，不比）', () => {
    const { transport, sent } = fakeTransport();
    const shell = createShell(transport);
    void shell.settings.revealPlugin();
    void shell.settings.openExtensionsPage();
    const web = samples.webToShell;
    const wanted = [web.revealPlugin, web.openExtensions];
    expect(sent.slice(-2).map((message, i) => ({ ...message, id: wanted[i]?.id }))).toEqual(wanted);
  });

  test('外框回的插件文件夹读得懂：回 {path}', async () => {
    const { transport, answer } = fakeTransport();
    const shell = createShell(transport);
    const revealed = shell.settings.revealPlugin();
    answer(samples.shellToWeb.pluginFolder);
    expect(await revealed).toEqual({ ok: true, value: { path: samples.shellToWeb.pluginFolder.body.path } });
  });

  test('插件文件夹没准备好、没装 Chrome：是没照办，外框说的原因原样给人看（不写成「后台返回错误」）', async () => {
    const { transport, answer } = fakeTransport();
    const shell = createShell(transport);
    const revealed = shell.settings.revealPlugin();
    answer({ status: 500, body: { error: '插件文件夹没准备好：这个 himind 里没带浏览器插件' } });
    expect(await revealed).toEqual({ ok: false, reason: 'failed', message: '插件文件夹没准备好：这个 himind 里没带浏览器插件' });

    const opened = shell.settings.openExtensionsPage();
    answer(samples.shellToWeb.chromeMissing);
    expect(await opened).toEqual({ ok: false, reason: 'failed', message: samples.shellToWeb.chromeMissing.body.error });
    const again = shell.settings.openExtensionsPage();
    answer({ status: 200, body: {} });
    expect(await again).toEqual({ ok: true, value: true });
  });
});
