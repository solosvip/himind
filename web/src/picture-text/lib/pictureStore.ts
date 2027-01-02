// 一条收藏里各张图认到哪了：开着的那几条各记一份，后台说这一条变了、后台重新连上时再要一次。
// 图上右键要拷、还没认过的那一张也记着：认好了拷走、说一声，那时「图片文字」那一行画没画着都一样（图片页放大看时就没有那一行）。
import type { ItemPicture, Shell } from '../../bridge';
import { showToast } from '../../parts';

export type PictureShell = Pick<Shell, 'transcribe' | 'copyText' | 'subscribe'>;

interface Kept {
  /** 还没要到是 null */
  list: readonly ItemPicture[] | null;
  /** 几处开着它；几次右键拷还没拷完 */
  watching: number;
  copying: number;
  /** 要过几回，和最近一回 */
  asked: number;
  loading: Promise<void>;
}

export class PictureStore {
  private readonly kept = new Map<number, Kept>();
  /** 要拷走、正等着认好的：收藏 → 哪几张 */
  private readonly waiting = new Map<number, Set<string>>();
  private readonly listeners = new Set<() => void>();
  /** 提示条上点了「查看」：那一条的那一行展开，滚到这一张 */
  opened: { item: number; file: string } | null = null;

  constructor(private readonly shell: PictureShell) {
    let online: boolean | null = null;
    shell.subscribe((event) => {
      if (event.type === 'changed') for (const item of this.items()) if (event.ids === null || event.ids.includes(item)) void this.load(item);
      if (event.type !== 'agent') return;
      if (event.online && online === false) for (const item of this.items()) void this.load(item);
      online = event.online;
    });
  }

  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => void this.listeners.delete(listener);
  };

  list(item: number): readonly ItemPicture[] | null {
    return this.kept.get(item)?.list ?? null;
  }

  /** 开着这一条：要一份，变了跟着要；回的是不看了 */
  watch(item: number): () => void {
    const one = this.keep(item);
    one.watching += 1;
    void this.load(item);
    return () => {
      one.watching -= 1;
      this.tidy(item);
    };
  }

  /** 认这几张；没排上说为什么 */
  async read(item: number, files: readonly string[]): Promise<boolean> {
    const reply = await this.shell.transcribe.readPictures(item, files);
    if (!reply.ok) showToast(reply.reason === 'offline' ? '无法连接后台，未能识别图片文字' : `未能识别图片文字：${reply.message}`, { icon: 'alert' });
    return reply.ok;
  }

  /** 拷这一张上的字：没要过这一条的先要一份；认过的直接拷，没认过的先认，认好了自己拷走。不知道文件名的，那一条只有一张图 */
  async copy(item: number, file?: string): Promise<void> {
    const held = this.keep(item);
    held.copying += 1;
    if (!held.list) await this.load(item);
    const one = file === undefined ? held.list?.[0] : held.list?.find((picture) => picture.file === file);
    // 评论里的图没认过的不在名单上，照文件名认
    const name = file ?? one?.file;
    if (one?.state === 'done') this.take(item, one);
    else if (name === undefined) showToast('未能识别图片文字，请重试', { icon: 'alert' });
    else if (one?.state === 'reading' || (await this.read(item, [name]))) {
      this.waiting.set(item, (this.waiting.get(item) ?? new Set()).add(name));
      await this.load(item);
    }
    held.copying -= 1;
    this.tidy(item);
  }

  open(item: number, file: string) {
    this.opened = { item, file };
    this.tell();
  }

  private items = () => new Set([...this.kept.keys(), ...this.waiting.keys()]);

  private keep(item: number): Kept {
    const one = this.kept.get(item) ?? { list: null, watching: 0, copying: 0, asked: 0, loading: Promise.resolve() };
    this.kept.set(item, one);
    return one;
  }

  private load(item: number): Promise<void> {
    const one = this.keep(item), mine = ++one.asked;
    one.loading = (async () => {
      const reply = await this.shell.transcribe.pictures(item);
      // 后到的那次才算数，等它；没要到的照旧
      if (mine !== one.asked) return one.loading;
      if (!reply.ok) return;
      one.list = reply.value;
      this.settle(item);
      this.tell();
    })();
    return one.loading;
  }

  /** 等着拷走的那几张里，认好了的 */
  private settle(item: number) {
    const waiting = this.waiting.get(item);
    for (const file of waiting ?? []) {
      const one = this.list(item)?.find((picture) => picture.file === file);
      if (!one || one.state === null || one.state === 'reading') continue;
      waiting!.delete(file);
      if (one.state === 'failed') showToast(`未能识别图内文字：${one.problem ?? '请重试'}`, { icon: 'alert' });
      else this.take(item, one);
    }
    this.tidy(item);
  }

  private take(item: number, { file, text }: ItemPicture) {
    if (!text.trim()) return void showToast('图内没有文字', { icon: 'info' });
    this.shell.copyText(text.trim());
    const actions = this.kept.get(item)?.watching ? [{ label: '查看', onClick: () => this.open(item, file) }] : [];
    showToast('已复制图内文字', { icon: 'copy', actions });
  }

  /** 没人看着、也没有等着拷的，不留 */
  private tidy(item: number) {
    if (!this.waiting.get(item)?.size) this.waiting.delete(item);
    const one = this.kept.get(item);
    if (one && !this.waiting.has(item) && !one.watching && !one.copying) this.kept.delete(item);
  }

  private tell() {
    for (const listener of [...this.listeners]) listener();
  }
}

const stores = new WeakMap<object, PictureStore>();

/** 一个外框一份 */
export function pictureStore(shell: PictureShell): PictureStore {
  const store = stores.get(shell) ?? new PictureStore(shell);
  stores.set(shell, store);
  return store;
}
