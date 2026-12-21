# The Three Lanterns artwork

The built-in imagegen tool created the paintings. Each section records the prompt used for that image. The [Godot loader](../game/assets/art/art.gd) maps source pixels to individual characters.

## [harbour.png](../game/assets/art/harbour.png)

```text
Use case: illustration-story. Paint an original edge-to-edge landscape key art background for a warm, mysterious fantasy strategy game, The Three Lanterns. No words, no letters, no interface. Extra-wide panoramic 2.22:1 landscape composition for a horizontal phone. Painterly storybook realism, the jewel-like tiny narrative detail and deep colour of late-1990s painted fantasy strategy game box paintings, finely layered gouache and oil, atmospheric and tactile. View from a wooded slope looking down on a curved medieval seaside harbour at blue hour. On the RIGHT half a small village of crooked timber and stone houses, mossy russet shingle roofs, glowing apricot windows, a wooden mill wheel, a thin bell tower, and a tall distinctive copper-roofed lighthouse on a crag. One winding pier reaches out from the right. Three beautiful amber lights and their long gold reflections beckon through cool cerulean sea mist. Two tiny sailing boats in the inlet, distant layered fir-covered headlands, a few stars and a pale waxing crescent. A single beautiful small luminous blue silk moth on a foreground foxglove on the lower right to suggest a magical mystery. The left 42 percent must be a very quiet, dark teal silhouette of framing pine boughs and shadowy misty water with very little bright detail so an app can overlay its own title. Keep all important subjects in the middle 65% of image height, the top and bottom may be cropped. Compose confident readable silhouettes at small sizes. The town should feel like a real place to explore. No text, no UI, no frames, no people, no modern objects, no embedded logos, no signature.
```

## Creature sheet before transparency

This intermediate sheet still had a white surround. The next pass made the spaces between units transparent. Only the final sheet ships.

```text
Use case: stylized-concept. Create a production quality original 2D turn-based fantasy game SPRITE SHEET on a genuinely transparent alpha background. Horizontal 5:2 canvas. A strict grid with exactly FIVE equally spaced columns, TWO straight rows, TEN separate individual creatures total. No text, no borders, no box lines, no background, no shadows cast onto the ground or ground. Each entire figure and any equipment and wings must fit its one square cell with a transparent margin on every side. Give every creature a bold distinguishable silhouette and clean edged finish. The centres across each row are at 10%,30%,50%,70%,90% of total width, and row centres at 25% and 75% of total height. Full body with feet visible, poised ready for combat, a slightly elevated three-quarter side view in the style of hand-painted classic late-1990s fantasy strategy game miniatures, richly detailed but readable at small phone size, softened outline in dark ink, vibrant jewel colours and bronze highlights, a touch of magical realism, no pixelation.
Top row from left to right, each one facing RIGHT, your allies in teal, emerald and old gold: 1. a sturdy medieval human harbour guard in a bronze helmet carrying a navy kite shield with gold lantern device and upright spear. 2. A forest scout in green hood with a recurved bow nocked. 3. A small helmeted cavalry rider holding sword on a chestnut pony, teal caparison. 4. A squat massive walking bronze bell-shaped golem with two huge fists and glowing turquoise eyes. 5. One luminous ivory luna moth with golden wings and trailing tails.
Bottom row from left to right, facing LEFT, opponents in purple, rust and cold blue: 1. curled floating pale turquoise fog spirit with two bright round eyes and a curling whisp tail, no humanoid legs. 2. A mischievous little charcoal imp with orange ember hair brandishing a fireball. 3. A sinister purple hawkmoth with crimson eye-spots on spread wings. 4. Moss green lizard-like marsh dragon with frog feet and gold reed fins, low predatory stance. 5. Towering indigo storm elemental with muscular swirling upper body and white lightning crackling from both fists, a tornado for a lower body. Key constraints: exact 5 by 2 regular grid, no touching, blank transparent gutters. Precise, charming, painterly game art.
```

## [troops.png](../game/assets/art/troops.png)

```text
Use case: background-extraction. This is an existing game sprite sheet. Perform a precision alpha cutout of all ten individual creatures. Remove absolutely every pixel of the white background to actual transparency including the gutters and spaces between limbs. Cut cleanly around silhouettes. Keep everything inside the figures solid and opaque, preserving faces, pale highlights, wings, equipment, exact colours and all ten designs. No shadows, no white background, no haze, no checkerboard. Artwork only on fully invisible empty surround. Preserve the five-column, two-row layout with all figures. Preserve source aspect ratio and positions.
```

## [portraits.png](../game/assets/art/portraits.png)

```text
Use case: illustration-story. A single landscape image 3:2 aspect ratio containing six absolutely square edge-to-edge painted character portraits for a warm fantasy strategy game. Arrange exactly THREE equal columns and TWO equal rows. Full-bleed art, no gutters, no lines, no frames, no text or type or emblems, just six square paintings touching each other. Each portrait is a close, expressive central head-and-shoulders composition from just above hair to upper chest. All six are adults of the same maritime medieval town, authentic original individuals, unposed stories in their faces. Hand-painted oil and gouache with subtle canvas grain, believable expressive realistic anatomy and eyes, classic romantic fantasy realism like lovingly painted miniature RPG portraits in a late-1990s strategy game, jewel tones with honey rim light against moody blue shadow, crisp detail and bold silhouettes distinct at 96 pixels. No generic plastic dolls, no exaggerated features, no anime, no modern attire.
TOP LEFT: Wren, brave adult woman harbour captain, chestnut red braid, sea-green eyes, freckles, confident half smile, burnished engraved plate armour with teal cloak and brass star, a little salt spray, blue bay backdrop.
TOP MIDDLE: Thea, adult woman lamplighter star mage, brown skin, very dark curls, serene confident gaze, indigo hood embroidered with silver constellations and small moon pendant, faint warm light under her face from a lamp, starry evening.
TOP RIGHT: Hester, middle-aged plump bustling innkeeper woman in a russet blouse and white apron, grey curly hair in bun, rosy face, welcoming, golden inn window background.
BOTTOM LEFT: Bram, a sturdy middle-aged working millwright man, short sandy beard, rolled-up linen, worn brown leather apron, friendly, waterwheel in background.
BOTTOM MIDDLE: Odile, a thoughtful marsh guide woman of about 40 with tan skin, raven hair, willow green hood, heron feather and willow leaves, jade marsh behind.
BOTTOM RIGHT: Old Callum, elderly weathered ferryman with a full white beard, knitted dark blue cap and ochre seaman cape, mysterious kind eyes, distant misty sails.
Keep faces centres on the centres of their corresponding equal square tiles. Absolutely no lettering.
```
