# Melotech: Guild Online

A compact online guild roster for WoW Forever. Party members appear first, followed by guild members sorted by level and name. Drag the panel to move it and use the mouse wheel to scroll.

## Installation

Install Melotech: Guild Online for WoW Forever through CurseForge or extract the [release ZIP](https://github.com/MelotechWoW/MelotechGuildOnline/releases) into your Forever client's `Interface\AddOns` folder. Check that `MelotechGuildOnline\MelotechGuildOnline.toc` sits directly inside it. Enable the addon in the AddOns list. No other addons are required.

## Get started

Use **Options > AddOns > Melotech Guild Online** to enable the addon. Open **Header**, **Members**, **Panel**, **Font**, or **Macro** to adjust individual settings. Use the **Grow from** slider to keep one corner fixed as the panel resizes. Bottom right is the default and expands up and to the left. Settings are account-wide. **Show guild tabard**, **Show guild name**, and **Show online count** are on by default. Guilds without a tabard design use the compact header. Turn on **Show zone** to see each member's current zone after their name. Under **Members**, **Show full names** controls names only. **Show notes** (off by default) and **Show officer notes** (on by default) apply independently to the roster and member info. Officer notes require guild permission. Turn both note options off to hide all notes without changing how names appear.

Open **Macro** and select **Create Macro** to add **Guild Online** to your account macros. Bind the macro to a gamepad button to focus the guild panel. **Remove Macro** deletes the matching account macro for all characters. Edited or conflicting macros are left alone.

With gamepad UI active, run `/melotechguildonline` directly or from a macro outside combat to toggle focus. Select a member to open the action menu. When someone else leads your party, choose **Suggest Invite** to ask the leader to invite that member. Back closes the current view. The panel stays visible after leaving navigation. Turn off Enabled to hide it and stop guild activity.

See [development and installation](AGENTS.md), the [Apache 2.0 license](LICENSE) and [branding terms](BRANDING.md).
