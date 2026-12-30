// 存进来的一条，himind 自己读完写进了知识树（知识库第 15 张）：说一声写到了哪几页，点「查看」去头一页。一样都没写的后台不说，这里也就不说。
import type { Update, WindowShell } from '../../bridge';

/** 一声「知识库变了」带着这一回的号（r 开头），就是读了一条；别的（归类、用户改的）只带动过的几页 */
export const turnsOf = (ids: readonly string[] | undefined): string[] => (ids ?? []).filter((id) => id.startsWith('r'));

/** 「已补充到「手冲咖啡」等 3 页」；点过去是头一页。用户自己改的、撤回了的不说 */
export function studiedSaid(update: Pick<Update, 'by' | 'item' | 'undoneAt' | 'did'>): { text: string; topic: string } | null {
  const pages = [...new Map(update.did.map(({ topic }) => [topic.id, topic.name]))];
  const [first] = pages;
  if (!first || !update.item || update.by === 'user' || update.undoneAt) return null;
  return { text: `已补充到「${first[1]}」${pages.length > 1 ? `等 ${pages.length} 页` : ''}`, topic: first[0] };
}

/** 听着，读完一条说一句。回来的一叫就不听了 */
export function createStudied(shell: Pick<WindowShell, 'subscribe' | 'knowledge'>, say: (text: string, topic: string) => void): () => void {
  let on = true;
  const off = shell.subscribe((event) => {
    if (event.type !== 'kb') return;
    const turns = turnsOf(event.ids);
    if (!turns.length) return;
    void shell.knowledge.recent(0).then((result) => {
      if (!on || !result.ok) return;
      for (const turn of turns) {
        const update = result.value.rows.find((row) => row.id === turn);
        const said = update && studiedSaid(update);
        if (said) say(said.text, said.topic);
      }
    });
  });
  return () => {
    on = false;
    off();
  };
}
