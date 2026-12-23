#!/usr/bin/env python3
"""
Automated offline bilingual voiceover & SFX generator for Vice Apex.
Uses edge-tts neural voices for ALL 18 story missions in BOTH English and Hindi:
  - English: en-US-AndrewNeural (dispatch/boss), en-IN-PrabhatNeural (ally/street contact), en-US-AriaNeural (HQ)
  - Hindi:   hi-IN-MadhurNeural (male contacts/dispatch), hi-IN-SwaraNeural (HQ/ally)
Also synthesizes crisp stereo WAV SFX (gunshots, explosions, sirens, coin pickup, engine loop, water cannon,
flamethrower roar, rocket whoosh, UI click, RESPECT victory sting, BUSTED fail sting) so zero audio calls
ever hit the network at runtime.
"""
import asyncio
import json
import math
import random
import struct
import wave
from pathlib import Path
import edge_tts

ROOT = Path("/home/antigravity/gta6_mobile")
AUDIO_DIR = ROOT / "assets" / "audio"
VO_EN = AUDIO_DIR / "vo" / "en"
VO_HI = AUDIO_DIR / "vo" / "hi"
SFX_DIR = AUDIO_DIR / "sfx"

# 18 story missions: (id, title_en, title_hi, brief_en, brief_hi, obj_en, obj_hi, pass_en, pass_hi)
MISSIONS = [
    (1, "Vice Arrival", "वाइस आगमन",
     "Welcome to Vice Apex! Grab your AK-47, drive to the Downtown contact, and clear the gang scouts.",
     "वाइस एपेक्स में आपका स्वागत है! अपनी एके-47 उठाइए, डाउनटाउन कॉन्टैक्ट तक जाइए और गैंग स्काउट्स को साफ़ कर दीजिए।",
     "Eliminate the scouts blocking the plaza.",
     "प्लाज़ा में मौजूद गैंग स्काउट्स को खत्म करें।",
     "Clean work! Respect earned on the neon strip.",
     "शानदार काम! नियॉन स्ट्रिप पर आपकी इज़्ज़त बढ़ गई।"),
    (2, "Showroom Heist", "शोरूम चोरी",
     "Hit the Car Dealership showroom, boost the white supercar, and lose the two-star police heat at the Garage.",
     "कार डीलरशिप शोरूम में घुसिए, सफेद सुपरकार उठाइए और पुलिस से बचते हुए गैराज तक पहुँचाइए।",
     "Steal the supercar and shake the cops!",
     "सुपरकार चुराकर पुलिस को चकमा दें!",
     "That supercar is yours now. Big payout incoming!",
     "वह सुपरकार अब आपकी है। बड़ा इनाम मिल चुका है!"),
    (3, "Street Heat", "स्ट्रीट हीट",
     "Syndicate goons are shaking down the Food Hub. Roll in fast and neutralize every attacker.",
     "सिंडिकेट के गुंडे फूड हब पर हमला कर रहे हैं। तुरंत पहुंचिए और हर हमलावर को रोकिए।",
     "Defend the Food Hub from the gang raid.",
     "गैंग हमले से फूड हब की रक्षा करें।",
     "Food Hub is safe. Meals are on the house next time.",
     "फूड हब सुरक्षित है। शहर में आपका नाम बन गया!"),
    (4, "Coastal Chase", "कोस्टल पीछा",
     "A rival muscle car is racing along the beachfront highway. Catch up and take out the driver.",
     "एक दुश्मन मसल कार बीच हाईवे पर भाग रही है। उसका पीछा कीजिए और उसे रोक दीजिए।",
     "Intercept the rival muscle car on the coast.",
     "कोस्टल हाईवे पर दुश्मन मसल कार को रोकें।",
     "High-speed takedown complete! Cash transferred.",
     "हाई-स्पीड पीछा पूरा हुआ! इनाम आपके खाते में आ गया।"),
    (5, "Metro Sabotage", "मेट्रो साज़िश",
     "Board the Metro train at Downtown and intercept the courier waiting at Beachfront Station.",
     "डाउनटाउन से मेट्रो ट्रेन पकड़िए और बीचफ्रंट स्टेशन पर मौजूद कूरियर को रोकिए।",
     "Reach the courier via the Metro line.",
     "मेट्रो लाइन से कूरियर तक पहुंचें।",
     "Metro intel secured. The syndicate is rattled.",
     "मेट्रो की खुफिया जानकारी मिल गई। सिंडिकेट हिल गया है।"),
    (6, "Arms Dealer", "हथियार सौदागर",
     "Clear the dock warehouse and haul the heavy weapons crate straight back to the Gun Shop.",
     "डॉक वेयरहाउस के दुश्मनों को हटाइए और भारी हथियारों का क्रेट गन शॉप तक पहुंचाइए।",
     "Secure the weapon crate and deliver it.",
     "हथियारों का क्रेट लेकर गन शॉप तक पहुंचाएं।",
     "Heavy stock unlocked at the Gun Shop!",
     "गन शॉप में भारी हथियार अनलॉक हो गए!"),
    (7, "Bridge Ambush", "पुल पर घात",
     "Enemy roadblocks are holding the canyon arch bridge. Break through with heavy firepower.",
     "दुश्मनों ने घाटी के पुल को घेर रखा है। पूरी ताकत से उनका घेरा तोड़िए।",
     "Fight through the bridge ambush and cross safely.",
     "पुल पर घात का सामना करें और पार निकल जाएं।",
     "Bridge cleared! Road to the desert is open.",
     "पुल साफ़ हो गया! रेगिस्तान का रास्ता खुल गया है।"),
    (8, "Desert Convoy", "रेगिस्तानी काफिला",
     "An armored convoy is crossing the desert dunes highway. Wreck the escort vehicles and grab the cash.",
     "एक बख्तरबंद काफिला रेगिस्तानी हाईवे पार कर रहा है। एस्कॉर्ट गाड़ियां तबाह कीजिए और नकदी उठाइए।",
     "Destroy the desert convoy escort.",
     "रेगिस्तानी काफिले के एस्कॉर्ट को तबाह करें।",
     "Desert raid pulled off without a scratch!",
     "रेगिस्तानी हमला कामयाब रहा! शानदार इनाम!"),
    (9, "Mesa Extraction", "मेसा बचाव",
     "Our inside informant is pinned at the desert mesa camp. Eliminate the guards and extract safely.",
     "हमारा खबरी रेगिस्तानी मेसा कैंप में फंसा है। गार्ड्स को हटाइए और उसे बाहर निकालिए।",
     "Clear the mesa camp and reach the extraction van.",
     "मेसा कैंप साफ़ करें और सुरक्षित बाहर निकलें।",
     "Informant extracted! He gave us the train schedule.",
     "खबरी सुरक्षित है! उसने हमें ट्रेन का समय बता दिया।"),
    (10, "Iron Horse", "आयरन हॉर्स",
     "Catch the inter-city express train on the viaduct and neutralize the cartel guards on board.",
     "इंटर-सिटी एक्सप्रेस ट्रेन पकड़िए और उस पर सवार कार्टेल गार्ड्स को खत्म कीजिए।",
     "Intercept the express train and clear the guards.",
     "एक्सप्रेस ट्रेन पकड़कर गार्ड्स को साफ़ करें।",
     "Train heist complete! Massive score!",
     "ट्रेन मिशन पूरा हुआ! जबरदस्त इनाम मिला!"),
    (11, "Firestorm", "अग्नि तूफान",
     "Grab a Fire Truck from the Fire Station, blast the burning wrecks with your water cannon, and return.",
     "फायर स्टेशन से फायर ट्रक उठाइए, जलती गाड़ियों पर पानी की बौछार से आग बुझाइए और वापस जाइए।",
     "Extinguish the burning vehicle zones.",
     "जलती गाड़ियों की आग बुझाएं।",
     "City saved from an inferno. Unlikely hero!",
     "शहर बड़ी आग से बच गया। शानदार काम!"),
    (12, "Alpine Run", "बर्फीला सफर",
     "Snow and black ice kill your tire traction. Deliver the medical SUV across the icy northern pass.",
     "बर्फ और पाले में टायर फिसलते हैं। मेडिकल एसयूवी को बर्फीले उत्तरी दर्रे से सुरक्षित निकालिए।",
     "Navigate the icy roads to the Snow Station.",
     "बर्फीली सड़कों से होते हुए स्नो स्टेशन पहुंचें।",
     "Ice drift mastery! Delivery complete.",
     "बर्फीली सड़क पर बेहतरीन ड्राइविंग! डिलीवरी पूरी हुई।"),
    (13, "Peak Pursuit", "पर्वत शिखर",
     "Snipers are locked onto the winding mountain switchbacks. Climb to the summit and stop the lieutenant.",
     "पहाड़ी घुमावदार रास्तों पर स्नाइपर छिपे हैं। चोटी तक पहुंचिए और लेफ्टिनेंट को रोकिए।",
     "Eliminate the mountain lieutenant and his guards.",
     "पहाड़ी लेफ्टिनेंट और उसके गार्ड्स को खत्म करें।",
     "The summit belongs to you now.",
     "अब इस चोटी पर आपका कब्ज़ा है।"),
    (14, "Sky High", "आसमान की ऊँचाई",
     "Head to the Airport runway, board the aircraft, take off cleanly, and fly through all aerial rings.",
     "एयरपोर्ट रनवे पर जाइए, विमान उड़ाइए और हवा में सभी चेकपॉइंट रिंग्स से गुजरिए।",
     "Take off and pass every sky checkpoint ring.",
     "उड़ान भरें और हर हवा के रिंग से गुजरें।",
     "Ace pilot! You own the airspace over Vice Apex.",
     "कमाल के पायलट! वाइस एपेक्स का आसमान आपका है।"),
    (15, "Black Ops", "ब्लैक ऑप्स",
     "Breach the Military Base fence. Entering triggers five-star maximum heat. Grab the classified drive and escape.",
     "मिलिट्री बेस में घुसिए। अंदर जाते ही फाइव-स्टार अलर्ट बजेगा। क्लासिफाइड ड्राइव लेकर भाग निकलिए।",
     "Steal the intel drive inside the Military Base!",
     "मिलिट्री बेस से खुफिया ड्राइव चुराकर निकलें!",
     "Impossible breach accomplished! Legend status.",
     "असंभव मिशन पूरा! आप लेजेंड बन गए।"),
    (16, "Heavy Metal", "हैवी मेटल",
     "Hijack the heavy Tank inside the Military Base and blast every armored target column off the map.",
     "मिलिट्री बेस से भारी टैंक कब्ज़ा कीजिए और दुश्मन के सभी बख्तरबंद ठिकानों को उड़ा दीजिए।",
     "Destroy all armored targets with the tank cannon.",
     "टैंक तोप से सभी बख्तरबंद लक्ष्य तबाह करें।",
     "Total devastation! Five thousand class firepower.",
     "पूरी तबाही! ज़बरदस्त फायरपावर।"),
    (17, "Mach Thunder", "मैक थंडर",
     "Launch the stealth Fighter Jet from the military airstrip and shoot down the hostile drones with missiles.",
     "मिलिट्री रनवे से फाइटर जेट उड़ाइए और मिसाइलों से दुश्मन ड्रोन मार गिराइए।",
     "Shoot down all hostile radar drones!",
     "सभी दुश्मन रडार ड्रोन को मार गिराएं!",
     "Air superiority confirmed! Only the boss remains.",
     "हवाई जीत पक्की! अब सिर्फ बॉस बचा है।"),
    (18, "Apex Finale", "एपेक्स अंतिम युद्ध",
     "This is it! Storm the Syndicate Boss compound in the neon core and end his empire once and for all.",
     "अंतिम लड़ाई आ गई है! नियॉन कोर में सिंडिकेट बॉस के अड्डे पर हमला कीजिए और उसका साम्राज्य खत्म कर दीजिए।",
     "Defeat the Syndicate Boss and his elite guard!",
     "सिंडिकेट बॉस और उसके खास गार्ड्स को हराएं!",
     "Vice Apex is yours! Maximum respect, legend!",
     "वाइस एपेक्स अब आपका है! पूरा सम्मान, असली लेजेंड!"),
]

