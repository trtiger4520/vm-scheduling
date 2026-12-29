# Windows 自動更新

適用 Windows Server 2019 / 2022 / 2025,主機需能連外網

## 安裝

1. 把整個 `windows` 資料夾複製到主機,例如 `C:\ops\patch`
2. 複製 `.env.example` 為 `.env`,填入設定
3. 用系統管理員身分開 PowerShell,在該資料夾執行

```powershell
powershell -ExecutionPolicy Bypass -File .\Install.ps1
```

安裝會做四件事

- 安裝 PSWindowsUpdate 模組
- 建立排程 `VmSchedulingPatch`(以 SYSTEM 執行)
- 停用 Windows 內建自動更新(`NoAutoUpdate=1`),之後只由排程更新
- 發一則 `status=test` 的 webhook,用來確認網址可用

## 日常操作

| 要做的事 | 指令 |
|---|---|
| 改設定或搬移資料夾後套用 | 重跑 `Install.ps1` |
| 立刻更新一次 | `powershell -ExecutionPolicy Bypass -File .\Invoke-Patch.ps1` |
| 移除並恢復內建自動更新 | `powershell -ExecutionPolicy Bypass -File .\Install.ps1 -Uninstall` |

每次執行的紀錄在 `logs\`

## .env 設定

| 鍵 | 可用值 | 說明 |
|---|---|---|
| `DISCORD_WEBHOOK_URL` | 網址或留空 | 留空就不發 |
| `ACTIVEPIECES_WEBHOOK_URL` | 網址或留空 | 留空就不發 |
| `UPDATE_TYPE` | `security`、`all` | 見最後一節 |
| `SCHEDULE` | `monthly-first`、`weekly` | 每月第一個週末,或每週末 |
| `SCHEDULE_DAY` | `SAT`、`SUN` | 週末的哪一天 |
| `SCHEDULE_TIME` | `HH:MM` | 24 小時制,主機本地時間 |
| `AUTO_REBOOT` | `true`、`false` | 更新後需要重開機時是否自動重開 |

`=` 後面直接寫值,不要加引號,註解要獨立一行

## Webhook 內容

Discord 收到一行文字;Activepieces 收到下列 JSON,可在流程裡依 `status` 決定是否發信

```json
{
  "host": "SRV01",
  "os": "windows",
  "status": "success",
  "update_type": "security",
  "installed": 3,
  "reboot_required": true,
  "error": "",
  "time": "2026-12-05T03:12:45.0000000+08:00"
}
```

`status` 有三種:`success`、`failed`、`test`(安裝時發的測試)

主機關機或排程沒觸發時不會有任何訊息,建議在 Activepieces 另外設「到期沒收到就通知」

## 更新類型

| `UPDATE_TYPE` | 安裝的 Windows Update 分類 |
|---|---|
| `security` | Security Updates、Critical Updates |
| `all` | 上列再加 Update Rollups、Updates、Definition Updates、Service Packs、Tools |

- 兩種都不裝 Drivers、Feature Packs、Upgrades
- 只更新 Windows 本身,不含 SQL Server、Office 等其他微軟產品
- 2019 之後的每月累積更新歸在 Security Updates,所以 `security` 已涵蓋每月例行修補
