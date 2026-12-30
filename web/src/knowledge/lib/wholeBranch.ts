// 一层的那一页要齐：最里面那一层主题多过一回给的数，接着往下要，拼成一份。归在别的主题下面的跟着它那一行，不单要。
import type { KnowledgeApi, KnowledgeBranch, Result } from '../../bridge';

export async function wholeBranch(api: Pick<KnowledgeApi, 'branch' | 'topics'>, id: string): Promise<Result<KnowledgeBranch>> {
  const page = await api.branch(id);
  if (!page.ok) return page;
  // 只有「直接挂着的主题」这一组时才要列全；下面还分着组的，每组本来就只列几个
  const [only, ...others] = page.value.groups;
  if (!only || others.length || only.node.id !== id) return page;
  const rows = [...only.rows];
  while (rows.length < only.topics) {
    const more = await api.topics(id, rows.length, true);
    if (!more.ok) return more;
    if (!more.value.rows.length) break;
    rows.push(...more.value.rows);
  }
  return { ok: true, value: { ...page.value, groups: [{ ...only, rows }] } };
}
