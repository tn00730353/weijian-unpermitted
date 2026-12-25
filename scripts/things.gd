extends Node
## Everything else in the flats answers 互動: every piece of furniture and every thing on a shelf.
## A wardrobe opens with a creak and you look inside, a kettle is picked up and turned over, a
## chair takes your weight, a ceiling fan starts turning, the washing swings when you go through
## it. Each thing says something of the family that lived with it (1977, 苓雅), a different
## line each time you come back to it, and now and then something that should not be there.

const L := preload("res://scripts/lang.gd")
var building: Node

## model or thing name -> [what it is called, what you do, the sound, lines]
const KINDS := {
	"Wardrobe": ["衣櫃", "open", "Creak", ["拉開衣櫃。樟腦丸的味道衝出來，一排西裝都是同一個尺寸。", "衣架輕輕晃了一下，像剛有人從裡面拿走一件。", "最下層壓著一雙小孩的布鞋，鞋帶綁得很緊。", "衣櫃門內側用原子筆寫著身高，最後一條是民國六十八年。", "兩扇門的內側各貼著一張黃色的符，紅色的字畫得很用力。衣桿上還掛著一個平安符。"]],
	"Drawers": ["五斗櫃", "open", "WoodDrop", ["抽屜裡是一疊繳費單，台電、自來水，都蓋了「催繳」。", "一抽屜的鈕扣，大大小小，按顏色排好了。", "最上層放著一把鑰匙，綁著紅線，不知道開哪一扇門。", "抽屜卡住了。用力一拉，裡面滾出一顆乳牙。"]],
	"Cabinet": ["櫃子", "open", "Creak", ["櫃子裡是過年才拿出來的碗，用報紙一個一個包著。", "一排米酒瓶，都是空的，洗得很乾淨。", "櫃門一開，裡面的東西都轉過來面向你。你眨了一下眼，又沒有了。"]],
	"Nightstand": ["床頭櫃", "open", "WoodDrop", ["抽屜裡有一罐綠油精，還有一張摺好的藥單。", "一本農民曆，翻開的那一頁寫著「忌：動土、修造」。", "床頭櫃裡放著一副老花眼鏡，鏡片上有指紋。"]],
	"Desk": ["書桌", "open", "WoodDrop", ["抽屜裡是一本作業簿，名字的地方被橡皮擦擦破了。", "桌墊玻璃下面壓著一張全家福，有一個人的臉被剪掉。", "一盒用剩的蠟筆。黑色的那支用得最短。"]],
	"Console": ["矮櫃", "open", "WoodDrop", ["矮櫃裡是錄音帶，標籤寫著「鄧麗君」，有一卷什麼都沒寫。", "一疊黃色的保證書，電扇、電鍋、黑白電視。", "裡面空空的，只有灰塵上一個手掌印。"]],
	"Dresser": ["梳妝台", "open", "WoodDrop", ["抽屜裡是一盒髮夾和一支口紅。"]],
	"TVCabinet": ["電視櫃", "open", "Creak", ["電視櫃裡是一疊錄音帶。"]],
	"Cupboard": ["碗櫃", "open", "Creak", ["碗櫃裡是過年才拿出來的碗，用報紙一個一個包著。"]],
	"Cabinet2": ["櫃子", "open", "Creak", ["裡面堆著舊月曆，每一本的十二月都被撕掉了。", "一包一包的冥紙，用橡皮筋綁好，好像還要用。"]],
	"Wardrobe2": ["衣櫃", "open", "Creak", ["衣櫃裡掛著一件新娘的紅禮服，袖口沾著泥。", "衣架上還夾著一張乾洗店的收據：民國六十六年。", "門板內側貼著符，邊角捲起來了，底下還有一張更舊的。"]],
	"Bookshelf": ["書架", "look", "Paper", ["書架上是《國語日報》合訂本和幾本武俠小說。", "一本《戶口名簿》夾在書中間，有一頁被撕掉了。", "書背都朝裡面放。好像不想讓人看到書名。"]],
	"Shelves": ["層架", "look", "Click", ["層架上排著醬油、味全的罐子，還有一罐沒開過的奶粉。", "一排玻璃罐，泡著東西。你決定不要看清楚。"]],
	"Box": ["紙箱", "open", "Paper", ["紙箱裡是過季的衣服，用塑膠袋包好，袋口打了死結。", "一箱舊報紙，最上面那份的日期，就是今天。", "紙箱很輕。打開，裡面是另一個紙箱。"]],
	"Fridge": ["冰箱", "look", "Click", ["冰箱沒有插電，門邊的膠條已經硬了。裡面剩半瓶醬油和一塊用報紙包著的東西。", "冰箱門上用磁鐵壓著一張紙條：「我去樓上，飯在電鍋裡。」樓上是頂樓。"]],
	"Crate": ["木箱", "open", "WoodDrop", ["木箱裡是空的汽水玻璃瓶，黑松、榮冠，一瓶一塊錢可以退。", "工具、鐵釘、一把生鏽的鐵鎚。鐵鎚柄上纏著紅布。"]],
	"Suitcase": ["皮箱", "open", "Click", ["皮箱沒鎖。裡面摺著一套嫁妝的被單，還是新的。", "裡面是一張船票，基隆到那霸，沒有用過。"]],
	"MedBox": ["醫藥箱", "open", "Click", ["紅藥水、面速力達母、一包「斯斯」。都過期很久了。", "醫藥箱裡有一張紙條：「三餐飯後，不要讓阿嬤知道」。"]],
	"Basket": ["竹籃", "look", "Paper", ["竹籃裡曬著菜脯，一條一條乾乾皺皺的，聞起來還很香。", "菜脯曬到一半，像是有人明天還要回來收。"]],
	"BasketCloth": ["一籃襯衫", "look", "Paper", ["竹籃裡是車好的襯衫，一件一件摺整齊，還沒交貨。", "襯衫底下壓著一張工錢單，最後一筆沒有簽名。"]],
	"BasketScraps": ["一籃碎布", "look", "Paper", ["剪剩的碎布。有一塊大紅的，比別的都舊，不是這批貨的顏色。", "碎布翻到底，是一件嬰兒的肚兜，繡到一半。"]],
	"BasketThread": ["一籃線筒", "look", "Click", ["車衣服的線筒。黑線用得最快，已經換過好幾捲了。", "有一條線拉得很長，一路牽到門口，在門把上繞了三圈。"]],
	"RiceJar": ["米缸", "look", "WoodDrop", ["米缸貼著紅紙，過年才換過。米還剩半缸，上面有五根手指抓過的印子。", "掀開木蓋，米是滿的。你明明記得剛才只剩半缸。"]],
	"WaterDrum": ["儲水桶", "look", "Knock", ["停水的時候用的儲水桶。你敲了一下，裡面也敲了一下。", "桶子是滿的，水面剛剛才停下來。"]],
	"GasBottle": ["瓦斯桶", "look", "Click", ["二十公斤的瓦斯桶，開關轉到底了。掛牌上的檢驗日期是民國六十五年。"]],
	"RiceCooker": ["電鍋", "look", "Click", ["電鍋的開關跳起來了。蓋子摸起來是熱的。", "鍋裡是一鍋白飯，中間直直插著一雙筷子。"]],
	"Schoolbag": ["書包", "lift", "Paper", ["帆布書包，背帶縫過兩次。名條上的字被水泡開了。", "書包裡有一把鑰匙，用紅線綁著，吊牌寫著「頂樓」。"]],
	"homework": ["作業簿", "look", "Paper", ["生字作業，寫到一半。最後兩行的字，跟前面不是同一個人寫的。", "「他說他也沒有家。」老師沒有改到這一頁。"]],
	"Telephone": ["電話", "look", "Click", ["黑色的轉盤電話。你拿起話筒，沒有聲音。電話線在桌腳就剪斷了。", "話筒是溫的。", "撥盤上，1 和 8 的數字磨到看不見了。"]],
	"Wire": ["電線", "look", "Click", ["後來才牽的電線，釘得歪歪的，一路往樓梯的方向走。", "線是溫的。這層上禮拜就斷電了。", "釘子旁邊用鉛筆寫著：跟著走。筆跡很舊，是工地的人寫的。"]],
	"RedDress": ["紅色的洋裝", "look", "Paper", ["一件剛做好的紅洋裝，別針別著一張紙條：「十二月十八日取件。訂金已收。」", "料子很厚實，袖口的線頭還沒剪。腰身改過，改小了兩次。", "你沒有碰它。裙擺還在輕輕地晃。"]],
	"Excavator": ["怪手", "look", "Gate", ["拆除隊的怪手已經停在路邊了。引擎蓋還是溫的，駕駛座上沒有人。", "駕駛座上放著一頂安全帽，帽子裡面寫著「六十五」。", "怪手的手臂，對著四樓最左邊的窗戶。"]],
	"Toilet": ["馬桶", "flush", "", []],     # toilet.gd
	"TimeClock": ["打卡鐘", "look", "Click", ["工務所用的打卡鐘。沒有插電，指針停在一點十五分。", "打卡鐘喀了一聲，像在等一張卡片。"]],
	"paper": ["紙", "read", "", []],      # papers.gd: which one it is stands in the item's "doc"
	"letter": ["沒寫完的信", "look", "Paper", ["「爸、媽：我在高雄很好。房租很便宜，因為隔壁那間沒有人敢住。」", "「晚上隔壁會有人搬椅子。我去問房東，房東說，隔壁沒有門。」信寫到這裡就沒了。"]],
	"ToyBall": ["皮球", "lift", "Thud", ["小孩的皮球，還很有彈性。放回去的時候，它自己滾了半圈。", "皮球上用原子筆寫著一個名字，擦過，又寫了一次。"]],
	"ToyTruck": ["玩具車", "lift", "Click", ["鐵皮的玩具卡車，車斗裡放著一塊小小的水泥。", "輪子還會轉。你沒有碰它的時候也在轉。"]],
	"ToyDuck": ["臉盆", "look", "Drip", ["小孩洗澡的臉盆，水還是溫的。小鴨慢慢轉過來，看著你。"]],
	"Guitar": ["吉他", "look", "Click", ["吉他少了一條弦。你手指碰到的時候，響的是少掉的那一條。", "琴頭上夾著一張歌譜，《外婆的澎湖灣》，後面兩段被塗黑了。"]],
	"TeaCups": ["茶杯", "look", "Click", ["三杯敬神的茶，早上才換的。中間那杯少了一口。"]],
	"BurnCan": ["金爐", "look", "Paper", ["燒金紙的鐵桶，灰還是溫的。上面留著一張沒燒完的，寫著這裡的門牌。"]],
	"tablet": ["神主牌", "look", "Muyu", ["祖先牌位。金漆的字描過很多次，最新的那一筆還沒乾。"]],
	"SoftSofa": ["沙發", "sit", "Creak", ["你陷了下去。坐墊中間早就塌了，是同一個人坐出來的形狀。", "扶手磨得發白，摸起來還是軟的。", "你往旁邊挪了一點。原來的那個位子，慢慢地彈了回來。"]],
	"Sofa": ["沙發", "sit", "Creak", ["你坐下來。沙發的彈簧響了一聲，旁邊的位子也陷了下去。", "沙發縫裡摸到一個一塊錢銅板，還有一根長頭髮。", "椅墊是溫的。"]],
	"Sofa2": ["沙發", "sit", "Creak", ["木頭沙發很硬，坐上去才知道為什麼每家都鋪著涼蓆。", "扶手上有菸蒂燙的洞，排成一直線。"]],
	"Sofa3": ["沙發", "sit", "Creak", ["你坐了一下。從這裡剛好看得到門口。他們以前一定也是這樣等人回家。"]],
	"Armchair": ["扶手椅", "sit", "Creak", ["這是阿公的位子。扶手被摸得發亮。", "你一坐下，電視那邊傳來「啪」的一聲。"]],
	"Stool": ["板凳", "sit", "WoodDrop", ["木頭板凳，椅面被坐得發亮，四隻腳不一樣長，坐下去會晃。", "你坐下來。對面的板凳，好像有人剛站起來。"]],
	"MetalStool": ["鐵椅", "sit", "Click", ["鐵椅很冰。椅腳下墊著摺起來的紙板，還是不穩。"]],
	"PlasticChair": ["塑膠椅", "sit", "Click", ["白色塑膠椅，辦桌借來的，椅背後面寫著「福德宮」。"]],
	"DeskChair": ["椅子", "sit", "Creak", ["椅子轉了半圈，停在面對你的方向。"]],
	"DiningTable": ["飯桌", "look", "WoodDrop", ["飯桌上的菜罩下面，是一盤炒好的高麗菜。還在冒煙。", "桌上擺著六副碗筷。這戶只有五個人。", "桌腳下壓著一張符，紙都黃了。"]],
	"DiningTable2": ["圓桌", "look", "WoodDrop", ["圓桌的轉盤轉了一下。你沒有碰它。", "桌面上有一圈一圈的杯印，像有人每天都坐在同一個位子。"]],
	"TeaTable": ["茶几", "look", "Click", ["茶几的玻璃下面壓著發票，最大的一張中了兩百塊，沒去領。", "菸灰缸裡的菸蒂還在冒煙。"]],
	"TeaTable2": ["茶几", "look", "Click", ["茶几上有一盤瓜子殼，剝得很整齊，堆成一座小山。"]],
	"BedFrame": ["床", "look", "Creak", ["棉被掀開一角，枕頭上還有頭的形狀。伸手進去，裡面是溫的。", "床底下有一雙拖鞋，鞋尖朝著床。老人說這樣不好。", "你掀開床單。床板上用粉筆畫著一個人形。"]],
	"Pillows": ["枕頭", "lift", "Paper", ["枕頭裡面是蕎麥殼，沙沙地響。", "枕頭下面壓著一把剪刀，聽說可以擋夢。"]],
	"CeilingFan": ["吊扇", "fan", "FanHum", []],
	"TV": ["電視", "look", "TVStatic", ["大同的黑白電視，旋鈕少了一個。"]],
	"Clock": ["時鐘", "lift", "Click", ["時鐘停在一點十五分。你拿起來，秒針又走了一格。", "背面貼著「結婚誌慶」的紅紙。"]],
	"WallClock": ["掛鐘", "look", "Click", ["掛鐘的鐘擺不動了。指針停在你進門的時間。"]],
	"Cassette": ["收錄音機", "radio", "Click", []],
	"Jug": ["水壺", "lift", "Click", ["水壺裡還有半壺水，是冰的。", "壺底結了一層白白的水垢。"]],
	"Kettle": ["茶壺", "lift", "Click", ["茶壺還是溫的。", "倒過來，掉出一片乾掉的茶葉，還有一顆牙。"]],
	"Vase": ["花瓶", "lift", "Click", ["花瓶裡插著塑膠花，灰塵很厚。", "花瓶裡有水，水裡有一根頭髮在轉。"]],
	"AltarVase": ["花瓶", "lift", "Click", ["神桌上的花瓶，菊花都乾了，花瓣一碰就掉。"]],
	"TeaSet": ["茶具", "lift", "Click", ["四個茶杯倒扣著，有一個是正的，裡面有茶。"]],
	"FruitPlate": ["水果盤", "look", "Click", ["拜拜用的水果，蘋果上貼著紅紙。底下的那一顆爛了。"]],
	"Apple": ["蘋果", "lift", "Click", ["進口的富士蘋果，一顆要好幾十塊，捨不得吃，就這樣放到皺了。"]],
	"Pear": ["水梨", "lift", "Click", ["梨子不能分著吃。分梨，分離。"]],
	"Bananas": ["香蕉", "lift", "Click", ["香蕉都黑了。旗山的香蕉，那年好像很便宜。"]],
	"Lychee": ["荔枝", "lift", "Click", ["荔枝殼剝了一半，汁還是濕的。"]],
	"Censer": ["香爐", "look", "Muyu", ["香爐裡的香腳插得滿滿的，最上面三支是新的。", "香灰上有一個指印。"]],
	"Candles": ["蠟燭", "look", "Click", ["紅蠟燭燒到一半，燭淚往同一個方向流。"]],
	"Cigarettes": ["香菸", "lift", "Paper", ["一包長壽菸，裡面只剩一支，倒插著。那是留給自己最後抽的。"]],
	"Books": ["書", "lift", "Paper", ["是一本日記，最後一篇只寫了一行：「樓上又在敲了。」", "國中課本，空白的地方畫滿了同一扇門。", "書裡夾著一張電影票根，國賓戲院，《梅花》。"]],
	"Clipboard": ["夾板", "lift", "Paper", ["夾板上是一張丈量紀錄，筆跡跟你的一模一樣。"]],
	"Lightbulb": ["燈泡", "lift", "Click", ["燈泡是燒壞的，搖一搖，裡面的鎢絲沙沙響。"]],
	"Stove": ["瓦斯爐", "look", "Click", ["瓦斯開關是關著的。爐上的鍋子裡有一層油，還沒凝。", "爐子旁邊貼著灶神的紅紙，被油煙燻黑了。"]],
	"Extinguisher": ["滅火器", "look", "Click", ["滅火器的檢查卡停在民國六十七年。"]],
	"ToolCart": ["工具推車", "look", "WoodDrop", ["推車上是水泥鏝刀和一捆鐵絲。加蓋的人用的。"]],
	"Drum": ["鐵桶", "look", "Knock", ["你敲了一下鐵桶。裡面也敲了一下。", "桶裡是雨水，水面上浮著香灰。"]],
	"Tyre": ["輪胎", "look", "Thud", ["機車的舊輪胎，裡面積了水，有孑孓。"]],
	"CementBag": ["水泥袋", "look", "Thud", ["台泥的水泥袋，硬掉了。有人要再砌一面牆，砌到一半。"]],
	"Jerrycan": ["油桶", "lift", "Click", ["油桶是空的，聞得到汽油味。"]],
	"Can": ["鐵罐", "lift", "Click", ["鐵罐裡是一罐的鐵釘，都彎了。"]],
	"Tins": ["罐頭", "look", "Click", ["幾罐罐頭和一盒牛奶。拜拜用過的，罐頭上還黏著紅紙。", "罐頭的保存期限都是同一天。就是今天。"]],
	"Gallon": ["水桶", "lift", "Click", ["塑膠桶裡的水是混的，底下沉著沙。"]],
	"Bucket": ["水桶", "lift", "Click", ["水桶裡泡著一條抹布，水還是溫的。"]],
	"WateringCan": ["澆水壺", "lift", "Click", ["澆水壺裡還有水。這些盆栽有人一直在澆。"]],
	"Broom": ["掃把", "lift", "WoodDrop", ["竹掃把倒著放，老人家說這樣是在趕人。"]],
	"Dustpan": ["畚箕", "lift", "Click", ["畚箕裡掃起來的，是一小撮指甲。"]],
	"TrashBag": ["垃圾袋", "look", "Garbage", ["黑色垃圾袋綁得很緊，裡面有東西在動。是蟑螂吧。", "垃圾袋破了一個洞，露出一角紅色的東西。"]],
	"TrashCan": ["垃圾桶", "look", "Garbage", ["垃圾桶裡是一堆撕碎的紅紙，拼起來是個「囍」字。"]],
	"Bleach": ["漂白水", "lift", "Click", ["漂白水只剩一點點。有人用它用得很兇。"]],
	"Cleaner": ["清潔劑", "lift", "Click", ["一罐去污粉，地上有一圈一圈刷過的痕跡。"]],
	"SprayCans": ["噴漆罐", "lift", "Click", ["別人留下的噴漆，紅色。蓋子上寫著一個名字，你認得那個字跡。"]],
	"Gloves": ["手套", "lift", "Paper", ["棉紗手套，指尖都磨破了。手套裡面還是溫的。"]],
	"Hat": ["帽子", "lift", "Paper", ["一頂斗笠。帽帶上別著一張平安符。"]],
	"Boots": ["雨鞋", "lift", "Thud", ["雨鞋裡有泥，是濕的。"]],
	"Rack": ["衣架", "look", "Click", ["鐵衣架上掛著幾件衣服，衣領都是黃的。"]],
	"Pot": ["盆栽", "look", "Click", ["盆栽的土是濕的。"]],
	"Ottoman": ["矮凳", "sit", "Creak", ["你坐下來，才發現對面的鏡子裡，你旁邊也坐著一個人。"]],
	# things built in code, not models
	"garment": ["衣服", "cloth", "Paper", ["衣服還沒乾。風吹過來，袖子碰了你一下。", "口袋裡有一張收據：西服訂做，民國六十六年。", "衣服上有一股香的味道，不是洗衣粉，是廟裡的那種。", "你撥開衣服。後面沒有人。"]],
	"fan": ["電扇", "stand", "Click", []],
	"plant": ["盆栽", "look", "Click", ["虎尾蘭的葉子硬硬的，一片一片直直站著，像在排隊。", "盆栽的土是濕的。有人一直在澆。"]],
	"slippers": ["拖鞋", "look", "Click", ["藍白拖，鞋底磨得只剩一半。", "拖鞋的鞋尖朝著門裡。好像有人剛回來。"]],
	"books": ["書", "lift", "Paper", ["是一本日記，最後一篇只寫了一行：「樓上又在敲了。」", "書裡夾著一張電影票根，國賓戲院，《梅花》。"]],
}
## What the hint under the crosshair says you will do, with the thing's name in it: plain words
## for what really happens (坐到沙發上 sits you down, 拿起水壺來看 brings it up to your eyes).
const VERBS := {"open": "打開%s", "look": "看看%s", "lift": "拿起%s來看", "sit": "坐到%s上", "fan": "開%s", "cloth": "撥開%s", "flush": "沖%s"}

