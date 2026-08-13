# Today-status cache

The daily bed board (`GET /records/today-status`) uses Nest **`CacheModule`** with an **in-memory** store.

There is **no Redis** dependency in the current runtime. Older diagrams / README mentions of Redis are outdated.

## Behavior

| Item | Value |
|------|--------|
| Module | Global `CacheModule.register()` in `AppModule` |
| Key | `beds_status_today` (see `constants` / cache-keys) |
| TTL | 1 hour (`3_600_000` ms) |
| Read/write | Only when requested date === server “today” (VN) |
| Development | Cache **skipped** when `NODE_ENV === 'development'` |

## Invalidation

Cache is cleared (or rewritten) when:

- `DailyRecordService.upsert()` succeeds
- End-of-day lock cron finishes (`lockTodayRecords`)

Past-date queries never use this cache key.

## Implications

- Multi-instance deployments do **not** share today-status cache (each process has its own memory)
- For horizontal scale with shared cache, introduce a Redis (or similar) store and document env vars — not implemented today
- Local `yarn dev` always hits the DB for today-status (no stale cache surprises)

## Related

- Consumer: `DailyRecordService.getTodayStatus()`
- Domain: [daily-record.md](./daily-record.md)
