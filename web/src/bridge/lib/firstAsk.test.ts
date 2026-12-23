// 窗口比后台早起来一步（装好新版、开机后头一回打开）：一打开就问的那一串没连上，等后台起来了自己再问一回。
import { expect, test } from 'vitest';
import { createShell, type Transport } from './shell';
import type { Outgoing } from './protocol';

function line() {
  const sent: Outgoing[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = { post: (message) => sent.push(message), listen: (handler) => (receive = handler) };
  const asks = () => sent.filter((message) => message.type === 'request');
  const answer = (status: number, body: unknown) => receive({ type: 'response', id: asks().at(-1)?.id, status, body });
  return { shell: createShell(transport), asks, answer, say: (raw: unknown) => receive(raw) };
}

const refused = { error: '无法连接后台' };
const kinds = { kinds: [{ source: 'file', label: '文件', name: 'PDF', extensions: ['pdf'] }], hints: {}, staging: '/tmp/添加中/' };
const settle = () => new Promise((resolve) => setTimeout(resolve, 0));

test('还没说过后台在不在就没连上：等它说「在」，再问一回，问得到（防：现在能收哪几种没问到，拖进来的一律没反应）', async () => {
  const { shell, asks, answer, say } = line();
  const asked = shell.localKinds();
  answer(0, refused);
  await settle();
  expect(asks()).toHaveLength(1);
  say({ type: 'agent', online: true });
  await settle();
  expect(asks()).toHaveLength(2);
  answer(200, kinds);
  expect(await asked).toMatchObject({ ok: true, value: [{ source: 'file', extensions: ['pdf'] }] });
});

test('「在」说完了，前面那句没连上的回话才到：一样再问一回', async () => {
  const { shell, asks, answer, say } = line();
  const asked = shell.localKinds();
  say({ type: 'agent', online: true });
  answer(0, refused);
  await settle();
  expect(asks()).toHaveLength(2);
  answer(200, kinds);
  expect((await asked).ok).toBe(true);
});

test('外框说后台不在：不再问，回没连上', async () => {
  const { shell, asks, answer, say } = line();
  const asked = shell.localKinds();
  answer(0, refused);
  await settle();
  say({ type: 'agent', online: false });
  expect(await asked).toEqual({ ok: false, reason: 'offline', message: '无法连接后台' });
  expect(asks()).toHaveLength(1);
});

test('说在、再问还是没连上：只多问一回，不一直问下去', async () => {
  const { shell, asks, answer, say } = line();
  const asked = shell.localKinds();
  answer(0, refused);
  await settle();
  say({ type: 'agent', online: true });
  await settle();
  answer(0, refused);
  expect(await asked).toMatchObject({ ok: false, reason: 'offline' });
  expect(asks()).toHaveLength(2);
});

test('要改东西的（不是读）没连上不自己再发一遍', async () => {
  const { shell, asks, answer, say } = line();
  const sent = shell.translate(7, 'text');
  answer(0, refused);
  say({ type: 'agent', online: true });
  expect(await sent).toMatchObject({ ok: false, reason: 'offline' });
  expect(asks()).toHaveLength(1);
});