## Looking at these, the supervisor has a word to say (dialogue.gd, events do_<word>).
const WORDS := {"Wire": "wire", "Excavator": "dig"}

var items: Array = []    # {name, kind, bb: AABB (world), node: Node3D or null, seen: int}
var _fans := {}          # node -> spinning
var _busy := {}          # node -> true while it is animating
## Something picked up to look at: {node, t, from (Transform3D, world), c (its middle, in its own
## space), foot (the middle of its bottom), d (how far in front of the eyes), phase}. One at a time.
var _held := {}
## Things with a handle are held by it, in a fist, not set on the palm: a bail or top handle hangs
## the thing under the hand (top), a jug's handle is gripped upright with the jug beside it (side).
const GRIPS := {"Kettle": "top", "Bucket": "top", "Jerrycan": "top", "Gallon": "top", "WateringCan": "top", "Jug": "side", "Bananas": "top"}

## Call what was placed as node by another name (the same model, something else in it).
func relabel(node: Node3D, name: String) -> void:
	for it: Dictionary in items:
		if it.node == node:
			it.name = name

func add(name: String, bb: AABB, node: Node3D = null) -> void:
	if not KINDS.has(name):
		return
	items.append({"name": name, "bb": bb.grow(0.02), "node": node, "seen": 0})

