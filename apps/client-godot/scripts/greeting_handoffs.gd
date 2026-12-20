extends RefCounted
## A host assignment and a greeting are separate records. Tell the server
## who had the table when a coworker covered it. Reading these records never
## claims a task or changes who earned the tip.
var shift:=""
var server:=""
var waiting:={}
var pending:={}

func clear() -> void:
	waiting.clear()
	pending.clear()

func sync(s:Dictionary,player:String) -> void:
	var service:Dictionary=s.get("shift",{})
	var active:bool=player!="" and service.get("state")=="open" and service.get("serviceMode")=="open" and \
		s.get("presences",[]).any(func(p):return p.characterId==player and p.kind=="employee" and p.get("roleId")=="server")
	if not active:
		clear()
		return
	if shift!=service.id or server!=player:
		clear()
		shift=service.id
		server=player
	# First snapshot after login only establishes which visits are awaiting
	# their greeting. Never announce a prior greeter to a replacement server.
	var now:=int(s.serverTime)
	var next:={}
	var covered:={}
	var stand:Dictionary=s.get("hostStand",{})
	for row in stand.get("tables",[]):
		if row.get("serverId")!=player:continue
		var party:String=row.partyId
		if not row.get("greeterId"):
			next[party]=true
			continue
		if not waiting.has(party) and not pending.has(party):continue
		if row.greeterId==player or not row.get("greetedBy"):continue
		# The rotation retains its original assignment after a greeting.
		# Recheck the primary table if the manager has moved the section.
		var primary:String=row.tableLabel.get_slice("+",0)
		if stand.get("floorTables",[]).any(func(t):return t.get("partyId")==party and t.label==primary and t.get("serverId") and t.serverId!=player):
			continue
		covered[party]=row.greeterId
		if waiting.has(party):
			# A player action is a service notice. Never put invented dialogue
			# in someone else's mouth.
			var npc:bool=row.greeterId.begins_with("npc/")
			var table:=_table(row.tableLabel)
			pending[party]={"id":"greeting/"+party,"partyId":party,"greeter":row.greeterId,
				"speaker":row.greetedBy if npc else "Table service","until":now+30000,
				"text":"I greeted %s for you."%table if npc else "%s greeted %s for you."%[row.greetedBy,table]}
	waiting=next
	for party in pending.keys():
		if covered.get(party)!=pending[party].greeter or now>=pending[party].until:
			pending.erase(party)

func _table(label:String) -> String:
	var numbers:=label.trim_prefix("T").split("+T")
	if numbers.size()==1:return "Table "+numbers[0]
	return "Tables "+", ".join(numbers.slice(0,-1))+" and "+numbers[-1]
