# PeekPack design system: Specimen

PeekPack's host app is set like a printed type specimen: one card per file type, each showing a real file
in the style Quick Look will use, on cream stock with black ink and one red. The previews themselves are
quiet and typographic so the file, not PeekPack, is what you see. PeekPack does not use Liquid Glass or the
Macloving glass window (owner decision, 13 Nov 2026).

## Where it comes from (13 Nov 2026)

- **The icon first.** A pack of specimen cards fanned on cream stock, the front card set with lines of type
  (two of them red), and a red space bar across the bottom: "press space and see the file". Original vector
  artwork in `design/AppIcon.svg`; rendered sizes in `App/Resources/Assets.xcassets/AppIcon.appiconset`.
- **The palette is the icon's:** stock `#F2ECDF`, ink `#1A1916`, red `#B8301B`. Dark mode is the same sheet
  printed in reverse: warm black stock `#161511`, cream ink `#EEE8DA`, a lighter red `#F2735A` so it keeps
  its contrast.
- **The type is Red Hat** (SIL Open Font License 1.1, bundled in `PeekPackKit/Resources/Fonts`): Red Hat
  Display for titles, Red Hat Text for everything else, Red Hat Mono for code, figures and catalogue labels.
  No SF for interface text. User content keeps its own fonts (and the code font is a setting).
- **The idea from the brief, improved:** the brief asked for a specimen sheet on a strict grid. The details
  added here: catalogue numbers ("No. 07") in tracked mono red, as on a printed specimen; a hairline rule
  under each section like the rules of a type book; the switches drawn as printed On/Off stamps rather than
  iOS-style pills; the samples are live renderings of real files (`App/Resources/Samples`) through the same
  code the extensions run, never pictures.

## Tokens

All tokens live in `PeekPackKit/Design/DesignSystem.swift`. Views use the names, never literal values.

### Colour roles (`PP.Ink`)

