class_name Money
extends RefCounted
## All money in the game is a whole number of quarter-asses, so that cheap goods
## can differ in price by less than a whole as. Data files are written in asses
## (1.75); Content turns them into quarters when it loads. Only text() turns
## quarters back into something to read: asses for small sums, sesterces (HS),
## as Romans reckoned them, for large ones.
## 1 sestertius = 4 asses, 1 denarius = 16 asses (from about 141 BC; see
## research/prices.md).
## SIMPLIFIED / VERIFY: the quarter-as is used as a unit of reckoning; whether
## small bronze coins circulated throughout the era is not researched.

## The game's smallest unit: how many make one as.
const PER_AS := 4
const ASSES_PER_SESTERTIUS := 4

## Sums of this many asses or more are shown in sesterces.
const SHOW_HS_FROM := 400

const _PARTS: Array[String] = ["", "¼", "½", "¾"]


## A sum written in asses (1.5), as the game stores it (6).
static func of(asses: float) -> int:
	return roundi(asses * PER_AS)


## A random sum from low to high, both included: whole asses if both ends are
## whole, so that a wage or a gift is a round sum.
static func random_between(low: int, high: int) -> int:
	var step := PER_AS if low % PER_AS == 0 and high % PER_AS == 0 else 1
	return randi_range(low / step, high / step) * step


## "¾ as", "1 as", "2½ asses", "600 HS", "600 HS and 1½ asses".
static func text(amount: int) -> String:
	var size := absi(amount)
	var out: String
	if size >= SHOW_HS_FROM * PER_AS:
		var per_hs := ASSES_PER_SESTERTIUS * PER_AS
		out = "%s HS" % _group(size / per_hs)
		if size % per_hs > 0:
			out += " and " + _asses(size % per_hs)
	else:
		out = _asses(size)
	return ("-" if amount < 0 else "") + out


static func _asses(size: int) -> String:
	var whole := size / PER_AS
	var part := _PARTS[size % PER_AS]
	if whole == 0:
		return "0 asses" if part == "" else part + " as"
	if whole == 1 and part == "":
		return "1 as"
	return "%s%s asses" % [_group(whole), part]


## 9600 -> "9,600"
static func _group(n: int) -> String:
	var digits := str(n)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return digits + out
