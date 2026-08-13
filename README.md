# InSight Care — Backend

NestJS API for hospital bed vitals, patient admissions, layout, and staff auth.

## Stack

| Tech | Notes |
|------|--------|
| NestJS 10 | Express platform |
| TypeORM 0.3 | `synchronize: false`, SnakeNamingStrategy |
| PostgreSQL (default) | Also supports `DB_TYPE=mysql` |
| JWT RS256 | `@nestjs/jwt` + `passport-jwt` |
| cache-manager | **In-memory** today-status cache (not Redis) |
| `@nestjs/schedule` | End-of-day lock cron (VN timezone) |
| Swagger | `/documentation` when enabled |
| Throttler | Global rate limit + stricter login |

Package manager: **yarn**.

## Quick start

```bash
cp .env.example .env
# Set JWT_* keys and DB_* 
yarn
yarn migration:run
yarn dev
```

- API: `http://localhost:8081`
- Swagger: `http://localhost:8081/documentation`
- Health: `http://localhost:8081/health`

On first boot, `SeedModule` creates:

- Hospital rooms / beds from `HOSPITAL_LAYOUT` (if empty)
- Admin user: username `admin`, password `0123456789`, role `ADMIN`

## Environment

See `.env.example`. Important variables:

| Variable | Purpose |
|----------|---------|
| `PORT` | HTTP port (default `8081`) |
| `ENABLE_DOCUMENTATION` | Swagger UI |
| `JWT_PRIVATE_KEY` / `JWT_PUBLIC_KEY` | RS256 keys (`\n` escaped OK) |
| `JWT_EXPIRATION_TIME` | Seconds (default `86400`) |
| `DB_TYPE` | `postgres` \| `mysql` |
| `DB_*` | Host, port, credentials, database |
| `DB_SESSION_TIMEZONE` | e.g. `+07:00` |
| `TYPEORM_MIGRATIONS_RUN` | Auto-run migrations from `dist` when `true` |

Optional (code, not always in example): `DB_POOL_MAX`, `DB_POOL_CONNECTION_TIMEOUT_MS`.

> README mentions of Redis are outdated. Runtime cache is in-memory Nest `CacheModule`.

## Scripts

```bash
yarn dev                 # nest start --watch
yarn build:prod          # nest build
yarn start:prod          # node dist/main.js
yarn migration:generate  # TypeORM generate
yarn migration:run
yarn migration:revert
yarn schema:drop
yarn seed:patients       # seed patients → admissions → daily_records
yarn seed:patients:clear
yarn backfill:patient-admissions
yarn backfill:patient-admissions:dry-run
yarn rename:beds
yarn lint / yarn test / yarn test:e2e
```

## Project layout

```text
src/
  main.ts                 # Bootstrap, CORS, ValidationPipe, swagger
  app.module.ts           # Root wiring
  common/                 # AbstractEntity, pagination, vietnam-date
  constants/              # StaffRole, cache keys, enums
  database/migrations/
  decorators/             # @Auth, @AuthUser, @PublicRoute, @Roles
  filters/ interceptors/ guards/
  modules/
    auth/                 # login, me
    user/                 # admin user CRUD
    layout/               # floors → rooms → beds
    daily-record/         # vitals + patients + admissions
    seed/                 # OnModuleInit layout + admin
    health-checker/
  i18n/
ormconfig.ts              # TypeORM CLI DataSource
docs/                     # Domain docs (auth, daily-record, cache)
```

`patient-record/` exists as an empty stub and is **not** registered in `AppModule`.

## HTTP API

No global prefix. Envelope via `ResponseInterceptor`:

```json
{ "statusCode": 200, "data": {}, "message": "...", "timestamp": "..." }
```

### Auth

| Method | Path | Auth | Notes |
|--------|------|------|-------|
| `POST` | `/auth/login` | Public | Throttle 10/min; body `{ username, password }` |
| `GET` | `/auth/me` | JWT | Current `UserDto` |

### Admin users

All require role **ADMIN** (or higher — hierarchy ends at ADMIN).

| Method | Path | Notes |
|--------|------|-------|
| `GET` | `/admin/users` | Paginated (`limit` / `offset`) |
| `POST` | `/admin/users` | Default password if omitted |
| `PATCH` | `/admin/users/:id` | Update fields |
| `PATCH` | `/admin/users/:id/role` | Update role |
| `DELETE` | `/admin/users/:id` | Soft deactivate |

### Layout

| Method | Path | Auth |
|--------|------|------|
| `GET` | `/layout` | JWT |

Returns floors → rooms → beds.

### Records (core)

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| `GET` | `/records/today-status` | JWT | Bed board for `?date=` (default today VN) |
| `POST` | `/records/upsert` | JWT | Upsert **today** only; sync admissions |
| `GET` | `/records/history` | JWT | Range query; daily or admission view |
| `GET` | `/records/patient-episode` | JWT | Episode + chart series for a bed stay |
| `GET` | `/records/patient-admissions` | JWT | Admissions by `patientCode` or `medicalRecordCode` |

### Ops

| Method | Path | Notes |
|--------|------|-------|
| `GET` | `/` | Service status + endpoint hints |
| `GET` | `/health` | Terminus |
| `GET` | `/documentation` | Swagger UI |
| Static | `/uploads/*` | `public/uploads` |

## Domain docs

| Doc | Topic |
|-----|-------|
| [docs/auth.md](./docs/auth.md) | JWT, roles, guards |
| [docs/daily-record.md](./docs/daily-record.md) | Vitals, patients, admissions, lock cron |
| [docs/cache.md](./docs/cache.md) | Today-status in-memory cache |

## Database

Tables (UUID PKs, `created_at` / `updated_at`):

| Table | Entity |
|-------|--------|
| `users` | `UserEntity` |
| `rooms` | `RoomEntity` |
| `beds` | `BedEntity` |
| `patients` | `PatientEntity` |
| `patient_admissions` | `PatientAdmissionEntity` |
| `daily_records` | `DailyRecordEntity` |

Migrations live under `src/database/migrations/`. Do not rely on `synchronize`.

## Docker / deploy

- `Dockerfile`: Node 20, `yarn`, `build:prod`, `yarn start:prod`
- `docker-compose.yml`: single app service; Postgres is external
- Align container `PORT` with compose port mapping (compose default example uses `8082`)
- `deploy.sh`: pushes a temporary `test-MM.DD.YYYY` git tag (CI trigger), not a full CD pipeline by itself

## Related docs

- [System overview](../docs/overview.md)
- [Frontend README](../InSight-Care-FE/README.md)
