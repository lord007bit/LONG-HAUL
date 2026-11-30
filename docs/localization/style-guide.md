# Hindi style guide (Stage L)

**Status:** updated after native-speaker review (Stage L, step 8). Applies to the `hi` column of `MasterText.csv` and `WorldText.csv`. Terms are fixed in [`glossary.md`](glossary.md); this guide covers voice, register and grammar.

## 1. The voice of the game

- **Everyday spoken Hindi (Hindustani), as heard at a dhaba, a transport nagar and in an Indian phone app.** It is not textbook *shuddh* Hindi. When a Sanskrit word and the word a trucker actually says differ, use the trucker's word: डीज़ल not ईंधन-तेल, लोन not ऋण, ड्राइवर not चालक, एक्सीडेंट not दुर्घटना, डेप्रिसिएशन not मूल्यह्रास, वर्कशॉप not कार्यशाला.
- **English loanwords that Indians use daily are written in Devanagari:** ट्रक, ट्रेलर, डिपो, गैराज, परमिट, चालान, ईएमआई, ओवरड्राफ़्ट, पॉज़, सस्पेंड, मैनेजमेंट. Hindi mode never shows Latin script, apart from the game title and model codes (§5).
- **Short and clear in the UI.** A button is a verb in the polite imperative (*सेव करें*, *चुनें*, *वापस*). A label is a noun (*नक़द*, *बैलेंस*). Avoid long noun chains of the *सूचना प्रबंधन प्रणाली* kind.
- **Warm and specific in the story.** Each character keeps the voice described in `_translator_note` (§4).

## 2. Address and politeness

| Who speaks | To whom | Form |
|---|---|---|
| The game (UI, tutorials, errors, notices) | the player | **आप**, polite imperative: *चुनें*, *देखें*, *भरें* |
| Elders and mentors (Kulwant, Datta, Sunanda, Babu Rao) | the player | **तुम** (warm, familial) |
| Patil Seth (older rival transporter) | the player | **तुम** (direct, grounded rival-boss tone) |
| Business contacts (Mehta, Lakshmi, Ramesh, Kavita) | the player | **आप** |
| Officials (doctor, temple trust, teacher) | the player | **आप** (*Exception:* Inspector More uses **तुम** for an authentic dry RTO-inspector tone) |
| Sandy and company drivers | the player (their boss) | **आप** / *सेठ जी* / *मालिक* as in the English |
| The player | elders | **आप** (Ustad-ji, Tai, Baba) |
| The player | Sandy, drivers | **तुम** |

## 3. Protagonist voice: masculine in story, neutral imperatives in UI

- **Story dialogue, phone messages, and narrative choices** use natural **masculine Hindi** for the protagonist (*पहुँच जाऊँगा*, *मैं अकेले सँभाल लूँगा*, *तुम कर पाओगे*, *दत्ता के बेटे*) to match the authentic Indian trucking setting and existing story cues (*पुत्तर*, *सेठ जी*, *मालिक*). Avoid stiff passive or impersonal workarounds (*ट्रक वहाँ होगा*, *किया जाए*, *औलाद*).
- **UI buttons, menus, tutorials, errors, and achievements** stay in standard polite imperatives and action-focused phrasing (*सेव करें*, *चुनें*, *पहली डिलीवरी पूरी हुई*).
- **NPCs** use their own natural grammatical gender when speaking about themselves (*मैं कहती हूँ* for Sunanda, Kavita, Lakshmi, Gurpreet, Meena-bai), and respectful plural agreement when referring to elders or parents (e.g. Sandy speaking about his *आई*: *करती हैं*, *बनाएँगी*).

## 4. Character voices

