import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';

import { OurAiBudgetCoordinator } from '../src/budget_do.ts';
import type { GatewayEnv } from '../src/types.ts';

const require = createRequire(import.meta.url);
const { DatabaseSync } = require('node:sqlite') as {
  DatabaseSync: new (location: string) => {
    exec(sql: string): void;
    prepare(sql: string): {
      all(...params: unknown[]): Array<Record<string, unknown>>;
      run(...params: unknown[]): { changes: number | bigint; lastInsertRowid: number | bigint };
    };
    close(): void;
  };
};

class NodeSqliteCursor<T extends Record<string, SqlStorageValue>>
  implements SqlStorageCursor<T>
{
  private readonly rows: T[];
  private cursorIndex = 0;
  readonly columnNames: string[];
  readonly rowsRead: number;
  readonly rowsWritten: number;

  constructor(rows: T[], rowsWritten: number) {
    this.rows = rows;
    this.rowsRead = rows.length;
    this.rowsWritten = rowsWritten;
    this.columnNames = rows.length > 0 ? Object.keys(rows[0]) : [];
  }

  next(): { done?: false; value: T } | { done: true; value?: never } {
    if (this.cursorIndex < this.rows.length) {
      const value = this.rows[this.cursorIndex++];
      return { done: false, value };
    }
    return { done: true };
  }

  toArray(): T[] {
    return [...this.rows];
  }

  one(): T {
    if (this.rows.length !== 1) {
      throw new Error(`Expected 1 row, got ${this.rows.length}`);
    }
    return this.rows[0];
  }

  *raw<U extends SqlStorageValue[]>(): IterableIterator<U> {
    for (const row of this.rows) {
      yield Object.values(row) as U;
    }
  }

  *[Symbol.iterator](): IterableIterator<T> {
    for (const row of this.rows) {
      yield row;
    }
  }
}

class NodeSqliteStorageAdapter implements SqlStorage {
  readonly Cursor = NodeSqliteCursor as unknown as typeof SqlStorageCursor;
  readonly Statement = class {} as unknown as typeof SqlStorageStatement;

  private readonly db: InstanceType<typeof DatabaseSync>;

  constructor(db: InstanceType<typeof DatabaseSync>) {
    this.db = db;
  }

  get databaseSize(): number {
    return 0;
  }

  exec<T extends Record<string, SqlStorageValue>>(
    query: string,
    ...bindings: unknown[]
  ): SqlStorageCursor<T> {
    const trimmed = query.trim();
    if (bindings.length === 0 && trimmed.includes(';') && !trimmed.toUpperCase().startsWith('SELECT')) {
      this.db.exec(query);
      return new NodeSqliteCursor<T>([], 0);
    }

    const upper = trimmed.toUpperCase();
    if (upper.startsWith('SELECT') || upper.startsWith('PRAGMA') || upper.includes('RETURNING')) {
      const rows = this.db.prepare(query).all(...bindings) as T[];
      return new NodeSqliteCursor<T>(rows, 0);
    }

    const info = this.db.prepare(query).run(...bindings);
    return new NodeSqliteCursor<T>([], Number(info.changes));
  }
}

export interface PersistentSqliteDoHarness {
  namespace: DurableObjectNamespace;
  db: InstanceType<typeof DatabaseSync>;
  dbPath: string;
  close(): void;
  reopenCoordinator(env?: GatewayEnv): PersistentSqliteDoHarness;
  cleanup(): void;
  inspectRawDb(): {
    projectRows: Array<Record<string, unknown>>;
    coupleRows: Array<Record<string, unknown>>;
    reservationRows: Array<Record<string, unknown>>;
  };
}

/**
 * Harness de testes reais com SQLite persistente (`node:sqlite` + `BEGIN IMMEDIATE`),
 * replicando a semântica transacional e de reinicialização de um Durable Object Cloudflare.
 */
export function createPersistentSqliteDoHarness(opts?: {
  dbPath?: string;
  env?: GatewayEnv;
}): PersistentSqliteDoHarness {
  const ownsDir = !opts?.dbPath;
  const dir = opts?.dbPath
    ? path.dirname(opts.dbPath)
    : fs.mkdtempSync(path.join(os.tmpdir(), 'our-ai-do-'));
  const dbPath = opts?.dbPath ?? path.join(dir, 'budget_coordinator.sqlite');

  const db = new DatabaseSync(dbPath);
  const sqlAdapter = new NodeSqliteStorageAdapter(db);

  const storageStub = {
    sql: sqlAdapter,
    transactionSync<T>(closure: () => T): T {
      db.exec('BEGIN IMMEDIATE');
      try {
        const result = closure();
        db.exec('COMMIT');
        return result;
      } catch (err) {
        try {
          db.exec('ROLLBACK');
        } catch {
          // rollback best-effort
        }
        throw err;
      }
    },
  } as unknown as DurableObjectStorage;

  const stateStub = {
    storage: storageStub,
    id: { toString: () => 'do_global_budget_1', equals: () => false },
    waitUntil() {},
    async blockConcurrencyWhile<T>(cb: () => Promise<T>): Promise<T> {
      return cb();
    },
  } as unknown as DurableObjectState;

  const coordinator = new OurAiBudgetCoordinator(stateStub, opts?.env ?? {});
  let actorQueue: Promise<unknown> = Promise.resolve();

  const stub = {
    async fetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
      const req = input instanceof Request ? input : new Request(String(input), init);
      const run = actorQueue.then(() => coordinator.fetch(req));
      actorQueue = run.catch(() => {});
      return run;
    },
  } as unknown as DurableObjectStub;

  const namespace = {
    idFromName(name: string): DurableObjectId {
      return { name, toString: () => name, equals: (o: DurableObjectId) => o.toString() === name };
    },
    get(_id: DurableObjectId): DurableObjectStub {
      return stub;
    },
    getByName(_name: string): DurableObjectStub {
      return stub;
    },
  } as unknown as DurableObjectNamespace;

  return {
    namespace,
    db,
    dbPath,
    close() {
      db.close();
    },
    reopenCoordinator(env?: GatewayEnv) {
      return createPersistentSqliteDoHarness({ dbPath, env });
    },
    cleanup() {
      try {
        db.close();
      } catch {
        // already closed
      }
      if (ownsDir) {
        fs.rmSync(dir, { recursive: true, force: true });
      }
    },
    inspectRawDb() {
      return {
        projectRows: db.prepare('SELECT * FROM project_monthly_usage').all(),
        coupleRows: db.prepare('SELECT * FROM couple_monthly_usage').all(),
        reservationRows: db.prepare('SELECT * FROM budget_reservations').all(),
      };
    },
  };
}
