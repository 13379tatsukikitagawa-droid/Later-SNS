# DesignSystem:どの役にどの部品を使うか

段階53(2-A)で作った部品の表。波2の組は、画面を直すときに下の「使う部品」へ置きかえる。
新しく書くときは、ここにない部品を作らない。足りないときは、ここの部品を育てる。
色は `LTColor`、字は `LTFont`、余白は `LTSpacing`、角丸は `LTRadius` だけを使う(生の hex と `.system(size:)` はテストが止める)。

## 1. 部品の表

| 役 | 使う部品 | 置きかえる前の名前(波2で消す) | ファイル |
|---|---|---|---|
| 押すと縮む・しずむ(全部のボタン) | `.buttonStyle(.lt(.button))`・`.lt(.card)`・`.lt(.icon)`・`.lt(.ledge(face:ledge:radius:depth:))` | `HVPress`・`PressScaleStyle`・`PressScaleV147`・`PressShrinkStyle`・`SquishButtonStyle`・`PopPressStyle`・`HVLedgePress`・`TripLedgeButtonStyleV44`・`LGPressableStyle`・`LGButtonStyle`・`SettingsPressStyle`・`OB*Press`・`OnboardingPressStyle` | `LTPress.swift` |
| 主ボタン(1かたまりに1つ) | `PrimaryButton(title:systemImage:kind:size:haptic:action:)` | `PopButton(.lime)`・`OBButtonStyle(.lime)`・手書きの `background(…lime, in: Capsule())` | `LTButtons.swift` |
| 主ボタンの形だけ(中身を自分で書く) | `.buttonStyle(PrimaryButtonStyle(kind:size:haptic:))` | `LimeButtonStyle`(消した) | `LTButtons.swift` |
| 2番目のボタン | `PrimaryButton(kind: .gray)` | `PopButton(.ghost)` | `LTButtons.swift` |
| 白黒の画面の主ボタン | `PrimaryButton(kind: .white)` | — | `LTButtons.swift` |
| とじる(×) | `LTCloseButton { }`(シートの上は `.solid`、写真の上は `.glass`) | 画面ごとの丸(44 白10%・surface3・48 ふち付き…) | `LTButtons.swift` |
| もどる(<) | `LTBackButton { }` | `chevron.left` を15〜20ptで手書き | `LTButtons.swift` |
| ほかの丸いアイコンのボタン | `LTCircleButton(systemImage:label:style:)` | `LTGlassCircleButton`(消した) | `LTButtons.swift` |
| シートのいちばん上 | `LTSheetHeader(title:subtitle:onClose:)` | 画面ごとの題+×の組み立て | `LTButtons.swift` |
| 全画面の上のバー | `LTNavBar(title:leading: .back {} / .close {}) { 右に1つ }` | 画面ごとの HStack | `LTButtons.swift` |
| シートの形 | `.ltSheet()`(中身の高さ)・`.ltSheet(fit: false)`(長い一覧) | `.sheetFitsContent(…background: 生の hex)`・`presentationCornerRadius`・`presentationBackground` の手書き | `LTButtons.swift` |
| 人の丸 | `LTAvatar(name:id:image:size:ring:)`・`LTAvatar(person)` | `AvatarViewV147`・`LayerAvatar`・`AvatarRingV161`・`PopAvatar`・`IAvatar`・`RequestAvatarV152`・`LTAvatarRing`(消した)・7色の配列・`61D278→EE5E9C` のグラデ | `LTComponents.swift` |
| 人の行(友だち・申請・検索・お知らせ・フォロー) | `PersonRow(name:id:image:sub:mutual:ring:onTap:) { 右に動き1つ }`・右のボタンは `PersonRowActionLabel(title:kind: .lime / .gray / .outline)`・寸法と「2時間前」は `PersonRowRules` | 画面ごとの HStack + 丸 + 2行(`FriendsV68View.friendRow`・`hitRow`・お知らせの surface3 の箱) | `LTComponents.swift` |
| 人の丸の色だけ(ウィジェットなど) | `LTAvatarRules.color(for:)`・`colorIndex(for:)` | `AvatarHueV147`・`HomeV134Parts.color`・`avatarPairs` | `LTComponents.swift` |
| タグ・えらぶチップ・札 | `LTChip(_:style: .tag(hash:) / .filter(selected:) / .status, systemImage:)` | `TagChip`(別名として残す)・`ProfileTagChipV147`・`TagGlassChip`・`FriendMusicChip`・`TripDayChipV147` | `LTComponents.swift` |
| 読みこみ中(形の見本) | `LTLoading(rows:onBack:onRetry:)` | `LoadingSkeletonV171`(別名)・`ProgressView` の手書き | `LTStates.swift` |
| 小さなぐるぐる | `LTSpinner()` | `ProgressView().tint(…)` の手書き(24ファイル) | `LTStates.swift` |
| 読みこめない | `LTErrorRow(title:onRetry:)` | `LoadFailedBarV170`(別名)・`JoinErrorView` | `LTStates.swift` |
| 空(1かたまり) | `LTEmpty(text:systemImage:) { 行動1つ }` | 灰色の2行だけの空 | `LTStates.swift` |
| 空のコマ(点線の枠+番号の丸) | `LTEmptySlot(number:)`・`LTEmptySlot(emphasized: true) { 行動 }` | `EmptySlotFrameV171`(別名) | `LTStates.swift` |
| 空の1行 | `LTEmptyLine(text:)` | `EmptyStateLineV171`(別名) | `LTStates.swift` |
| 案内・空・許可がない(S107) | `HintStateS107(symbol:title:message:buttonTitle:action:)`・`HintStateS107(symbol:sentence:)` | 印(白28)+太い題(20)+灰の説明(15)+灰のカプセル1つ。枠・点線・ライムなし。一覧の空・さがして0件・カメラ/位置/連絡先の許可がない時はこれ | `HintStateS107.swift` |
| ガラス | `.ltGlass(in: Capsule(), interactive: true)` | `.lgGlass(radius:)`(前の名前。ふちの光が傾きで動く)・生の `.ultraThinMaterial`・`GlassCapsule`・`GlassRect`・`SettingsGlass` | `LGGlass.swift` |
| 動き | `LTMotion.tap`・`.sheet`・`.card`・`.reveal`・`.list`(視差効果を減らす:`LTMotion.motion(_, reduceMotion:)`) | 生の `.spring(…)`(66通り)・`easeOut(duration:)`(40通り)・`LGMotion` | `LTTheme.swift` |
| 共有先(LINE・メッセージ・コピー・保存・その他・QR・リンク・ストーリー・連絡先) | `ShareTarget`・`ShareTargetMark(target:size:)`・`ShareTargetButton(target:action:)`(QR の下の列)・`ShareTargetRow(target:title:note:action:)`(よぶシート・はじめての友だちの段)。緑は LINE だけ | 画面ごとの丸(生の `#06C755`・`#34C759`・角丸の LINE の四角) | `LTShareTarget.swift` |
| トースト | `@Environment(\.ltToast)`・`.ltToastHost` | 自前のトースト(`Stage03bToastTests.legacyToastFiles`) | `LTToast.swift` |
| 振動 | `LTHaptics.play(.名前)`(押した時の tick は `LTPressStyle` が鳴らす) | `Haptics.play` を画面で直に呼ぶ所 | `LTHaptics.swift` |
| チャット(段階61) | `ChatKit`(決まり)・`ChatBubble`・`ChatTextBubble`・`ChatStickerView`・`ChatMessageRow`・`ChatDayDivider`・`ChatTimeLine`・`ChatSystemLine`・`ChatReadLine`・`ChatStatusLine`・`ChatReactionBadge`・`ChatReactionBar`・`ChatFocusOverlay`(`ChatFocusLayout`・`.chatFocusSource(_:)`)・`.chatBubbleGestures(onDoubleTap:onLongPress:)`・`ChatPhotoCheki`・`ChatPhotoPlaceholder`・`ChatInputBar`(`.environment(\.chatInputStyle, .roundSend)` = 1対1 の 右の 大きな 丸い 送る)・`ChatOfflineBar`・`.chatBottomBar { }` | Trip・個人の部屋・1対1 で別々の吹き出し・入力・区切り(`ChatColors`・`ChatDivider`・クリーム地の DM) | `ChatKit.swift` |

