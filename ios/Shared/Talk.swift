import Foundation

/// What the app says about the weather, the way a friend would. Three to five words, one line, never mean.
/// The plain facts always stand in the line below.
enum Talk {
    private static let lines: [String: [String]] = [
        // Clear sky, from freezing to far too hot
        "clear freezing": ["Sunny. Don't be fooled", "Bright, but bring gloves", "Pretty sky, frozen nose", "The sun is just decoration", "Sunglasses and a scarf", "Looks warm. Is not", "Blue sky, blue fingers", "Cold, but make it sunny"],
        "clear cold": ["Fresh air, free of charge", "Jacket on, sun out", "Crisp like a good apple", "Walk on the sunny side", "Coffee outside? Brave", "Sun's up, sleeves down", "Bright and a bit cheeky", "Good hair day outside", "A scarf says hello"],
        "clear mild": ["Go outside. Seriously", "Perfect walking weather", "The sky did its homework", "No excuses today", "Window open kind of day", "The sun likes you", "Take the long way home", "Call in sunny", "Laundry will love this", "Nice one, sky", "Bike beats bus today"],
        "clear warm": ["Ice cream is reasonable", "T-shirt weather, finally", "Find a patch of grass", "Lunch outside, obviously", "Sunglasses. Go", "The park is calling", "Big yellow is showing off", "Shorts have entered the chat", "Cancel your indoor plans", "This is the good stuff"],
        "clear hot": ["Shade is your friend", "Hello, sweaty season", "Ice cream is now lunch", "Slow down, drink up", "Sunscreen first, then fun", "Walk like a cat: slowly", "Your chair misses the shade", "The fridge looks comfy"],
        "clear scorching": ["The sun is angry", "Too hot. Even for me", "Eggs fry on the pavement", "Water. Shade. Repeat", "Who left the oven on?", "Not today, sun", "Stay in, stay cool", "Even lizards want shade", "Drink water. Now. Please"],
        "clear night": ["Look up. Stars", "The moon's on duty", "Good night, good sky", "Stars are out. Pyjamas too", "Quiet up there", "Make a wish or two", "Somebody dimmed the lights", "Moonlight, no charge", "Perfect for late thoughts", "Sleep tight, sky's fine"],
        // A bit of both
        "partly cold": ["Sun plays hide and seek", "Half sun, full jacket", "Clouds with sunny breaks", "Layers. It's all about layers", "The sun is shy today", "Bit of this, bit of that"],
        "partly mild": ["Sun and clouds share custody", "The sky can't decide", "Peekaboo, says the sun", "A little bit of everything", "Fifty-fifty. Go anyway", "Sunglasses on, off, on, off", "The clouds need an audience", "Good enough for a walk"],
        "partly warm": ["Free shade every ten minutes", "Clouds as parasols. Neat", "Warm with fluffy extras", "Sun takes little breaks", "Picnic? I'd risk it", "Fluffy clouds, happy people", "Nature's dimmer switch"],
        "partly night": ["The moon plays peekaboo", "Clouds tuck in the moon", "A few stars, some fluff", "Half a starry night", "Moon's under the covers", "Sleepy sky, few clouds"],
        // Grey
        "cloudy freezing": ["Grey and freezing. Lovely", "Stay in. Make soup", "Blanket weather, clearly", "The sky needs a hug", "Cold, grey, very cocoa", "Bed was a good place"],
        "cloudy cold": ["Fifty shades of sky", "The sun called in sick", "Grey outside, tea inside", "Sofa: one. Outside: zero", "The sky forgot its colours", "Good day for soup", "A hoodie kind of grey", "Clouds have moved in", "Sun's on a coffee break"],
        "cloudy mild": ["The sky wears grey today", "Sun's in a meeting", "No sun, no drama", "Clouds everywhere. It's fine", "Soft light, great selfies", "Meh, says the sky", "A ceiling of cotton wool", "Grey, but good for walks", "The sun is buffering"],
        "cloudy warm": ["Warm, with the lid on", "Sauna with a grey roof", "Clouds hold the heat in", "No sun, still sweaty", "Free shade all day", "Cloudy, but T-shirt cloudy", "The sun hides. Lucky you"],
        "cloudy night": ["No stars tonight. Sorry", "The sky pulled the curtains", "Dark and fluffy up there", "Moon's behind the sofa", "Clouds on night shift", "Nothing to see. Sleep well"],
        // Wet
        "drizzle": ["Spitting. How rude", "Tiny drops, big opinions", "A hood will do", "It's only sky sprinkles", "Hair will get ideas", "Damp, not dramatic", "Just enough to annoy you", "The sky is leaking a bit", "Free plant watering"],
        "rain": ["Umbrella, my friend", "Don't forget your umbrella", "Puddles are open", "The sky needs a cry", "Ducks love this", "Wellies, not sneakers", "Car wash: free today", "Wet socks loading", "Good day for windows", "Bring the big umbrella", "Your plants say thanks"],
        "pouring": ["Do you own a boat?", "Seriously. Stay in", "Umbrella? Get two", "The sky dropped everything", "Noah would be nervous", "That's a shower, not rain", "Swim or take the bus", "It's bucketing down", "Even fish are complaining"],
        "rain night": ["Rain on the roof. Bliss", "Best sleep soundtrack", "Let it rain, you're in bed", "The sky hums a lullaby", "Drip, drop, good night", "Close the window, sleepyhead"],
        "storm": ["The sky is grumpy", "Boom. Stay inside", "Somebody upset the clouds", "Sky disco. Watch from inside", "Unplug, sit down, enjoy", "Not kite weather", "Drama queen up there", "Thunder has entered the room", "Hug the dog"],
        "snow": ["Snowball, anyone?", "Blanket. Cocoa. Done", "The world got icing", "Build the snowman", "Careful, it's slippery", "Fluffy stuff is falling", "Warm socks. Two pairs", "Quiet, white and lovely", "Penguins approve", "Catch one on your tongue"],
        // Special effects
        "wind": ["Hold on to your hat", "Free hairdo outside", "Umbrellas will lose today", "The trees are dancing", "Kites: yes. Hats: no", "Lean forward and walk", "The wind has opinions", "Bins are on the move", "Cycling home? Good luck"],
        "fog": ["Where did everything go?", "The world is loading", "Someone boiled the kettle", "Low clouds, high mystery", "Can't see it. It's there", "Walk slowly, wave a lot", "Very detective movie", "The city's under a blanket"],
        // One measure at a time
        "no rain": ["Leave the umbrella", "Dry as a biscuit", "Umbrella can sleep in", "Not a drop in sight", "Suede shoes: approved", "Hang out the laundry", "Zero puddles. Sad ducks", "Dry. You're welcome"],
        "calm": ["Barely a whisper", "The leaves are asleep", "Your hair is safe", "Candles would stay lit", "Not a flag moves", "Pinwheel's on holiday"],
        "breeze": ["A friendly little breeze", "Just enough to feel it", "The leaves are gossiping", "Soft push from behind", "Nice and airy", "Skirts, be careful"],
        "uv low": ["The sun is harmless", "Skin says: all good", "No sunscreen drama", "Gentle as a lamp", "Vampires could manage", "Relax, it's mild"],
        "uv mid": ["Sunscreen wouldn't hurt", "A hat looks good on you", "The sun means business", "Mind your nose", "Cream first, sun second", "Shade at lunch is smart"],
        "uv high": ["Sunscreen. No discussion", "The sun bites today", "Hat, shades, cream. Go", "Lobster is not a look", "Stay in the shade", "Your skin votes shade"],
        "uv none": ["The sun is asleep", "Moonburn isn't a thing", "Zero rays, all clear", "Nothing to cream for"],
        "damp": ["The air is soup", "Hair doubles in size", "Everything's a bit sticky", "Frizz alert", "Sponges feel at home", "Breathing counts as drinking"],
        "dry": ["Drink something, will you", "Lip balm time", "Cactus weather", "The air is thirsty too", "Static shocks included", "Hand cream says hi"],
        "comfy": ["The air is just right", "Not sticky, not dusty", "Your hair behaves", "Goldilocks air", "Nothing to complain about", "Air: ten out of ten"],
        "far": ["You can see forever", "Clean your glasses, wow", "Mountains, if you have any", "Great view, no filter", "Sharp to the horizon", "Climb something tall"],
        "near": ["Can't see much. Relax", "Glasses won't help", "The horizon left early", "Everything's in soft focus", "Headlights on, please", "The view is on a break"],
        "up": ["Things are looking up", "Good mood is coming", "The sky cheers up", "Better days are loading", "Pressure's up, chin up"],
        "down": ["Something's brewing", "The sky plots something", "Keep a jacket close", "Mood swing ahead", "Knees may complain"],
        "steady": ["Nothing changes. Relax", "Steady as she goes", "The sky is chilling", "No surprises planned", "More of the same"],
    ]

