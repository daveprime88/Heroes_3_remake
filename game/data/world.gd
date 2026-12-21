class_name World
extends RefCounted
## The adventure map, its objects and the story text.
##
## Map legend:
##   . grass   : meadow   T trees   F dense forest (blocked)   ^ cliffs (blocked)
##   ~ water (blocked)    = road    s sand    h house (blocked)   H Saltmere (blocked)
##   f starry fog: blocked until Mote the moth joins
##   b broken bridge: blocked until Bram mends it
##   m marsh: passable only with Odile, the marsh guide
##   w tide causeway: passable after the second lantern is lit

const ROWS := [
	"FFFFFFFFFFFFFF~FFFFFFFF^^^^^^^^^^~~~",
	"FTT...T.....TT~..T....T^^^.h..h.s~~~",
	"F.:..T..::...T~....==..^^^......s~~~",
	"F....TT......mmm...=...^^^.hh...s~~~",
	"F..T..T.......~...T=.T.^^^....h.s~~~",
	"FT.....::....T~T...=...^^^..=...s~~~",
	"F.hh..h.......~....=..:^^^..========",
	"F......:...h..~.:..=...^^^..=.h.s~~~",
	"F..:.T........~....=..T^~^..=...s~~~",
	"F..........T..~FF..=...~~~..=.h.s~~~",
	"F.H===========b=======.www===...s~~~",
	"F.h.......=...~FF.....T~~~..=...s~~~",
	"F...:.....=.T.~..:..T..^~^..=.h.s~~~",
	"F..T......=...~.T......^^^.h=...s~~~",
	"FFFFFFFFFfffFF~....:...^^^..====s~~~",
	"FFFT.....fff.F~..T.....^^^..=.h.s~~~",
	"FF.....h..=.hF~......T.^^^.h....s~~~",
	"FF.:......=..F~.:......^^^....:.s~~~",
	"FF..h...:.=..F~....T...^^^..h...s~~~",
	"FF.T.....h...F~T.......^^^......s~~~",
	"FF......T....F~..T...:.^^^..h...s~~~",
	"FFFFFFFFFFFFFF~FFFFFFFF^^^^^^^^^^~~~",
]

const WIDTH := 36
const HEIGHT := 22
const START := Vector2i(4, 10)
const TOWN := Vector2i(2, 10)

## Movement points needed to enter a tile. Missing keys are blocked.
const COST := {".": 3, ":": 3, "T": 5, "=": 2, "s": 3, "m": 4, "w": 3, "f": 3, "b": 2}

