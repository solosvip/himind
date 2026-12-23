// 侧栏底部齿轮右边的收件箱（2026-12-03 用户定，样子 12-09 看定）：图标右上角外侧是还有几条（没有就不画），点了到收件箱那一页，在那一页时它是选中的样子。
import { inboxPage, inInbox, navGo, type Page } from '../../nav';
import { RowButton } from '../../parts';
import './inbox.css';

/** 角标最多写到几 */
const MOST = 99;

export function InboxButton({ page, count }: { page: Page; count: number }) {
  return (
    <span className="inbox-foot">
      <RowButton
        icon="inboxIn"
        iconSize="lg"
        label={count ? `收件箱：${count} 条` : '收件箱'}
        data-foot="inbox"
        aria-current={inInbox(page) ? 'page' : undefined}
        onClick={() => navGo(inboxPage(), { root: true })}
      />
      {count > 0 && (
        <span className="inbox-count" aria-hidden="true">
          {count > MOST ? `${MOST}+` : count}
        </span>
      )}
    </span>
  );
}
