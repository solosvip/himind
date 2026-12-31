import { describe, expect, it } from 'vitest';
import { waitingText } from './findWaiting';

describe('找一遍正等着时那一句', () => {
  const now = new Date(2026, 11, 15, 14, 0);
  const at = (minutes: number) => new Date(now.getTime() + minutes * 60 * 1000);

  it('太频繁、一会儿就好的写「稍后」；要等十分钟以上的写几点接着找', () => {
    expect(waitingText({ until: at(1), why: 'busy' }, now)).toBe('请求太频繁，稍后自动继续');
    expect(waitingText({ until: at(10), why: 'busy' }, now)).toBe('请求太频繁，稍后自动继续');
    expect(waitingText({ until: at(150), why: 'busy' }, now)).toBe('所选模型的额度暂时用完了，16:30 自动继续');
    expect(waitingText({ until: at(18 * 60), why: 'busy' }, now)).toBe('所选模型的额度暂时用完了，明天 8:00 自动继续');
  });

  it('服务出错、连不上各说各的，都不写几点', () => {
    expect(waitingText({ until: at(600), why: 'server' }, now)).toBe('所选模型的服务暂时出错，稍后自动继续');
    expect(waitingText({ until: at(600), why: 'offline' }, now)).toBe('暂时连不上所选模型，稍后自动继续');
  });

  it('要他去改的：写为什么、几点自己再试（待定第 300 张）', () => {
    expect(waitingText({ until: at(15), why: 'refused', problem: '所选模型的账户余额不足' }, now)).toBe('所选模型的账户余额不足（14:15 自动重试）');
  });
});