## The thing the player is looking at, within reach and not behind a wall: the nearest box the
## line of sight enters, if it is no further than whatever solid the ray hit (wall_d).
func pick(from: Vector3, dir: Vector3, reach: float, wall_d: float) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for it: Dictionary in items:
		var bb: AABB = it.bb
		if from.distance_to(bb.get_center()) > reach + bb.size.length() * 0.5:
			continue
		var n = it.node
		if n != null and not is_instance_valid(n):
			continue
		if it.name == "paper" and not (n as Node3D).is_visible_in_tree():
			continue
		var d := _enter(bb, from, dir)
		if d < 0.0 or d > reach or d > wall_d + 0.06:
			continue
		if d < bd:
			bd = d
			best = it
	return best

## Where a ray enters a box (0 if it starts inside), or -1.
func _enter(bb: AABB, o: Vector3, d: Vector3) -> float:
	var t0 := 0.0
	var t1 := INF
	for i in 3:
		var lo := bb.position[i]
		var hi := bb.end[i]
		if absf(d[i]) < 1e-8:
			if o[i] < lo or o[i] > hi:
				return -1.0
			continue
		var a := (lo - o[i]) / d[i]
		var b := (hi - o[i]) / d[i]
		if a > b:
			var tmp := a
			a = b
			b = tmp
		t0 = maxf(t0, a)
		t1 = minf(t1, b)
		if t0 > t1:
			return -1.0
	return t0

