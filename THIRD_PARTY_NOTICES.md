# Third-Party Notices

ZanGIT incorporates or depends on the following permissive open-source packages, vector icon assets, and open compression/version-control specifications. All runtime dependencies are distributed under permissive licenses (MIT / Apache-2.0 / BSD). ZanGIT uses a clean-room native Zan implementation of Git object/index/packfile formats and links zero GPL or LGPL code (no `libgit2` or GPL `git` binary embedding).

## 1. Zan Language Standard Library & SDK Packages
- **Components**: `Zan.AppUpdate`, `Zan.Commercial`, `Zan.Diagnostics`, `Zan.Gui`, `Zan.Gui.DataTable`, `Zan.Gui.Dialogs`, `Zan.Gui.Markup`, `Zan.Gui.Testing`, `Zan.Gui.Theme`, `Zan.Gui.Widgets`, `Zan.IO.Compression`, `Zan.Json`, `Zan.Keychain`, `Zan.Security`
- **License**: MIT License

## 2. Tabler Icons
- **Component**: Embedded vector icon set (`Zan.Gui/src/Zan/Gui/icons/tabler.json`)
- **License**: MIT License

## 3. Open Algorithms & Format Specifications Referenced
- **RFC 1950 & RFC 1951**: ZLIB Compressed Data Format & DEFLATE Compressed Data Format Specifications
- **FIPS 180-4 (SHA-1 / SHA-256)**: Cryptographic content-addressable object hashing specifications
- **Eugene W. Myers (1986)**: An O(ND) Difference Algorithm and Its Variations
- **Git Packfile v2 & Index v2/v3 Binary Format**: Public repository on-disk storage specifications