## 2. 決まり

### 押した時(`LTPressStyle`)
- `.button` 0.97・`.card` 0.95・`.icon` 0.92・`.ledge` は段(depth)のうち depth−2 しずむ。
- 振動はボタンが本当に押された時(action が動く時)に1回(既定 `.tap`)。指がさわった瞬間には鳴らさない(指がずれた・スクロールになった押しで鳴らないように、`PrimitiveButtonStyle` の中の `Button` の action で鳴らす)。**action の中で同じ振動を鳴らさない**。action で成功・失敗などの別の振動を鳴らすボタンは `haptic: nil` にする。
- 視差効果を減らすでは、縮まず・しずまず、0.3秒の不透明度だけ(DESIGN_SPEC 5.1)。
- 押せる所は44pt以上。見た目が小さい物は呼ぶ側で `frame(minWidth: 44, minHeight: 44)` + `contentShape`。

### 主ボタン(`PrimaryButton`)
- `.regular` 高さ56以上・角丸18・字16 heavy/`.hero` 高さ62以上・カプセル・字17.5 heavy・字間0.06em。字が大きくなったらのびる。
- `.lime` はライム+limeInk+ライムの影(1かたまりに1つ)/`.white` は白い面+黒い字/`.gray` は surface3+hairline2 のふち+ink。
- 使えないときの見た目(`.disabled` と うすさ)は呼ぶ側で決める。まだ押せないライムの主ボタンは `kind: .lime(if: 押せる)`(押せない間は灰。うすいライムにしない)。