| Character | Hindi voice |
|---|---|
| **Kulwant Singh (Ustad-ji)** | Warm, blunt, Punjabi-tinged Hindi: *पुत्तर*, *ओए*, *चल*, *रब*, *बल्ले*. Short sentences. Never caricature: one Punjabi word per line at most |
| **Datta (father)** | Quiet Marathwada Hindi with Marathi words: *बाळा*, *अरे*, *बरं*. Restraint carries the emotion |
| **Sunanda-tai** | Motherly and sharp. Marathi-tinged: *अरे*, *बाळा*, *जेवण कर* (Marathi "eat") where the English has the flavour |
| **Anwar Shaikh** | Dakhini Hindi-Urdu: *क्या रे*, *नक्को* (no), *हौ* (yes), *मियाँ*, *अपुन*. Playful and honest; never uses textbook Sanskrit (*वर्कशॉप*, not *कार्यशाला*) |
| **Patil Seth** | Direct, grounded Marathi-Hindi rival businessman speaking **तुम**; sharp and persuasive, never crude |
| **Kavita Deshmukh** | Crisp startup Hindi with English tech words in Devanagari (*ऐप*, *डेटा*, *पारदर्शी*), plus the odd Marathi word |
| **Hiralal Mehta** | Polite, measured, Gujarati-tinged: *भाई*, *जी*, *केम छो* only where the English greets. Not a villain |
| **Lakshmi Reddy** | Precise, formal, professional Hindi. Numbers and deadlines are exact |
| **Ramesh Gowda** | Warm once trusted. Kannada greetings stay as transliterations: *नमस्कारा* |
| **Sandy (Sandeep)** | Young, cocky, Latur slang: *भाऊ*, *एकदम*, *भारी*, *टेंशन नको*; respectful plural when talking about his mother (*आई*) |
| **Gurpreet Kaur** | Direct, ex-army: short orders, *रिपोर्ट*, *ड्यूटी*, *ठीक है* |
| **Inspector More** | Dry and official RTO register speaking **तुम**: *कागज़ात*, *चालान*, *नियम* |
| **Radio** | Neutral news-reader Hindi on Sur Sangam; warm Maharashtrian trucker tone on Sahyadri Lok; Dakhini flair on Dakkhan Express |
| **Farmers, teacher, doctor, temple trust** | Plain, respectful, regional only where the English is |

Regional words come from the English line or its note; do not add regional colour the English does not have.

## 5. Script, spelling and typography

- **Nukta:** written for Urdu and English sounds (*ज़रूरी, ज़्यादा, नक़द, ख़र्च, ग़लत, साफ़, कारख़ाना*), but not for native Hindi words (*जल्दी*, *फल*).
- **Marathi `ळ`:** preserved in Maharashtra place names, Marathi surnames, and cultural terms that genuinely use `ळ` (*तुळजापूर, चिपळूण, लोणावळा, खंडाळा, तळेगाँव, नळदुर्ग, भुसावळ, जळगाँव, धुळे, चाळीसगाँव, वाळूज, काळे, साळुंखे, कांबळे, बाळा, पुरणपोळी*). Keep Hindi `गाँव` suffix (*तळेगाँव, जळगाँव, चाळीसगाँव*).
- **Chandrabindu (ँ) vs anusvara (ं):** *पहुँच, हूँ, यहाँ, कहाँ* keep the chandrabindu; anusvara is used where a matra is above the headline (*में, हैं, नहीं*).
- **Hindi** is written हिन्दी in the language list (the autonym).
- **Digits:** Western (0–9) everywhere, decided at Stage L start (user decision). Money is ₹12,34,567 with Indian grouping, from `InrFormat`. The compact suffixes are लाख and करोड़.
- **Units:** किमी, किमी/घंटा, किलो, टन, लीटर, %. Model codes stay Latin (`LP1109`, `4x2`).
- **Kept in Latin:** only the title **LONG HAUL** and codes containing a digit. The lint fails any other Latin word in a Hindi cell.
- **Punctuation:** the danda (।) ends a full sentence in dialogue, journal, descriptions and notices. Short UI labels and buttons take no full stop. Question and exclamation marks stay as they are. Ellipses are kept where the English uses them.
- **Placeholders** (`{amount}`, `{name}` …) and BBCode tags stay exactly as in the English; move them freely to fit Hindi word order. The lint checks both.
- **Postpositions after placeholders:** write *{city} में*, *{name} को*, with a space; never glue a postposition to a placeholder.

## 6. Grammar habits for game text

- **Counts:** Hindi nouns do not need a plural form after a number in UI labels: *{count} ट्रक*, *{count} ड्राइवर*. No `?plural` rows are needed.
- **Gender of English loanwords** follows common usage: ट्रक (m), डिलीवरी (f), लोन (m), ईएमआई (f), गाड़ी (f), डेडलाइन (f), कंपनी (f), डिपो (m), सर्विस (f), मरम्मत (f), एक्सीडेंट (m).
- **Money sentences:** *{amount} मिले*, *{amount} बाक़ी हैं*, *{amount} का भुगतान करें*.
- **Errors and refusals** say what is wrong and what to do: *नक़द कम है: {amount} चाहिए।*

## 7. Review

The native-speaker review (step 8 of the procedure, decision D-9) uses `tools/loc/hindi.py export-review`; see [`hindi-review-guide.md`](hindi-review-guide.md).
