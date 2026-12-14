// S118M:First Take = その 人の その 日(taken_day)に いちばん 早く 撮った 1枚(見ずに 撮る ・ 次の 9:00 に みんなで 現像)。
// 印(列)は 持たず、撮った 時刻から 毎回 出す(migration なし ・ アプリと 同じ きまり)。消した 1枚も 数える
// (= 1枚目を 消しても 2枚目が First Take に くり上がらない)。同じ 時刻は id の 小さい 方。

/** その 行が First Take か(SQL の 式。alias は 外の shots の 名前) */
export const firstTakeSql = (alias: string) =>
  `NOT EXISTS (SELECT 1 FROM shots ft WHERE ft.owner_uid = ${alias}.owner_uid AND ft.taken_day = ${alias}.taken_day AND (ft.taken_at < ${alias}.taken_at OR (ft.taken_at = ${alias}.taken_at AND ft.id < ${alias}.id)))`;

/** 返事の 印(First Take の 時 だけ キーを 付ける = 今の 返事を 変えない) */
export const firstTakeOut = (v: unknown) => (v ? { firstTake: true as const } : {});