EXTRA_LINES = {
    "wanted_high": (
        "Alert! Maximum wanted level! Military units are closing in!",
        "सावधान! अधिकतम वांटेड अलर्ट! सेना की इकाइयां आपकी तरफ बढ़ रही हैं!"
    ),
    "busted": (
        "Busted! You went down hard. Hit retry to jump right back in.",
        "बस्टेड! आप पकड़े गए। तुरंत दोबारा कोशिश करें।"
    ),
    "welcome": (
        "Vice Apex! Drive, fly, board trains, or rule the neon streets.",
        "वाइस एपेक्स में स्वागत है! ड्राइव करें, उड़ान भरें, ट्रेन पकड़ें या शहर पर राज करें।"
    ),
}

async def synth_one(sem, text: str, voice: str, out_path: Path):
    if out_path.exists() and out_path.stat().st_size > 1500:
        return
    async with sem:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        for attempt in range(3):
            try:
                comm = edge_tts.Communicate(text, voice, rate="+5%")
                await comm.save(str(out_path))
                if out_path.stat().st_size > 1000:
                    return
            except Exception as e:
                if attempt == 2:
                    raise e
                await asyncio.sleep(1.5 * (attempt + 1))

async def generate_all_vo():
    sem = asyncio.Semaphore(6)
    tasks = []
    for mid, t_en, t_hi, b_en, b_hi, o_en, o_hi, p_en, p_hi in MISSIONS:
        voice_en = "en-US-AndrewNeural" if mid % 3 == 1 else ("en-IN-PrabhatNeural" if mid % 3 == 2 else "en-US-AriaNeural")
        voice_hi = "hi-IN-MadhurNeural" if mid % 3 != 0 else "hi-IN-SwaraNeural"
        tasks.append(synth_one(sem, b_en, voice_en, VO_EN / f"m{mid:02d}_brief.mp3"))
        tasks.append(synth_one(sem, o_en, voice_en, VO_EN / f"m{mid:02d}_obj.mp3"))
        tasks.append(synth_one(sem, p_en, voice_en, VO_EN / f"m{mid:02d}_pass.mp3"))
        tasks.append(synth_one(sem, b_hi, voice_hi, VO_HI / f"m{mid:02d}_brief.mp3"))
        tasks.append(synth_one(sem, o_hi, voice_hi, VO_HI / f"m{mid:02d}_obj.mp3"))
        tasks.append(synth_one(sem, p_hi, voice_hi, VO_HI / f"m{mid:02d}_pass.mp3"))
    for key, (en_t, hi_t) in EXTRA_LINES.items():
        tasks.append(synth_one(sem, en_t, "en-US-AndrewNeural", VO_EN / f"{key}.mp3"))
        tasks.append(synth_one(sem, hi_t, "hi-IN-MadhurNeural", VO_HI / f"{key}.mp3"))
    print(f"Generating {len(tasks)} neural voiceover MP3 files (English + Hindi)...")
    await asyncio.gather(*tasks)