### 丸いボタン・シート
- 丸は見た目40・押せる所48。アイコンは `size × 0.39`・bold・ink。読み上げの名前は必ず(`LTCloseButton` は「とじる」、`LTBackButton` は「もどる」)。
- シートの地は `LTColor.sheet` の1色(material にしない)・上の角丸34・システムのつまみ。高さは中身から(`.presentationDetents([.height(数)])` はテストが止める)。
- シートの題は SF Pro heavy 20(2行まで)、説明は13 bold ink2。

### 人の丸(`LTAvatar`)
- 写真があれば写真。なければ名前の1文字(前後の空白と「@」を外す・英字は大文字)+ `LTColor.frameInitials` の6色のどれか。
- 色は uid(なければ名前)の FNV-1a で決める(端末がちがっても同じ)。色の決め方はこの1つだけ。
- 輪:`.new` = ライム2.5、`.pending` = hairline2 の点線。友だちの数は出さない。

### 人の行(`PersonRow`)
- 丸44 + 名前16 heavy ink + 下の1行12.5 bold ink2・高さ64以上・地はぬらない(行の間は hairline の線)。
- 左(丸と名前)を押すとプロフィール(`onTap`)。右に置くのは動き1つ(`PersonRowActionLabel`)。ライムは1かたまりに1つ(承認・申請・参加)。
- 経った時間は `PersonRowRules.ago(_:)`(「たった今」「5分前」「2時間前」「3日前」)。英語の「2h」は使わない。

### 空・読みこみ・エラー
- 失敗(読めない=nil)を「まだありません」と言わない。空(本当に [])だけ `LTEmpty`。
- 読みこみは5秒で `LTErrorRow` に切りかえる(`LoadingRulesV171.timeout`)。もどるボタンは読みこみ中も出す。

