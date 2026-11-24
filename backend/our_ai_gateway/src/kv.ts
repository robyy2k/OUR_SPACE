import type { KvPutOptions, KvStoreAdapter } from './types.ts';

/**
 * Adaptador oficial para Cloudflare Workers KVNamespace (Free Tier).
 */
export class CloudflareKvAdapter implements KvStoreAdapter {
  private readonly ns: KVNamespace;

  constructor(ns: KVNamespace) {
    this.ns = ns;
  }

  async get(key: string): Promise<string | null> {
    return this.ns.get(key, 'text');
  }

  async put(key: string, value: string, options?: KvPutOptions): Promise<void> {
    if (options?.expirationTtl && options.expirationTtl > 0) {
      await this.ns.put(key, value, { expirationTtl: options.expirationTtl });
      return;
    }
    await this.ns.put(key, value);
  }
}

/**
 * Implementação em memória com expiração TTL para testes unitários e dev sem binding KV.
 */
export class InMemoryKvAdapter implements KvStoreAdapter {
  private readonly store = new Map<string, { value: string; expiresAtMs?: number }>();
  private readonly nowFn: () => number;

  constructor(nowFn: () => number = () => Date.now()) {
    this.nowFn = nowFn;
  }

  async get(key: string): Promise<string | null> {
    const entry = this.store.get(key);
    if (!entry) return null;
    if (entry.expiresAtMs !== undefined && this.nowFn() >= entry.expiresAtMs) {
      this.store.delete(key);
      return null;
    }
    return entry.value;
  }

  async put(key: string, value: string, options?: KvPutOptions): Promise<void> {
    const expiresAtMs =
      options?.expirationTtl && options.expirationTtl > 0
        ? this.nowFn() + options.expirationTtl * 1000
        : undefined;
    this.store.set(key, { value, expiresAtMs });
  }
}