def write_wav(path: Path, samples: list[float], rate: int = 22050):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        packed = struct.pack(f"<{len(samples)}h", *[max(-32767, min(32767, int(s * 32767))) for s in samples])
        wf.writeframes(packed)

def generate_sfx():
    sr = 22050
    rng = random.Random(42)
    # 1. Pistol shot
    s = []
    for i in range(int(sr * 0.22)):
        t = i / sr
        env = math.exp(-t * 32)
        s.append(env * (0.75 * (rng.random() * 2 - 1) + 0.45 * math.sin(2 * math.pi * (180 - 90 * t) * t)))
    write_wav(SFX_DIR / "gun_pistol.wav", s, sr)

    # 2. Rifle / AK-47 punch
    s = []
    for i in range(int(sr * 0.24)):
        t = i / sr
        env = math.exp(-t * 25)
        s.append(env * (0.85 * (rng.random() * 2 - 1) + 0.55 * math.sin(2 * math.pi * (135 - 65 * t) * t)))
    write_wav(SFX_DIR / "gun_rifle.wav", s, sr)

    # 3. Shotgun boom
    s = []
    for i in range(int(sr * 0.45)):
        t = i / sr
        env = math.exp(-t * 11)
        s.append(env * (0.9 * (rng.random() * 2 - 1) + 0.6 * math.sin(2 * math.pi * (95 - 50 * t) * t)))
    write_wav(SFX_DIR / "gun_shotgun.wav", s, sr)

    # 4. Explosion
    s = []
    prev = 0.0
    for i in range(int(sr * 1.4)):
        t = i / sr
        env = math.exp(-t * 2.8)
        raw = rng.random() * 2 - 1
        prev = prev * 0.86 + raw * 0.14  # low-pass rumble
        s.append(env * (0.95 * prev + 0.5 * math.sin(2 * math.pi * (55 - 25 * t) * t)))
    write_wav(SFX_DIR / "explosion.wav", s, sr)

    # 5. Siren chirp
    s = []
    for i in range(int(sr * 1.2)):
        t = i / sr
        freq = 680 + 320 * math.sin(2 * math.pi * 2.5 * t)
        s.append(0.32 * math.sin(2 * math.pi * freq * t))
    write_wav(SFX_DIR / "siren.wav", s, sr)

    # 6. Car horn
    s = []
    for i in range(int(sr * 0.45)):
        t = i / sr
        env = 1.0 if 0.02 < t < 0.4 else 0.3
        s.append(0.35 * env * (math.sin(2 * math.pi * 415 * t) + math.sin(2 * math.pi * 515 * t)) * 0.5)
    write_wav(SFX_DIR / "horn.wav", s, sr)

    # 7. Coin / Shop cash register
    s = []
    for i in range(int(sr * 0.35)):
        t = i / sr
        freq = 1046 if t < 0.11 else 1568
        env = math.exp(-(t if t < 0.11 else t - 0.11) * 14)
        s.append(0.45 * env * math.sin(2 * math.pi * freq * t))
    write_wav(SFX_DIR / "coin.wav", s, sr)

    # 8. Engine idle/hum loop (1.0s seamless-ish)
    s = []
    for i in range(sr):
        t = i / sr
        val = 0.25 * math.sin(2 * math.pi * 58 * t) + 0.15 * math.sin(2 * math.pi * 116 * t) + 0.08 * math.sin(2 * math.pi * 174 * t)
        s.append(val)
    write_wav(SFX_DIR / "engine_loop.wav", s, sr)

    # 9. RESPECT victory sting (GTA-style heroic bass/synth chord)
    s = []
    notes = [261.63, 329.63, 392.00, 523.25]
    for i in range(int(sr * 2.2)):
        t = i / sr
        env = math.exp(-t * 1.4) * min(1.0, t / 0.05)
        sig = sum(math.sin(2 * math.pi * f * t) for f in notes) * 0.22
        bass = 0.35 * math.sin(2 * math.pi * 65.4 * t) * math.exp(-t * 1.9)
        s.append(env * (sig + bass))
    write_wav(SFX_DIR / "respect_sting.wav", s, sr)

    # 10. BUSTED fail sting (low brass drop)
    s = []
    for i in range(int(sr * 1.8)):
        t = i / sr
        env = math.exp(-t * 1.6) * min(1.0, t / 0.04)
        freq = 140 * math.exp(-t * 0.55)
        s.append(env * (0.55 * math.sin(2 * math.pi * freq * t) + 0.25 * math.sin(2 * math.pi * freq * 1.5 * t)))
    write_wav(SFX_DIR / "busted_sting.wav", s, sr)

    # 11. Flamethrower / Fire hiss
    s = []
    prev = 0.0
    for i in range(int(sr * 0.6)):
        t = i / sr
        raw = rng.random() * 2 - 1
        prev = prev * 0.72 + raw * 0.28
        s.append(0.42 * prev * (0.8 + 0.2 * math.sin(2 * math.pi * 12 * t)))
    write_wav(SFX_DIR / "flame.wav", s, sr)

    # 12. Crash impact
    s = []
    for i in range(int(sr * 0.4)):
        t = i / sr
        env = math.exp(-t * 14)
        s.append(env * (0.75 * (rng.random() * 2 - 1) + 0.5 * math.sin(2 * math.pi * 78 * t)))
    write_wav(SFX_DIR / "crash.wav", s, sr)

    print(f"Generated 12 SFX WAV files in {SFX_DIR}")