## Objects. `when` hides an object until a flag is set. `until` hides it once a flag is set.
## Guards and lanterns start a battle. A guard also attacks when the hero stops next to it.
const OBJECTS := [
	{"id": "town", "type": "town", "pos": Vector2i(2, 10)},
	{"id": "candle_steps", "type": "candle", "pos": Vector2i(6, 7), "memory": "memory_arden"},
	{"id": "prints_a", "type": "prints", "pos": Vector2i(6, 5)},
	{"id": "prints_b", "type": "prints", "pos": Vector2i(7, 4)},
	{"id": "prints_c", "type": "prints", "pos": Vector2i(8, 3)},
	{"id": "glade_wisps", "type": "guard", "pos": Vector2i(9, 2), "label": "A few fog wisps",
		"army": [{"type": "fog_wisp", "count": 6}, {"type": "fog_wisp", "count": 5}], "obstacles": 3},
	{"id": "moth", "type": "moth", "pos": Vector2i(9, 1), "until": "moth"},
	{"id": "chest_crossroads", "type": "chest", "pos": Vector2i(4, 13)},
	{"id": "gold_north", "type": "gold", "pos": Vector2i(12, 2), "amount": 500},
	{"id": "gold_west", "type": "gold", "pos": Vector2i(2, 4), "amount": 300},
	{"id": "scholar_road", "type": "scholar", "pos": Vector2i(12, 7), "skills": ["logistics", "fortune"]},
	{"id": "post_road", "type": "waypoint", "pos": Vector2i(9, 9)},
	{"id": "lantern_market", "type": "lantern", "pos": Vector2i(10, 19), "lantern": 1, "label": "The market lantern",
		"army": [{"type": "fog_wisp", "count": 12}, {"type": "coal_sprite", "count": 6}, {"type": "dusk_moth", "count": 4}],
		"bonus": {"atk": 0, "def": 0}, "obstacles": 4},
	{"id": "gold_market", "type": "gold", "pos": Vector2i(3, 17), "amount": 400},
	{"id": "well_market", "type": "well", "pos": Vector2i(5, 19)},
	{"id": "bram", "type": "recruit", "pos": Vector2i(7, 18), "companion": "bram", "when": "lantern1", "until": "companion"},
	{"id": "odile", "type": "recruit", "pos": Vector2i(12, 18), "companion": "odile", "when": "lantern1", "until": "companion"},

	{"id": "bridge", "type": "bridge", "pos": Vector2i(14, 10), "until": "bridge_mended"},
	{"id": "marsh_sign", "type": "sign", "pos": Vector2i(12, 4), "text": "sign_marsh"},
	{"id": "bridge_sentries", "type": "guard", "pos": Vector2i(16, 10), "label": "Reed drake sentries",
		"army": [{"type": "reed_drake", "count": 3}, {"type": "fog_wisp", "count": 8}], "obstacles": 4},
	{"id": "gold_mill", "type": "gold", "pos": Vector2i(16, 6), "amount": 600},
	{"id": "mill_drakes", "type": "guard", "pos": Vector2i(20, 4), "label": "Drakes on the mill road",
		"army": [{"type": "reed_drake", "count": 2}, {"type": "coal_sprite", "count": 5}], "obstacles": 4},
	{"id": "lantern_mill", "type": "lantern", "pos": Vector2i(21, 2), "lantern": 2, "label": "The mill lantern",
		"army": [{"type": "reed_drake", "count": 4}, {"type": "coal_sprite", "count": 8}, {"type": "dusk_moth", "count": 6}],
		"bonus": {"atk": 1, "def": 1}, "obstacles": 5},
	{"id": "post_mill", "type": "waypoint", "pos": Vector2i(21, 9)},
	{"id": "mine_salt", "type": "mine", "pos": Vector2i(17, 16), "income": 200},
	{"id": "shrine_star", "type": "shrine", "pos": Vector2i(18, 13), "spell": "haste"},
	{"id": "moth_guard", "type": "guard", "pos": Vector2i(20, 18), "label": "Hungry dusk moths",
		"army": [{"type": "dusk_moth", "count": 9}], "obstacles": 3},
	{"id": "relic_cloak", "type": "artifact", "pos": Vector2i(21, 19), "artifact": "cloak"},
	{"id": "tide_sign", "type": "sign", "pos": Vector2i(22, 9), "text": "sign_tide"},

	{"id": "candle_pell", "type": "candle", "pos": Vector2i(29, 4), "memory": "memory_pell"},
	{"id": "candle_morrow", "type": "candle", "pos": Vector2i(29, 9), "memory": "memory_morrow"},
	{"id": "candle_quill", "type": "candle", "pos": Vector2i(29, 12), "memory": "memory_quill"},
	{"id": "harbour_storm", "type": "guard", "pos": Vector2i(28, 12), "label": "A squall in the street",
		"army": [{"type": "storm_spirit", "count": 2}, {"type": "fog_wisp", "count": 10}], "obstacles": 4},
	{"id": "post_harbour", "type": "waypoint", "pos": Vector2i(27, 11)},
	{"id": "ferryman", "type": "ferryman", "pos": Vector2i(32, 15)},
	{"id": "scholar_harbour", "type": "scholar", "pos": Vector2i(30, 2), "skills": ["leadership", "archery"]},
	{"id": "relic_lamp", "type": "artifact", "pos": Vector2i(27, 17), "artifact": "lamp"},
	{"id": "gold_harbour", "type": "gold", "pos": Vector2i(30, 19), "amount": 600},
	{"id": "lantern_breakwater", "type": "lantern", "pos": Vector2i(35, 6), "lantern": 3, "label": "The breakwater lantern",
		"when": "ferryman", "protect": "moth_swarm",
		"army": [{"type": "storm_spirit", "count": 3}, {"type": "coal_sprite", "count": 10}, {"type": "dusk_moth", "count": 6}, {"type": "fog_wisp", "count": 12}],
		"bonus": {"atk": 1, "def": 1}, "obstacles": 3},
]