    static func line(_ topic: String, seed: Int) -> String? {
        guard let list = lines[topic], !list.isEmpty else { return nil }
        // One after the other, so that nothing repeats before all have had their turn.
        return list[((seed % list.count) + list.count) % list.count]
    }
}

extension Metric {
    /// The playful line. It changes every three hours, and differs from place to place.
    func quip(_ r: Reading) -> String {
        let place = Int((r.day.sunrise ?? r.day.start).timeIntervalSince1970 / 60) % 97
        let seed = Int(r.hour.date.timeIntervalSince1970 / 10_800) + place
        return topic(r).flatMap { Talk.line($0, seed: seed) } ?? headline(r)
    }

    /// The facts behind it.
    func facts(_ r: Reading) -> String {
        let h = r.hour
        switch self {
        case .weather: return "\(headline(r)). Feels like \(r.unit.text(h.feelsLike))"
        case .rain: return h.precipitation < 0.05 ? detail(r) : "\(headline(r)). \(detail(r))"
        case .sunMoon: return detail(r)
        case .pressure: return "\(headline(r)). \(h.pressure > 1013 ? "High" : "Low") pressure"
        default: return "\(headline(r)). \(detail(r))"
        }
    }

    private func topic(_ r: Reading) -> String? {
        let h = r.hour
        let warmth = h.temperature < 2 ? "freezing" : h.temperature < 11 ? "cold" : h.temperature < 20 ? "mild" : h.temperature < 28 ? "warm" : h.temperature < 32 ? "hot" : "scorching"
        switch self {
        case .weather:
            switch h.condition {
            // The sun can also be angry about the UV index on a cool day. The words are about the warmth.
            case .clear: return r.isDay ? "clear \(warmth)" : "clear night"
            case .partly:
                guard r.isDay else { return "partly night" }
                if h.temperature >= 32 { return "clear scorching" }
                return "partly " + (h.temperature < 11 ? "cold" : h.temperature < 20 ? "mild" : "warm")
            case .cloudy:
                guard r.isDay else { return "cloudy night" }
                return "cloudy " + (h.temperature < 2 ? "freezing" : h.temperature < 11 ? "cold" : h.temperature < 20 ? "mild" : "warm")
            case .rain:
                if h.precipitation > 4 { return "pouring" }
                if !r.isDay { return "rain night" }
                return h.precipitation > 0.6 ? "rain" : "drizzle"
            case .storm: return "storm"
            case .snow: return "snow"
            case .wind: return "wind"
            case .fog: return "fog"
            }
        case .rain:
            if h.precipitation < 0.05 { return "no rain" }
            if h.condition == .snow { return "snow" }
            return h.precipitation > 4 ? "pouring" : h.precipitation > 0.6 ? "rain" : "drizzle"
        case .wind: return h.windSpeed < 8 ? "calm" : h.windSpeed < 32 ? "breeze" : "wind"
        case .uv:
            if !r.isDay { return "uv none" }
            return h.uvIndex.rounded() < 3 ? "uv low" : h.uvIndex.rounded() < 6 ? "uv mid" : "uv high"
        case .humidity: return h.humidity > 0.8 ? "damp" : h.humidity < 0.4 ? "dry" : "comfy"
        case .visibility: return h.visibility < 5 ? "near" : "far"
        case .pressure: return ["Rising": "up", "Falling": "down", "Steady": "steady"][headline(r)]
        // The number is a time here, so the line has to say what happens then.
        case .sunMoon: return nil
        }
    }
}