func hint(it: Dictionary) -> String:
	var k: Array = KINDS[it.name]
	if k[1] == "stand":
		return it.node.hint()
	if it.name == "paper":
		return L.t("拿起《%s》來看") % L.t(building.papers.title(it.doc))
	if k[1] == "fan":
		return (L.t("關掉%s") if _fans.get(it.node, false) else L.t("打開%s")) % L.t(str(k[0]))
	if k[1] == "radio":
		return building.radio.hint(it)
	if k[1] == "open" and it.node != null and (_doors_open.get(it.node, false) or int(_part_open.get(it.node, -1)) >= 0):
		return L.t("關上%s") % L.t(str(k[0]))
	return L.t(str(VERBS[k[1]])) % L.t(str(k[0]))

## 互動 with it: the sound, the motion, and what you find. Returns the line to show.
func use(it: Dictionary) -> String:
	var k: Array = KINDS[it.name]
	var at: Vector3 = (it.bb as AABB).get_center()
	var n: Node3D = it.node if it.node != null and is_instance_valid(it.node) else null
	var act: String = k[1]
	if it.name == "BedFrame":
		building.did.emit("bed")
	elif act in ["open", "stand", "radio"]:
		building.did.emit({"open": "open", "stand": "fan", "radio": "radio"}[act])
	if WORDS.has(it.name):
		building.did.emit(WORDS[it.name])
	if act in ["stand", "flush"]:
		return it.node.press()
	if act == "read":
		building.papers.open(str(it.doc))
		return ""
	building.play_at(str(k[2]), at, -8.0, randf_range(0.92, 1.08))
	match act:
		"radio":
			return building.radio.press(it)
		"fan":
			if n:
				if not n.has_meta("pivot"):
					n.set_meta("pivot", (it.bb as AABB).get_center())
				var on: bool = not _fans.get(n, false)
				_fans[n] = on
				set_process(true)
				return "吊扇慢慢轉起來，咿呀咿呀。" if on else "吊扇停了，又多轉了好幾圈才停。"
		"open":
			if n and int(n.get_meta("parts", 0)) > 0:
				return _open_part(it, n)
			if n and n.find_child("DoorL", true, false):
				var was: bool = _doors_open.get(n, false)
				_open_doors(n, not was)
				if was:
					return "你把衣櫃門關上。"
			elif n:
				_rattle(n, 0.012)
		"sit":
			var p = building.player if "player" in building else null
			if p and p.has_method("sit_on"):
				p.sit_on(it.bb, n, str(it.name))
			elif n:
				_rattle(n, 0.006)
		"lift":
			if n:
				if can_hold(it) and _held.is_empty() and _cam() != null:
					_pick_up(n, it.bb, str(it.name))
				else:
					_lift(n)     # too big to bring up to your face: lifted where it stands
		"cloth":
			if n:
				_swing(n)
	var lines: Array = k[3]
	if it.name in ["homework", "letter"]:
		building.papers.open(it.name)        # up to your eyes, with what you make of it under it
	if lines.is_empty():
		return ""
	var i: int = it.seen
	it.seen = i + 1
	# the first look is always the plain one; after that the lines go round, and on a third
	# visit or later now and then the house answers instead
	if i >= 2 and randf() < 0.15 and building.has_method("play_at"):
		building.play_at("Whisper", at, -14.0, 0.9)
	return str(lines[i % lines.size()])

