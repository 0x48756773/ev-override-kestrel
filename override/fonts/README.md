# The game's fonts (WP6.26)

`run.ps1` and `package.ps1` copy these into the game's `Fonts` folder. The engine registers each face by family and style, and looks a font name up there first, before the system's fonts. So Windows, macOS, Linux and the Steam Deck all draw the same text.

| File | Family | Used for | Widths match | Licence | Source |
| --- | --- | --- | --- | --- | --- |
| `Arimo-Regular.ttf` | Arimo | Dialogs, panels and all other port text (formerly Arial) | Arial | OFL 1.1, `Arimo-OFL.txt` | Google Fonts, 2026-12-14 |
| `Coppet-Regular.ttf` | Coppet | The Main Screen's pilot box, 9 pixels (the original's Geneva 9) | Geneva 9 (printable ASCII only) | OFL 1.1, `Coppet-OFL.txt` | systemless 0.129.2 crate, `quickdraw/fonts/coppet` |
| `NimbusRoman-Regular.ttf` | Nimbus Roman | The Main Screen's credits, 24 pixels (the original's Times 24) | Times | OFL 1.1, `NimbusRoman-OFL.txt` | systemless 0.129.2 crate, `quickdraw/fonts/urw` (URW Core 35, OFL option) |
| `Cousine-Regular.ttf` | Cousine | The engine's developer console (formerly Menlo, macOS only) | — | OFL 1.1, `Cousine-OFL.txt` | Dear ImGui submodule, `misc/fonts` |

Keep each licence file next to its font when redistributing. The OFL forbids selling the fonts on their own. Coppet's licence reserves the font name "Systemless".
