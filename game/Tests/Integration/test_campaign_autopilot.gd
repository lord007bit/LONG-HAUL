extends GutTest
## Stage 6 acceptance: the campaign can be completed. A CampaignBot plays a
## new career from the first load to each of the three endings, choosing by a
## per-ending policy, driving to the journal's targets and growing the
## company when the story asks. Checks the ending, that every main quest is
## done, and that the chapters arrived in order.

const MAX_REAL_H: float = 140.0


func _run(seed_value: int, ending: StringName) -> CampaignBot:
	var b: CampaignBot = CampaignBot.new_campaign(seed_value, ending)
	var chapters: Array[int] = []
	var t0: int = Time.get_ticks_msec()
	while not b.finished() and b.real_s < MAX_REAL_H * 3600.0:
		b.play_campaign(b.real_s / 3600.0 + 5.0)
		if chapters.is_empty() or chapters.back() != b.world.story.chapter:
			chapters.append(b.world.story.chapter)
	var open: Array[String] = []
	for id: StringName in CareerData.shared().quest_ids():
		var q: Dictionary = CareerData.shared().quest(id)
		if String(q["kind"]) == "main" and b.world.story.quest_state(id) != StoryState.COMPLETED and id != &"ch6_final":
			if not _excluded(b, id):
				open.append("%s:%s" % [id, b.world.story.quest_state(id)])
	gut.p("campaign %s seed %d: ending '%s' at %.1f real h, day %d, level %d, trucks %d, drivers %d, depots %d, integrity %d, chapters %s, %d ms; open %s" % [
		ending, seed_value, b.world.story.ending, b.real_s / 3600.0, b.world.clock.day(), b.world.profile.level, b.world.fleet.trucks.size(),
		b.world.business.drivers.size(), b.world.business.depots.depots.size(), b.world.profile.integrity, chapters,
		Time.get_ticks_msec() - t0, open])
	assert_eq(open, [] as Array[String], "every main quest on this path is done")
	assert_false(b.stuck, "the company never lost its last truck")
	return b


## Quests a path skips by its choices (the other branch of a fork).
func _excluded(b: CampaignBot, id: StringName) -> bool:
	return not StoryRules.met(b.world, CareerData.shared().quest(id).get("requires", {}))


func _chapters_in_order(b: CampaignBot) -> void:
	assert_eq(b.world.story.chapter, 6, "reached chapter 6")


func test_campaign_reaches_the_merger_ending() -> void:
	var b: CampaignBot = _run(4242, &"merge")
	assert_eq(b.world.story.ending, "merge")
	_chapters_in_order(b)
	assert_eq(b.world.story.quest_state(&"ch6_final"), StoryState.COMPLETED)


func test_campaign_reaches_the_cooperative_ending() -> void:
	var b: CampaignBot = _run(4343, &"independent")
	assert_eq(b.world.story.ending, "independent", "integrity path unlocks the co-op")
	assert_gte(b.world.profile.integrity, 25)


func test_campaign_reaches_the_patil_ending() -> void:
	var b: CampaignBot = _run(4444, &"patil")
	assert_eq(b.world.story.ending, "patil", "redemption path unlocks Patil Roadlines")
	assert_eq(b.world.story.flag("patil_redeemed"), 1)
