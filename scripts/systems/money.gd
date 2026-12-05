class_name Money
extends RefCounted
## Money is stored as whole asses, the everyday bronze coin.
## Large sums are also shown in sesterces (HS), as Romans reckoned them.
## 1 sestertius = 4 asses, 1 denarius = 16 asses (from about 141 BC; see
## research/prices.md).

const ASSES_PER_SESTERTIUS := 4

## Sums at or above this also show their value in sesterces.
const SHOW_HS_FROM := 400


## "1 as", "12 asses", "9,600 asses (2,400 HS)".
static func text(asses: int) -> String:
	var s := "1 as" if absi(asses) == 1 else "%s asses" % _group(asses)
	if absi(asses) >= SHOW_HS_FROM:
		s += " (%s HS)" % _group(asses / ASSES_PER_SESTERTIUS)
	return s


## 9600 -> "9,600"
static func _group(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out
