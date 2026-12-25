# Developing Melotech: Guild Online

Run `lua5.1 .tools/tests.lua` from the repository root. Keep the version in MelotechGuildOnline.toc authoritative and update CHANGELOG.md for each version. Include tests for changed behavior. Keep startup silent and avoid idle polling and global writes.

For a local test, copy MelotechGuildOnline.toc, Actions.lua, Roster.lua, MelotechGuildOnline.lua, MelotechSmall.tga, GuildOnline.tga, LICENSE and BRANDING.md into a folder named MelotechGuildOnline under the Forever client's Interface/AddOns directory. Verify the copies against the source. Enable the addon at character selection, log in and run `/reload`. Verify the addon list icon and the title without a version under Options > AddOns > Melotech Guild Online. Check for Lua errors and unexpected chat output.

Keep Options accessible when disabled. Gate guild activity on ns.IsEnabled() and stop active work when disabled. Toggle Enabled off and on, reloading after each change to verify persistence.
Check gamepad focus and Back with the roster, member menu and bags. Test combat entry and exit, UI mode changes, guild changes, notes permissions and disabling with a menu open. Simulations do not verify native focus or live performance.

Before deploying UI changes, check which window owns gamepad focus. Exercise registered control callbacks for unchanged and changed values, including roster updates while another window owns focus. Fail on unexpected focus or binding calls. Use a native labeled slider for Grow from. An isolated dropdown reproduced a blocked gamepad action on Back and did not highlight choices with the D-pad. Keep navigation and bindings under WoW control. Exercise competing windows during active browsing and while a member menu is open. Document any untested native behavior explicitly. A direct setter test cannot verify A, Back, taint or protected actions in the client.
Check that the icon matches the Guild Online macro on the action bar. Verify that creation and removal require a click outside combat and leave unrelated macros, cursor contents and action bars alone.
