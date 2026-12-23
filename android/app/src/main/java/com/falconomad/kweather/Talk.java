package com.falconomad.kweather;

import java.util.HashMap;
import java.util.Map;

/** What the app says about the weather, the way a friend would. The plain facts always stand in the line below. */
final class Talk {
    private static final Map<String, String[]> LINES = new HashMap<>();
    private Talk() {}

    static {
        LINES.put("clear freezing", new String[] {"Sunny. Don't be fooled", "Bright, but bring gloves", "Pretty sky, frozen nose", "The sun is just decoration", "Sunglasses and a scarf", "Looks warm. Is not", "Blue sky, blue fingers", "Cold, but make it sunny"});
        LINES.put("clear cold", new String[] {"Fresh air, free of charge", "Jacket on, sun out", "Crisp like a good apple", "Walk on the sunny side", "Coffee outside? Brave", "Sun's up, sleeves down", "Bright and a bit cheeky", "Good hair day outside", "A scarf says hello"});
        LINES.put("clear mild", new String[] {"Go outside. Seriously", "Perfect walking weather", "The sky did its homework", "No excuses today", "Window open kind of day", "The sun likes you", "Take the long way home", "Call in sunny", "Laundry will love this", "Nice one, sky", "Bike beats bus today"});
        LINES.put("clear warm", new String[] {"Ice cream is reasonable", "T-shirt weather, finally", "Find a patch of grass", "Lunch outside, obviously", "Sunglasses. Go", "The park is calling", "Big yellow is showing off", "Shorts have entered the chat", "Cancel your indoor plans", "This is the good stuff"});
        LINES.put("clear hot", new String[] {"Shade is your friend", "Hello, sweaty season", "Ice cream is now lunch", "Slow down, drink up", "Sunscreen first, then fun", "Walk like a cat: slowly", "Your chair misses the shade", "The fridge looks comfy"});
        LINES.put("clear scorching", new String[] {"The sun is angry", "Too hot. Even for me", "Eggs fry on the pavement", "Water. Shade. Repeat", "Who left the oven on?", "Not today, sun", "Stay in, stay cool", "Even lizards want shade", "Drink water. Now. Please"});
        LINES.put("clear night", new String[] {"Look up. Stars", "The moon's on duty", "Good night, good sky", "Stars are out. Pyjamas too", "Quiet up there", "Make a wish or two", "Somebody dimmed the lights", "Moonlight, no charge", "Perfect for late thoughts", "Sleep tight, sky's fine"});
        LINES.put("partly cold", new String[] {"Sun plays hide and seek", "Half sun, full jacket", "Clouds with sunny breaks", "Layers. It's all about layers", "The sun is shy today", "Bit of this, bit of that"});
        LINES.put("partly mild", new String[] {"Sun and clouds share custody", "The sky can't decide", "Peekaboo, says the sun", "A little bit of everything", "Fifty-fifty. Go anyway", "Sunglasses on, off, on, off", "The clouds need an audience", "Good enough for a walk"});
        LINES.put("partly warm", new String[] {"Free shade every ten minutes", "Clouds as parasols. Neat", "Warm with fluffy extras", "Sun takes little breaks", "Picnic? I'd risk it", "Fluffy clouds, happy people", "Nature's dimmer switch"});
        LINES.put("partly night", new String[] {"The moon plays peekaboo", "Clouds tuck in the moon", "A few stars, some fluff", "Half a starry night", "Moon's under the covers", "Sleepy sky, few clouds"});
        LINES.put("cloudy freezing", new String[] {"Grey and freezing. Lovely", "Stay in. Make soup", "Blanket weather, clearly", "The sky needs a hug", "Cold, grey, very cocoa", "Bed was a good place"});
        LINES.put("cloudy cold", new String[] {"Fifty shades of sky", "The sun called in sick", "Grey outside, tea inside", "Sofa: one. Outside: zero", "The sky forgot its colours", "Good day for soup", "A hoodie kind of grey", "Clouds have moved in", "Sun's on a coffee break"});
        LINES.put("cloudy mild", new String[] {"The sky wears grey today", "Sun's in a meeting", "No sun, no drama", "Clouds everywhere. It's fine", "Soft light, great selfies", "Meh, says the sky", "A ceiling of cotton wool", "Grey, but good for walks", "The sun is buffering"});
        LINES.put("cloudy warm", new String[] {"Warm, with the lid on", "Sauna with a grey roof", "Clouds hold the heat in", "No sun, still sweaty", "Free shade all day", "Cloudy, but T-shirt cloudy", "The sun hides. Lucky you"});
        LINES.put("cloudy night", new String[] {"No stars tonight. Sorry", "The sky pulled the curtains", "Dark and fluffy up there", "Moon's behind the sofa", "Clouds on night shift", "Nothing to see. Sleep well"});
        LINES.put("drizzle", new String[] {"Spitting. How rude", "Tiny drops, big opinions", "A hood will do", "It's only sky sprinkles", "Hair will get ideas", "Damp, not dramatic", "Just enough to annoy you", "The sky is leaking a bit", "Free plant watering"});
        LINES.put("rain", new String[] {"Umbrella, my friend", "Don't forget your umbrella", "Puddles are open", "The sky needs a cry", "Ducks love this", "Wellies, not sneakers", "Car wash: free today", "Wet socks loading", "Good day for windows", "Bring the big umbrella", "Your plants say thanks"});
        LINES.put("pouring", new String[] {"Do you own a boat?", "Seriously. Stay in", "Umbrella? Get two", "The sky dropped everything", "Noah would be nervous", "That's a shower, not rain", "Swim or take the bus", "It's bucketing down", "Even fish are complaining"});
        LINES.put("rain night", new String[] {"Rain on the roof. Bliss", "Best sleep soundtrack", "Let it rain, you're in bed", "The sky hums a lullaby", "Drip, drop, good night", "Close the window, sleepyhead"});
        LINES.put("storm", new String[] {"The sky is grumpy", "Boom. Stay inside", "Somebody upset the clouds", "Sky disco. Watch from inside", "Unplug, sit down, enjoy", "Not kite weather", "Drama queen up there", "Thunder has entered the room", "Hug the dog"});
        LINES.put("snow", new String[] {"Snowball, anyone?", "Blanket. Cocoa. Done", "The world got icing", "Build the snowman", "Careful, it's slippery", "Fluffy stuff is falling", "Warm socks. Two pairs", "Quiet, white and lovely", "Penguins approve", "Catch one on your tongue"});
        LINES.put("wind", new String[] {"Hold on to your hat", "Free hairdo outside", "Umbrellas will lose today", "The trees are dancing", "Kites: yes. Hats: no", "Lean forward and walk", "The wind has opinions", "Bins are on the move", "Cycling home? Good luck"});
        LINES.put("fog", new String[] {"Where did everything go?", "The world is loading", "Someone boiled the kettle", "Low clouds, high mystery", "Can't see it. It's there", "Walk slowly, wave a lot", "Very detective movie", "The city's under a blanket"});
        LINES.put("no rain", new String[] {"Leave the umbrella", "Dry as a biscuit", "Umbrella can sleep in", "Not a drop in sight", "Suede shoes: approved", "Hang out the laundry", "Zero puddles. Sad ducks", "Dry. You're welcome"});
        LINES.put("calm", new String[] {"Barely a whisper", "The leaves are asleep", "Your hair is safe", "Candles would stay lit", "Not a flag moves", "Pinwheel's on holiday"});
        LINES.put("breeze", new String[] {"A friendly little breeze", "Just enough to feel it", "The leaves are gossiping", "Soft push from behind", "Nice and airy", "Skirts, be careful"});
        LINES.put("uv low", new String[] {"The sun is harmless", "Skin says: all good", "No sunscreen drama", "Gentle as a lamp", "Vampires could manage", "Relax, it's mild"});
        LINES.put("uv mid", new String[] {"Sunscreen wouldn't hurt", "A hat looks good on you", "The sun means business", "Mind your nose", "Cream first, sun second", "Shade at lunch is smart"});
        LINES.put("uv high", new String[] {"Sunscreen. No discussion", "The sun bites today", "Hat, shades, cream. Go", "Lobster is not a look", "Stay in the shade", "Your skin votes shade"});
        LINES.put("uv none", new String[] {"The sun is asleep", "Moonburn isn't a thing", "Zero rays, all clear", "Nothing to cream for"});
        LINES.put("damp", new String[] {"The air is soup", "Hair doubles in size", "Everything's a bit sticky", "Frizz alert", "Sponges feel at home", "Breathing counts as drinking"});
        LINES.put("dry", new String[] {"Drink something, will you", "Lip balm time", "Cactus weather", "The air is thirsty too", "Static shocks included", "Hand cream says hi"});
        LINES.put("comfy", new String[] {"The air is just right", "Not sticky, not dusty", "Your hair behaves", "Goldilocks air", "Nothing to complain about", "Air: ten out of ten"});
        LINES.put("far", new String[] {"You can see forever", "Clean your glasses, wow", "Mountains, if you have any", "Great view, no filter", "Sharp to the horizon", "Climb something tall"});
        LINES.put("near", new String[] {"Can't see much. Relax", "Glasses won't help", "The horizon left early", "Everything's in soft focus", "Headlights on, please", "The view is on a break"});
        LINES.put("up", new String[] {"Things are looking up", "Good mood is coming", "The sky cheers up", "Better days are loading", "Pressure's up, chin up"});
        LINES.put("down", new String[] {"Something's brewing", "The sky plots something", "Keep a jacket close", "Mood swing ahead", "Knees may complain"});
        LINES.put("steady", new String[] {"Nothing changes. Relax", "Steady as she goes", "The sky is chilling", "No surprises planned", "More of the same"});
    }

    static String line(String topic, long seed) {
        String[] list = LINES.get(topic);
        // One after the other, so that nothing repeats before all have had their turn.
        return list == null ? null : list[(int) Math.floorMod(seed, (long) list.length)];
    }
}
