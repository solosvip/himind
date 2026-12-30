import { expect, test } from 'vitest';
import { keepPick, pickedIn } from './picked';

test('每个主题各记各的：点着哪一处，后来点的盖掉先点的', () => {
  keepPick('n1', { claim: 's1', spot: 'p1.0.0.0' });
  keepPick('n2', { claim: 's5', spot: null, whole: true, said: '喝浅烘：94 度的水' });
  keepPick('n1', { claim: 's2', spot: null });
  expect([pickedIn('n1')?.claim, pickedIn('n2')?.said, pickedIn('n3')]).toEqual(['s2', '喝浅烘：94 度的水', null]);
});
