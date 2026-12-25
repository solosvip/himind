import { expect, test } from 'vitest';
import type { HomeFacts } from '../../bridge';
import { mark, noticesOf } from './HomeNotice';

const facts = (states: Record<number, string>) =>
  new Map(Object.entries(states).map(([id, phase]) => [Number(id), { id: Number(id), state: { phase } } as unknown as HomeFacts]));

test('先说要动手的，有新标签等确认排在补写前面；又有新的，记号就和收起来时的不一样（防：收起一回，以后再也不说）', () => {
  const all = noticesOf(facts({ 1: 'failed', 2: 'unset', 3: 'idle', 4: 'waiting' }), [{ id: 9 }]);
  expect(all.map((one) => one.kind)).toEqual(['unset', 'failed', 'proposed', 'idle']);
  expect(noticesOf(facts({ 4: 'waiting' }), [])).toEqual([]);
  expect(noticesOf(facts({}), [{ id: 9 }]).map(mark)).toEqual(['proposed:9']);
  expect(noticesOf(facts({}), [{ id: 9 }, { id: 10 }]).map(mark)).toEqual(['proposed:10']);
});
