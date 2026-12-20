extends Node
## Everything else in the flats answers 互動: every piece of furniture and every thing on a shelf.
## A wardrobe opens with a creak and you look inside, a kettle is picked up and turned over, a
## chair takes your weight, a ceiling fan starts turning, the washing swings when you go through
## it. Each thing says something of the family that lived with it (1977, 苓雅), a different
## line each time you come back to it, and now and then something that should not be there.

var building: Node

## model or thing name -> [what it is called, what you do, the sound, lines]
const KINDS := {
	"Wardrobe": ["衣櫃", "open", "Creak", ["拉開衣櫃。樟腦丸的味道衝出來，一排西裝都是同一個尺寸。", "衣架輕輕晃了一下，像剛有人從裡面拿走一件。", "最下層壓著一雙小孩的布鞋，鞋帶綁得很緊。", "衣櫃門內側用原子筆寫著身高，最後一條是民國六十八年。"]],
	"Drawers": ["五斗櫃", "open", "WoodDrop", ["抽屜裡是一疊繳費單，台電、自來水，都蓋了「催繳」。", "一抽屜的鈕扣，大大小小，按顏色排好了。", "最上層放著一把鑰匙，綁著紅線，不知道開哪一扇門。", "抽屜卡住了。用力一拉，裡面滾出一顆乳牙。"]],
	"Cabinet": ["櫃子", "open", "Creak", ["櫃子裡是過年才拿出來的碗，用報紙一個一個包著。", "一排米酒瓶，都是空的，洗得很乾淨。", "櫃門一開，裡面的東西都轉過來面向你。你眨了一下眼，又沒有了。"]],
	"Nightstand": ["床頭櫃", "open", "WoodDrop", ["抽屜裡有一罐綠油精，還有一張摺好的藥單。", "一本農民曆，翻開的那一頁寫著「忌：動土、修造」。", "床頭櫃裡放著一副老花眼鏡，鏡片上有指紋。"]],
	"Desk": ["書桌", "open", "WoodDrop", ["抽屜裡是一本作業簿，名字的地方被橡皮擦擦破了。", "桌墊玻璃下面壓著一張全家福，有一個人的臉被剪掉。", "一盒用剩的蠟筆。黑色的那支用得最短。"]],
	"Console": ["矮櫃", "open", "WoodDrop", ["矮櫃裡是錄音帶，標籤寫著「鄧麗君」，有一卷什麼都沒寫。", "一疊黃色的保證書，電扇、電鍋、黑白電視。", "裡面空空的，只有灰塵上一個手掌印。"]],
	"Cabinet2": ["櫃子", "open", "Creak", ["裡面堆著舊月曆，每一本的十二月都被撕掉了。", "一包一包的冥紙，用橡皮筋綁好，好像還要用。"]],
	"Wardrobe2": ["衣櫃", "open", "Creak", ["衣櫃裡掛著一件新娘的紅禮服，袖口沾著泥。", "空的。衣架上還掛著一張乾洗店的收據：民國六十六年。"]],
	"Bookshelf": ["書架", "look", "Paper", ["書架上是《國語日報》合訂本和幾本武俠小說。", "一本《戶口名簿》夾在書中間，有一頁被撕掉了。", "書背都朝裡面放。好像不想讓人看到書名。"]],
	"Shelves": ["層架", "look", "Click", ["層架上排著醬油、味全的罐子，還有一罐沒開過的奶粉。", "一排玻璃罐，泡著東西。你決定不要看清楚。"]],
	"Box": ["紙箱", "open", "Paper", ["紙箱裡是過季的衣服，用塑膠袋包好，袋口打了死結。", "一箱舊報紙，最上面那份的日期，就是今天。", "紙箱很輕。打開，裡面是另一個紙箱。"]],
	"Crate": ["木箱", "open", "WoodDrop", ["木箱裡是空的汽水玻璃瓶，黑松、榮冠，一瓶一塊錢可以退。", "工具、鐵釘、一把生鏽的鐵鎚。鐵鎚柄上纏著紅布。"]],
	"Suitcase": ["皮箱", "open", "Click", ["皮箱沒鎖。裡面摺著一套嫁妝的被單，還是新的。", "裡面是一張船票，基隆到那霸，沒有用過。"]],
	"MedBox": ["醫藥箱", "open", "Click", ["紅藥水、面速力達母、一包「斯斯」。都過期很久了。", "醫藥箱裡有一張紙條：「三餐飯後，不要讓阿嬤知道」。"]],
	"Basket": ["竹籃", "look", "Paper", ["竹籃裡是曬乾的菜脯，聞起來還很香。", "竹籃裡墊著報紙，上面放著一顆紅蛋。"]],
	"Sofa": ["沙發", "sit", "Creak", ["你坐下來。沙發的彈簧響了一聲，旁邊的位子也陷了下去。", "沙發縫裡摸到一個一塊錢銅板，還有一根長頭髮。", "椅墊是溫的。"]],
	"Sofa2": ["沙發", "sit", "Creak", ["木頭沙發很硬，坐上去才知道為什麼每家都鋪著涼蓆。", "扶手上有菸頭燙的洞，排成一直線。"]],
	"Sofa3": ["沙發", "sit", "Creak", ["你坐了一下。從這裡剛好看得到門口。他們以前一定也是這樣等人回家。"]],
	"Armchair": ["扶手椅", "sit", "Creak", ["這是阿公的位子。扶手被摸得發亮。", "你一坐下，電視那邊傳來「啪」的一聲。"]],
	"Stool": ["板凳", "sit", "WoodDrop", ["矮板凳，坐下去膝蓋就到胸口。夏天在騎樓吃西瓜就坐這個。"]],
	"MetalStool": ["鐵椅", "sit", "Click", ["鐵椅很冰。椅腳下墊著摺起來的紙板，還是不穩。"]],
	"PlasticChair": ["塑膠椅", "sit", "Click", ["紅色塑膠椅，辦桌借來的，椅背後面寫著「福德宮」。"]],
	"DeskChair": ["椅子", "sit", "Creak", ["椅子轉了半圈，停在面對你的方向。"]],
	"DiningTable": ["飯桌", "look", "WoodDrop", ["飯桌上的菜罩下面，是一盤炒好的高麗菜。還在冒煙。", "桌上擺著六副碗筷。這戶只有五個人。", "桌腳下壓著一張符，紙都黃了。"]],
	"DiningTable2": ["圓桌", "look", "WoodDrop", ["圓桌的轉盤轉了一下。你沒有碰它。", "桌面上有一圈一圈的杯印，像有人每天都坐在同一個位子。"]],
	"TeaTable": ["茶几", "look", "Click", ["茶几的玻璃下面壓著發票，最大的一張中了兩百塊，沒去領。", "菸灰缸裡的菸頭還在冒煙。"]],
	"TeaTable2": ["茶几", "look", "Click", ["茶几上有一盤瓜子殼，剝得很整齊，堆成一座小山。"]],
	"BedFrame": ["床", "look", "Creak", ["棉被摺成豆腐乾，枕頭上還有頭的形狀。", "床底下有一雙拖鞋，鞋尖朝著床。老人說這樣不好。", "你掀開床單。床板上用粉筆畫著一個人形。"]],
	"Pillows": ["枕頭", "lift", "Paper", ["枕頭裡面是蕎麥殼，沙沙地響。", "枕頭下面壓著一把剪刀，聽說可以擋夢。"]],
	"CeilingFan": ["吊扇", "fan", "FanHum", []],
	"TV": ["電視", "look", "TVStatic", ["大同的黑白電視，旋鈕少了一個。"]],
	"Clock": ["時鐘", "lift", "Click", ["時鐘停在一點十五分。你拿起來，秒針又走了一格。", "背面貼著「結婚誌慶」的紅紙。"]],
	"WallClock": ["掛鐘", "look", "Click", ["掛鐘的鐘擺不動了。指針停在你進門的時間。"]],
	"Cassette": ["錄放音機", "lift", "Click", ["你按下播放。是一首台語歌，唱到一半，有人在旁邊咳了一聲。", "卡帶轉了兩圈就卡住了。"]],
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
	"Tins": ["餅乾盒", "lift", "Click", ["餅乾盒裡不是餅乾，是一疊照片，每一張都是這棟樓。"]],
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
	"fan": ["電扇", "look", "Click", ["大同電扇，扇葉上有一層灰。開關卡在「強」。", "電扇的頭慢慢轉過來，對著你。插頭沒有插。"]],
	"plant": ["盆栽", "look", "Click", ["虎尾蘭的葉子硬硬的，一片一片直直站著，像在排隊。", "盆栽的土是濕的。有人一直在澆。"]],
	"slippers": ["拖鞋", "look", "Click", ["藍白拖，鞋底磨得只剩一半。", "拖鞋的鞋尖朝著門裡。好像有人剛回來。"]],
	"books": ["書", "lift", "Paper", ["是一本日記，最後一篇只寫了一行：「樓上又在敲了。」", "書裡夾著一張電影票根，國賓戲院，《梅花》。"]],
}
const VERBS := {"open": "打開", "look": "看看", "lift": "拿起來看", "sit": "坐一下", "fan": "開", "cloth": "翻翻"}

