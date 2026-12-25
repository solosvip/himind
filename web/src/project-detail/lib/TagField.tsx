// 表单里挑标签的一行（GitHub这条线第 13 张）：一颗颗胶囊，× 去掉；「添加」开勾选的小面板，里面是正用着的标签和标签表里的，打个新名字就新建。
import type { ProjectTagsApi } from '../../bridge';
import { AddTag, CheckPicker, openPanel, showToast, Tag } from '../../parts';
import { MAX_TAG_LENGTH, MAX_TAGS, PART_NAMES, sameTag } from './introForm';

type Kind = 'tags' | 'tech';

export function TagField({ kind, tags, api, onChange }: {
  kind: Kind;
  tags: readonly string[];
  api: ProjectTagsApi;
  /** 照现在的换一份：小面板开着时表单还在变，不能拿打开那一刻的改 */
  onChange(change: (tags: readonly string[]) => string[]): void;
}) {
  const name = PART_NAMES[kind];
  const pick = async (anchor: HTMLElement) => {
    const found = await api.list();
    // 要不到能挑的：照样能自己打字新建
    const known = found.ok ? found.value[kind === 'tags' ? 'usage' : 'tech'] : [];
    const all = [...tags.filter((tag) => !known.some((one) => one.name === tag)).map((tag) => ({ name: tag, count: 0 })), ...known]
      .map((one, id) => ({ id, ...one }));
    // 小面板自己记着勾了哪几个，这里跟着数，满了不让再勾
    const chosen = new Set(all.filter((one) => tags.includes(one.name)).map((one) => one.name));
    const add = (tag: string) => {
      if (chosen.size >= MAX_TAGS) return refuse(`${name}最多 ${MAX_TAGS} 个，请先移除一个`);
      chosen.add(tag);
      onChange((now) => [...now, tag]);
      return true;
    };
    openPanel(
      anchor,
      () => (
        <CheckPicker
          all={all}
          targets={[{ id: 0, chosen: all.filter((one) => chosen.has(one.name)).map((one) => one.id) }]}
          words={{
            search: '搜索或新建标签',
            list: name,
            create: (typed) => `新建标签「${typed}」`,
            none: '尚无标签，输入名称即可新建',
            foot: `最多 ${MAX_TAGS} 个，保存后生效`,
          }}
          look={{ count: (one) => one.count, clashes: () => true }}
          onToggle={async (one, on) => {
            if (on) return add(one.name);
            chosen.delete(one.name);
            onChange((now) => now.filter((tag) => tag !== one.name));
            return true;
          }}
          onCreate={async (typed) => {
            const same = all.find((one) => sameTag(one.name, typed));
            if (same) {
              refuse(`已有标签「${same.name}」`);
              return null;
            }
            if (typed.length > MAX_TAG_LENGTH) {
              refuse(`标签最多 ${MAX_TAG_LENGTH} 个字`);
              return null;
            }
            if (!add(typed)) return null;
            const made = { id: all.length, name: typed, count: 0 };
            all.push(made);
            return made;
          }}
        />
      ),
      { align: 'start', label: name },
    );
  };
  return (
    <div className="intro-form-tags" role="group" aria-label={name}>
      {tags.map((tag) => (
        <Tag key={tag} onRemove={() => onChange((now) => now.filter((one) => one !== tag))} removeLabel={`移除标签：${tag}`}>
          {tag}
        </Tag>
      ))}
      <AddTag onClick={(event) => void pick(event.currentTarget)}>添加</AddTag>
    </div>
  );
}

function refuse(text: string): false {
  showToast(text, { icon: 'alert' });
  return false;
}
