// 一个来源的全部作者（第 1 段第 14 张工单，后台的 AuthorAPI）：侧栏、作者目录、作者页用同一份。
// 一开始要一回；后台说有东西变了（新存了、删了，几条、最近收藏的时间跟着变）、后台又在了，再要一回：一下变了好多条（图片一张张下好）只要一回。
// 置顶、取消置顶先照着改（一点就到位），后台回了换上回的；没改成摆回去、提示条上说为什么。
import { useEffect, useMemo, useRef, useState } from 'react';
import type { Author, Profile, Shell } from '../../bridge';
import { showToast } from '../../parts';

/** 有东西变了以后等多久再要（全部作者是一张大表，几千人时一下变了好多条只要一回） */
const SETTLE_MS = 300;

export interface Authors {
  /** 不排顺序；还没要到是 null */
  list: readonly Author[] | null;
  byId: ReadonlyMap<string, Author>;
  /** 置顶到侧栏、取消置顶 */
  pin(author: Author, pinned: boolean): void;
}

export function useAuthors(shell: Shell, source: string): Authors {
  const [list, setList] = useState<readonly Author[] | null>(null);
  /** 第几回改置顶：没改成摆回去时只摆回这一回改的那一个 */
  const turn = useRef(0);
  useEffect(() => {
    let live = true;
    let timer: ReturnType<typeof setTimeout> | undefined;
    const ask = (wait: number) => {
      clearTimeout(timer);
      timer = setTimeout(
        () =>
          void shell.authors.list(source).then((result) => {
            if (live && result.ok) setList(result.value);
          }),
        wait,
      );
    };
    ask(0);
    const off = shell.subscribe((event) => {
      if (event.type === 'changed' || (event.type === 'agent' && event.online)) ask(SETTLE_MS);
    });
    return () => {
      live = false;
      clearTimeout(timer);
      off();
    };
  }, [shell, source]);

  const byId = useMemo(() => new Map((list ?? []).map((one) => [one.id, one])), [list]);

  function pin(author: Author, pinned: boolean) {
    const mine = ++turn.current;
    const swap = (to: Author) => setList((was) => (was ?? []).map((one) => (one.id === to.id ? to : one)));
    swap({ ...author, pinned });
    void shell.authors.pin(source, author.id, pinned).then((result) => {
      if (result.ok) return swap(result.value);
      if (mine === turn.current) swap(author);
      const why = result.reason === 'offline' ? '无法连接后台' : result.message;
      showToast(`${pinned ? '置顶失败' : '取消置顶失败'}：${why}`, { icon: 'alert' });
    });
  }

  return { list, byId, pin };
}

/** 作者页的资料卡（简介、主页）：换了作者、他又存了一条（最近存的那条可能换了简介）再要；没要到是 null */
export function useProfile(shell: Shell, source: string, author: Author | undefined): Profile | null {
  const [profile, setProfile] = useState<Profile | null>(null);
  const id = author?.id;
  const last = author?.lastSaved.getTime();
  useEffect(() => {
    if (id === undefined) return;
    let live = true;
    void shell.authors.profile(source, id).then((result) => {
      if (live && result.ok) setProfile(result.value);
    });
    return () => {
      live = false;
    };
  }, [shell, source, id, last]);
  return profile?.author.id === id ? profile : null;
}
