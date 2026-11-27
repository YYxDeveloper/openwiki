---
name: review-merge-deploy
description: 程式寫完後的收尾流程：兩輪 code review（review → review）→ merge 進 develop → push 部署到 GitHub 並確認部署成功。使用者說「寫完了」「做完了」「收尾」「review 完就 merge」「review 兩次再部署」「merge into develop 然後 deploy」「ship it」，或剛完成一段功能或修正、想一路走到上線時，即使沒明講技能名稱也要使用。只想單純 commit 或單純 push 時不要用。
---

# review → review → merge into develop → deploy to GitHub

寫完程式後，把變更依序走過：第一輪審查、第二輪審查、合併進 develop、推到 GitHub 並確認部署成功。
使用者呼叫這個技能，就等於授權你 **merge 進 develop 並 push develop**；除此之外的對外動作（force push、推到 main、DB migration）一律另外問。

## 為什麼是兩輪審查

第一輪的修正本身可能引入新問題，而且做修正的人（你）已經帶著「這樣改應該對」的想法。
第二輪要用**全新的審查者**（新的 subagent，或至少換一個角度）重看「合併後的完整 diff」，才抓得到第一輪合理化掉的東西。

## 流程

### 0. 預檢（唯讀）
```bash
bash <本技能資料夾>/scripts/preflight.sh develop   # 在要發佈的專案 repo 內執行；<本技能資料夾> 是這份 SKILL.md 所在的目錄
```
依輸出判斷，任一項成立就先處理或詢問，不要往下走：
- `base_exists: NO`：這個 repo 沒有 develop（例如只有 main）。問使用者要合併到哪個分支，不要自己建立或改合到 main。
- `MIGRATION: yes`：DB schema／migration 屬高風險，先問，並依專案規則先備份。
- `HTML: yes`：先依全域規範做本機 headless + headed UI 測試。
- 有**不是你改的**未提交變更：留著不動。之後只 `git add` 你自己改的檔案，不要 `git add -A`；需要 rebase 時先 `git stash push -- <那些檔案>`，完成後再 `git stash pop`。
- 本機檢查（測試、型別檢查、build）沒過：先修。所有測試只在本機跑，不拿雲端 CI 結果當驗收。

### 1. 第一輪審查
對「相對於 develop 的 diff」做 code review（`/code-review`，或 code-reviewer agent）。
動到認證、使用者輸入、DB 查詢、檔案系統、外部 API 時，加上 security-reviewer。
- CRITICAL、HIGH：必修。MEDIUM：成本低就修。LOW：記錄即可。
- 修完重跑本機檢查，用 Conventional Commit 提交（附上環境指定的 Co-Authored-By 行）。

### 2. 第二輪審查
用**新的 subagent** 重新審查完整 diff（含第一輪的修正 commit），角度換成：安全性、設計原則（高內聚低耦合、SOLID）、邊界與錯誤處理、測試是否真的覆蓋變更。
- 驗證方式：要求審查者對每個 finding 附上可重現的證據；你自己也用實際指令或測試確認，不要只轉述。
- 仍有 CRITICAL／HIGH：修正後重審。**最多重審 2 次**，還沒清零就停下來回報，不要無限迴圈。

### 3. merge 進 develop
```bash
git fetch origin
git switch develop && git pull --ff-only origin develop
git merge --no-ff <feature-branch>
```
- 與 `/merge-into-dev` 一致用 `--no-ff`；若功能在 worktree 裡做，改走 `/merge-into-dev` 以順便清理 worktree。
- develop 受保護，或 push 被拒時，改走 PR：`gh pr create --base develop`，再 `gh pr merge --merge`。PR 描述以環境指定的 🤖 行結尾。
- 有衝突就停下來，用 `resolving-merge-conflicts` 技能或詢問使用者，不要自行猜測取捨。
- merge 後在 develop 上重跑一次本機檢查，確認「合併後的結果」仍然通過。

### 4. 部署到 GitHub 並確認
```bash
git push origin develop        # 絕不 force push
```
接著看預檢輸出的 workflow `on:` 區塊，判斷這次 push 會觸發什麼：
- **有 workflow 由 develop 觸發**：`gh run watch <id> --exit-status`。失敗時先讀 `gh run view <id> --log-failed` 找根本原因再處理。若是平台暫時性錯誤（例如 `Deployment failed, try again later`、artifact 抓取失敗，而 build 與 upload 步驟都成功），只重跑失敗的 run 一次（`gh run rerun <id>`）；其他失敗要修程式碼，不要盲目重跑。
- **部署的是 GitHub Pages**：另外用 `gh api repos/{owner}/{repo}/pages` 確認 build_type 與網址，並 `curl -s -o /dev/null -w '%{http_code}'` 對實際頁面確認回 200。
- **沒有任何 workflow 由 develop 觸發**（例如 Pages 只在 main 觸發）：不要偷偷把 develop 推進 main。如實告知「develop 已推送，但部署需要 main」，問使用者要不要做 develop → main 的發佈，因為那是另一個對外動作。

## 何時停下來

本機檢查失敗、審查清不掉、有衝突、有 migration、base 分支不存在、部署連續失敗兩次。停下時說明：卡在哪一步、已排除什麼、下一步需要使用者決定什麼。

## 最後回報（繁體中文）

- 合併了哪個分支、進了哪個 commit
- 兩輪審查各找到什麼、修了什麼、剩下什麼（含嚴重度）
- 部署：run 編號、結論、網址與 HTTP 狀態
- 跳過或沒做的步驟，以及原因
