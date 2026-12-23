// 假外框的图文详情（第 1 段第 32 张工单，noteProtocol.ts）：GET 回这一条全部的图、正文、存下的评论。后台现在只给公众号的小绿书，这份只在检查里用（docs/adr/0007）。
import { NOTE_PATH, type Note } from '../noteProtocol';
import type { FakeReply } from './fakePages';

export interface FakeNotes {
  /** 这条路认不认；认就回话 */
  answer(method: string, path: string, params: URLSearchParams): FakeReply | null;
  set(notes: Map<number, Note>): void;
  /** 改这一条的几样（检查用） */
  patch(id: number, patch: Partial<Note>): void;
  /** 加一条（检查里编的公众号小绿书、小红书视频笔记用） */
  put(note: Note): void;
  /** 这一条的详情（单独下载照它认视频笔记的视频，小红书这条线第 06 张）；没有是 undefined */
  get(id: number): Note | undefined;
}

export function fakeNotes(): FakeNotes {
  let notes = new Map<number, Note>();
  return {
    set(next) {
      notes = next;
    },
    put(note) {
      notes.set(note.id, note);
    },
    get: (id) => notes.get(id),
    patch(id, patch) {
      const was = notes.get(id);
      if (was) notes.set(id, { ...was, ...patch });
    },
    answer(method, path, params) {
      if (path !== NOTE_PATH) return null;
      if (method !== 'GET') return { status: 405, body: { error: `${path} 不收 ${method}` } };
      const note = notes.get(Number(params.get('id')));
      return note ? { status: 200, body: note } : { status: 404, body: { error: '没有这一条' } };
    },
  };
}
