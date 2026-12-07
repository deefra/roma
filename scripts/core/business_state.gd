class_name BusinessState
extends RefCounted
## What one business in data/businesses.json holds in this game: who runs it,
## what is on its shelves or in its store, and for each good it makes or deals
## in, today's price and stock. The rules are in systems/production.gd and
## systems/shipments.gd.

var id := ""
## The id of the person who runs it. Their purse is the business's money for now.
var keeper := ""
## Ingredients on hand, or a dealer's stored goods: good id -> how much (may be part of a unit).
var inputs: Dictionary[String, float] = {}
## The goods it makes or deals in: good id -> price and stock.
var goods: Dictionary[String, GoodState] = {}
## Shipped goods waiting at the quay: good id -> how much.
var afloat: Dictionary[String, float] = {}
## The day the next boat is due: good id -> day index.
var next_boat: Dictionary[String, int] = {}
## Bought and still being carried here: good id -> how much.
var coming: Dictionary = {}
## The last day it shopped for supplies at its shopping hour.
var restocked_day := -2


func to_dict() -> Dictionary:
	var goods_data := {}
	for good: String in goods:
		goods_data[good] = goods[good].to_dict()
	return {"keeper": keeper, "inputs": inputs.duplicate(), "goods": goods_data, "afloat": afloat.duplicate(), "next_boat": next_boat.duplicate(), "coming": coming.duplicate(), "restocked_day": restocked_day}


## The business as `entry` (businesses.json) describes it, with what `saved`
## holds. A good the save does not have starts empty at its normal price.
static func from_dict(entry: Dictionary, saved: Dictionary) -> BusinessState:
	var b := BusinessState.new()
	b.id = entry["id"]
	b.keeper = str(saved.get("keeper", entry["keeper"]))
	var held: Dictionary = saved.get("inputs", entry.get("starts_with", {}))
	for good: String in held:
		b.inputs[good] = float(held[good])
	var goods_data: Dictionary = saved.get("goods", {})
	for good: String in entry.get("makes", []) + entry.get("deals", []):
		b.goods[good] = GoodState.from_dict(goods_data.get(good, {}), int(Content.goods[good]["normal_price"]))
	var waiting: Dictionary = saved.get("afloat", {})
	for good: String in waiting:
		b.afloat[good] = float(waiting[good])
	var due: Dictionary = saved.get("next_boat", {})
	for good: String in due:
		b.next_boat[good] = int(due[good])
	var bought: Dictionary = saved.get("coming", {})
	for good: String in bought:
		b.coming[good] = float(bought[good])
	b.restocked_day = int(saved.get("restocked_day", -2))
	return b
