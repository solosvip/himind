// 浮起来的那几样（菜单、提示条、确认框）各有一份「现在开着什么」，放在页面外面，开、关的函数谁都能叫；
// 画它们的那一层用 useSyncExternalStore 订阅。这里是三份共用的那一点：存着，换掉时告诉订阅的。
export function createStore<T>(initial: T) {
  let value = initial;
  const listeners = new Set<() => void>();
  return {
    get: () => value,
    set(next: T) {
      value = next;
      for (const listener of listeners) listener();
    },
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
  };
}
