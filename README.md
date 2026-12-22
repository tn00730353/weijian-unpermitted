# 違建 UNPERMITTED

一款台灣老公寓恐怖遊戲。用 Godot 4.6 製作，整棟建築、街景、家具和燈光都由程式產生。

高雄市苓雅區，一棟民國六十六年蓋的四樓公寓下個月就要都更。你是測量員，今晚要拿著測距儀和建照圖，一層一層量，找出圖上沒有的牆，噴上「拆」。

住戶都搬走了。應該都搬走了。

## 怎麼玩

你是市府的違建稽查員。這棟樓的住戶早就搬走了，可是房間還在自己長出來。

1. 爬樓梯上到二樓，按 Tab 打開建照圖。
2. 拿起測距儀（電腦按住右鍵，手機點一下「測距」）對著牆量。量到的距離比建照圖上的短，就代表那裡多了一面圖上沒有的牆。
3. 走到那面牆前面噴「拆」。牆倒下後，後面是被砌起來的房間，常常還供著神桌。
4. 這層的違建全部標完，往上的樓梯鐵門才會打開。一路清到頂樓。
5. 東西會在你轉身時移動。地上的紅包不要撿（撿了，紅拖鞋會出現在你腳邊，拖鞋後面站著新娘）。拆出來的神桌可以擲筊問神。拆過牆之後，樓裡會出現一個穿紅衣的女人：走廊盡頭、鏡子裡你的身後、剛打開的房間裡。手電筒每熄一次，她就更近一點。每一戶客廳的電視都能打開（互動），各播一台不該有的節目；六台都打開過，會發生一件事。

畫面左上角的「須知」卡會一步一步教你，做完一步才換下一張。

### 存檔

每一層的樓梯平台牆上都掛著一本「稽查日誌」，走過去按「互動」簽名就會存檔。每拆掉一面牆，遊戲也會自己存一次。下次開遊戲，標題畫面點「繼續」，會回到最後簽名（或拆牆）的地方：拆掉的牆、打開的鐵門、找到的線索、聽過的對話都還在。看完一個結局之後存檔也還在，想試別的結局點「繼續」就好，不用整晚重來。

### 五個結局（輕微劇透）

- 三個壞結局：撿了不該撿的東西、對神明不敬、問神問到三次陰筊。
- 普通結局《拆除完畢》：把違建全部拆完，下樓收工。
- 隱藏真結局《結案》：這棟樓裡藏著十個彩蛋，信箱、對講機、電表、報紙、測距儀都有線索。湊齊四段記憶，頂樓會變得不一樣。

已經看過的結局會記在遊戲裡，結局卡上會寫「已達成結局 n／5」。

### Mac 鍵盤滑鼠

| 按鍵 | 動作 |
| --- | --- |
| W A S D | 移動 |
| 滑鼠 | 看 |
| 按住右鍵（或 R） | 測距儀 |
| 左鍵或 Q | 噴漆（不必先測距） |
| E | 互動（開門、神桌擲筊、信箱、對講機） |
| F | 手電筒 |
| Tab | 建照圖 |
| Shift | 跑 |
| Ctrl 或 C | 蹲 |
| 空白鍵 | 跳 |
| Esc | 暫停、打開設定 |

也支援遊戲手把。

### Android 觸控

左邊拖動走路（推到底就是跑），右邊拖動看。右手拇指平常放在右下角的「互動」（大顆：開門、擲筊、信箱、對講機這些都用它），常用的按鈕繞著它排一圈，拇指一伸就按得到：左邊「噴漆」、左上「測距」（點一下拿起測距儀、再點一下收起來，拇指不用一直按著，可以同時轉視角瞄準）、正上方「跳」，再外面一點是「建照圖」。左邊有「蹲」（點一下蹲下、再點一下站起來），右上角是「手電筒」「暫停」，手機的返回鍵也能打開設定。按鈕會避開瀏海、挖孔鏡頭和圓角。開場劇情和標題畫面只認點螢幕，按音量鍵不會開始或翻頁。

## 設定

開始畫面的「設定」，或遊戲中暫停，都能調整：

