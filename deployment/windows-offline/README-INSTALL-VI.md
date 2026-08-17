# InSight Care Backend - cai dat Windows offline

Goi nay chay NestJS API duoi Windows Service va PostgreSQL 18 cai native
tren cung may. Server khong can Internet.

## Thanh phan

- `runtime/`: Node.js 24 LTS portable.
- `app/`: ma da build, production dependencies, cau hinh WinSW.
- `postgres/`: bo cai PostgreSQL 18 Windows x64.
- `tools/`: WinSW, VC++ Redistributable va script tao JWT.
- `install.ps1`: cai database, service va firewall.
- `uninstall.ps1`: go service, giu database va du lieu.
- `smoke-test.ps1`: kiem tra API, database health, Swagger va login.
- `CHECKSUMS.txt`: SHA256 cua cac binary ben ngoai.

## Yeu cau

- Windows Server 2019/2022 x64 hoac Windows 10/11 x64 de thu.
- Quyen Administrator.
- Cong `8081` va `5432` chua bi chiem, hoac truyen port khac khi cai.

## Cai tren server khong co Internet

1. Giai nen ZIP, vi du vao `D:\InSightCare-BE-offline`.
2. Mo PowerShell bang **Run as Administrator**.
3. Cho phep script trong process hien tai:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd D:\InSightCare-BE-offline
```

4. Cai dat, dung mat khau manh:

```powershell
.\install.ps1 `
  -DbPassword 'MAT_KHAU_POSTGRES' `
  -AdminPassword 'MAT_KHAU_ADMIN' `
  -AppPort 8081
```

Script se:

- cai VC++ Redistributable;
- cai PostgreSQL 18 neu chua co;
- tao database `insight-care`;
- sinh cap khoa JWT RS256 va ghi `app\.env`;
- dang ky service `InSightCare-BE`;
- mo firewall inbound cho cong API;
- khoi dong va doi HTTP endpoint.

5. Kiem tra:

```powershell
.\smoke-test.ps1 -Password 'MAT_KHAU_ADMIN'
```

Endpoints:

- API: `http://<server>:8081/`
- Health: `http://<server>:8081/health`
- Swagger: `http://<server>:8081/documentation`

6. Sau lan khoi dong dau thanh cong, co the dat
   `TYPEORM_MIGRATIONS_RUN=false` trong `app\.env`, sau do restart service.

## Neu PostgreSQL da duoc cai

```powershell
.\install.ps1 `
  -SkipPostgresInstall `
  -DbPassword 'MAT_KHAU_POSTGRES_HIEN_CO'
```

## Go Windows Service

```powershell
.\uninstall.ps1
```

Lenh nay khong xoa PostgreSQL, database, uploads hoac thu muc cai dat.

## Logs

WinSW ghi rolling logs vao `app\logs\`.

## Luu y bao mat

- Goi ZIP khong chua credentials production. JWT duoc sinh luc cai.
- Doi mat khau admin va PostgreSQL cho moi server.
- Khong can chay Yarn, npm hay truy cap package registry tren server.
- Khong chay Stack Builder; no chi dung de tai them cong cu tu Internet.
