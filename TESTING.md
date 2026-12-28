# Guild Online 1.1.0 verification

Compare with 1.0.0 (ac8c4b6) on WoW Forever. Blizzard's CommunitiesMemberList filters member events by club ID. Use C_Club.GetGuildClubId for that check and keep the existing guild refresh when identity is unavailable. The compact roster needs party ordering across online guild members. WoW provides group unit GUIDs, so party-only events can reuse the online roster. Guild events, incomplete data and changed officer access require a full refresh.

Check party join, leave, reordering, officer permissions, updates while the member menu is open, combat, competing windows, disable and re-enable. Keep the original corner, scroll reset, menu and gamepad behavior. Run the Lua tests before deployment. Simulations cannot verify physical input, taint or live performance.

## Simulated results

The Lua 5.1 harness used 500 guild entries with 20 separate event batches per case. With the member menu closed, unrelated community presence updates and unchanged group updates each dropped from 10,000 guild member reads to zero. The group case dropped from 820 text assignments to zero. Guild roster updates still made 10,000 reads and no text assignments. A single burst of 20 unrelated presence updates dropped from 500 reads to zero. These counts do not measure client timing, CPU or allocations.

Roster scrolling and the member menu remain unchanged pending review. The last visible row still links to itself on D-pad Down.

The roster applies the configured size to four labels per row. Compare the native font file, size and flags before writing them again. Test scrolling across reused rows and changing the font size with ten rows visible. The member dialog and roster share one display text sanitizer.
