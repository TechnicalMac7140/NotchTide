# MediaRemoteAdapter

Third-party component, bundled to read the macOS "Now Playing" session.

- Project: https://github.com/ungive/mediaremote-adapter
- Commit: 9e9dcbe4f05e322a35e818c256b3e960c3a74f28
- License: BSD 3-Clause (see LICENSE)
- Built locally with CMake 4.5.1 against the macOS 27.2 SDK. Deployment target macOS 14.0, universal (arm64 + x86_64).

The framework is not linked into NotchTide. The Perl script loads it inside
`/usr/bin/perl`, which macOS lets read MediaRemote. NotchTide starts
`perl mediaremote-adapter.pl MediaRemoteAdapter.framework stream` and reads
one JSON object per line.
