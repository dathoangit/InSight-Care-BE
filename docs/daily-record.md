# Daily Record (`/records`)

Module for **per-bed, per-business-day vitals** (pulse, temperature, blood pressure, patient identity, notes) across **morning** and **evening** shifts.

**Source:** `src/modules/daily-record/`  
**Controller:** `daily-record.controller.ts`  
**Frontend:** `InSight-Care-FE/src/components/records/`, `patient/`, `history/`

Today-status caching: [cache.md](./cache.md).

## Architecture

```mermaid
flowchart LR
  subgraph FE
    Dashboard[DashboardPage]
    Poll[useBedStatusByDate]
    Modal[BedRecordModal]
    PatientModal[PatientEpisodeModal]
    History[HistorySection]
  end

  subgraph BE
    C[DailyRecordController]
    S[DailyRecordService]
    R[PatientAdmissionResolverService]
    DB[(Postgres)]
    Cache[(In-memory cache)]
  end

  Dashboard --> Poll
  Poll -->|GET /records/today-status| C
  Modal -->|POST /records/upsert| C
  PatientModal -->|GET /records/patient-episode| C
  PatientModal -->|GET /records/patient-admissions| C
  History -->|GET /records/history| C
  C --> S
  S --> R
  S --> DB
  S --> Cache
```

| Endpoint | Purpose | FE consumer |
|----------|---------|-------------|
| `GET /records/today-status` | Bed board for a business day | Spreadsheet + 3s polling |
| `POST /records/upsert` | Create/update **today** for one bed | `BedRecordModal` |
| `GET /records/patient-episode` | Stay episode + chart series | `PatientEpisodeModal` |
| `GET /records/patient-admissions` | All admissions for a patient/code | Other-admissions section |
| `GET /records/history` | Range search | `HistorySection` |

All require `@Auth()` (JWT).

## Business day & shifts (VN)

Helpers: `src/common/vietnam-date.ts` — timezone **`Asia/Ho_Chi_Minh`**.

| Shift | Local clock | Column prefix |
|-------|-------------|-----------------|
| Morning | 00:00–11:59 | `morning*` |
| Evening | 12:00–23:59 | `evening*` |

- Upsert is allowed **only for the server’s today**.
- Response includes `editableShift` so the client knows which columns are writable.
- Cron `DailyRecordLockCron`: `59 59 23 * * *` (`Asia/Ho_Chi_Minh`) sets `is_locked = true` for today. Locked upserts → **409**.

## Data model

### `daily_records` (`DailyRecordEntity`)

Unique: `(business_day_at, bed_id)` — one row per bed per day.

Per shift (morning / evening):

- Identity: `*_patient_name`, `*_patient_code`, `*_medical_record_code`
- Admission FK: `*_patient_admission_id`
- Vitals: `*_pulse` (int), `*_temp` (float), `*_bp` (varchar), `*_note` (varchar ≤ 500)
- Audit: `*_entered_by` → `users`

Also: `is_locked` (boolean), `bed_id` → `beds`.

### `patients` (`PatientEntity`)

- `patient_code` (unique when not null)
- `display_name`
- `identity_type` (enum)

### `patient_admissions` (`PatientAdmissionEntity`)

- `patient_id`, `bed_id`
- `medical_record_code` (unique when not null)
- `start_date` / `end_date`
- `status`: `active` | `discharged`
- `source`: `with_code` | `no_code`

On upsert, `PatientAdmissionResolverService` runs inside a transaction to create/update patient + admission rows and attach FKs on the daily record.

Episode queries prefer admission linkage; older name/bed derivation remains as fallback where needed.

## Endpoints (detail)

### `GET /records/today-status?date=`

- `date` optional (`YYYY-MM-DD` or omit for today)
- Returns floors/rooms/beds + vitals snapshot + server date metadata + `editableShift`
- Today path may use in-memory cache (skipped in development) — see [cache.md](./cache.md)

### `POST /records/upsert`

Body (`UpsertDailyRecordDto`) — partial fields for **today** only, keyed by `bedId` (and shift-specific vitals/identity). Typical fields:

- `bedId`
- Morning/evening: patient name, patient code, medical record code, pulse, temp, bp, note

Effects:

1. Upsert `daily_records` for today + bed
2. Resolve / sync patient + admission
3. Invalidate today-status cache
4. Reject if locked

### `GET /records/history`

Query: `startDate`, `endDate`, optional `patientName` / `patientCode` / `medicalRecordCode` / `bedId` / `limit` / `offset`.

When identity filters are present, response may use an **admission-oriented** view; otherwise a **daily** row view.

### `GET /records/patient-episode`

Episode + daily series for charts (pulse / temp / BP). Query typically includes bed + patient identity / admission context (see `PatientEpisodeQueryDto`).

### `GET /records/patient-admissions`

Requires `patientCode` **or** `medicalRecordCode`. Lists admissions so the FE can switch episodes.

## Seed & maintenance scripts

```bash
yarn seed:patients                 # patients → admissions → daily_records
yarn seed:patients:clear
yarn backfill:patient-admissions   # backfill from historical rows
yarn backfill:patient-admissions:dry-run
yarn rename:beds
```

Layout seed (rooms/beds) runs via `SeedModule` on boot when rooms are empty.

## FE feature map

| # | Feature | APIs |
|---|---------|------|
| 1 | Live vitals board | `today-status` + `upsert` |
| 2 | Patient episode (charts + table) | `patient-episode` (+ `patient-admissions`) |
| 3 | History search | `history` |
| 4 | Excel export | Client-side from today-status payload |

## Related

- Auth: [auth.md](./auth.md)
- Layout beds: `GET /layout` (FE board primarily uses today-status bed metadata)
- Migrations: `src/database/migrations/`
