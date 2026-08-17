# InSight Care Frontend — đóng gói & cài Windows offline

Mô hình giống BE: build trên máy có mạng → ZIP → copy lên server → 1 lệnh cài (WinSW).
FE **không cần PostgreSQL**.

## Khác BE

| | BE | FE |
|---|---|---|
| Chạy bằng | `node dist/main.js` | `node server.js` (standalone) |
| Database | PostgreSQL | Không |
| Env quan trọng | `.env` runtime | `NEXT_PUBLIC_API_URL` bake lúc **build** |
| Port gợi ý | 8081 | 3000 |

> Đổi IP BE sau khi build FE → phải **build lại FE**.

---

## A. Trên máy build (có Internet)

### 1) Cấu hình Next.js

Trong `next.config.js` / `next.config.ts`:

```js
const nextConfig = {
  output: 'standalone',
};
module.exports = nextConfig;
```

### 2) Set API URL trước khi build

Tạo/sửa `.env.production` (đổi IP cho đúng server BE):

```env
NEXT_PUBLIC_API_URL=http://192.168.x.x:8081
```

Không dùng `http://localhost:8081` nếu user mở FE từ máy khác.

### 3) Build

```bash
yarn install
yarn build
```

### 4) Gom artifact vào thư mục bundle

Tạo cấu trúc:

```text
InSightCare-FE-offline/
  runtime/                 # Node portable (copy từ BE bundle cũng được)
  app/
    server.js              # và toàn bộ nội dung .next/standalone/
    .next/static/          # copy từ .next/static
    public/                # copy từ public/
    InSightCare-FE.exe     # WinSW-x64.exe đổi tên
    InSightCare-FE.xml
    logs/
  install.ps1
  uninstall.ps1
  smoke-test.ps1
  README-INSTALL-VI.md
```

Lệnh copy (PowerShell, chạy trong root repo FE):

```powershell
$out = '.\dist-offline\InSightCare-FE-offline\app'
New-Item -ItemType Directory -Force -Path $out, "$out\.next\static", "$out\public", "$out\logs" | Out-Null

# standalone
Copy-Item -Path '.\.next\standalone\*' -Destination $out -Recurse -Force
# static + public
Copy-Item -Path '.\.next\static\*' -Destination "$out\.next\static" -Recurse -Force
Copy-Item -Path '.\public\*' -Destination "$out\public" -Recurse -Force
```

Copy thêm:

- Node portable → `runtime\`
- `WinSW-x64.exe` → `app\InSightCare-FE.exe`

### 5) File `app/InSightCare-FE.xml`

```xml
<service>
  <id>InSightCare-FE</id>
  <name>InSight Care Frontend</name>
  <description>InSight Care Next.js frontend</description>
  <executable>%BASE%\..\runtime\node.exe</executable>
  <arguments>"%BASE%\server.js"</arguments>
  <workingdirectory>%BASE%</workingdirectory>
  <env name="NODE_ENV" value="production"/>
  <env name="PORT" value="3000"/>
  <env name="HOSTNAME" value="0.0.0.0"/>
  <logpath>%BASE%\logs</logpath>
  <log mode="roll">
    <sizeThreshold>10240</sizeThreshold>
    <keepFiles>8</keepFiles>
  </log>
  <onfailure action="restart" delay="5 sec"/>
  <onfailure action="restart" delay="10 sec"/>
  <onfailure action="restart" delay="30 sec"/>
  <resetfailure>1 hour</resetfailure>
  <stoptimeout>20 sec</stoptimeout>
  <startmode>Automatic</startmode>
</service>
```

### 6) `install.ps1` (gợi ý tối thiểu)

```powershell
#Requires -Version 5.1
param(
  [string]$InstallRoot = 'C:\InSightCare\FE',
  [int]$AppPort = 3000,
  [switch]$SkipFirewall
)

$ErrorActionPreference = 'Stop'
$BundleRoot = $PSScriptRoot

New-Item -ItemType Directory -Force -Path $InstallRoot | Out-Null
robocopy $BundleRoot $InstallRoot /E /XD .git | Out-Null

$app = Join-Path $InstallRoot 'app'
$exe = Join-Path $app 'InSightCare-FE.exe'

if (-not $SkipFirewall) {
  $rule = "InSightCare-FE $AppPort"
  if (-not (Get-NetFirewallRule -DisplayName $rule -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName $rule -Direction Inbound -Protocol TCP -LocalPort $AppPort -Action Allow | Out-Null
  }
}

Push-Location $app
try {
  if (Get-Service -Name 'InSightCare-FE' -ErrorAction SilentlyContinue) {
    & $exe stop
    & $exe uninstall
  }
  & $exe install
  & $exe start
}
finally {
  Pop-Location
}

Start-Sleep 3
sc.exe query InSightCare-FE
Write-Host "FE should be at http://127.0.0.1:$AppPort"
```

### 7) Nén ZIP

Nén cả folder `InSightCare-FE-offline` → `InSightCare-FE-offline.zip`.

---

## B. Đưa lên server (từ máy Win có RDP)

1. Remote Desktop vào server.
2. Trước Connect: Options → Local Resources → More → tick ổ có ZIP.
3. Copy `InSightCare-FE-offline.zip` sang server, ví dụ `F:\`.

---

## C. Cài trên server (Admin PowerShell)

```powershell
Expand-Archive -LiteralPath 'F:\InSightCare-FE-offline.zip' -DestinationPath 'F:\' -Force
Set-ExecutionPolicy -Scope Process Bypass
Set-Location 'F:\InSightCare-FE-offline'
.\install.ps1 -AppPort 3000
```

Kiểm tra:

- Trên server: `http://127.0.0.1:3000`
- Máy khác LAN: `http://<IP-server>:3000`
- FE phải gọi BE: `http://<IP-server>:8081`

Smoke nhanh:

```powershell
Invoke-WebRequest http://127.0.0.1:3000 -UseBasicParsing | Select-Object StatusCode
Invoke-RestMethod http://127.0.0.1:8081/health
```

---

## D. Checklist

- [ ] `output: 'standalone'` đã bật
- [ ] `NEXT_PUBLIC_API_URL=http://<IP-BE>:8081` đúng **trước** `yarn build`
- [ ] Đã copy `.next/static` và `public` vào standalone
- [ ] WinSW `HOSTNAME=0.0.0.0`, `PORT=3000`
- [ ] Firewall TCP 3000 đã mở
- [ ] BE đang chạy (`:8081/health` OK)
- [ ] Không dùng `localhost` trong `NEXT_PUBLIC_API_URL` cho môi trường LAN

## E. Gỡ service FE

```powershell
cd C:\InSightCare\FE\app
.\InSightCare-FE.exe stop
.\InSightCare-FE.exe uninstall
```

## F. Đổi IP BE sau này

1. Sửa `NEXT_PUBLIC_API_URL` trên máy build
2. `yarn build` lại
3. Đóng gói ZIP mới
4. Copy lên server → chạy lại `install.ps1`
