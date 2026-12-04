# GitHub configuration

The collector runs in GitHub Actions and publishes JSON to a branch called
`data`. The app downloads the JSON from `raw.githubusercontent.com`. No server
and no paid service is needed.

## 1. Create the repository

1. Create a **public** repository (for example `s7aba`).
   - `raw.githubusercontent.com` serves files of public repositories without
     a token. With a private repository the app cannot read the data.
   - The code contains no secret: no token, no password, no API key.
2. Push this project to the `main` branch.

```bash
git remote add origin https://github.com/<owner>/<repo>.git
git push -u origin main
```

## 2. Allow the workflow to publish

Settings → Actions → General:

| Setting | Value |
|---|---|
| Actions permissions | Allow all actions (or allow `actions/checkout` and `actions/setup-python`) |
| Workflow permissions | **Read and write permissions** |

The workflow uses only the built-in `GITHUB_TOKEN`. No secret must be added.

## 3. What the workflow does

File: `.github/workflows/collect.yml`

| Step | Action |
|---|---|
| Trigger | Every 3 hours at minute 17 (`17 */3 * * *`, UTC), and by hand (Actions → Collect weather → Run workflow) |
| Test | Runs the 46 collector tests. If one fails, nothing is published. |
| Restore | Copies the last published files from the `data` branch, so a failed source keeps the previous file |
| Wait | Random 0–4 minutes (scheduled runs only), as MET Norway asks |
| Collect | `python -m s7aba.collect --out ../publish/v1` |
| Publish | Force-pushes one commit with `v1/` to the `data` branch. The branch never grows: it holds only the latest files. |

GitHub can start a scheduled run late, and it stops schedules on repositories
with no activity for 60 days. The app shows the real age of the data, so a
late run is visible, never hidden.

### Load on INM per run

7 requests: the remaining slots of today, 3 slots of tomorrow, 1 slot of each
of the 2 days after. Each URL is requested at most once per run (every 3 hours).
If INM asks for less, change the cron line (for example `17 5,8,14,20 * * *`).

## 4. First run

1. Actions → **Collect weather** → **Run workflow**.
2. When the run is green, open the `data` branch. You must see `v1/index.json`
   and `v1/locations/*.json`.
3. Open in a browser:
   `https://raw.githubusercontent.com/<owner>/<repo>/data/v1/index.json`

## 5. Connect the app

Build the app with:

```
--dart-define=S7ABA_DATA_URL=https://raw.githubusercontent.com/<owner>/<repo>/data/v1
```

`raw.githubusercontent.com` caches files for about 5 minutes. That is short
compared to the 3-hour schedule.

## 6. If a run fails

| Symptom | Cause and fix |
|---|---|
| "Test engine" fails | A code or rules change broke a test. Fix it on `main`; nothing was published. |
| "Collect" exits 1 | No point was refreshed: both sources failed. Read the warnings in the log (`inm:` / `met.no`). The previous data stays online. |
| Push to `data` refused (403) | Workflow permissions are read-only. See step 2. |
| Runs stopped | 60 days without repository activity. Re-enable the workflow in the Actions tab. |