### ガラス
- `.ltGlass` 1つ。iOS 26 は `.glassEffect`(押せる物は `interactive: true`)、それより前はマテリアル+白12%+止めたふちの光(Core Motion・Timer は動かさない。傾きで動くふちは前からの `.lgGlass` だけ)。
- 浮いている操作だけ(ヘッダーの丸・下のバー・#の丸・トースト)。1画面8枚まで。シートとカードの地には使わない。

### 動き(`LTMotion`)
| 名前 | 値 | 使う所 |
|---|---|---|
| `tap` | spring 0.32 / 0.72 | 押す |
| `sheet` | spring 0.4 / 0.88 | シート・全画面・重ねた板の出入り |
| `card` | spring 0.38 / 0.82(= `spring`) | カード・タイルが出る・動く |
| `reveal` | timingCurve(0.16, 1, 0.3, 1) 0.8秒 | ひらく(不透明度だけ) |
| `list` | easeOut 0.25秒 | 一覧の行がふえる・へる・切りかえ |
| `reduced` | easeInOut 0.3秒 | 視差効果を減らす時は全部これ(不透明度だけ動かす) |

### チャット(`ChatKit`・段階61)
- 案 A(暗室の吹き出し・iMessage 26 型)+ B から 2つ(ステッカーのリアクション・写真のチェキに Trip 色のテープ)。Trip のチャット・個人の部屋・1対1 が同じ部品。
- 自分 = ミルク(`LTColor.paper`)+ 墨(`paperInk`)、相手 = `surface3` + 白。字は SF Pro 太字15。角は20・つながる側だけ6。同じ人の間2pt・人が変わると12pt。名前はかたまりの最初・顔は最後(1対1 は顔と名前を出さない)。
- 区切りは「Day N」(チャットでセリフはここだけ)+ 日付 + 細い線。時刻は15分あいた所だけ。既読は自分の最後の下に1行(読んだ人の小さな丸3つまで)。
- 入力はガラスのカプセル1本(+ は横のガラスの丸)。字がある時だけライムの ↑(ライムはこれ1つ)。送る触感は `LTHaptics.play(.sent)` を1回。送った物は下からばねで(`ChatKit.insertion`・視差効果を減らすでは不透明度だけ)。
- リアクションは長押し(`ChatFocusOverlay`:暗く・1.04倍・上に5つ・下に操作)かダブルタップ(ハート)。保存は今ある `GroupChatSticker`(1人1つ・スキーマは変えない)。角に小さく + 2つ以上で数の丸。
- 長押しの重ねは元の位置に浮く(`.chatFocusSource` で元の枠を渡し、重ねている間は元をかくす。上下に入りきらない時だけ `ChatFocusLayout` で画面の中へ)。長押し・ダブルタップは `.chatBubbleGestures`(UIKit の認識。SwiftUI の `onLongPressGesture` を ScrollView の中で使わない)。
- 角のリアクションは Button(押せる所44pt・見た目26)。リアクションの保存・消しに失敗したら画面を前にもどしてトーストで知らせる(だまって捨てない)。
- 写真が端末に無い時は `ChatPhotoPlaceholder`(小さな吹き出し):はじめは写真の絵だけ(字を出さない)→5秒で来なければ / つながっていなければ「この写真は見られません」。大きな灰色のチェキで画面をうめない。
- 取り消しは個人の部屋だけ(送信中は出さない・失敗したらもどして知らせる)。Trip のチャットには置かない。
- 0件は `LTEmpty`、オフラインは `ChatOfflineBar`、写真が端末に無い時は `ChatPhotoPlaceholder`(下の決まり)。入力中・自動の返事は作らない。

## 3. テストが見張ること(`LaterTests/Stage53DesignSystemTests.swift`)
- 部品の数と形(押した時の大きさ・主ボタンの高さ・丸の大きさ・人の丸の色・チップの高さ・シートの地と角丸・5つの動き)。
- `DesignSystem/` の外で新しい `ButtonStyle` を作らない(今ある名前は減らすだけ)。
- 生のばね(`.spring(`)と生の material は `LaterTests/RawSpringBaseline.txt`・`RawMaterialBaseline.txt` の数まで(減らすだけ)。
- `.glassEffect(` は `DesignSystem/` の外で増やさない。
- この README が全部の部品の名前を書いていること(部品を足したらここにも書く)。
- 前の名前(`LoadFailedBarV170` など)を置きかえたら、それを探しているテスト(`Stage16FixesTests`・`Stage20PolishTests`)も新しい名前に直す。
