# Ubuntu 自動更新

適用使用 systemd 的 Ubuntu LTS,主機需能連外網

## 安裝

1. 把整個 `ubuntu` 資料夾複製到主機,例如 `/opt/patch`
2. 複製 `.env.example` 為 `.env`,填入設定
3. 在該資料夾執行

```bash
sudo bash install.sh
```

安裝會做四件事

- 安裝 `unattended-upgrades`、`curl`、`python3`(通常已內建)
- 建立排程 `vm-scheduling-patch.timer`
- 停用系統內建的 `apt-daily-upgrade.timer`,之後只由排程更新
- 發一則 `status=test` 的 webhook,用來確認網址可用

## 日常操作

| 要做的事 | 指令 |
|---|---|
| 改設定或搬移資料夾後套用 | 重跑 `sudo bash install.sh` |
| 立刻更新一次 | `sudo bash patch.sh` |
| 看下次執行時間 | `systemctl list-timers vm-scheduling-patch.timer` |
| 移除並恢復內建自動更新 | `sudo bash install.sh --uninstall` |

每次執行的紀錄在 `logs/`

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

`=` 前後不要有空白,值不要加引號,註解要獨立一行

## Webhook 內容

Discord 收到一行文字;Activepieces 收到下列 JSON,可在流程裡依 `status` 決定是否發信

```json
{
  "host": "srv01",
  "os": "ubuntu",
  "status": "success",
  "update_type": "security",
  "installed": 12,
  "reboot_required": false,
  "error": "",
  "time": "2026-12-05T03:04:10.123456+08:00"
}
```

`status` 有三種:`success`、`failed`、`test`(安裝時發的測試)

主機關機或排程沒觸發時不會有任何訊息,建議在 Activepieces 另外設「到期沒收到就通知」

## 更新類型

| `UPDATE_TYPE` | 安裝的套件來源 |
|---|---|
| `security` | `-security`(安全性更新),以及系統預設允許的 ESM 來源 |
| `all` | 上列再加 `-updates`(一般錯誤修正與改版) |

- 只更新 Ubuntu 官方來源,不含 Docker、PPA 等第三方來源
- 不做版本升級(例如 22.04 升 24.04)
