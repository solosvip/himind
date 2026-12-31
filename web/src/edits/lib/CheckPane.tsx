// 侧栏「每日检查」点开的那一页：现在这张单子。换了新的一回还是这一页，不重来。
import { useSyncExternalStore } from 'react';
import { Failed } from '../../library';
import type { CheckFeed } from './checkFeed';
import { CheckPage } from './CheckPage';
import type { EditPageProps } from './props';
import { useEdit } from './useEdit';

export function CheckPane({ feed, ...rest }: Omit<EditPageProps, 'feed'> & { feed: CheckFeed }) {
  const { batch, state } = useEdit(feed), sheet = useSyncExternalStore(feed.sheet.subscribe, feed.sheet.get);
  if (batch || state.status === 'ready') return <CheckPage {...{ feed, batch, sheet, ...rest }} />;
  if (state.status === 'loading') return null;
  return <Failed title="无法打开每日检查" offline={state.status === 'offline'} message={state.message ?? ''} again={feed.again} />;
}
