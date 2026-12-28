// 这一面没有东西画：没搜到、没有符合条件的，废纸篓里没有这一类的、整个是空的；还有名单没读到。别的类里有的说一声有几条。
import { PROMPT_KINDS, type PromptKind } from '../../bridge';
import { Button, EmptyState } from '../../parts';
import { KIND_NAMES, narrowed, type Found, type PromptView } from '../../prompts';

export interface NoneHereProps {
  view: PromptView;
  /** 照现在搜的、筛的挑出来的三类 */
  found: Found;
  /** 在废纸篓里，里面一条都没有 */
  empty: boolean;
}

export function NoneHere({ view, found, empty }: NoneHereProps) {
  if (empty) return <EmptyState icon="trash" title="废纸篓为空" />;
  const { kind, bin } = view, looking = narrowed(view), advice = bin ? '请更换关键词。' : '请更换关键词，或减少筛选条件。';
  return <EmptyState icon={looking ? 'search' : 'trash'} title={titleOf(view)} note={elsewhere(kind, found) ?? advice} />;
}

function titleOf(view: PromptView): string {
  const what = `${KIND_NAMES[view.kind]}提示词`, q = view.q.trim();
  if (q) return `没有包含「${q}」的${what}`;
  return narrowed(view) ? `没有符合条件的${what}` : `废纸篓中没有${what}`;
}

/** 这一类没有，别的类里有几条 */
function elsewhere(kind: PromptKind, found: Found): string | null {
  const some = PROMPT_KINDS.filter((one) => one !== kind && found[one].length);
  return some.length ? `${some.map((one) => `「${KIND_NAMES[one]}」中有 ${found[one].length} 条`).join('，')}。` : null;
}

export function Unread({ offline, message, again }: { offline: boolean; message: string | null; again(): void }) {
  return (
    <div role="status" data-offline={offline ? '' : undefined}>
      <EmptyState icon="alert" title={offline ? '无法连接后台' : '无法读取提示词'} note={(offline ? '后台恢复后会自动重新连接。' : message) ?? undefined}>
        <Button size="sm" onClick={again}>
          重试
        </Button>
      </EmptyState>
    </div>
  );
}
