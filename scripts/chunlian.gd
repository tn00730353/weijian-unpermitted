extends RefCounted
## 春聯: which piece of T_Chunlian_D / T_ChunlianOld_D is what (drawn by tools/make_couplets.py), and
## pasting it up the way it is done here: 上聯 on the right as you face the door, 下聯 on the left,
## the 橫批 over it, a 斗方 hung on its corner on the leaf.

const S := 2048.0
## The pairs in the picture, in order. 4 and 5 (gold) belong beside an altar.
const PAIRS := [["向陽門第春常在", "積善人家慶有餘", "五福臨門"], ["一帆風順年年好", "萬事如意步步高", "吉星高照"],
	["春臨大地百花艷", "節至人間萬象新", "萬事如意"], ["春滿人間歡樂地", "福臨宅第吉祥家", "萬象更新"],
	["佛力永扶家安宅吉", "祖宗長佑子孝孫賢", "佛光普照"], ["祖德流芳思木本", "宗功浩大想水源", "祖德流芳"]]
const ALTAR := 5
const DOOR_PAIRS := 4
const TALL := 1160.0 / 168.0       # a strip's height over its width
const WIDE := 680.0 / 168.0        # a 橫批's width over its height

## Where in the picture: side 0 上聯, 1 下聯, 2 橫批.
static func piece(pair: int, side: int) -> Rect2:
	if side < 2:
		return Rect2((pair * 2 + side) * 170 + 1, 1, 168, 1160)
	return Rect2((pair % 3) * 682 + 1, 1164 + (pair / 3) * 170, 680, 168)

## 斗方: 0 春, 1 福, 2 滿 (gold), 3 福 (gold).
static func square(k: int) -> Rect2:
	return Rect2(k * 342 + 1, 1506, 340, 340)

## One piece pasted flat, its middle at c, facing n, turned by turn (radians, clockwise as you look).
static func paste(b, key: String, r: Rect2, c: Vector3, w: float, h: float, n: Vector3, turn: float = 0.0) -> void:
	var right := (-n).cross(Vector3.UP).normalized()
	var x := right * cos(turn) - Vector3.UP * sin(turn)
	var y := right * sin(turn) + Vector3.UP * cos(turn)
	var hw := x * w * 0.5
	var hh := y * h * 0.5
	var a := (r.position + Vector2.ONE) / S
	var z := (r.end - Vector2.ONE) / S
	b.face(key, c - hw + hh, c + hw + hh, c + hw - hh, c - hw - hh, n, x, a, Vector2(z.x, a.y), z, Vector2(a.x, z.y))

## The pair, gap metres apart (middle to middle) round c, w wide; over: the 橫批's middle this far
## above the strips' top (negative: none).
static func pair(b, key: String, k: int, c: Vector3, gap: float, w: float, n: Vector3, over: float = -1.0) -> void:
	var right := (-n).cross(Vector3.UP).normalized()
	var h := w * TALL
	paste(b, key, piece(k, 0), c + right * gap * 0.5, w, h, n, 0.006)
	paste(b, key, piece(k, 1), c - right * gap * 0.5, w, h, n, -0.008)
	if over >= 0.0:
		paste(b, key, piece(k, 2), c + Vector3.UP * (h * 0.5 + over), w * WIDE, w, n, 0.004)

## A 斗方 hung on its corner, d across the paper's side.
static func diamond(b, key: String, k: int, c: Vector3, d: float, n: Vector3) -> void:
	paste(b, key, square(k), c, d, d, n, PI * 0.25)
