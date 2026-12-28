# Quest client verification

Branch `wt/quest-client`, baseline `38a43717` (fresh fetch matched origin/main). No server/export preset edits, no push/merge.

## Implementation

- `scripts/net/proto.gd`: C2S_QUEST_ACCEPT 1037, C2S_QUEST_COMPLETE 1038, S2C_QUEST_SYNC 1039, S2C_QUEST_RESULT 1040.
- `autoload/game_app.gd`: persistent QuestState, send helpers, authoritative sync handling and result toast. Both requests use exactly `{questId: int}` (Go QuestIDReq). No optimistic progress, completion, inventory or reward updates.
- `scripts/game/quest_state.gd`: full-list replacement, accepted/turned-in distinction (`done` is turned in, NOT ready), objective progress, complete eligibility and tracker formatting. Kill updates arrive via 1039; do not count entity_die locally.
- Quest definitions: runtime catalog (`ServerRules.QUESTS`, from `GET /content/catalog.json`; bundled snapshot `assets/catalog.json`, regenerate with `UPDATE_CATALOG=1 go test ./internal/game -run TestBundledCatalog` in `server/`). Objective names come from the catalog's `monsterNames`.
- `scripts/ui/quest_ui.gd`: standalone scrollable list/detail, three categories, progress bars, reward text, eligibility reason, 44px actions, outside/✕ close. Uses the HUD's existing nested MuTheme constants/functions, without restyling other panels.
- `scripts/ui/mu_hud.gd`: shared dialog_actions container, server payload-driven quest buttons, documented shop hook integrated. Tracker sits **under the vitals block**, with a 44px tappable area opening the quest log. Geometry verified clear of vitals, minimap and skill cluster at 1280×720 and 844×390.

The baseline did not contain dialog_actions or an applied shop hook, contrary to the brief. SHOP_HOOK.md explicitly calls it an integration variable. Existing portrait/text/close/menu behavior retained. Server npcQuestIDs intentionally omits in-progress quests; accepted quests remain accessible from the tracker/log.

## Results

- quest_verify: PASS headless and Xvfb; protocol values read and compared against Go, QuestIDReq JSON tag checked, sync progress/done, incomplete no-send, ready vs finished, full-list replacement, bag-full message, live UI, tracker formatting, NPC hook and tracker geometry.
- npc_dialog_verify: PASS, exit 0.
- hud_mobile_verify: PASS, exit 0.
- calmness_verify: PASS, exit 0 using its .tscn (it is a scene script, not a SceneTree --script runner).
- shop_verify: PASS, exit 0.
- ui_redesign_verify: PASS, exit 0 on retry with --max-fps 60 (initial run printed PASS but timed out during shutdown).
- hok_camera_verify: INCOMPLETE. Repeated Xvfb runs (default, 60fps, 30fps) timed out around frame_post_draw captures. All initial camera checks passed; one run captured/measured the before frame. No full PASS claimed and existing test was not modified.
- Final incremental editor import: zero errors (`~/workspace/verification/quest-import-final.log`). Fresh import required multiple passes because initial full asset import was interrupted by time limits; pre-import missing-resource errors cleared after assets completed.
- git diff --check: PASS.

Logs in `~/workspace/verification/quest/` plus `quest-test.log` in its parent.

## Screenshots

`~/workspace/verification/quest/{tracker,npc,panel,finished}_{1280x720,844x390}.png` (eight captures). Canned syncs in the real offline map: available quest 3, accepted quest 1 at 3/10, finished quest 2. panel captures show list/detail; finished captures scroll the list and select the finished quest. No live transactions are implied. This model cannot view image attachments; screenshots require human visual review.

## Remaining real Mac / live checks

Real accept → kill → complete, nearby NPC/distance/level errors, actual full-bag reward refusal and successful exp/gold/item delivery; reconnect/map-change timing on real transport; touch/Retina tracker and scroll readability at 844×390. Re-run hok_camera_verify on Mac to finish camera capture regression. No production credentials were accessed or changed.
