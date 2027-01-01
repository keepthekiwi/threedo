# ThreeDo

**Three things a day, on purpose.**

[Website](https://keepthekiwi.github.io/threedo/) | [Download](https://github.com/keepthekiwi/threedo/releases/latest) | [Deutsch](README.de.md)

Most of us have far too many to-dos. It is enough to focus on three. ThreeDo is not a to-do list. It is a small focus tool for the Mac: you choose three things for today, and that is the day.

<img src="docs/img/projekte-ruhe-en.webp" width="340" alt="ThreeDo unfolded: one to-do done, two open, one extra"> <img src="docs/img/finale-en.webp" width="340" alt="Animation: small triangles build a large one">

## The rule

- You plan three to-dos a day. No setting raises that limit.
- One done? That makes room for exactly one more. It appears below as an extra.
- At midnight the list starts empty, except for what is in focus. Other unfinished to-dos wait under “Previous days”.

## What it does

- **Triangles at the top of the screen**, next to the camera: a gray outline is free, a blue one is open, solid green is done. Move the mouse there and the list unfolds. Click a circle to check off a to-do, click the text to edit, drag to reorder.
- **Sub-to-dos:** each of the three can have up to three small steps. Hover over the to-do and click the small triangle on the right. They only show while the mouse is there, and each step is one side of the to-do’s triangle, pink while open, green when done. Drag to reorder them, too. You can turn this off in the settings.
- **Focus:** right-click a circle to turn it purple, right-click again to pin the to-do below the triangles, a third time to switch it off. This also works on the triangle of a sub-to-do. Whatever is in focus stays on the list the next day. Finished sub-to-dos don’t come along, so there is room for new ones.
- **“Focus?”:** after 45 to 90 minutes ThreeDo checks. If one of your three is still open and you haven’t checked anything off since the last time, it asks. Click the question away and the next check comes after 40 to 60 minutes. You can change the times or turn it off.
- **Look back:** the last seven days as a list, or week, month, quarter and year as triangles. To-dos you finished later can still be checked off and turn purple.
- **Projects & Next:** a list for what is coming up. The projects themselves can’t be checked off. Each project can have up to three sub-to-dos, which work like the ones above. Right-click up to three projects to mark them: they turn purple, move to the top, and wait on your free to-do slots each new day.
- **Topic widgets:** the (+) next to the gear creates a separate widget for a topic. Give it a heading and add projects. They look like the ones in “Projects & Next” but don’t go on your to-do slots. From the sixth project on, the widget shows only the first five and unfolds while the mouse is on it, from the eleventh on you can scroll. There are at most three, and you can turn each one off in the settings.
- **Recently deleted:** deleted to-dos, sub-to-dos, projects and topics can be restored for 30 days, by right-clicking a widget or in the settings.
- **Sounds** when you check something off, with a finale once all three are done. Pick one of five in the settings or turn them off. They play at the alert volume of your Mac.
- **Two more desktop widgets** for your to-dos and the triangles that you can move or turn off.
- **Questions** above the empty list to help you choose. You can add your own and remove any.
- **English and German**, switchable in the settings. It starts in English.

## Requirements

- A Mac with macOS 14 (Sonoma) or later. Tested on macOS 27 with Apple silicon.
- The download also contains a version for Intel Macs. It has not been tested.
- To build it yourself: Xcode 26 or later (Swift 6.2). Xcode 26.0 runs on macOS 15.6 or later, newer versions need a newer macOS.

## Install

1. Download `ThreeDo.zip` from the [latest release](https://github.com/keepthekiwi/threedo/releases/latest), unzip it and move ThreeDo to your Applications folder.
2. Open it. macOS will say that it can’t check the app. Click “Done”.
3. Within about an hour, open System Settings > Privacy & Security, scroll down and click “Open Anyway”. Confirm and enter your login password. You only do this once per version.

The warning appears because ThreeDo has no Apple Developer ID and is not notarized by Apple. That would take a paid developer account. Only open it if you trust the source, or build it yourself:

```bash
git clone https://github.com/keepthekiwi/threedo.git
cd threedo
scripts/install.sh
```

`scripts/uninstall.sh` uninstalls the app you built. Your to-dos stay.

After an update, macOS may ask whether ThreeDo may access data from other apps. That is its own data from the previous version. Choose “Allow” if you trust the version you installed.

## Privacy

ThreeDo runs in the macOS app sandbox without any further entitlement: no network, no access to your other files. There is no account, no tracking and no update check. Your to-dos and projects, including deleted ones for 30 days, are readable JSON files in `~/Library/Containers/local.threedo/Data/Library/Application Support/ThreeDo/`. If ThreeDo can’t read one of them, it starts empty and keeps the old file next to it with “defekt” in its name. Settings are in the same container. To remove all data, quit ThreeDo and delete the folder `~/Library/Containers/local.threedo`.

## For developers

Swift and AppKit, no dependencies. `scripts/check.sh` runs all checks: rules, user interface, sandbox, memory, leaks and CPU time. While it runs, a test version takes over the keyboard for a moment. Code comments and the output of the checks are in German.

## Say thanks

ThreeDo costs nothing, and you don’t owe anything for it. If it makes your days a little calmer and you feel like it, you can [treat me to a coffee](https://paypal.me/keepthekiwi) through PayPal. A star here on GitHub makes me happy too. The app is the same for everyone. It is a personal thank-you.

## License

Copyright (C) 2026 keepthekiwi

[GPL-3.0](LICENSE). You may use, study, change and share ThreeDo. If you share it, changed or not, its source code has to be available under the same license. It comes without warranty, as far as the law allows.