| Role | Light | Dark | Light, Increase Contrast | Dark, Increase Contrast | Used for |
| --- | --- | --- | --- | --- | --- |
| `stock` | `#F2ECDF` | `#161511` | `#F7F3EA` | `#0E0D0A` | Window background |
| `card` | `#FBF8F1` | `#201E19` | `#FFFFFF` | `#1A1814` | Specimen cards, chosen rows, button fill |
| `well` | `#EAE3D3` | `#0F0E0B` | `#E6DECB` | `#000000` | Proof drop area, warnings strip |
| `paper` | `#FBF8F1` | `#1A1915` | `#FFFFFF` | `#000000` | Preview background (the theme's paper wins inside previews) |
| `primary` | `#1A1916` | `#EEE8DA` | `#000000` | `#FFFFFF` | Titles, body text, inked buttons |
| `secondary` | `#5C574D` | `#A8A090` | `#3A362F` | `#D3CCBC` | Captions, facts, extensions lists |
| `red` | `#B8301B` | `#F2735A` | `#8E2212` | `#FF9C87` | The one accent: active tab, catalogue numbers, focus ring, "off" notes |
| `onRed` | `#FFFFFF` | `#1A1916` | | | Text on a red fill (check box ticks) |
| `rule` | `#D9D0BD` | `#3A362D` | `#8A8170` | `#8A8270` | Decorative hairlines (card edges, row rules) |
| `control` | `#7A7364` | `#8C8473` | `#3A362F` | `#C9C1B0` | Borders of controls (3:1 on every surface) |
| `selection` | `#F1D8CF` | `#4A2A22` | `#E7BFB1` | `#6A3426` | Selected rows and selected text |
| `stripe` | `#F5F0E5` | `#1F1D18` | `#F0E9DA` | `#141310` | Table striping |

Red means "this one" or "off": it marks the active section, the catalogue number of a type that is on, the
focus ring, and the note on a card whose type is off. It never decorates.

### Type scale (`PP.TypeScale`)

| Token | Face | Size | Use |
| --- | --- | --- | --- |
| `masthead` | Red Hat Display Black | 30 | "PeekPack" in the masthead |
| `title` | Red Hat Display Bold | 22 | Section titles (Code, Data…) |
| `cardTitle` | Red Hat Display Bold | 16 | Card and group titles |
| `body` / `bodyMedium` | Red Hat Text Regular / Medium | 13 | Text and controls; Medium for the chosen option |
| `caption` | Red Hat Text Regular | 11 | Notes, footnotes, facts |
| `label` | Red Hat Mono Medium, tracked 1.2 | 10 | Catalogue numbers, extension lists, stamp labels |
| `code` | Red Hat Mono Regular | 11 | Code in the app's own surfaces |

Every SwiftUI font is `relativeTo:` a text style, so it grows with the system's larger text setting.

### Space, shape, stroke, motion

- **Grid:** 4 points. Steps `xxs 2, xs 4, s 8, m 12, l 16, xl 24, xxl 32, page 40`. Window gutters are `xl`,
  card padding `l`, gaps between cards `l`.
- **Radius:** cards and wells 3 (trimmed stock, barely rounded), controls 2. Nothing is pill-shaped.
- **Stroke:** hairline 1, ink 1.5 (glyphs, chosen theme row), focus 2 (focus ring, active tab underline).
- **Motion:** quick 0.14 s, settle 0.22 s, ease-out, for toggles and choices only. With Reduce Motion every
  animation is off (`PP.Motion.animation()` returns nil). Nothing moves on its own.
- **Layout:** minimum window 760 × 520; cards at least 264 wide in an adaptive grid; card samples 132 high.

## Components

All in `App/Views/Controls.swift` unless noted.

| Component | What it looks like | States |
| --- | --- | --- |
| `InkTab` (masthead sections) | Text in `body`, secondary; chosen in `bodyMedium`, primary, with a 2-point red underline | rest, chosen, focused (red ring), pressed |
| `StampToggle` (On/Off) | Two cells in mono `label` type, hairline `control` border; "On" chosen is an ink block with stock text, "Off" chosen is a `well` block | on, off, focused; VoiceOver: label, value "On"/"Off", toggle trait |
| `InkButtonStyle` | Bordered `card` fill with `control` border; `prominent` is filled with ink and stock text | rest, pressed (75 %), disabled (45 %, with a tooltip saying why) |
| `InkChoice` (segmented) | Bordered cells divided by hairlines; the chosen one is inked | as above; each option is a button with the selected trait |
| `SizeStepper` | − size + in a bordered box, size in mono figures | − disabled at 9 pt, + at 24 pt; adjustable for VoiceOver |
| `ThemeRow` | The theme's paper with five letters in its token colours, name and one sentence; chosen row is a card with an ink border and a red tick | rest, chosen, focused |
| `SpecimenCard` (`SpecimensView.swift`) | Catalogue number and stamp, title, extensions in mono, the live sample in a hairline frame, a footnote | on; off (sample desaturated at 40 %, number secondary, footnote in red) |
| Preview header (`PreviewViewController.swift`) | File name in Text Medium 13, facts in Mono 10, view switch tabs at the right; a notice strip in `well` with a 3-point bar (red for problems) | one mode (no tabs), several modes, notice, problem |
| Glyphs (`Glyphs.swift`) | 18 glyphs on a 16-point grid, 1.5 stroke, square caps: folder, file, page, lock, chevrons, drop, check, warning, eye, gear, grid, table, braces, archive, text, open, external | drawn in any token colour |

## Previews (inside Quick Look)

Previews are quiet: the theme's paper, the file's text, a header strip of 48 points with a hairline under it.

- **Themes** (`SyntaxTheme.swift`): Specimen (default), Newsprint, Blueprint, Garden, Ink. Each has light and
  dark palettes and follows the system appearance. Ink uses weight instead of colour. Comments are italic,
  function names medium weight.
- **Code and logs:** monospaced at the chosen size, line numbers in a gutter with a hairline, no wrapping
  unless chosen. Logs: timestamps muted, levels coloured (fault/error in the deleted colour, warnings in the
  attribute colour, info in the keyword colour, debug muted).
- **Markdown and notebooks:** Red Hat Text at the chosen size + 2, headings in Red Hat Display with a
  hairline under H1 and H2, code blocks on the theme's well, quotes with a 3-point accent bar, tables with an
  ink rule under the header and light striping, task boxes drawn in the accent colour.
- **Data:** a two-column tree (keys medium, values coloured by type, container summaries in italics).
- **Tables:** a frozen header in Red Hat Text Medium with an ink rule, a row-number column, light striping.
- **Archives:** name with folder/file/lock glyph, size, modified date.

### Contrast (measured 13 Nov 2026, WCAG 2 relative luminance)

App colours: text roles against every surface (4.5:1 needed), `control` against every surface (3:1 needed).

| Colour | Surface | Light | Dark | Light, more contrast | Dark, more contrast |
| --- | --- | ---: | ---: | ---: | ---: |
| primary | stock | 14.9 | 15.0 | 19.0 | 19.4 |
| primary | card | 16.6 | 13.6 | 21.0 | 17.7 |
| primary | well | 13.8 | 15.8 | 15.7 | 21.0 |
| secondary | stock | 6.1 | 7.0 | 10.8 | 12.2 |
| secondary | card | 6.8 | 6.4 | 12.0 | 11.1 |
| secondary | well | 5.6 | 7.4 | 9.0 | 13.1 |
| red | stock | 5.1 | 6.4 | 7.9 | 9.6 |
| red | card | 5.7 | 5.8 | 8.8 | 8.7 |
| red | well | 4.7 | 6.8 | 6.6 | 10.4 |
| control | stock | 4.0 | 4.9 | 10.8 | 10.9 |
| control | card | 4.4 | 4.5 | 12.0 | 9.9 |
| control | well | 3.7 | 5.2 | 9.0 | 11.7 |

Preview themes: the lowest ratio of any token colour (including muted comments) against the theme's paper and
against its code-block well.

| Theme | Light on paper | Light on well | Dark on paper | Dark on well |
| --- | ---: | ---: | ---: | ---: |
| Specimen | 5.5 | 5.0 | 5.7 | 5.2 |
| Newsprint | 5.1 | 4.6 | 5.5 | 5.0 |
| Blueprint | 5.2 | 4.8 | 7.3 | 6.5 |
| Garden | 5.2 | 4.8 | 6.5 | 5.9 |
| Ink | 6.5 | 5.8 | 7.4 | 6.7 |

`ThemeTests` in `Tests/PeekPackKitTests` checks both tables on every test run.

## Rules

- Tokens only; no literal colours, sizes or fonts in views.
- Never `glassEffect`, system materials, `.formStyle(.grouped)`, SF Symbols or SF for interface text in
  PeekPack's windows. Glyphs come from `Glyphs.swift`.
- No gradients, shadows, emoji, fake 3D, stock pictures, or centred walls of text. Text is left-aligned.
- No em dashes in interface text. Short, plain, specific words.
- Every control is keyboard reachable, has a red focus ring and a VoiceOver label (and value where it has one).
- A disabled control says why (tooltip).

## What stays system-drawn

The About window (MaclovingKit, never restyled), open panels, alerts, menus, the window's traffic lights,
scroll bars, and the find bar inside previews. Onboarding uses the MaclovingKit template with PeekPack's
fonts and colours passed through its style hook.

## Accessibility

- Light, Dark and Increase Contrast each have their own values (table above).
- Reduce Motion turns off the only animations (toggles, choices).
- Larger text: SwiftUI fonts scale relative to text styles; previews follow the size setting (9 to 24 points).
- VoiceOver: sections are a labelled group of buttons with the selected trait; cards are containers named
  "<type>, on/off"; the stamps are toggles; preview headers expose the facts as one label; trees and tables
  have labelled cells.
- Keyboard: ⌘1 to ⌘4 for sections, ⌘O to open a file to proof, ⌘Z for undoing a setting, ⌘+ and ⌘− for
  text size; inside a preview ⌘1 and ⌘2 switch views and ⌘F finds.

## Decisions (dated)

- 13 Nov 2026, owner: PeekPack has its own non-glass look; Red Hat faces; specimen-book direction.
- 13 Nov 2026, this build: the stamps instead of switches; live samples rendered by the extensions' own code;
  Red Hat Mono as the default code font (a setting offers SF Mono, Menlo and Courier New); five themes.
- Alternative considered: a darker "proof press" direction (ink-black window, cream cards, red as a spot
  colour), set aside because the brief's cream stock reads better beside Finder in both appearances and the
  dark mode already gives the reversed sheet. Recorded in `docs/design-review/README.md`.
