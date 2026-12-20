extends RefCounted
## Quotes are server-provided. Both routes show the same fixed payment terms.
const UI=preload("res://scripts/atlas_ui.gd")

static func schedule(terms:Dictionary) -> String:
	var regular:=int(terms.months)-1
	return "%s down. The 8%% fee on %s borrowed is %s. Fixed total %s.\n%d monthly payments of %s and a final %s. Due monthly from next month at midnight New York time, on today's date or the last day of shorter months. A missed payment sells the home, clears the loan and stores your belongings."%[
		UI.money(terms.downCents),UI.money(terms.principalCents),UI.money(terms.feeCents),UI.money(terms.totalCents),
		regular,UI.money(terms.paymentCents),UI.money(terms.finalCents)]

static func apply(payload:Dictionary,item:Dictionary) -> void:
	payload.payment="loan"
	payload.loanTotalCents=item.terms.totalCents
