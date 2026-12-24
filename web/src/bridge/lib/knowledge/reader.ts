// 照样子读后台发来的 JSON：一份样子既是读法也是类型（Read<typeof 样子>），不用类型写一遍、检查再写一遍。
// 知识库的消息有几十种小结构，一种结构套一种；读不懂一处就整个算读不懂，不半截显示。
// 字段名线上用下划线（updated_at），这里用驼峰（updatedAt），读的时候自动换。没有的字段线上不出现：样子里写 maybe，读出来是 null。
import { isCount, isFields, isInteger } from '../guards';

/** 读得懂回读出来的，读不懂回 undefined */
export type Reader<T> = (raw: unknown) => T | undefined;
export type Read<R> = R extends Reader<infer T> ? T : never;

export const text: Reader<string> = (raw) => (typeof raw === 'string' ? raw : undefined);
export const flag: Reader<boolean> = (raw) => (typeof raw === 'boolean' ? raw : undefined);
export const count: Reader<number> = (raw) => (isCount(raw) ? raw : undefined);
/** 数据库里的编号 */
export const number: Reader<number> = (raw) => (isInteger(raw) ? raw : undefined);
/** 一个时间，「2026-12-20T02:33:00Z」 */
export const time: Reader<string> = (raw) => (typeof raw === 'string' && !Number.isNaN(Date.parse(raw)) ? raw : undefined);

/** 只能是这几个里的一个 */
export const oneOf =
  <T extends string>(...names: readonly T[]): Reader<T> =>
  (raw) =>
    names.find((name) => name === raw);

/** 可以没有：没有是 null，有就得读得懂 */
export const maybe =
  <T>(reader: Reader<T>): Reader<T | null> =>
  (raw) =>
    raw === undefined || raw === null ? null : reader(raw);

/** 没写就当是 fallback */
export const withDefault =
  <T>(reader: Reader<T>, fallback: T): Reader<T> =>
  (raw) =>
    raw === undefined ? fallback : reader(raw);

export const list =
  <T>(reader: Reader<T>): Reader<readonly T[]> =>
  (raw) => {
    if (!Array.isArray(raw)) return undefined;
    const out: T[] = [];
    for (const one of raw) {
      const read = reader(one);
      if (read === undefined) return undefined;
      out.push(read);
    }
    return out;
  };

/** 名字对名字：{"text": "……"} */
export const texts: Reader<Readonly<Record<string, string>>> = (raw) =>
  isFields(raw) && Object.values(raw).every((value) => typeof value === 'string') ? (raw as Record<string, string>) : undefined;

const wire = (name: string) => name.replace(/[A-Z]/g, (letter) => `_${letter.toLowerCase()}`);

type Shape = Record<string, Reader<unknown>>;
type Shaped<S extends Shape> = { readonly [K in keyof S]: Read<S[K]> };

/** 一组字段。样子里没写的字段不管，后台以后多给几样也照样读得懂 */
export function record<S extends Shape>(shape: S): Reader<Shaped<S>> {
  const fields = Object.entries(shape).map(([name, reader]) => [name, wire(name), reader] as const);
  return (raw) => {
    if (!isFields(raw)) return undefined;
    const out: Record<string, unknown> = {};
    for (const [name, key, reader] of fields) {
      const read = reader(raw[key]);
      if (read === undefined) return undefined;
      out[name] = read;
    }
    return out as Shaped<S>;
  };
}

/** 自己套着自己的结构（一层里还有下一层） */
export const lazy =
  <T>(reader: () => Reader<T>): Reader<T> =>
  (raw) =>
    reader()(raw);
