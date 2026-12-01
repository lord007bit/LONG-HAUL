# Hindi review guide

**Status:** Stage L, 2026-11-29. This is step 8 of the procedure (decision D-9): a native speaker reviews the Hindi. **Your review is done and imported:** 235 lines corrected, the rest approved as-is, and the glossary and style guide updated to match. The regional and cultural review (D-9) is also complete (§6). **Step 8 and D-9: Complete: signed off by the project owner on 2026-12-01.** The decisions from your review are marked *Review decision* in §4.

The Hindi column is complete: 2,520 strings, every one translated from the frozen English (commit `6305330`). Each string passes the Hindi lint (placeholders, BBCode, no stray English, length) and HarfBuzz shaping, and has been played through all three endings in tests. None of that checks whether a line *sounds right*. That part is yours.

## 1. What you get

| File | What it is |
|---|---|
| `docs/localization/hindi-review.csv` | The review sheet: one row per string, grouped by game area in the order a player meets them. Saved as UTF-8 with a BOM, so Excel, LibreOffice and Google Sheets open the Devanagari correctly |
| `docs/localization/style-guide.md` | The rules the translation follows: address forms, the protagonist's voice, character voices, numbers and units |
| `docs/localization/glossary.md` | Fixed terms (साख, बेड़ा, ईएमआई, धर्मकाँटा …) and what stays in Latin script (LONG HAUL, keys, plates) |
| The game itself | Settings → Language → **हिन्दी**. The switch is live: no restart, and the choice is saved |

Sheet columns: `key`, `area`, `english`, `hindi`, `context` (where the text appears), `speaker`, `tone`, `max_length`, `translator_note`, then two columns for you: **`your_hindi`** and **`your_comment`**.

## 2. How to review

1. Open the sheet and filter by `area`. Read in the order of §3.
2. If a line is wrong, write your version in **`your_hindi`**. Keep every `{placeholder}` and `[b]…[/b]` tag exactly as it is. You can move them within the sentence, but don't rename or translate them.
3. If you're unsure, or want something changed everywhere (a term, a character's voice), write it in **`your_comment`** and leave `your_hindi` empty.
4. Leave correct rows untouched. An empty row means "approved".
5. Save as CSV (UTF-8) under the same name and send it back, or commit it.

To see a line in the game, switch the language in Settings. Most text updates immediately, including in the middle of a conversation.

## 3. Reading order (most visible first)

| Order | Areas in the sheet | Rows | What to look for |
|---|---|---|---|
| 1 | Menus and common buttons, Settings, Driving HUD | ~220 | Short and natural; button labels are imperatives without a danda (पक्का करें) |
| 2 | Story dialogue, Phone messages | ~285 | Each character's voice (§4); address forms; the protagonist's voice (masculine in story since the review) |
| 3 | Quests (journal), Story journal, Story screens, Endings | ~305 | Story tone; chapter and quest titles |
| 4 | Job board, Contracts, Delivery results, Cargo, Error messages | ~270 | Clarity under time pressure; terms from the glossary |
| 5 | Business, Finance and ledger | ~385 | Accounting terms a small transporter really uses (बही-खाता, नफ़ा-नुकसान, बकाया, ओवरड्राफ़्ट) |
| 6 | Garage, Dealer, Workshop, Upgrades, Customisation, Trucks | ~280 | Mechanic and dealer vocabulary; truck model names are transliterated with digits kept |
| 7 | Skills and progression, Skills screen, Driver profile, Achievements | ~335 | Skill names should be catchy but clear |
| 8 | Places and map, In-world text, People's names | ~380 | Spellings of real places (Marathi ळ kept in Maharashtra names since the review), road signs, radio, driver names |
| 9 | World events, Photo mode, Number and time formats, Performance overlay, System | ~55 | Formats: Western digits, ₹1,25,000, लाख / करोड़ |

## 4. Points that need your judgement

**Voices** (style guide §4). Each should come through in Hindi without becoming a caricature:
- Ustad-ji: Punjabi warmth, पुत्तर / ओए / रब, at most one Punjabi word per line.
- Datta: quiet, with a little Marathi (बाळा, अरे, बरं).
- Sunanda-tai: motherly.
- Anwar: Dakhini (नक्को, हौ, अपुन).
- Kavita: startup English words in Devanagari.
- Mehta: Gujarati-tinged (केम छो, भाई).
- Ramesh: Kannada greeting (नमस्कारा).

**Address forms.** The player is always आप in the UI. Elders call the player तुम. Business contacts and officials use आप. *Review decision:* Patil Seth and Inspector More use तुम (style guide §2). Sandy and fleet drivers use आप / सेठ जी. The player uses आप to elders and तुम to Sandy.

