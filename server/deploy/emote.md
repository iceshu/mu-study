# G48 · 表情与快捷语

Sync **configs/emote.yaml** with the new server binary before restarting (deploy.sh already syncs the full configs directory). Missing or invalid config stops startup. No SQL migration: three quickPhrases strings are stored in the character JSON. Deploy the Godot client with the server; older clients may display unrecognized chat channels.

- 1006 adds `emotes` (eight clockwise labels, 1–4 code points each) and `quickPhrases` (three slots; empty uses the client default).
- 1013 `{channel:"emote",text:"你好"}` → 1014 only to players in the sender's current AOI, including the sender, excluding blocked relationships. Labels must exactly match the configured wheel. Bubbles expire after 3 s.
- 1013 `{channel:"phrase",slot:2,text:"需要支援！"}` → private 1014 echo after successful save. Slots are 1–3, single line, 1–24 code points. Sending uses ordinary `party` or `guild` chat with existing membership checks. Emotes, edits and public/group chat share the existing 1/s character throttle.
- `blocked` rejects case-insensitive substrings in chat, horns (before consumption), whispers and slot edits. It does not normalize lookalikes or remove intervening punctuation. Restart to reload.