var _doors_open := {}
var _part_open := {}     # node -> the part of it standing open now (-1: all shut)

## A case of drawers and doors (furniture.gd case_scene): if something of it stands open it is
## shut; else the next drawer or door (from the top down, one more each time) is pulled open, and
## you are told what is in that one.
func _open_part(it: Dictionary, n: Node3D) -> String:
	if _busy.get(n, false):
		return ""
	var parts := {}
	for c in n.get_children():
		if c is Node3D and c.has_meta("part"):
			var k: int = c.get_meta("part")
			if k >= 0:
				if not parts.has(k):
					parts[k] = []
				parts[k].append(c)
	if parts.is_empty():
		return ""
	var cur: int = _part_open.get(n, -1)
	_busy[n] = true
	var tw := create_tween().set_parallel(true)
	var said := ""
	if cur >= 0 and parts.has(cur):
		for c: Node3D in parts[cur]:
			_move_part(tw, c, false)
		_part_open[n] = -1
		var shut := _insides(n, cur)
		tw.chain().tween_callback(func() -> void:
			for q: Node3D in shut:
				q.visible = false)
		said = "你把抽屜推回去。" if str(parts[cur][0].get_meta("kind")) == "drawer" else "你把櫃門關上。"
	else:
		var nxt: int = int(n.get_meta("next_part", 0))
		var keys := parts.keys()
		keys.sort()
		var k: int = keys[nxt % keys.size()]
		n.set_meta("next_part", nxt + 1)
		for q: Node3D in _insides(n, k):
			q.visible = true
		for c: Node3D in parts[k]:
			_move_part(tw, c, true)
		_part_open[n] = k
		var first: Node3D = parts[k][0]
		var lines: Array = first.get_meta("says", [])
		var seen: int = int(first.get_meta("seen", 0))
		first.set_meta("seen", seen + 1)
		if not lines.is_empty():
			said = str(lines[seen % lines.size()])
		else:
			var kl: Array = KINDS[it.name][3]
			if not kl.is_empty():
				said = str(kl[nxt % kl.size()])
	tw.chain().tween_callback(func() -> void: _busy.erase(n))
	return said

