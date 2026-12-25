// 重新生成的那一份和现有的哪几样不一样（GitHub这条线第 13 张）：照点开看到的先后，一样的不列。
import type { ProjectIntro } from '../../bridge';
import { PART_NAMES } from './introForm';

export interface Difference {
  name: string;
  /** 一段字，或者一条条 */
  old: string | string[];
  fresh: string | string[];
}

const usage = ({ usage: one }: ProjectIntro) =>
  one ? [`形式：${one.forms.join('、')}`, `部署：${one.selfHost ? '需要自行部署' : '不需要'}`, `密钥：${one.needsKey ? '需要填写' : '不需要'}`] : [];

export function introDiff(old: ProjectIntro, fresh: ProjectIntro): Difference[] {
  const all: Difference[] = [
    { name: PART_NAMES.line, old: old.line, fresh: fresh.line },
    { name: PART_NAMES.about, old: old.about, fresh: fresh.about },
    { name: PART_NAMES.abilities, old: old.abilities, fresh: fresh.abilities },
    { name: PART_NAMES.scenes, old: old.scenes, fresh: fresh.scenes },
    { name: '怎么用上', old: usage(old), fresh: usage(fresh) },
    { name: '别人会怎么叫它', old: old.aliases.join('、'), fresh: fresh.aliases.join('、') },
    { name: PART_NAMES.tags, old: old.tags.join('、'), fresh: fresh.tags.join('、') },
    { name: PART_NAMES.tech, old: old.tech.join('、'), fresh: fresh.tech.join('、') },
  ];
  return all.filter((one) => JSON.stringify(one.old) !== JSON.stringify(one.fresh));
}