**Gender.** *Before the review* the player's lines and lines addressed to the player avoided gendered verbs (गया/गई, करोगे/करोगी). *Review decision:* story dialogue, phone messages and narrative choices now use natural masculine Hindi for the protagonist; UI buttons, tutorials, errors and achievements keep polite imperatives (style guide §3).

**Same Hindi for different English.** These are deliberate. *Review decision:* all confirmed as-is.
- RPG_REP_TIER_BHAROSEMAND = भरोसेमंद (professional tier), while the customer tier RPG_REP_TIER_RELIABLE was changed to भरोसे लायक to keep the two ladders apart.
- MAP_POI_DHABA_SAHYADRI and MAP_POI_DHABA_01 are both सह्याद्रि ढाबा (the same fictional dhaba, two keys).
- CON_VCLASS_TRACTOR and CON_TAG_TRACTOR are both ट्रेलर-ट्रक.
- QST_CH3_PURANA_SATHI_TITLE and QST_CH6_FINAL_TITLE are both पुराना साथी (the truck's name). CH2's "The Old Companion" (Ustad-ji) is now बाबा का पुराना हमसफ़र, so the truck's name stays unique.
- STORY_TOAST_CHAPTER and STORY_CHAPTER_LINE use the same wording.
- WSH_SHOP_DIY = आप filled WSH_INSPECTED as "दिन {day} को आप ने जाँचा". *Review decision:* WSH_INSPECTED is now "जाँच: दिन {day} ({shop})" and WSH_SHOP_DIY is ख़ुद.

**Names.** Driver names (People's names area) are transliterated by the game: "Santosh Patil" is shown as "संतोष पाटिल". Check spellings such as गायकवाड़, चव्हाण, राठोड़.

## 5. After you send it back

```
python3 tools/loc/hindi.py import-review docs/localization/hindi-review.csv --dry-run   # what would change
python3 tools/loc/hindi.py import-review docs/localization/hindi-review.csv             # apply your_hindi
python3 tools/loc/loc_lint.py && python3 tools/loc/hindi_shaping.py                      # checks
```
`import-review` writes only the `your_hindi` cells and prints every `your_comment`. Comments that ask for a change everywhere (a term or a voice) are applied by hand, and the glossary and style guide are updated to match. Then the test gate runs. Its Hindi tests cover completeness, layout at four resolutions, every screen, and all three endings.

## 6. Regional and cultural review (D-9): complete

**Complete: signed off by the project owner on 2026-12-01.** You audited all four D-9 categories line by line during your full review of the 2,520-string sheet: Marathi touches (`char.datta`, `char.sunanda`, `WORLD_RADIO_SAHYADRI_LOK_*`): 55 rows, 12 edited, 43 approved. Dakhni voice (`char.anwar`, `WORLD_RADIO_DAKKHAN_EXPRESS_*`): 23 rows, 4 edited, 19 approved. Wari and Tuljapur Navratri (`*_WARI_*`, `*_YATRA_*`, `EVT_NAVRATRI_*`): 17 rows, 7 edited, 10 approved. Kannada and Punjabi register (`char.ramesh`, `char.kulwant`): 36 rows, 5 edited, 31 approved. That makes 129 unique rows: 28 edited, 101 approved as-is. The 28 edits are part of the 235 already imported from `hindi-review.csv`. No separate regional reviewers are needed.

The table below lists the four areas from the Stage 6 cultural self-review (`docs/stage-6/cultural-self-review.md`) and the rows they cover. All four are closed.

| Area (originally planned reviewer) | What was checked | Where |
|---|---|---|
| A Marathi speaker | Datta's and Sunanda-tai's Marathi touches; the Sahyadri Lok radio lines | Story dialogue (speaker `char.datta`, `char.sunanda`); In-world text (`WORLD_RADIO_*`) |
| A Dakhini speaker (Hyderabad or Solapur) | Anwar's voice; the Dakkhan Express lines | `char.anwar` rows; `WORLD_RADIO_*` |
| A warkari / Pandharpur-area and a Tuljapur-area reader | The Wari side story and event; the Navratri quest | `DLG_SIDE_WARI_*`, `QST_SIDE_WARI_*`, `EVT_ASHADHI_WARI_*`, `MAP_SITE_WARI_CAMP`; `DLG_CH01_YATRA_*`, `QST_CH1_TULJAPUR_YATRA_*`, `EVT_NAVRATRI_TULJAPUR_*` |
| Kannada and Punjabi speakers | Ramesh Gowda's greeting; Ustad-ji's register | `char.ramesh`, `char.kulwant` rows |

Status of all four rows: **Complete: signed off by the project owner** (28 edits imported with the 235, 101 approved as-is).
