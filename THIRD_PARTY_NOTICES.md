# Third-party notices

This file covers the source tree and its distribution targets. The Windows playtest [notice generator](tools/three/windows_notices.py) produces separate client and server notices. Each ZIP carries `THIRD_PARTY_NOTICES.md`, a CycloneDX 1.5 inventory named `sbom.cdx.json` and license texts. Open **Credits** in the installed launcher to view the documents. See [Windows package checks](docs/WINDOWS_RELEASES.md#package-credits-and-software-inventories).

## Runtime components

The Linux x64 game bundles Godot 4.4.1 and Node.js 24.14.0. Their license notices ship in `licenses/Godot.txt` and `licenses/Node.txt`.

### Godot Engine

The Windows playtest client includes Godot's compiled engine notices in `licenses/Godot.txt`. It also incorporates the [NVIDIA Godot Vulkan fork](https://github.com/NVIDIA-RTX/godot/tree/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a) and [NVIDIA Streamline 2.10.0](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0) production binaries. Their license and third-party notices are included under `rtx-engine`. NVIDIA, RTX and DLSS are marks of NVIDIA Corporation. This software contains source code provided by NVIDIA Corporation.

The Windows playtest ships the two Direct3D runtime DLLs included with the NVIDIA engine. The packager matches their hashes to [Direct3D 12 Agility SDK 1.618.5](https://www.nuget.org/packages/Microsoft.Direct3D.D3D12/1.618.5) and includes its terms in `licenses/Direct3D.txt`.

The native game client is built with Godot Engine 4.4.1 or a compatible later 4.x release.

Copyright © 2007-present Juan Linietsky, Ariel Manzur and contributors.

Godot Engine is available under the MIT License. Official source and full third-party engine notices are available from <https://github.com/godotengine/godot> and are included by the Godot export process where required.

### Node.js

The Windows playtest workflow uses Node.js 24.14.0. Local playtest builds record the actual runtime version and ship the matching license bundle in `licenses/Node.txt`. Node.js is copyright Node.js contributors and is available under the MIT License. The bundle includes notices for embedded dependencies.

The separate version-tagged standalone server records runtime provenance and the verified npm tarball digest in `runtime/RUNTIME_SOURCE.txt`. The [Node.js 24.14.0 source](https://github.com/nodejs/node/tree/v24.14.0) includes the complete license bundle.

### ws 8.21.1

The server bundles [ws](https://github.com/websockets/ws/tree/8.21.1) and its MIT License in `node_modules/ws/LICENSE`.

Copyright © 2011 Einar Otto Stangvik.  
Copyright © 2013 Arnout Kazemier and contributors.  
Copyright © 2016 Luigi Pinca and contributors.

## Atlas and type

The thirteen local district maps use [OpenFreeMap](https://openfreemap.org/) vector tiles, © [OpenMapTiles](https://openmaptiles.org/) and © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). The map data and [derived street coordinates](apps/server/src/market-streets.ts) are available under the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/). The [map generator](tools/three/districts.py) samples snapshot `20261122_124456_pt` at zoom 13. The game supplies fictional sites, venue names, listings and market values. These maps are for gameplay.

Made with [Natural Earth](https://www.naturalearthdata.com/about/terms-of-use/). The public-domain data includes [Natural Earth II with shaded relief and water](https://www.naturalearthdata.com/downloads/50m-raster-data/50m-natural-earth-2/), [Admin 0 countries](https://www.naturalearthdata.com/downloads/50m-cultural-vectors/50m-admin-0-countries-2/) and [lakes](https://www.naturalearthdata.com/downloads/50m-physical-vectors/). The game adds colors, region hubs and gameplay values. The boundaries are for game navigation.

[DM Sans](https://github.com/google/fonts/tree/main/ofl/dmsans) is copyright 2014 The DM Sans Project Authors. [Fraunces](https://github.com/google/fonts/tree/main/ofl/fraunces) is copyright 2018 The Fraunces Project Authors. Both are distributed under the SIL Open Font License 1.1. See [DM Sans terms](apps/client-godot/assets/atlas/DMSans-OFL.txt) and [Fraunces terms](apps/client-godot/assets/atlas/Fraunces-OFL.txt).

## Guest speech

Guest lines were synthesized locally with [Kokoro-82M v1.0](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad, using [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx) and its [model files](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0). The model weights are Apache-2.0 and the Python wrapper is MIT. The model card credits Koniwa and SIWIS training data. The game distributes prerecorded Ogg Vorbis clips of the project's [dialogue](packages/game-data/menu/speech.json). The model and synthesis tools stay on the development machine.

## Development-only components

The source tree uses the following development tools.

- TypeScript 5.9.3 — Apache License 2.0, Microsoft Corporation.
- `@gdscript-analyzer/core` 0.6.1 — MIT OR Apache-2.0, Yaniv Kalfa and contributors.
- Node.js type declarations — MIT, DefinitelyTyped contributors.
- `@types/ws` — MIT, DefinitelyTyped contributors.

CI uses third-party GitHub Actions and a Godot setup action under their respective repository licenses. The Windows playtest inventory covers bundled runtime files and content dependencies. Development tools and the separately installed Tailscale service are outside those ZIPs.

## MIT License

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the “Software”), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Apache License 2.0

The full Apache License 2.0 text is available at <https://www.apache.org/licenses/LICENSE-2.0>. Source redistributors must retain the exact license and notices supplied with each Apache-licensed dependency.
