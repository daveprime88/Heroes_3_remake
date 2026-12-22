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
## A page is shown only if each condition on it holds:
##   "class": the hero class   "with": the companion   "guess": the ledger guess
##   "if": a flag that is set   "unless": a flag that is not set
## Use World.pages() to read a story. It applies the conditions and adds the
## pages that depend on the save: the offer to light a family's hearth, Hester's
## list of cold hearths after Callum's story, and the chest's choices.
const STORY := {
	"intro": [
		{"who": "narrator", "text": "Saltmere has three harbour lanterns. For as long as anyone remembers, they burned every night. A month ago, all three went dark."},
		{"who": "narrator", "text": "Since then, every morning, a lit candle appears on the steps of a different empty house. The flame is cold and blue."},
		{"who": "hester", "text": "{hero}! Thank the tide you're back. Half the town blames Old Callum, the ferryman. He won't leave his boat, and he won't explain."},
		{"who": "hero", "class": "guardian", "text": "The night the flood came, I stood at Callum's ferry rail and counted every family aboard. I've waited eight years to count them home."},
		{"who": "hero", "class": "spellcaster", "text": "I lit those lanterns every dusk for eleven years. Lanterns don't just go out, Hester. Not all three at once."},
		{"who": "hester", "text": "I’ll collect the rents. You decide what to build and who to hire. If you want a hand, open Town and give me orders for the morning."},
		{"who": "hester", "text": "This morning's candle is on the Arden steps, just north of the road. Someone left wax prints in the frost. Will you look?"},
	],
	"memory_arden": [
		{"who": "narrator", "unless": "moth", "text": "The candle burns blue on the empty steps. Fresh wax prints lead north, toward the starry glade."},
		{"who": "memory", "text": "Glimmer stirs the flame. A girl in a yellow coat stands at a ferry rail. She waves at this house as the water rises around the town."},
		{"who": "hero", "class": "guardian", "text": "Maisie Arden. I lifted her aboard myself. Why would anyone light a candle for her house now?"},
		{"who": "hero", "class": "spellcaster", "text": "The Ardens left in the great flood, eight years ago. Why would anyone light a candle for them now?"},
	],
	"memory_pell": [
		{"who": "memory", "text": "The flame shows a fisherman packing nets into a crate marked PELL. He says: 'We'll come home when the harbour is safe.'"},
	],
	"memory_morrow": [
		{"who": "memory", "text": "The flame shows two old sisters on a deck. They share one coat and count the lanterns on the shore: one, two, three."},
	],
	"memory_quill": [
		{"who": "memory", "text": "The flame shows a boy writing a letter: 'Dear Saltmere, we'll sail home at midwinter. Leave the lights on.'"},
	],
	"candle_plain": [
		{"who": "narrator", "text": "A blue candle burns on the steps. Its flame flickers as if it remembers something."},
	],
	"moth": [
		{"who": "narrator", "text": "In the glade, a moth the size of a sparrow sits on a stone. Its wings glow with the same cold blue as the candles."},
		{"who": "mote", "text": "You carry a candle flame. Good. I am Mote. I keep the memories that would otherwise fade, and I turn them into light."},
		{"who": "mote", "text": "A month ago, my sisters and I carried the lantern flames out over the sea. Somebody asked us to. I can't remember who."},
		{"who": "hero", "text": "How do you forget a thing like that?"},
		{"who": "mote", "text": "A flame has to burn something. Far out over the water, I burned the memory of the one who asked. I kept only this: their hand was warm."},
		{"who": "mote", "text": "The starry fog has buried the old market road. My glow can open it. Light the market lantern at the end of the road, and the market wakes up."},
		{"who": "narrator", "text": "Mote settles on your shoulder. South of the town, the starry fog thins and shows a road."},
	],
	"lantern1_before": [
		{"who": "mote", "text": "Fog creatures circle the market lantern. A dark lamp draws them in. Drive them off, and I can call its flame home."},
	],
	"lantern1_after": [
		{"who": "narrator", "text": "Mote touches the wick. The market lantern blazes gold, and the stalls fold open under it. People step out of their doorways, blinking."},
		{"who": "hero", "class": "spellcaster", "text": "The oil is full and the wick is trimmed, just as I left it. Nobody broke this lantern. Someone lifted the flame out, gently."},
		{"who": "hero", "class": "guardian", "text": "That's one light the boats can see again. Two to go."},
		{"who": "mote", "text": "One flame home. My sisters still carry the other two, far out over the water."},
		{"who": "hester", "text": "The market is open again! That means more gold every day. Two travellers came in with the traders. Both say they can get you to the mill."},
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
		{"who": "odile", "text": "Odile. I grew up in the marsh north of the river. There's a path the drakes don't watch. Wet boots, no fight."},
		{"who": "odile", "text": "I know the short ways, too. With me, your army walks farther each day."},
		{"who": "narrator", "text": "Choose a companion for the road to the mill. The other traveller stays in town.", "choices": [
			{"text": "Travel with Odile (cross the marsh, skip the sentries, +8 movement: 4 more road tiles a day)", "effect": "recruit_odile"},
			{"text": "Not yet", "effect": ""},
		]},
	],
	"bridge_broken": [
		{"who": "narrator", "unless": "companion", "text": "The bridge has lost its middle planks. The river runs fast below. A millwright could mend it."},
		{"who": "odile", "with": "odile", "text": "Leave the bridge. My path through the marsh is north of here, and the drakes don't watch it."},
	],
	"bridge_mend": [
		{"who": "bram", "text": "Hold this. And this. There! She'll take a cart and a whole army now."},
		{"who": "bram", "text": "My father built this bridge. I wasn't going to let one storm have it."},
	],
	"sign_marsh": [
		{"who": "narrator", "text": "A weathered sign: MARSH PATH. NOT WITHOUT A GUIDE."},
		{"who": "odile", "with": "odile", "text": "That sign's older than me. Step where I step, and keep the army close. The reeds hide the deep pools."},
	],
	"sign_tide": [
		{"who": "narrator", "text": "A stone marker by the inlet reads: THE TIDE ROAD SLEEPS UNTIL THE MILL LIGHT WAKES IT."},
	],
	"lantern2_before": [
		{"who": "bram", "with": "bram", "text": "The bridge held under the whole army. Told you it would."},
		{"who": "odile", "with": "odile", "text": "Wet boots, as promised. And not one drake on the whole marsh crossing."},
		{"who": "mote", "text": "The mill lantern is close. Drakes nest around it now. They don't like light."},
	],
	"lantern2_after": [
		{"who": "narrator", "text": "The mill lantern catches. Its beam swings east and falls on the inlet. Under the water, a line of stones rises: the tide road."},
		{"who": "narrator", "text": "In the lantern room, a ledger lies open: the passenger list from the flood ferry. A brass Tide Compass marks the page."},
		{"who": "hero", "class": "guardian", "text": "This is my tally from the flood night. Arden. Pell. Morrow. Quill. Every house with a candle is on it."},
		{"who": "hero", "class": "spellcaster", "text": "Arden. Pell. Morrow. Quill. Every house with a candle is on this list. They all left on the flood ferry."},
		{"who": "bram", "with": "bram", "text": "Somebody kept this dry for eight years. That's not a thief's work. That's care."},
		{"who": "odile", "with": "odile", "text": "The ink on the last page is fresh. Someone still writes in it."},
		{"who": "narrator", "text": "You take the Tide Compass. It gives +1 luck and +8 movement each day."},
		{"who": "mote", "text": "These names feel warm. I think my sisters carried the flames out for them."},
		{"who": "narrator", "text": "Who do you think leaves the candles?", "choices": [
			{"text": "Old Callum. He rowed every one of them out.", "effect": "guess_callum"},
			{"text": "Hester. She knows every house in town.", "effect": "guess_hester"},
			{"text": "The families. Someone has come home in secret.", "effect": "guess_families"},
		]},
	],
	"ferryman": [
		{"who": "callum", "guess": "callum", "text": "You've worked it out, then. Aye, the candles are mine."},
		{"who": "callum", "guess": "hester", "text": "Hester? She'd have tied a ribbon on each one. No. The candles are mine."},
		{"who": "callum", "guess": "families", "text": "I wish they were home to do it. No. The candles are mine."},
		{"who": "callum", "guess": "", "text": "So you found the list. Aye, the candles are mine."},
		{"who": "callum", "text": "One for each family on its way home. I wanted their houses to know them."},
		{"who": "callum", "text": "The boats set out from the far shore at first frost. Then the storm spirits came, and the fog with them. No captain can find this harbour in fog like that."},
		{"who": "callum", "text": "So I walked up to the glade and asked the moths to carry the lantern flames out to the boats. I couldn't tell the town. They'd have said I stole the lights."},
		{"who": "callum", "text": "One of them sat on my hand before it flew. It was you, little one."},
		{"who": "mote", "text": "A warm hand. So it was you. I spent the memory to light the way, but I kept the warmth."},
		{"who": "hero", "class": "guardian", "text": "You kept my tally all these years, Callum. Let's finish the count."},
		{"who": "hero", "class": "spellcaster", "text": "You could have asked me. I'd have climbed up and handed you the flames myself."},
		{"who": "bram", "with": "bram", "text": "Next time, ask for help, Callum. I'd have built you a bigger boat."},
		{"who": "odile", "with": "odile", "text": "You crossed the marsh at night to reach that glade? You're braver than you look, old man."},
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
		{"who": "narrator", "text": "One by one, the boats come home along the beam. On every step, the blue candle turns gold."},
	],
	"ending_flotilla": [
		{"who": "narrator", "text": "The moths lift off the breakwater and scatter over the water: a hundred little lights. Each one finds a boat and leads it in."},
		{"who": "narrator", "text": "The families step onto the quay. On every step, the blue candle turns gold."},
	],
	"ending_common": [
		{"who": "callum", "text": "Eight years. Eight years I kept that list. Thank you, {hero}."},
		{"who": "hester", "text": "I'll have the inn open all night. Saltmere has guests."},
		{"who": "bram", "with": "bram", "text": "Bridge held, didn't it? I'll start on the quay next. There'll be a lot of boats to tie up."},
		{"who": "odile", "with": "odile", "text": "The marsh path will need a lantern too, now. I'll carry one out tomorrow."},
		{"who": "hero", "class": "guardian", "text": "Arden. Pell. Morrow. Quill. Every family I counted out, I've counted home."},
		{"who": "hero", "class": "spellcaster", "text": "Tomorrow at dusk I'll climb up and light the lanterns again. This time I know who they're for."},
		{"who": "mote", "text": "I'll keep the old memories safe. Come and find me when you have new ones."},
	],
	"chest": [
		{"who": "narrator", "text": "An old harbour chest, half sunk in the frost. Inside are a purse of gold and a lamplighter's journal full of star charts."},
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

## What Hester charges to light the hearth in one family's house.
const HOME_COST := 300

## The chest's purse. When the Seaside Inn is still a ruin, Hester spends the
## inn's cost from it and the hero keeps CHEST_GOLD.
const CHEST_GOLD := 300
const CHEST_XP := 120

## Set once the player answers Hester's list of cold hearths, by paying or not.
const HEARTHS_FLAG := "hearths_answered"

## The families behind each candle, in the order Hester lights their hearths.
## Each family has one homecoming line: `ready` if Hester lit the hearth, `seen`
## if the hero saw the family's memory, and `arrive` otherwise.
const FAMILIES := {
	"candle_steps": {"house": "Arden",
		"arrive": "Maisie Arden runs up the quay in her yellow coat and into her gran's arms.",
		"seen": "Maisie Arden runs up the quay in her yellow coat, into her gran's arms. She waves at her own front door, and this time {hero} waves back.",
		"ready": "Maisie Arden runs up the quay in her yellow coat, into her gran's arms, then up her own steps. The hearth is lit. She stops in the doorway and laughs."},
	"candle_pell": {"house": "Pell",
		"arrive": "Old Pell carries his crate of nets up the quay. He watches the water a long while before he sets it down.",
		"seen": "Old Pell sets down his crate of nets. {hero} gives him back his own words: 'Harbour's safe.' He grins. 'Then we're home.'",
		"ready": "The Pells find a fire in the grate and hooks waiting for their nets. 'Harbour's safe,' says old Pell. 'So we're home.'"},
	"candle_morrow": {"house": "Morrow",
		"arrive": "The Morrow sisters step off arm in arm, sharing one coat, and count the lanterns under their breath: one, two, three.",
		"seen": "The Morrow sisters share their one coat on the quay and count the lanterns. {hero} counts along with them: one, two, three.",
		"ready": "The Morrow sisters find two chairs by a warm stove, and a second coat on the hook."},
	"candle_quill": {"house": "Quill",
		"arrive": "Young Quill jumps onto the quay before his boat is tied and stares up at the lights.",
		"seen": "{hero} tells young Quill that Saltmere got his letter. He looks up at the harbour. 'You left the lights on,' he says.",
		"ready": "Young Quill finds a fire in the hearth and every light in the house on. 'They left the lights on,' he whispers."},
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

## The pages of a story for the current save, with each page's conditions
## applied. "ending" is the whole homecoming. A candle memory ends with the
## offer to light that family's hearth. Callum's story ends with Hester's list
## of cold hearths, and the chest ends with choices that fit the save.
## Returns [] for an unknown key.
static func pages(key: String, state: Dictionary) -> Array:
	if key == "ending":
		return ending_pages(state)
	if not STORY.has(key):
		return []
	var out := []
	for p in STORY[key]:
		if _page_shown(p, state):
			out.append(p)
	for o in OBJECTS:
		if o["type"] == "candle" and o["memory"] == key:
			out.append(home_page(o["id"], state))
	if key == "ferryman":
		var offer := hearths_page(state)
		if not offer.is_empty():
			out.append(offer)
	if key == "chest" and not out.is_empty():
		out[-1] = out[-1].merged({"choices": chest_choices(state)}, true)
	return out

static func has_story(key: String) -> bool:
	return key == "ending" or STORY.has(key)

static func _page_shown(p: Dictionary, state: Dictionary) -> bool:
	var flags: Dictionary = state.get("flags", {})
	if p.has("class") and p["class"] != state.get("hero", {}).get("class", ""):
		return false
	if p.has("with") and p["with"] != state.get("companion", ""):
		return false
	if p.has("guess") and p["guess"] != state.get("guess", ""):
		return false
	if p.has("if") and not flags.get(p["if"], false):
		return false
	if p.has("unless") and flags.get(p["unless"], false):
		return false
	return true

static func _home_ready(candle_id: String, state: Dictionary) -> bool:
	var homes = state.get("homes", {})
	if typeof(homes) != TYPE_DICTIONARY or not homes.get(candle_id, false):
		return false
	return true

const _COUNT_WORDS := ["no", "one", "two", "three", "four"]

## "Arden", "Arden and Pell", "Arden, Pell and Morrow".
static func _house_list(ids: Array) -> String:
	var names := []
	for id in ids:
		names.append(FAMILIES[id]["house"])
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " and " + names[-1]

## What a purchase leaves, and whether it reaches into the town's reserve.
## Hester's own building and hiring never spend the reserve, but a story
## purchase that the player picks may.
static func _gold_left(state: Dictionary, cost: int) -> String:
	var left := int(state.get("gold", 0)) - cost
	var reserve := int(state.get("town", {}).get("reserve", 0))
	if left < reserve:
		return "leaves %d gold, below your %d reserve" % [left, reserve]
	return "leaves %d gold" % left

## The last page of a candle memory: Hester can light the family's hearth for
## HOME_COST gold. The offer comes back each time the memory is seen, until
## the hearth is lit. Until Callum's story, nobody knows the family is coming
## back, so the offer is only in case they ever do.
static func home_page(candle_id: String, state: Dictionary) -> Dictionary:
	var house: String = FAMILIES[candle_id]["house"]
	var told: bool = state.get("flags", {}).get("ferryman", false)
	if _home_ready(candle_id, state):
		if told:
			return {"who": "narrator", "text": "Hester's people have aired the %s house and lit the hearth. It's ready for the family." % house}
		return {"who": "narrator", "text": "A fire burns in the %s hearth, in case anyone ever comes back." % house}
	var offer := "Hester could light a hearth in the empty %s house, in case anyone ever comes back. It costs %d gold." % [house, HOME_COST]
	if told:
		offer = "Hester can ready the %s house before the family comes home: air the rooms, light the hearth. It costs %d gold." % [house, HOME_COST]
	var gold := int(state.get("gold", 0))
	if gold < HOME_COST:
		return {"who": "narrator", "text": offer + " You have %d gold. Come back any time." % gold}
	return {"who": "narrator", "text": offer, "choices": [
		{"text": "Send word to Hester (%d gold, %s)" % [HOME_COST, _gold_left(state, HOME_COST)], "effect": "home:" + candle_id},
		{"text": "Not now", "effect": ""},
	]}

## Hearths that Hester has not lit, in FAMILIES order.
static func cold_hearths(state: Dictionary) -> Array:
	var out := []
	for id in FAMILIES:
		if not _home_ready(id, state):
			out.append(id)
	return out

## Hester's one offer after Callum's story: light every cold hearth, or as many
## as the gold covers, in FAMILIES order. Returns {} once the player has
## answered, when every hearth is lit, or when the gold covers none.
static func hearths_page(state: Dictionary) -> Dictionary:
	var flags: Dictionary = state.get("flags", {})
	if not flags.get("ferryman", false) or flags.get(HEARTHS_FLAG, false):
		return {}
	var cold := cold_hearths(state)
	var lit := cold.slice(0, mini(cold.size(), int(state.get("gold", 0)) / HOME_COST))
	if lit.is_empty():
		return {}
	var cost: int = lit.size() * HOME_COST
	var one := cold.size() == 1
	var text := "Word reached me from the harbour. The %s %s still cold. I can light %s before the boats come in." % [
		_house_list(cold), "hearth is" if one else "hearths are", "it" if one else "them"]
	if lit.size() < cold.size():
		text += " Your gold covers %s." % _COUNT_WORDS[lit.size()]
	var what := "the %s %s" % [_house_list(lit), "hearth" if lit.size() == 1 else "hearths"]
	if lit.size() == cold.size() and lit.size() == 2:
		what = "both hearths"
	elif lit.size() == cold.size() and lit.size() > 2:
		what = "all %s hearths" % _COUNT_WORDS[lit.size()]
	return {"who": "hester", "text": text, "choices": [
		{"text": "Light %s (%d gold, %s)" % [what, cost, _gold_left(state, cost)], "effect": "hearths:" + ",".join(lit)},
		{"text": "Not now. I'll see to each house at its candle.", "effect": "hearths_later"},
	]}

## The chest's two choices. Each one says what it gives in this save: the inn
## may already stand, and a late find may not reach the next level.
static func chest_choices(state: Dictionary) -> Array:
	var gold := "Take the gold: Hester repairs the Seaside Inn now (+1 morale) and you keep %d gold." % CHEST_GOLD
	if state.get("town", {}).get("built", {}).has("inn"):
		gold = "Take the gold: the Seaside Inn already stands, so you keep all %d gold." % (CHEST_GOLD + int(Town.BUILDINGS["inn"]["cost"]))
	var xp := int(state.get("hero", {}).get("xp", 0))
	var need := Progression.xp_to_next(xp)
	var read := "Read the journal: +%d experience." % CHEST_XP
	if need > 0 and need <= CHEST_XP:
		read += " That is enough for a level now."
	elif need > CHEST_XP:
		read += " The next level needs %d more after that." % (need - CHEST_XP)
	return [{"text": gold, "effect": "chest_gold"}, {"text": read, "effect": "chest_xp"}]

## One line for each family. What the hero did for a family changes its line.
static func homecoming_pages(state: Dictionary) -> Array:
	var out := []
	for id in FAMILIES:
		var line: String = FAMILIES[id]["arrive"]
		if _home_ready(id, state):
			line = FAMILIES[id]["ready"]
		elif state.get("flags", {}).get("memory_" + id, false):
			line = FAMILIES[id]["seen"]
		out.append({"who": "narrator", "text": line})
	return out

static func ending_pages(state: Dictionary) -> Array:
	var out := []
	var e: String = state.get("ending", "")
	if e != "":
		out += pages("ending_" + e, state)
	out += homecoming_pages(state)
	out += pages("ending_common", state)
	return out