var items: Array = []    # {name, kind, bb: AABB (world), node: Node3D or null, seen: int}
var _fans := {}          # node -> spinning
var _busy := {}          # node -> true while it is animating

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
	if k[1] == "fan":
		return ("關掉" if _fans.get(it.node, false) else "打開") + str(k[0])
	return VERBS[k[1]] + str(k[0])

## 互動 with it: the sound, the motion, and what you find. Returns the line to show.
func use(it: Dictionary) -> String:
	var k: Array = KINDS[it.name]
	var at: Vector3 = (it.bb as AABB).get_center()
	var n: Node3D = it.node if it.node != null and is_instance_valid(it.node) else null
	var act: String = k[1]
	building.play_at(str(k[2]), at, -8.0, randf_range(0.92, 1.08))
	match act:
		"fan":
			if n:
				if not n.has_meta("pivot"):
					n.set_meta("pivot", (it.bb as AABB).get_center())
				var on: bool = not _fans.get(n, false)
				_fans[n] = on
				set_process(true)
				return "吊扇慢慢轉起來，咿呀咿呀。" if on else "吊扇停了，又多轉了好幾圈才停。"
		"open", "sit":
			if n:
				_rattle(n, 0.012 if act == "open" else 0.006)
		"lift":
			if n:
				_lift(n)
		"cloth":
			if n:
				_swing(n)
	var lines: Array = k[3]
	if lines.is_empty():
		return ""
	var i: int = it.seen
	it.seen = i + 1
	# the first look is always the plain one; after that the lines go round, and on a third
	# visit or later now and then the house answers instead
	if i >= 2 and randf() < 0.15 and building.has_method("play_at"):
		building.play_at("Whisper", at, -14.0, 0.9)
	return str(lines[i % lines.size()])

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

## Picked up, turned over in the hand, put back where it was.
func _lift(n: Node3D) -> void:
	if _busy.get(n, false):
		return
	_busy[n] = true
	var p0 := n.position
	var r0 := n.rotation
	var tw := create_tween()
	tw.tween_property(n, "position", p0 + Vector3(0, 0.09, 0), 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(n, "rotation", r0 + Vector3(0.25, 0.6, 0), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.5)
	tw.tween_property(n, "rotation", r0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(n, "position", p0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void: _busy.erase(n))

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
	var any := false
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
