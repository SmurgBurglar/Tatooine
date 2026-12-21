# Tatooine

A wallpaper slideshow for KDE Plasma 6 that changes pictures with classic space-opera film wipes. In Plasma's settings the plugin is called **Swipe**.

> **AI disclosure:** all of the code and documentation in this repository was written by an AI, [Claude](https://claude.com/claude-code) by Anthropic, using Claude Code. A person decided what it should do and tried it out on their own desktop. The testing described below was also done by the AI. Please read the code before relying on it.

## Features

- **Nine wipes:** straight edge, clock (clockwise and counter-clockwise), iris (opening and closing), barn doors (opening and closing), blinds and fade. Tick the ones you want.
- **Pulses:** split a swipe into several pushes, with a pause between them, or run it at a steady speed.
- **Busiest part last:** picks a wipe and direction that uncover the most detailed part of the picture last.
- **Aimed iris:** centers the iris on a face or emblem.
- **Order:** by name, random, or most similar picture next.
- **Sources:** your own folders and Plasma's picture-of-the-day providers.
- **Color mode:** keep the desktop one color and show wallpapers only during the swipe.
- **Pauses when hidden:** no swipes behind a maximized or full-screen window, or while the screen is locked.

## Install

Needs KDE Plasma 6. It has only been tested on Plasma 6.8 with Wayland. The picture-of-the-day sources also need Plasma's own picture-of-the-day plugin.

```bash
git clone https://github.com/SmurgBurglar/Tatooine.git
./Tatooine/install.sh
```

Then right-click the desktop, choose **Desktop and Wallpaper**, and set the wallpaper type to **Swipe**.

After an update, restart Plasma's shell to load the new version:

```bash
systemctl --user restart plasma-plasmashell
```

If `qsb` (from Qt's shader tools) is installed, the script rebuilds the shader. Otherwise it uses the prebuilt one.

## Uninstall

Choose another wallpaper type first, then run:

```bash
kpackagetool6 -t Plasma/Wallpaper -r local.swipe
```

## Known limits

- The iris does not truly recognize faces. It looks for symmetrical, portrait-like figures and compact shapes that stand out, so it misses some, especially faces that are off to one side or turned away.
- The Flickr source failed to load in testing. The error came from Plasma's own Flickr provider.
- A maximized window counts as hiding the desktop even if it is see-through.
- Pausing on the lock screen was tested with a simulated lock signal, not a real lock screen.

## License

[MIT](LICENSE)

This is an unofficial fan-named project. It is not affiliated with or endorsed by Lucasfilm, Disney or KDE.
