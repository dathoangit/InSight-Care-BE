# Auth (Backend)

Stateless **JWT (RS256)** authentication. Clients send `Authorization: Bearer <accessToken>` on protected routes. There is **no refresh-token flow**; clients re-login when the access token expires.

## Architecture

```mermaid
sequenceDiagram
  participant Client
  participant API as AuthController
  participant Auth as AuthService
  participant DB

  Client->>API: POST /auth/login
  API->>Auth: validate credentials
  Auth->>DB: find user + password hash
  Auth->>Client: { user, token: { accessToken, expiresIn } }

  Client->>API: GET /auth/me (Bearer JWT)
  API->>Auth: JwtStrategy.validate(payload)
  Auth->>DB: load user
  API->>Client: UserDto
```

### JWT access token

- Algorithm: **RS256** (`JWT_PRIVATE_KEY` / `JWT_PUBLIC_KEY`)
- Default TTL: **86400s** (`JWT_EXPIRATION_TIME`)
- Payload (`IJwtAccessPayload`):

| Claim | Description |
|-------|-------------|
| `sub` | User UUID |
| `type` | `ACCESS_TOKEN` |
| `role` | Staff role (`ADMIN` \| `DOCTOR` \| `NURSE`) |
| `email` | Optional, when user has email |

## Environment variables

```env
JWT_EXPIRATION_TIME=86400
JWT_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----"
JWT_PUBLIC_KEY="-----BEGIN PUBLIC KEY-----\n...\n-----END PUBLIC KEY-----"
```

Escaped `\n` sequences in env values are normalized when loading keys.

## Endpoints

| Method | Path | Auth | Throttle | Body / notes |
|--------|------|------|----------|--------------|
| `POST` | `/auth/login` | Public (`@PublicRoute`) | 10 / 60s | `{ username, password }` — `username` matches username **or** verified email |
| `GET` | `/auth/me` | JWT | Global | Current `UserDto` |

Login checks: user exists, `isActive`, bcrypt password match. Response:

```ts
{
  user: UserDto;
  token: { accessToken: string; expiresIn: number };
}
```

## Guards & decorators

| Decorator / guard | Behavior |
|-------------------|----------|
| `@Auth()` | Requires JWT (`AuthGuard`) + optional roles (`RolesGuard`) |
| `@Auth([StaffRole.ADMIN])` | JWT + minimum role rank |
| `@PublicRoute(true)` | Skip auth (used on login) |
| `@AuthUser()` | Inject authenticated user entity/DTO into handler |

### Role hierarchy

```ts
enum StaffRole {
  NURSE = 'NURSE',   // rank 1
  DOCTOR = 'DOCTOR', // rank 2
  ADMIN = 'ADMIN',   // rank 3
}
```

A caller passes if their rank is **≥** the required role. Example: `@Auth([StaffRole.DOCTOR])` allows `DOCTOR` and `ADMIN`, not `NURSE`.

## Bootstrap admin

`SeedModule` / `SeedService` (idempotent on empty admin):

- Username: `admin`
- Password: `0123456789`
- Role: `ADMIN`

Change this password immediately in non-local environments.

## Client expectations

- Store `accessToken` and schedule re-login before `expiresIn`
- Send `Authorization: Bearer <token>` on every protected call
- Treat `401` as session end (FE clears storage and redirects to `/login`)

## Related

- FE auth: `InSight-Care-FE/src/auth/*`
- Admin user CRUD: `UserAdminController` under `/admin/users`