- 畫面：畫質（低、中、高）、解析度、亮度、陰影、霧氣、幀率上限（30、60、90、120、144 或跟螢幕一樣）、視野，以及在角落顯示幀數（FPS）。Mac 版另外可以開關垂直同步、全域光照、環境光遮蔽和地面反光。
- 操作：視角靈敏度、上下反轉。
- 聲音：總音量、音效、對話語音、字幕。

設定會記住，下次打開還在。

高幀率：角色移動用物理補幀（physics interpolation），畫面每一幀都平順，不受物理更新率限制。手機預設跟螢幕更新率一樣快；手機的螢幕更新率要在系統設定裡開到 120Hz，遊戲才跑得到 120。

螢幕比例：4:3 平板到 21:9 長螢幕都能玩，文字和按鈕會避開瀏海、挖孔和圓角。

## 場景素材

打包時會從 [Poly Haven](https://polyhaven.com) 下載免費的 CC0 掃描材質和家具模型（`tools/fetch_assets.py`，清單在 `assets/manifest.json`）：牆面、水泥、柏油、木頭、鐵皮、鐵捲門，以及沙發、茶几、電視、衣櫃、吊扇、紙箱、水桶、輪胎、水泥袋，神明桌上的銅香爐、燭台、水果、茶具，地上的掃把、垃圾袋、水桶、雨鞋等七十多件。每一戶的牆色、地板、窗簾和家具款式都不一樣，而且住的人不一樣：二樓是老夫妻和小家庭（上下鋪、書桌、玩具），三樓是打麻將的一家和做家庭代工的（縫紉機、一籃籃零件），四樓是分租的學生（地鋪、衣架、泡麵）和什麼都捨不得丟的人（堆到天花板的紙箱和報紙）。廚房有櫥櫃門、不鏽鋼水槽、接瓦斯桶的雙口爐和冰箱。門開關的範圍和走道不會被家具擋住（`tests/clutter_test.gd` 會檢查）。鏡子裡的你是開源的真人 3D 角色：Microsoft Rocketbox 角色庫（MIT）裡穿西裝的亞洲男性 Business_Male_02（外面套一件程式做的反光稽查背心，跟著身體彎曲），臉、皮膚、頭髮都是掃描等級的貼圖；遊戲每一格畫面都用它的骨架即時擺姿勢：頭跟著你看的方向，你手上拿著測距儀、噴漆罐或建照圖時，鏡中的你也拿著同一樣東西、在同一個位置，手電筒換到空著的那隻手，關掉時鏡中的燈也熄（`scripts/person.gd`、`scripts/eggs.gd`、`assets/rocketbox/`）。門上的喇叭鎖、鐵門的掛鎖、藍白拖、電視和電視櫃、盆栽（虎尾蘭）、衣架上的衣服是程式做的 3D 模型。第一人稱的手（右撇子）：只拿一樣東西時一律用右手，手電筒開著就拿在右手（光從手電筒射出來）；再拿測距儀、噴漆或建照圖時，手電筒先交給左手，右手拿新東西；拿兩樣時建照圖在左手、測距儀在右手，手電筒夾到胸前口袋照路；手電筒關掉就收進口袋，兩手空空。換手都有動作。建照圖會跟著你轉：你面對的方向永遠朝上，紅色箭頭是你。開遊戲先出現載入頁（`scripts/loading.gd`）：進度條跟著材質、模型、聲音一個個讀進來，讀完才蓋樓、進標題，回標題時也一樣。手機上只畫附近三十幾公尺內的東西，遠處的燈和牆上的污漬淡出。手機版和 Mac 版都用 4K 材質和 2K 模型，錄音和配音都不壓縮。這些檔案不放在 repo 裡；下載失敗時遊戲改用自己畫的材質和家具。

音效是真實錄音（`tools/fetch_sounds.py`，打包時下載）：腳步聲（水泥地和木地板上的皮鞋，切成單步並去掉底噪）、公寓門的開關和門閂、鐵門、機車、狗叫、滴水、風、心跳、電風扇、水塔馬達、噴漆和夜晚街道來自 BigSoundBank 和維基共享資源（CC0、公共領域或 CC BY）。夜裡還會聽到台灣民俗的聲音：狗吠螺、樓上的木魚、帝鐘、遠處的鞭炮、嗩吶、念經、神明廳旁燒金紙，以及收垃圾車的《給愛麗絲》。每個檔案都轉成單聲道、裁切、淡入淡出並統一音量，作者和授權列在 Release 附的 `sound-credits.txt`。錄音不放在 repo 裡；下載失敗的那幾個聲音改用 `tools/make_sounds.py` 合成的版本。

介面用台灣民俗元素：紅紙春聯和橫批、金紙、黃符紙配朱砂框、印章，都在 `scripts/folk_ui.gd` 用程式畫出來。

## 對話與語音

按「開始」後先有一段開場劇情，可以點畫面翻頁或按「跳過」。進入遊戲後，主任會用對講機跟你講話，住戶也會開口。台詞在 `dialogue/lines.json`，有字幕。

住戶、新娘、對講機歐巴桑的台語台詞也由 Fish Audio 念：它自己不會台語（給台語漢字會念成粵語），所以每一句先用 [MMS Min Nan](https://huggingface.co/facebook/mms-tts-nan)（Meta，CC BY-NC 4.0，**只限非商業使用**）照白話字念一次，換成那位住戶的聲線（老伯、阿嬤、歐巴桑、太太、新娘……），再請 Fish Audio 跟著念，並用語言辨識檢查不是粵語。主任、旁白、無線電的華語台詞用 [Fish Audio](https://fish.audio) 公開庫裡的台灣腔聲音念（`tools/fish_voices.py`，免費模型 s2.1-pro-free；用的是哪個聲音寫在 `dialogue/lines.json` 的 `fish`），「都更」念ㄉㄨ更、「永泰街」的街念ㄐㄧㄝ，每句念三次、用語音辨識挑最清楚的一次。這些語音要用 Fish Audio 的金鑰產生，所以做好後放在 `voice_fish/`，打包時直接複製。其他語音是打包時產生的（`tools/make_voices.py`，透過 sherpa-onnx）：華語用 ZipVoice（用十萬小時日常說話錄音訓練的模型，語調像人在講話，一、不和破音字的聲調也比較少念錯），每個角色的聲線來自 Kokoro v1.1-zh 的不同聲音（主任是男聲，旁白和無線電是女聲），整句一次念完；每句念三次，再用 Paraformer 語音辨識聽，留下聽得最清楚、語調最自然的一次；台語只用 Fish Audio 的台語聲音（`voice_fish/`），沒有的就只顯示字幕。語音檔不放在 repo 裡，只在打包好的遊戲裡。產生失敗時遊戲照常打包，只是只有字幕。

住戶、歐巴桑和新娘講台語：字幕是台語漢字（下面附華語），語音由 Fish Audio 照白話字與台語示範音念出（每個住戶一個聲音）。主任和公家機關的人講華語。

## 下載與安裝

每次推上 `main`，GitHub Actions 會自動打包，放在 [Releases](../../releases/latest)。

### Android

1. 在手機上下載 `Weijian.apk`。
2. 打開檔案。第一次會問要不要允許這個來源安裝應用程式，允許後再按安裝。
3. 需要 64 位元（arm64）手機，支援 Vulkan。

沒有設定簽署密碼時，每次打包都用一把新的、用完即丟的金鑰簽署，所以裝新版之前要先移除手機上的舊版。

想讓之後的新版直接蓋過舊版安裝：在 repo 的 Settings → Secrets and variables → Actions 新增一個叫 `WEIJIAN_SIGNING_PASSWORD` 的 secret（自己取一組長密碼）。下一次打包會產生固定金鑰，用這組密碼加密後才存進 repo；密碼本身只存在 Actions secrets 裡。

### Mac

1. 下載 `Weijian-macOS.zip`，打開解壓縮，把「違建 Unpermitted」拖到「應用程式」。
2. 第一次打開時 macOS 會說無法確認開發者。到「系統設定 → 隱私權與安全性」，往下找到這個 App，按「仍要打開」。
3. Apple Silicon 和 Intel Mac 都可以跑。

Mac 版用 Forward+ 算繪：即時全域光照（SDFGI）、體積霧、螢幕空間反射與環境光遮蔽。Android 版用行動算繪器，光影比較簡化。

Apple 晶片（M4、M5、M6 與 Pro、Max）另外調過：3D 畫面依晶片等級先畫一部分解析度，再由 MetalFX 補成 Retina 的完整解析度，全域光照、體積霧、反射都照樣開著；M4／M5／M6 標準版的間接光用一半解析度算；進到屋內時月光陰影從四層減成兩層。設定裡可以把「MetalFX 升頻」關掉。

## 專案結構

- `scripts/building.gd`：建築產生器，包含騎樓、樓梯間、八戶住宅、頂樓、街景，還有遊戲流程。
- `scripts/player.gd`：測量員、測距儀、手電筒、噴漆。
- `scripts/scares.gd`：民俗事件（紙紮人、紅包、神桌與擲筊、停電）和紅衣女（走廊逼近到貼臉尖叫、鏡中站在身後、拆開的房間裡面壁站著）。
- `scripts/ghost.gd`、`tools/make_ghost.py`：紅衣女，用 Microsoft Rocketbox 角色庫的 Female_Adult_11（MIT）重新上色：紅衣、死灰的皮膚、混濁的眼睛和血淚。
- `scripts/eggs.gd`：十個彩蛋、四段記憶和五個結局。
- `scripts/folk.gd`：七個彩蛋（腳尾飯、倒貼的符、倒著走的掛鐘、椅仔姑、多一階的樓梯、背後有人叫你、自己亮的車燈）。
- `tools/make_bones.py`：真結局的白骨，每一根骨頭都是用程式雕出來的（`assets/bones/remains.glb`）。
- `scripts/scooter.gd`：騎樓下停的 125cc 機車。
- `scripts/folk_ui.gd`：紅紙、金紙、符令、春聯和印章的介面樣式。
- `scripts/hud.gd`：畫面文字、建照圖、觸控按鈕、結局。
- `scripts/main.gd`：夜空、月光、霧、輸入設定。
- `scripts/settings.gd`、`scripts/settings_menu.gd`：設定和設定選單。
- `scripts/dialogue.gd`、`dialogue/lines.json`：對話、字幕、語音。
- `tests/smoke.gd`：自動試玩，打包前先跑一遍。
- `tests/layout_test.gd`：檢查每層樓的物件沒有穿牆、浮空或擋路。
- `tests/eggs_test.gd`：七條路線各玩一遍，每個彩蛋和結局都要觸發得到。
- `tests/ui_test.gd`：測設定選單、暫停、字幕和對話。
- `tests/touch_test.gd`：模擬手指點擊開始畫面、設定、開場劇情和暫停。
- `tests/screens_test.gd`：4:3、16:9、20:9、21:9 加假瀏海，檢查文字和按鈕都在安全範圍內。
- `tests/shots.gd`：拍幾張關卡畫面，打包時附在 Release 的 `shots.zip`。

## 製作

遊戲製作　Dylan Liao

## 授權

- 程式、自製貼圖和合成音效都是這個專案自己做的。
- 真實錄音音效來自 Kenney（CC0）和維基共享資源，各檔案的作者與授權見 `sound-credits.txt`。
- 高解析度材質和家具模型來自 Poly Haven，CC0（公共領域）。
- 電視畫面用的是台灣、中國等地的真實照片（CC BY 2.0，裁切、調色、加字幕，臉部都打了馬賽克；照片裡的人和故事無關），作者與出處見 `tv-credits.txt`；監視器和最後那張臉是在遊戲裡拍的（`tools/make_tv.py`、`tools/tv_render.gd`）。
- 符咒由 `tools/make_fu.py` 依民間符令的一般格式畫成，不是照抄哪一間廟的符；字型是 Yuji Boku（SIL Open Font License）。
- 字型 `fonts/WeijianSans.ttf` 是文泉驛正黑的子集（`tools/make_font.py` 依遊戲用到的字重新產生），GPLv2 加字型嵌入例外，見 `fonts/LICENSE.txt`。
- 網頁版：就是同一個遊戲（同一份程式、同一棟樓、同樣的語音和彩蛋），每次推上 main 由 CI 匯出成 WebAssembly，放在 GitHub Pages：<https://tn00730353.github.io/weijian-unpermitted/>。手機瀏覽器打開會有和 APK 一樣的觸控按鈕；電腦用鍵盤滑鼠。為了讓瀏覽器下載得動，網頁版的家具與材質圖縮小（`tools/web_shrink.py`），大檔切成 8 MB 的分段、由頁面自己接回去（`tools/web_split.py`）。第一次要下載約 55 MB，之後瀏覽器會快取。主畫面右上角有一個「全螢幕」按鈕，按了才會變成全螢幕。
  - 第一次要在 GitHub 的 Settings → Pages → Build and deployment → Source 選「GitHub Actions」，之後每次打包都會自動更新。
- 舊的網頁原型（另做的簡化版）：`web/index.html`。
- 改版企劃：`docs/改版企劃_v10.md`。
- 第一人稱的手是 WebXR Input Profiles 的手部模型（`assets/hands/`，Amazon，MIT 授權，見該資料夾的 LICENSE.md），在遊戲裡逐根手指擺出握姿。
- 神明桌上的遺照每一張都是不同的老先生（樓裡六座神明桌，六個人）：一位是 MakeHuman 真人模型做的，另外五位是 Microsoft Rocketbox 角色庫（MIT）的真人模型，在攝影棚光下拍、再做成泛黃的老照片，臉都打上馬賽克（`tools/portrait_render.gd`、`tools/portrait_render_rb.gd`、`tools/make_portrait.py`），不是任何真實的人。
- 紅衣女：Microsoft Rocketbox 角色庫的 Female_Adult_11（MIT，Microsoft），見 `assets/ghost/LICENSE-Rocketbox.md`。
- 鏡子裡的主角：Microsoft Rocketbox 角色庫的 Business_Male_02（MIT，Microsoft），見 `assets/rocketbox/LICENSE-Rocketbox.md`。
- 遺照人物：Rocketbox 的 Male_Adult_03、Male_Adult_05、Gardener_Male_01、Business_Male_07、Medical_Male_03（MIT，Microsoft，只放拍好的照片）；另一位用 MakeHuman 的基礎人體、體型與臉型 targets、骨架、權重和眼球（CC0，Data Collection AB、Joel Palmius、Jonas Hauquier），見 `assets/person/LICENSE.md`。
- 華語語音模型 ZipVoice 由 k2-fsa 釋出，Apache-2.0 授權（sherpa-onnx 版 zipvoice-distill-int8-zh-en-emilia，聲碼器 Vocos）；挑選用的語音辨識 Paraformer（Apache-2.0）。
- 角色聲線 Kokoro-82M v1.1-zh 由 hexgrad 釋出，Apache-2.0 授權（sherpa-onnx 轉檔版 kokoro-int8-multi-lang-v1_1）。
- 結局的〈給愛麗絲〉是貝多芬的作品，已是公共領域。

## 原創標記

遊戲裡有兩處防盜用標記：頂樓樓梯間外牆上的紅色噴漆（「小熊維尼到此一遊」「習近平 勿拆」「違建 UNPERMITTED 2026」），和一樓信箱上方的貼紙（「盜用者小心受到懲罰」「習近平 小熊維尼」「《違建 UNPERMITTED》原創」）。手機版也一定會畫出來。材質由 `tools/make_marks.py` 產生，SHA-256：

- `textures/T_Mark_Roof.png`：`7bdd61e74b203fc297277b2b49643c542a7da13d19cd6dc00c62730b8504cb47`
- `textures/T_Mark_Sticker.png`：`940cb2701ee8011ba417bf059005027f541d8719bc6c8d8dc44dc42d12f41f82`
