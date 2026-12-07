# APEX Music Player

An offline-first Flutter music player for Android with local library management, audio effects, metadata & album art editing, and synced lyrics support.

## Features

- **Offline Audio Playback**: Background playback, lock-screen & notification controls, queue management, and proper Android audio focus handling (`just_audio`, `audio_service`, `audio_session`).
- **Library Management**: Browse and search local songs, albums, artists, playlists, and favorites (`on_audio_query`).
- **Synced & Karaoke Lyrics**:
  - Reads companion lyric files (`.lrc`, `.txt`, `.qrc`, `.ttml`) and embedded lyrics (`ID3v2`, `FLAC`, `M4A`).
  - Fetches synced and plain lyrics online with preview and per-song timing offset adjustment.
- **Tag & Artwork Editor**:
  - Edit song metadata fields (title, artist, album, album artist, genre, year, track/disc numbers) and update album artwork from the device gallery or online search.
  - Optional direct audio file embedding for tags, album art, and time-adjusted lyrics.
- **Equalizer & Visualizer**: Built-in equalizer, bass boost, virtualizer, volume boost, and real-time audio visualizer.

## Credits & Third-Party Providers

APEX Music Player integrates with the following third-party services for optional online lyrics and album artwork lookup:

- **Lyrics**
  - [LRCLIB](https://lrclib.net) ([API Documentation](https://lrclib.net/docs)) — Primary synced and plain lyrics provider.
  - [Lyrica API](https://wilooper.github.io/lyrica-api/developers.html) — Secondary lyrics provider.
- **Album Artwork & Metadata**
  - [iTunes Search API](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/) (`itunes.apple.com`) — Album cover art and tag search.
  - [Deezer API](https://developers.deezer.com/api) (`api.deezer.com`) — Album cover art search.

## Copyright & Disclaimer

- **No Ownership or Rights Claimed**: APEX Music Player does **not** own, host, store, or distribute any music files, album artwork, or lyrics.
- **No Licensing / Permissions**: This project does not hold any copyright licenses or redistribution permissions for any songs or lyrics displayed or fetched through the app.
- **Respective Owners**: All audio tracks, compositions, album artwork, and lyrics belong strictly to their respective artists, songwriters, record labels, publishers, copyright holders, and the third-party providers credited above.
- **Personal Use**: Online lyrics and artwork lookups are queried directly on-device for personal, offline library playback and organization.

## Getting Started

```bash
git clone https://github.com/sivasankar653/musicplayer.git
cd musicplayer
flutter pub get
flutter run
```

### Run Tests & Analysis

```bash
dart analyze lib
flutter test
```

### Build Release APKs

```bash
flutter build apk --release --split-per-abi
```

## License

APEX Music Player is licensed under the **MIT License**.

Copyright (c) 2026 Sivasankar

You are free to use, copy, modify, merge, publish, distribute, sublicense, and sell copies of the software, subject to the conditions of the MIT License.

See the [LICENSE](LICENSE) file for the full license text.

**Third-party content notice:** This license applies only to original source code owned by the APEX Music Player author. Third-party libraries, APIs, music files, lyrics, album artwork, trademarks, and other copyrighted materials remain subject to their respective owners' licenses and terms.
