# 3D Widgets

Turn any Serpantinum desktop widget (built-in or plugin) into a sculpted **3D matte or crystal-glass slab** right from the Widget Editor — with zero permissions and zero external dependencies.

## Features

- **Per-Widget 3D Studio**: Click the `󰆧` cube button in the Widget Editor toolbar on any selected widget to customize:
  - **Pitch (X), Yaw (Y), Roll (Z)** with true 3D camera perspective.
  - **Glass Finish Toggle**: Switch smoothly between clean **Matte** 3D slabs and translucent **Crystal Glass** with curved-edge Snell refraction, Fresnel highlights, and soft glass shadows.
  - **3D Thickness (0–28 px)** & **Edge Bevel (0–100%)**: Real single-pass raymarched 3D SDF geometry (`shaders/glass3d.frag`) with adaptive 9× subpixel anti-aliasing that conforms to rounded cards, circles, and floating text widgets.
  - **Glass Sheen & Floating 3D Shadow**: Energy-conserving skylight reflection and soft Gaussian shadow behind the widget.
  - **Interactive Hover 3D Tilt**: Smooth cursor parallax on the desktop (0% idle CPU when not hovered).
- **6 Built-in Presets**: `Flat`, `Float`, `Left wall`, `Right wall`, `Isometric`, `Desk`.
- **Clean Unload**: Disabling or uninstalling the plugin immediately restores every widget to flat 2D without touching any shell files.

## Shader Build

The compiled Qt6 RHI shader (`shaders/glass3d.frag.qsb`) is generated from `shaders/glass3d.frag` with Qt Shader Baker:

```bash
qsb --qt6 -o shaders/glass3d.frag.qsb shaders/glass3d.frag
```

## Credits

Widget host-discovery pattern inspired by [`ignatiliya.widget-tilt`](https://github.com/ignatiliya1/serpantinum-widget-tilt) (MIT).

## License

MIT
