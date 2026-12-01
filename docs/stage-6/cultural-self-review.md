# Stage 6 cultural self-review

**Date:** 2026-11-29. **Scope:** all Stage 6 content: the story campaign (70 quests, 70 dialogues, 17 phone messages, 9 world events, 3 endings), the radio (3 stations, 9 RJ lines, 7 track titles), the yard buildings, the production truck models and liveries, and photo mode.
**Basis:** `docs/design/indian-authenticity-reference.md` §8 (cultural sensitivity rules) and §6 (people and languages), plus `docs/design/story-characters.md` §6 (tone).

**This is a self-review, not the cultural review.** Rule 7 of §8 asks for a review by people from each region, and decision **D-9** (cultural and language reviewers, user-provided) is still open. That review remains a sign-off condition for Stage 6 and Stage L. This document records what the development team checked and changed, so the human reviewers can start from it.

## Method

1. Read every Stage 6 English line in `MasterText.csv` and `WorldText.csv` (dialogue, choices, messages, quest text, events, endings, radio).
2. Searched both tables for terms that need care (religion, community, caste, corruption, poverty, regional labels, slurs) and read each hit in context.
3. Checked each character's translator note against §6.1 (regional voice, code-switching, honorifics) and §8 rule 2 (individuals first).
4. Reviewed Cycles stills of the four yard buildings and the truck roster against §2.3 and §5.

## Findings

| # | Area | Rule | Finding | Outcome |
|---|---|---|---|---|
| 1 | Religion | §8.1 | Pilgrimages appear as dignified world events and side stories: the Ashadhi Wari to Pandharpur (water and food for the dindi camps; "go gently through the crowds") and Navratri at Tuljapur (temple-kitchen supplies before the road closures). Traffic slows; nobody is mocked. | No change |
| 2 | Religion | §8.1 | "Vitthal will remember" (Sunanda, Wari side story) means the deity of Pandharpur. Vitthal is also the name of a Vidarbha cotton farmer in another side story, so a translator could read it as the farmer. | **Fixed:** the translator note now says it is the deity, keep it reverent |
| 3 | Religion | §8.1 | The side-story title "Ganpati Bappa" is a devotional call. A literal translation would lose it. | **Fixed:** translator note: keep and transliterate, from "Ganpati Bappa Morya" |
| 4 | Community | §8.2 | The Ganesh murti side story is offered by Anwar Shaikh, a Muslim mechanic, for a friend's murti-making family in Pen. This shows ordinary neighbourly life without comment. | No change |
| 5 | Community | §6.1, §8.2 | Names follow regional conventions (Jadhav, Gill, Shaikh, Patil, Deshmukh, Mehta, Reddy, Gowda, Waghmare, Kaur, More, Kamble). No line ties a trait or job to a community. The dhaba "Hotel Maratha Darbar" follows a common real naming style and is not a joke. | No change |
| 6 | Language | §6.1 | Code-switching is in the translator notes, not caricatured in English: Kavita mixes English and Marathi, Anwar has a Dakhini flavour, Ramesh greets in Kannada ("Namaskara"), and Ustad-ji says "puttar". The player's lines are gender-neutral. | No change |
| 7 | Enforcement | §8.3 | Inspector More is "neither villain nor saint". Patil Seth's overloading offer is a choice with consequences, and the refusal path is fully viable. There is no bribery mechanic. The broker says "I am a broker, not a thief": a character defending his trade, not the game accusing brokers. | No change |
| 8 | Rural life | §8.4 | The Vidarbha cotton farmer under debt and the Beed civil hospital doctor are written with dignity. The player helps as a carrier, not a saviour. | No change |
| 9 | Brands | §8.5 | Every company, OEM, station and app is fictional: MalGaadi, Patil Roadlines, Mehta Cargo Movers, Sur Sangam, Sahyadri Lok, Dakkhan Express. The dealer showroom fascia is brand-neutral. | No change |
| 10 | Accidents | §8.6 | Story crises (brake fade, the Chapter 3 truth about Datta's accident) are told as consequence and memory, without gore. | No change |
| 11 | Music | GDD audio, §7 | All seven tracks are original compositions on pentatonic raga material (Bhupali, Durga, Megh flavour, Shivranjani). There are no film or commercial songs. Raag names are kept in the titles. "Durga at Dusk" names the raga, and its note says to keep the raag name. | No change |
| 12 | Radio languages | §6.1 | The stations are Hindi (Hindustani instrumental), Marathi (folk: dholki, tasha) and Dakhni/Urdu (Deccan fusion), matching the Marathwada–Hyderabad corridor. The RJs (Meera, Pandu, Salim) are fictional and speak to drivers about safe ghat driving and chai stops. | No change |
| 13 | Yard art | §5.2, §2.3 | The workshop has a marigold and mango-leaf toran over the service bay. This is a common shop-front custom across communities, so it is not a religious marker. Buildings sit on brick plinths and have corrugated cladding, rolling shutters and roof water tanks, which is normal Deccan commercial architecture. Default trucks stay tasteful (§2.3), and company livery is the player's own paint. | No change |
| 14 | Safety | story-characters §3 | Phone messages arrive in the journal. Nothing asks the player to use a phone while driving. Photo mode freezes the world. | No change |

## Open points for the human reviewers (D-9)

> **Closed 2026-12-01.** The project owner reviewed all four text areas below line by line during the full Hindi review and signed D-9 off: 129 rows, 28 edited and imported, 101 approved. No separate regional reviewers are needed. See `docs/localization/localization-audit.md` §9. The visual-library point (last bullet) is not a reviewer item and is tracked separately.

- **Marathi idiom.** Sunanda-tai, Datta and the Sahyadri Lok RJ lines carry Marathi voice only in translator notes. A Marathi speaker should check that the notes ask for the right register.
- **Dakhni.** A Hyderabad or Solapur Dakhni speaker should check Anwar's voice notes and the Dakkhan Express lines.
- **Pilgrimage portrayal.** A warkari or Pandharpur-area reviewer should check the Wari side story and event, and a Tuljapur-area reviewer should check the Navratri quest.
- **Kannada and Punjabi touches.** Check Ramesh Gowda's greeting and Ustad-ji's register.
- **Visual library.** `docs/reference/` still has no photo references (indian-authenticity-reference §9; the sandbox cannot reach image hosts). The yard buildings and trucks were built from written references and should be compared with real photos.
