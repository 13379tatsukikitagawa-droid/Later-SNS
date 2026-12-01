# 通報・運営(24時間以内に 対応)
1. 新しい 通報は `reports`(status=open)に 入る。ログには uid と 種類・理由だけ(本文・URL は 出さない)。
2. 確認:`GET /admin/reports?status=open`(`x-admin-token: <ADMIN_TOKEN>`)
3. 対応:写真 → `POST /admin/shots/{id}/takedown`(R2 から 消す)・人 → `POST /admin/users/{uid}/ban`(写真も 消す)
4. 通報した 人からは すぐ 見えなくなる(ミュートと 同じ)。相手には 知らせない
5. TODO(あなた):運営への メール通知は Cloudflare Email Routing / Email Workers で `REPORT_NOTIFY_TO` へ(まだ つないで いない)
