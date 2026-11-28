import { v7 } from "uuid";

/** New row id: UUIDv7, time-ordered so SQLite inserts stay fast (ADR 0002). */
export function newId(): string {
  return v7();
}
