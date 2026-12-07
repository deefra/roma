class_name GoodState
extends RefCounted
## The state of one good where it is sold: today's price and how much there is.
## A stall's goods are in GameState.goods (systems/market.gd); a made good is in
## the business that makes it (core/business_state.gd).

## Today's price, in quarter-asses (systems/money.gd).
var price := 0
## What is on sale now (on the counter or the stall).
var stock := 0
## How much was made or brought in today in all.
var made := 0
## How much the stall wanted to stock today, before what the keeper could
## afford. Less than this was made when he was short of money.
var wanted := 0
## Made but still at the maker's, waiting to be carried to where it is sold.
var in_store := 0
## How many of today's deliveries (economy.json, bread, deliveries) have been made.
var deliveries_made := 0


func to_dict() -> Dictionary:
	return {"price": price, "stock": stock, "made": made, "wanted": wanted, "in_store": in_store, "deliveries_made": deliveries_made}


## True if the keeper could not afford all the goods he wanted today.
func is_short() -> bool:
	return made < wanted


static func from_dict(d: Dictionary, normal_price: int) -> GoodState:
	var g := GoodState.new()
	g.price = int(d.get("price", normal_price))
	g.stock = int(d.get("stock", 0))
	g.made = int(d.get("made", 0))
	g.wanted = int(d.get("wanted", g.made))
	g.in_store = int(d.get("in_store", 0))
	g.deliveries_made = int(d.get("deliveries_made", 0))
	return g