const PEOPLE := {
	"hester": {"name": "Hester, the steward", "color": Color(0.85, 0.62, 0.42)},
	"mote": {"name": "Mote", "color": Color(0.62, 0.84, 1.0)},
	"bram": {"name": "Bram, millwright", "color": Color(0.78, 0.55, 0.33)},
	"odile": {"name": "Odile, marsh guide", "color": Color(0.45, 0.72, 0.52)},
	"callum": {"name": "Old Callum, ferryman", "color": Color(0.55, 0.6, 0.78)},
	"memory": {"name": "A memory in the flame", "color": Color(0.6, 0.8, 1.0)},
	"narrator": {"name": "", "color": Color(0.9, 0.85, 0.7)},
	"hero": {"name": "{hero}", "color": Color(0.95, 0.8, 0.45)},
}

## Story pages. `{hero}` becomes the hero's name. A page with `choices` waits for a
## choice. Each choice names an effect that Game.apply_effect() carries out.
const STORY := {
	"intro": [
		{"who": "narrator", "text": "Saltmere has three harbour lanterns. For as long as anyone remembers, they have burned every night. A month ago, all three went dark."},
		{"who": "narrator", "text": "Since then, every morning, someone leaves a lit candle on the steps of a different empty house. The flame is cold and blue."},
		{"who": "hester", "text": "{hero}! Thank the tide you're back. Half the town blames Old Callum, the ferryman. He won't leave his boat, and he won't explain."},
		{"who": "hester", "text": "I'll keep the town running while you're out. I build and recruit on my own each day, and I never touch the reserve. Change my plan any time from the Town button."},
		{"who": "hester", "text": "This morning's candle is on the steps of the Arden house, just north of the road. Someone left wax prints in the frost. Will you look?"},
	],
	"memory_arden": [
		{"who": "narrator", "text": "The candle burns blue on the empty steps. Fresh wax prints lead north, toward the starry glade."},
		{"who": "memory", "text": "Glimmer stirs the flame. You see a girl in a yellow coat at a ferry rail. She waves at this house as the water rises around the town."},
		{"who": "hero", "text": "The Ardens left in the great flood. That was eight years ago. Why would anyone light a candle for them now?"},
	],
	"memory_pell": [
		{"who": "memory", "text": "The flame shows a fisherman packing nets into a crate marked PELL. He says: 'We'll come home when the harbour is safe.'"},
	],
	"memory_morrow": [
		{"who": "memory", "text": "The flame shows two old sisters on a deck. They share one coat and count the lanterns on the shore: one, two, three."},
	],
	"memory_quill": [
		{"who": "memory", "text": "The flame shows a boy writing a letter: 'Dear Saltmere, we sail home at midwinter. Leave the lights on.'"},
	],
	"candle_plain": [
		{"who": "narrator", "text": "A blue candle burns on the steps. Its flame flickers as if it remembers something."},
	],
	"moth": [
		{"who": "narrator", "text": "In the glade, a moth the size of a sparrow sits on a stone. Its wings glow with the same cold blue as the candles."},
		{"who": "mote", "text": "You carry a candle flame. Good. I am Mote. I eat old memories, the ones nobody needs. In return I give light."},
		{"who": "mote", "text": "The starry fog has buried the old market road. My glow can open it. The market lantern is at the end of the road. Light it and the market wakes up."},
		{"who": "narrator", "text": "Mote settles on your shoulder. South of the town, the starry fog thins and shows a road."},
	],
	"lantern1_before": [
		{"who": "mote", "text": "The fog keeper's creatures circle the market lantern. They feed on the dark. Drive them off, and I'll give the flame back."},
	],
	"lantern1_after": [
		{"who": "narrator", "text": "Mote touches the wick. The market lantern blazes gold, and stalls fold open under it. People step out of their doorways, blinking."},
		{"who": "mote", "text": "There. One flame back. But I didn't take it. Moths like me carried the flames out to sea. Somebody asked us to."},
		{"who": "hester", "text": "The market is open again! That means more gold every day. Two travellers came in with the traders. Both say they can help you reach the mill."},
	],
	"bram": [
		{"who": "bram", "text": "Bram, millwright. The bridge east of town lost its middle planks in the last storm. Give me an afternoon and I'll mend it."},
		{"who": "bram", "text": "There are drakes past the bridge, mind. You'll have to fight through. I'll keep the army's shields in good repair while you do."},
		{"who": "narrator", "text": "Choose a companion for the road to the mill. The other traveller stays in town.", "choices": [
			{"text": "Travel with Bram (mend the bridge, fight the sentries, +1 defence)", "effect": "recruit_bram"},
			{"text": "Not yet", "effect": ""},
		]},
	],
	"odile": [
		{"who": "odile", "text": "Odile. I grew up in the marsh north of the river. There is a path the drakes don't watch. Wet boots, no fight."},
		{"who": "odile", "text": "I know the short ways, too. With me, your army walks farther each day."},
		{"who": "narrator", "text": "Choose a companion for the road to the mill. The other traveller stays in town.", "choices": [
			{"text": "Travel with Odile (cross the marsh, skip the sentries, +8 movement)", "effect": "recruit_odile"},
			{"text": "Not yet", "effect": ""},
		]},
	],
	"bridge_broken": [
		{"who": "narrator", "text": "The bridge has lost its middle planks. The river runs fast below. A millwright could mend it."},
	],
	"bridge_mend": [
		{"who": "bram", "text": "Hold this. And this. There! She'll take a cart and a whole army now."},
	],
	"sign_marsh": [
		{"who": "narrator", "text": "A weathered sign: MARSH PATH. NOT WITHOUT A GUIDE."},
	],
	"sign_tide": [
		{"who": "narrator", "text": "A stone marker by the inlet reads: THE TIDE ROAD SLEEPS UNTIL THE MILL LIGHT WAKES IT."},
	],
	"lantern2_before": [
		{"who": "mote", "text": "The mill lantern is close. Drakes nest around it now. They don't like light."},
	],
	"lantern2_after": [
		{"who": "narrator", "text": "The mill lantern catches. Its beam swings east and falls on the inlet. Under the water, a line of stones rises: the tide road."},
		{"who": "narrator", "text": "In the lantern room, a ledger lies open. It is a passenger list from the flood ferry, in Old Callum's hand."},
		{"who": "hero", "text": "Arden. Pell. Morrow. Quill. These are the houses with the candles. Every family on this list left Saltmere on Callum's ferry."},
		{"who": "mote", "text": "And every one of them is coming home. Go to the harbour. Ask Callum."},
	],
	"ferryman": [
		{"who": "callum", "text": "So you found the list. Aye, the candles are mine. One for each family due home tonight. I wanted their houses to know them."},
		{"who": "callum", "text": "The boats left the far shore three days ago. Then the storm spirits came and the fog with them. No captain can find this harbour in fog like that."},
		{"who": "callum", "text": "So I asked the moths. They carried the lantern flames out over the water to guide the boats in. I couldn't tell the town. They'd have said I stole the lights."},
		{"who": "mote", "text": "We are tired, {hero}. The storm spirits are at the breakwater, snapping at us. Defend us there, and we'll bring the last flame home."},
	],
	"lantern3_before": [
		{"who": "narrator", "text": "The breakwater shakes. Storm spirits wheel over the moths that carry the last flame. Keep the Lantern Moths alive."},
	],
	"lantern3_after": [
		{"who": "narrator", "text": "The last storm spirit breaks apart into rain. The moths settle on the breakwater lantern, and it lights."},
		{"who": "mote", "text": "One more choice, {hero}. We can stay in the lantern and make it a beacon that never goes out. Or we can fly out as a flotilla of little lights to lead every boat in."},
		{"who": "narrator", "text": "How should the harbour keep its light?", "choices": [
			{"text": "A permanent beacon on the breakwater", "effect": "ending_beacon"},
			{"text": "A travelling flotilla of moth lights", "effect": "ending_flotilla"},
		]},
	],
	"ending_beacon": [
		{"who": "narrator", "text": "The beacon blazes white and gold. Far out in the fog, a ship's bell answers. Then another. Then a dozen."},
		{"who": "narrator", "text": "One by one, the boats come home along the beam. The Ardens, the Pells, the Morrow sisters, young Quill with his letter. Each candle on each step burns gold."},
	],
	"ending_flotilla": [
		{"who": "narrator", "text": "The moths lift off the breakwater and scatter over the water: a hundred little lights. Each one finds a boat and leads it in."},
		{"who": "narrator", "text": "The Ardens, the Pells, the Morrow sisters, young Quill with his letter. They step onto the quay, and the candles on their steps turn gold."},
	],
	"ending_common": [
		{"who": "callum", "text": "Eight years. Eight years I kept that list. Thank you, {hero}."},
		{"who": "hester", "text": "I'll have the inn open all night. Saltmere has guests."},
		{"who": "companion", "text": ""},
		{"who": "mote", "text": "I'll keep the old memories safe. Come and find me when you have new ones."},
	],
	"companion_end_bram": [
		{"who": "bram", "text": "Bridge held, didn't it? I'll start on the quay next. There'll be a lot of boats to tie up."},
	],
	"companion_end_odile": [
		{"who": "odile", "text": "The marsh path will need a lantern too, now. I'll carry one out tomorrow."},
	],
	"chest": [
		{"who": "narrator", "text": "An old harbour chest, half sunk in the frost. Inside are a purse of gold and a lamplighter's journal full of star charts.", "choices": [
			{"text": "Take the gold: Hester repairs the Seaside Inn now (+1 morale) and you keep 300 gold.", "effect": "chest_gold"},
			{"text": "Read the journal: +120 experience. That is enough for a level now, and a new spell sooner.", "effect": "chest_xp"},
		]},
	],
	"well": [
		{"who": "narrator", "text": "The market well is cold and clear. Drinking from it restores the hero's mana. It refills each day."},
	],
	"well_dry": [
		{"who": "narrator", "text": "The well is still settling. Come back tomorrow."},
	],
	"mine": [
		{"who": "narrator", "text": "An old salt mine. The miners cheer when they see the lantern light on your banner. They'll send Saltmere 200 gold each day."},
	],
	"waypoint": [
		{"who": "narrator", "text": "A signal post with a horn. Hester can send troops from the garrison here."},
	],
	"shrine": [
		{"who": "narrator", "text": "A circle of standing stones hums with wind. Words carved in the stones teach a spell: Tailwind."},
	],
	"town_far": [
		{"who": "hester", "text": "You'll need to walk back to Saltmere for that."},
	],
	"defeat_hint_glade_wisps": [
		{"who": "mote", "text": "Wisps are frail. Let the Briar Scouts shoot first, and keep the Quay Guards in front."},
	],
	"defeat_hint_default": [
		{"who": "hester", "text": "No shame in falling back. Try calling reinforcements at a signal post, or cast Glimmer before your strongest stack attacks."},
	],
}

static func tile(p: Vector2i) -> String:
	if p.x < 0 or p.y < 0 or p.x >= WIDTH or p.y >= HEIGHT:
		return "F"
	return ROWS[p.y][p.x]

static func object_by_id(id: String) -> Dictionary:
	for o in OBJECTS:
		if o["id"] == id:
			return o
	return {}