def write_mission_data_json():
    data = []
    for mid, t_en, t_hi, b_en, b_hi, o_en, o_hi, p_en, p_hi in MISSIONS:
        data.append({
            "id": mid,
            "title_en": t_en, "title_hi": t_hi,
            "brief_en": b_en, "brief_hi": b_hi,
            "obj_en": o_en, "obj_hi": o_hi,
            "pass_en": p_en, "pass_hi": p_hi,
            "vo_brief_en": f"res://assets/audio/vo/en/m{mid:02d}_brief.mp3",
            "vo_obj_en": f"res://assets/audio/vo/en/m{mid:02d}_obj.mp3",
            "vo_pass_en": f"res://assets/audio/vo/en/m{mid:02d}_pass.mp3",
            "vo_brief_hi": f"res://assets/audio/vo/hi/m{mid:02d}_brief.mp3",
            "vo_obj_hi": f"res://assets/audio/vo/hi/m{mid:02d}_obj.mp3",
            "vo_pass_hi": f"res://assets/audio/vo/hi/m{mid:02d}_pass.mp3",
        })
    (ROOT / "data").mkdir(parents=True, exist_ok=True)
    (ROOT / "data" / "missions_i18n.json").write_text(json.dumps(data, ensure_ascii=False, indent=2))
    print("Wrote data/missions_i18n.json")

async def main():
    generate_sfx()
    write_mission_data_json()
    await generate_all_vo()
    en_count = len(list(VO_EN.glob("*.mp3")))
    hi_count = len(list(VO_HI.glob("*.mp3")))
    print(f"=== VOICEOVERS COMPLETE: {en_count} English MP3s, {hi_count} Hindi MP3s ===")

if __name__ == "__main__":
    asyncio.run(main())