## What is behind part k of a case: its drawer's box and contents, or the shelf behind its doors.
func _insides(n: Node3D, k: int) -> Array:
	var out: Array = []
	for q in n.find_children("Inside_P%d" % k, "Node3D", true, false):
		out.append(q)
	return out

## One drawer slides out along its case's front (or back in); one door swings on its hinge.
func _move_part(tw: Tween, c: Node3D, open: bool) -> void:
	if str(c.get_meta("kind")) == "drawer":
		if not c.has_meta("z0"):
			c.set_meta("z0", c.position.z)
		var z: float = float(c.get_meta("z0")) + (float(c.get_meta("slide", 0.2)) if open else 0.0)
		tw.tween_property(c, "position:z", z, 0.42 if open else 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		var a := deg_to_rad(100.0) * float(c.get_meta("swing", 1.0)) if open else 0.0
		tw.tween_property(c, "rotation:y", a, 0.65 if open else 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## The wardrobe's two doors swing open on their hinges (furniture.gd builds them as DoorL /
## DoorR); asked again, they swing shut.
func _open_doors(n: Node3D, open: bool) -> void:
	if _busy.get(n, false):
		return
	_busy[n] = true
	_doors_open[n] = open
	var inside := n.find_child("Clothes", true, false) as Node3D
	if inside and open:
		inside.visible = true
	var tw := create_tween().set_parallel(true)
	var l := n.find_child("DoorL", true, false) as Node3D
	var r := n.find_child("DoorR", true, false) as Node3D
	var a := deg_to_rad(95.0) if open else 0.0
	tw.tween_property(l, "rotation:y", -a, 0.7 if open else 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(r, "rotation:y", a * 0.93, 0.8 if open else 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		if inside and not open:
			inside.visible = false
		_busy.erase(n))

func _rattle(n: Node3D, amp: float) -> void:
	if _busy.get(n, false):
		return
	_busy[n] = true
	var base := n.rotation
	var tw := create_tween()
	for j in 4:
		var a := amp * (1.0 - j * 0.22) * (1.0 if j % 2 == 0 else -1.0)
		tw.tween_property(n, "rotation", base + Vector3(0, 0, a), 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(n, "rotation", base, 0.09).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: _busy.erase(n))

func _cam() -> Camera3D:
	var p = building.player if building and "player" in building else null
	return p.cam if p and "cam" in p else null

## Small enough for one hand: it fits on the palm (or hangs from the fist by its handle). A wide
## thing, a set of several, or a tall vase is not lifted into the air: you tip it where it stands.
func can_hold(it: Dictionary) -> bool:
	var bb: AABB = it.bb
	if bb.size.length() >= 0.75:
		return false
	if GRIPS.has(str(it.name)):
		return true
	var sz := bb.size - Vector3(0.04, 0.04, 0.04)     # the box was grown 2 cm each side
	# a thing standing askew has a wider box than itself: go by its own measure
	var n: Node3D = it.node if it.node != null and is_instance_valid(it.node) else null
	if n and n.global_basis.y.normalized().dot(Vector3.UP) > 0.99:
		var own := _local_aabb(n).size * n.global_basis.get_scale()
		if own.length() > 0.01:
			sz = Vector3(minf(sz.x, maxf(own.x, own.z)), minf(sz.y, own.y), minf(sz.z, maxf(own.x, own.z)))
	return maxf(sz.x, sz.z) <= 0.22 and sz.y <= 0.28

## Picked up and brought to the eyes: it comes up into the right hand, is turned over slowly in
## front of you (wherever you look, it stays in the hand), then goes back where it was.
func _pick_up(n: Node3D, bb: AABB, name: String = "") -> void:
	if _busy.get(n, false):
		return
	_busy[n] = true
	var t0 := n.global_transform
	_squeeze(n, true)
	_held = {"node": n, "t": 0.0, "from": t0, "c": t0.affine_inverse() * bb.get_center(),
		"d": clampf(0.3 + bb.size.length() * 0.45, 0.32, 0.6), "h": bb.size.y,
		"yaw": _cam().global_rotation.y, "grip": str(GRIPS.get(name, "palm"))}
	# the middle of its bottom, in its own space: what rests on the palm
	var lb0 := _local_aabb(n)
	_held["foot"] = Vector3(lb0.get_center().x, lb0.position.y, lb0.get_center().z)
	_held["phase"] = "wait"
	if _held.grip != "palm":
		# where the handle is, in the thing's own space: the top middle, or the middle of the -x end
		var lb := _local_aabb(n)
		var c := lb.get_center()
		if _held.grip == "top":
			_held["gl"] = Vector3(c.x, lb.end.y - minf(0.015, lb.size.y * 0.1), c.z)
			# the handle runs along the longer of the two level sides
			_held["ax"] = Vector3.RIGHT if lb.size.x >= lb.size.z else Vector3.BACK
		else:
			_held["gl"] = Vector3(lb.position.x + minf(0.018, lb.size.x * 0.08), c.y + lb.size.y * 0.1, c.z)
	set_process(true)

## A thing's bounds in its own space, from its meshes.
func _local_aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := n.global_transform.affine_inverse()
	for m in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = (inv * mi.global_transform) * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

## How the hand holds what is picked up now: "palm", "top" or "side" (hands.gd), or "" for nothing.
func held_grip() -> String:
	return "" if _held.is_empty() else str(_held.get("grip", "palm"))

## The first-person hands are drawn pressed toward the eye (z_clip_scale, hands.gd) so they never
## sink into a wall; a thing held in them is drawn the same way while it is held, or the palm
## under it would be drawn over it. Its own materials come back when it is put down.
func _squeeze(n: Node3D, on: bool) -> void:
	for m in [n] + n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		# a model made in code wears one material over the whole mesh (mesh_builder.gd)
		if on and mi.material_override is BaseMaterial3D:
			mi.set_meta("held_over", mi.material_override)
			var over := mi.material_override.duplicate() as BaseMaterial3D
			over.use_z_clip_scale = true
			over.z_clip_scale = 0.3
			mi.material_override = over
			continue
		if not on and mi.has_meta("held_over"):
			mi.material_override = mi.get_meta("held_over")
			mi.remove_meta("held_over")
			continue
		if on:
			var keep: Array = []
			for i in mi.mesh.get_surface_count():
				keep.append(mi.get_surface_override_material(i))
				var cur := mi.get_active_material(i) as BaseMaterial3D
				if cur:
					var sq := cur.duplicate() as BaseMaterial3D
					sq.use_z_clip_scale = true
					sq.z_clip_scale = 0.3
					mi.set_surface_override_material(i, sq)
			mi.set_meta("held_mats", keep)
		elif mi.has_meta("held_mats"):
			var keep: Array = mi.get_meta("held_mats")
			for i in mini(keep.size(), mi.mesh.get_surface_count()):
				mi.set_surface_override_material(i, keep[i])
			mi.remove_meta("held_mats")

## Where the thing is held this frame, in the camera's space (for the hand, hands.gd): its middle.
## Asked for from the moment it is picked up, so the hand comes up first; let go as it is put down.
func held_point() -> Variant:
	if _held.is_empty() or str(_held.get("phase", "wait")) == "down":
		return null
	return Vector3(0.05, -0.13, -float(_held.d))

func _hands() -> Node:
	var p = building.player if building and "player" in building else null
	return p.hands if p and "hands" in p else null

## A small warm light by the hand while something is held up: the torch's beam goes past a thing
## this close to you, and without it the thing is a black shape.
var _held_light: OmniLight3D

## How long it is looked at in the hand before it goes back.
const HELD_FOR := 2.1

func _update_held(dt: float) -> void:
	var n = _held.node
	if not is_instance_valid(n):
		_held = {}
		return
	_held.t = float(_held.t) + dt
	var t: float = _held.t
	var cam := _cam()
	var t0: Transform3D = _held.from
	var hs := _hands()
	var in_hand: bool = hs != null and hs._item == "thing"
	# it stays where it lies until the hand is there to take it, comes into the hand quickly, is
	# held still while you look at it, then goes back down with the hand: it never floats alone
	var phase: String = _held.get("phase", "wait")
	var k := 0.0
	match phase:
		"wait":
			if in_hand or hs == null:
				_held.phase = "rise"
				_held.p = 0.0
			elif t > 1.2:
				# the hand is busy (measuring, spraying): it is left where it lies, not floated up
				_squeeze(n, false)
				_busy.erase(n)
				_held = {}
				return
		"rise", "look":
			if hs != null and not in_hand:
				# the hand went to something else: it goes back down with it, now
				_held.phase = "down"
				_held.p = 1.0 if phase == "look" else float(_held.p)
				_held.last = n.global_transform
				return
	match phase:
		"rise":
			_held.p = minf(1.0, float(_held.p) + dt / 0.26)
			k = _held.p
			if _held.p >= 1.0:
				_held.phase = "look"
				_held.lt = 0.0
		"look":
			k = 1.0
			_held.lt = float(_held.lt) + dt
			if _held.lt >= HELD_FOR or cam == null:
				_held.phase = "down"
				_held.p = 1.0
				_held.last = n.global_transform
		"down":
			_held.p = float(_held.p) - dt / 0.42
			if _held.p <= 0.0 or cam == null:
				n.global_transform = t0
				_squeeze(n, false)
				_busy.erase(n)
				_held = {}
				if _held_light:
					_held_light.visible = false
				return
			var ed: float = float(_held.p) * float(_held.p) * (3.0 - 2.0 * float(_held.p))
			n.global_transform = t0.interpolate_with(_held.last, ed)
			_light_held(cam, ed)
			return
	if cam == null:
		return
	var e := k * k * (3.0 - 2.0 * k)
	var turn := Basis(Vector3.UP, cam.global_rotation.y - float(_held.yaw))
	var held := Transform3D()
	if in_hand and _held.grip != "palm" and hs.has_method("grip_point"):
		# hanging from the fist by its handle, upright and still
		var g: Array = hs.grip_point()
		var sc := t0.basis.get_scale()
		var ax: Vector3 = g[1]
		var yaw := 0.0
		var hb := Basis()
		if _held.grip == "top":
			var f := Vector3(ax.x, 0.0, ax.z)
			if f.length() < 0.01:
				f = -cam.global_basis.z
			f = f.normalized()
			var la: Vector3 = _held.ax
			yaw = atan2(f.x, f.z) - atan2(la.x, la.z)
			hb = Basis(Vector3.UP, yaw)
		else:
			# the jug's body out to the left of the hand and a little forward, upright
			var d := -cam.global_basis.x * 0.8 - cam.global_basis.z * 0.6
			d.y = 0.0
			d = d.normalized()
			yaw = atan2(d.x, d.z) - atan2(1.0, 0.0)
			hb = Basis(Vector3.UP, yaw)
		hb = hb * Basis.from_scale(sc)
		held = Transform3D(hb, (g[0] as Vector3) - hb * (_held.gl as Vector3))
	elif in_hand:
		# resting on the palm: the middle of its bottom flat on the skin, still, moving only as
		# the hand moves; turned once so the side you were looking at faces you
		var pt: Array = hs.palm_top()
		var up: Vector3 = (pt[1] as Vector3).normalized()
		var fwd: Vector3 = -(hs.right.global_basis * Vector3.FORWARD)   # toward the wrist
		fwd = (fwd - up * fwd.dot(up)).normalized()
		if fwd.length() < 0.5:
			fwd = (cam.global_basis.z - up * cam.global_basis.z.dot(up)).normalized()
		var frame := Basis(up.cross(fwd).normalized(), up, fwd)
		var own := Basis(Vector3.UP, t0.basis.get_euler().y - float(_held.yaw))
		var hb := (frame * own).orthonormalized() * Basis.from_scale(t0.basis.get_scale())
		held = Transform3D(hb, (pt[0] as Vector3) + up * 0.002 - hb * (_held.foot as Vector3))
	else:
		# no hands to hold it (a test, or the hands are hidden): just in front of the eyes, still
		var at: Vector3 = cam.global_transform * Vector3(0.05, -0.13, -float(_held.d))
		var basis: Basis = turn * t0.basis
		held = Transform3D(basis, at - basis * (_held.c as Vector3))
	n.global_transform = t0.interpolate_with(held, e)
	_light_held(cam, e)

func _light_held(cam: Camera3D, e: float) -> void:
	if _held_light == null:
		_held_light = OmniLight3D.new()
		_held_light.light_color = Color(1.0, 0.9, 0.75)
		_held_light.omni_range = 0.9
		_held_light.shadow_enabled = false
		add_child(_held_light)
	var p = building.player
	var lit: bool = p != null and p.flash != null and p.flash.visible
	_held_light.visible = true
	_held_light.light_energy = (1.4 if lit else 0.15) * e
	_held_light.global_position = cam.global_transform * Vector3(-0.08, 0.06, -0.12)

## Too big to bring up to your face: you take hold of one edge and tip it toward you a little,
## its far edge staying on what it stands on, then let it down again. It never leaves the floor.
func _lift(n: Node3D) -> void:
	if _busy.get(n, false):
		return
	var cam := _cam()
	if cam == null:
		return
	_busy[n] = true
	var t0 := n.global_transform
	var bb := _local_aabb(n)
	# the bottom edge away from you is the pivot, along the side you face
	var c: Vector3 = t0 * bb.get_center()
	var to_me := cam.global_position - c
	to_me.y = 0.0
	to_me = to_me.normalized() if to_me.length() > 0.01 else Vector3.FORWARD
	var corners: Array = []
	for i in 4:
		var lc := Vector3(bb.position.x if i % 2 == 0 else bb.end.x, bb.position.y, bb.position.z if i < 2 else bb.end.z)
		corners.append(t0 * lc)
	corners.sort_custom(func(a: Vector3, b: Vector3) -> bool: return (a - c).dot(to_me) < (b - c).dot(to_me))
	var p0: Vector3 = corners[0]
	var p1: Vector3 = corners[1]
	var axis := (p1 - p0).normalized()
	if axis.length() < 0.5:
		axis = Vector3.UP.cross(to_me).normalized()
	# tip the near side up: turn about the far edge so the near edge rises
	if (to_me).dot(axis.cross(Vector3.UP)) > 0.0:
		axis = -axis
	var pivot := (p0 + p1) * 0.5
	var tip := func(a: float) -> void:
		var r := Transform3D(Basis(axis, a), Vector3.ZERO)
		var tt := Transform3D(Basis(), pivot) * r * Transform3D(Basis(), -pivot) * t0
		n.global_transform = tt
	var tw := create_tween()
	tw.tween_method(tip, 0.0, 0.12, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.45)
	tw.tween_method(tip, 0.12, 0.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		n.global_transform = t0
		_busy.erase(n))

## Washing pushed aside: it swings from where it hangs and settles.
func _swing(n: Node3D) -> void:
	if _busy.get(n, false):
		return
	_busy[n] = true
	var r0 := n.rotation
	var tw := create_tween()
	var amp := 0.32
	for j in 5:
		tw.tween_property(n, "rotation", r0 + _about(n, amp * (1.0 if j % 2 == 0 else -1.0)), 0.36 + j * 0.03).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		amp *= 0.55
	tw.tween_property(n, "rotation", r0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: _busy.erase(n))

## A swing about the line or bar the thing hangs from (its own x axis), as euler angles.
func _about(n: Node3D, a: float) -> Vector3:
	var b := Basis(n.basis.x.normalized(), a) * n.basis
	return b.get_euler() - n.rotation

func _ready() -> void:
	set_process(false)

func _process(dt: float) -> void:
	var any := not _held.is_empty()
	if any:
		_update_held(dt)
	for n in _fans.keys():
		if not is_instance_valid(n):
			_fans.erase(n)
			continue
		var on: bool = _fans[n]
		var sp: float = n.get_meta("spin", 0.0)
		sp = move_toward(sp, 7.0 if on else 0.0, dt * (2.5 if on else 0.9))
		n.set_meta("spin", sp)
		# about the fan's own hub (the middle of its box), whatever the model's origin is
		var pivot: Vector3 = n.get_meta("pivot", n.global_position)
		var t: Transform3D = n.global_transform
		t.origin -= pivot
		t = Transform3D(Basis(Vector3.UP, sp * dt), Vector3.ZERO) * t
		t.origin += pivot
		n.global_transform = t
		any = any or sp > 0.0
	if not any:
		set_process(false)
