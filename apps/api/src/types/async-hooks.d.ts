// Minimal types for node:async_hooks (Workers provides it under nodejs_compat).
// Declared here rather than pulling in @types/node, so the API's types stay
// free of Node globals for web and mobile, which type-check them through
// @trace/api-client.
declare module "node:async_hooks" {
  export class AsyncLocalStorage<T> {
    run<R>(store: T, fn: () => R): R;
    getStore(): T | undefined;
  }
}
